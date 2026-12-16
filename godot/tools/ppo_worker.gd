extends "res://tools/train_nn.gd"
## Persistent headless Godot environment. One new policy per synchronized batch.
const BASE := "res://tools/base_5000.json"
const TEMPERATURE := .38
var trace := []
var hz := 30
var ticks := 0

func _heroes() -> Array:
	# Fixed 1.16 opponent pool. Later roster additions don't change the seeds.
	return D.roster(0).filter(func(id): return id < 20)

func _tick() -> void:
	var dt := 1.0 / hz
	ticks += 1
	game.now += dt
	t_round += dt
	if game.hitstop > 0:
		game.hitstop -= dt
		return
	if game.slow > 0:
		game.slow -= dt
		dt *= .3
	game.step(dt)

func _score() -> float:
	var a = game.F[0]
	var b = game.F[1]
	return 3.0 * (maxf(0, b.hp) / b.hpmax - maxf(0, a.hp) / a.hpmax)

func _sample(h, y, bias, allowed) -> int:
	var weights := []
	var offsets := []
	var total := 0.0
	for i in Brain.RESP.size():
		var offset := float(bias.get(Brain.RESP[i], 0.0)) if allowed[i] else -1000.0
		offsets.append(offset)
		var w := exp((y[i] + offset) / TEMPERATURE) if allowed[i] else 0.0
		total += w
		weights.append(total)
	var draw := randf() * total
	var a := 0
	while a < weights.size() - 1 and draw >= weights[a]: a += 1
	trace.append([Array(h), offsets, a, _score()])
	return a

func _run() -> void:
	await frames(2)
	Brain = load("res://scripts/ai.gd")
	game.set_process(false)
	game.ui.visible = false
	game.diff = 2
	game.boss_seen = true
	game.autopilot = Callable(self, "_p1_input")
	root.get_node("Haptics").enabled = false
	learner = Brain.new(false)
	classic = Brain.new(false)
	classic.use_net = false
	sparring = Brain.new(false)
	for actor in [learner, classic, sparring]:
		actor.no_save = true
		actor.frozen = true
		actor.ppo_controller = false
	game.brain = learner
	var base = JSON.parse_string(FileAccess.get_file_as_string(BASE)).net
	if not learner.net.from_dict(base): quit(1); return
	var path: String = opt.dir + "/" + opt.worker
	print("READY ", path)
	while true:
		if not FileAccess.file_exists(path + ".job"):
			OS.delay_msec(10)
			continue
		var job = JSON.parse_string(FileAccess.get_file_as_string(path + ".job"))
		DirAccess.remove_absolute(path + ".job")
		if job.has("stop"): break
		hz = int(job.hz)
		learner.ppo_controller = job.eval and job.get("ppo", false)
		learner.rollout = Callable() if job.eval else _sample
		learner.net.W[-1] = PackedFloat32Array(job.w)
		learner.net.B[-1] = PackedFloat32Array(job.b)
		sparring.net = learner.net.copy()
		if job.eval and not sparring.net.from_dict(base):
			quit(1)
			return
		var batch := []
		for id in job.ids:
			round_i = int(id)
			seed(round_i + int(job.seed))
			learner.ng = {}
			learner.stm_reset()
			learner.hist = "--"
			game.wins = [0, 0]
			game.round_n = 1
			game.F[0].ul = 0
			game.F[1].ul = 0
			game.clk = 0
			game.now = 0
			if job.eval:
				game.last_fall = -1
				game.last_corner = -1
			game.bunty = 0
			game.sea.new_match()
			game.sea.ship.at = 999.0
			trace = []
			ticks = 0
			var opp: String = SCHED[round_i % SCHED.size()]
			var result := await _round(opp, learner)
			if game.ph != "end":
				push_error("Incomplete duel %d in %s" % [round_i, game.ph])
				quit(1)
				return
			batch.append([round_i, opp, result.w, ticks, _score(), trace])
		var out := FileAccess.open(path + ".tmp", FileAccess.WRITE)
		out.store_string(JSON.stringify(batch))
		out.close()
		DirAccess.rename_absolute(path + ".tmp", path + ".done")
	quit()
