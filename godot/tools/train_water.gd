extends SceneTree
## Trains Aquarius's water form to dodge. In real fights inside the game: Aquarius (fighter 1) turns into a
## puddle again and again while a hard bot with a random fighter attacks it (fists, kicks, weapons,
## projectiles, its own Special). The puddle's network picks where to flow every 0.12 s (flow left, stay, flow
## right) and learns by Q-learning from a replay memory: struck = -1 and the form ends, every step alive +0.03,
## the value of the next step discounted by 0.9; a frozen target copy is refreshed every 80 forms. Every 500
## forms the network is checked on 160 forms and the best one is kept.
##
## Run:  godot --headless --path . -s tools/train_water.gd -- [forms=1500] [eval=150] [fresh] [out=res://ai/water.json] [seed=1]
## Before and after training the hit rate is measured with learning and exploration off, next to a puddle
## that stands still and one that flows at random.

const D := preload("res://scripts/data.gd")
const NN := preload("res://scripts/nn.gd")
var Specials
const DT := 1.0 / 60.0

var game
var opt := {}
var aqua_id := -1
var t_start := 0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv = a.split("=")
		opt[kv[0]] = kv[1] if kv.size() > 1 else "1"
	seed(int(opt.get("seed", "1")))
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_run()

func _run() -> void:
	for i in 5: await process_frame
	Specials = load("res://scripts/specials.gd")
	game.set_process(false)
	game.ui.visible = false
	for c in game.get_children():
		if c is CanvasItem: c.visible = false
	game.diff = 2
	game.bot_grab_escape = false
	game.autopilot = func(_dt): return game._empty_input()
	for i in D.CHARS.size():
		if D.CHARS[i].key == "aqua": aqua_id = i
	game.brain.frozen = true     # the attackers stay as they are while the puddle learns
	game.brain.no_save = true
	t_start = Time.get_ticks_msec()
	var out: String = opt.get("out", "res://ai/water.json")
	var net = Specials.water_net()
	if opt.has("fresh") or not FileAccess.file_exists(out):
		net.init_random([Specials.WATER_IN, 16, 3], int(opt.get("seed", "1")) + 6)
	var ev_n := int(opt.get("eval", "150"))
	var report := {}
	report["stand_still"] = await _evaluate(ev_n, "still")
	report["random"] = await _evaluate(ev_n, "random")
	report["before"] = await _evaluate(ev_n, "net")
	var forms := int(opt.get("forms", "1500"))
	Specials.water_learn = false   # the trainer learns itself, from the replay memory
	target = net.copy()
	var best = null
	var best_struck := 2.0
	var hits := 0
	var curve := []
	for n in forms:
		Specials.water_eps = lerpf(.4, .05, float(n) / forms)
		var st := await _form("net")
		if st: hits += 1
		_remember(_last_mem, st)
		_replay(net, 8)
		if (n + 1) % 80 == 0: target = net.copy()
		if (n + 1) % 500 == 0:
			# keep the best network seen so far (Q-learning can drift)
			var keep_eps: float = Specials.water_eps
			var ck := await _evaluate(160, "net")
			Specials.water_eps = keep_eps
			if ck.struck < best_struck:
				best_struck = ck.struck
				best = net.copy()
				print("    best so far")
		if (n + 1) % 100 == 0:
			curve.append(snappedf(hits / 100.0, .01))
			print("  forms %d: struck %.2f  (%ds)" % [n + 1, hits / 100.0, (Time.get_ticks_msec() - t_start) / 1000])
			hits = 0
	if best != null:
		net.from_dict(best.to_dict())
	report["after"] = await _evaluate(ev_n, "net")
	report["curve"] = curve
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify({net=net.to_dict(), meta={forms=forms, eval=ev_n, report=report, trained_with="tools/train_water.gd"}}, "\t"))
	f.close()
	print("WATER DONE forms=%d time=%ds  struck: still %.2f random %.2f before %.2f after %.2f" % [forms, (Time.get_ticks_msec() - t_start) / 1000,
		report.stand_still.struck, report.random.struck, report.before.struck, report.after.struck])
	quit(0)

## Share of water forms that got struck, and the average damage taken, with learning off.
func _evaluate(n: int, mode: String) -> Dictionary:
	Specials.water_learn = false
	Specials.water_eps = 0.0 if mode == "net" else 1.0
	seed(9001)   # every policy meets the same attackers
	var struck := 0
	var dm := 0.0
	for i in n:
		var r = await _form(mode)
		if r: struck += 1
		dm += _last_dm
	seed(int(opt.get("seed", "1")) + Time.get_ticks_msec())
	print("  eval %s: struck %.2f  damage %.1f per form" % [mode, float(struck) / n, dm / n])
	return {struck=snappedf(float(struck) / n, .01), dm=snappedf(dm / n, .1)}

var _last_dm := 0.0
var _last_mem: Array = []
var replay: Array = []      # {x, a, r, x2, done}
var target                  # frozen copy for the next-step values
const GAMMA := .9
const STEP_R := .03

func _remember(mem: Array, struck: bool) -> void:
	for i in mem.size():
		var last: bool = i == mem.size() - 1
		var tr := {x=mem[i].x, a=mem[i].a, r=STEP_R, x2=null, done=last}
		if last: tr.r = -1.0 if struck else 0.0
		else: tr.x2 = mem[i + 1].x
		if replay.size() < 30000: replay.append(tr)
		else: replay[randi() % replay.size()] = tr

func _replay(net, batches: int) -> void:
	if replay.size() < 500: return
	for b in batches:
		for k in 32:
			var tr: Dictionary = replay[randi() % replay.size()]
			var y: float = tr.r
			if not tr.done:
				var q2: PackedFloat32Array = target.forward(tr.x2)
				y += GAMMA * maxf(q2[0], maxf(q2[1], q2[2]))
			var q: PackedFloat32Array = net.forward(tr.x)
			net.backward_one(tr.a, q[tr.a] - y)
		net.apply(.0005, 32)

## One water form against a random attacker. Returns true when the puddle got struck.
func _form(mode: String) -> bool:
	var pool: Array = D.roster(1) + D.roster(0)
	var foe_id: int = pool[randi() % pool.size()]
	if foe_id == aqua_id: foe_id = 0
	game.sel = [aqua_id, foe_id]
	game.match_map = ["canyon", "snow", "bamboo", "steppe", "grotto"][randi() % 5]
	game.round_n = 1
	game.boss_fight = false; game.coop = false; game.mp_playing = false
	game.ph = "fight"
	game.start_round()
	game.ph = "fight"; game.pT = 3.0; game.loading = null; game.msg = ""
	game.drop_t = 99.0
	game.clash_cd = 99.0
	game.ai = {cd=.3, mv="none", blk=0.0, read="", counter=0.0, mode="", mode_t=0.0, pend=null}
	var a = game.F[0]; var b = game.F[1]
	a.x = randf_range(120, 840)
	b.x = clampf(a.x + (randf_range(70, 320) * (1 if randf() < .5 else -1)), 70, 890)
	a.face = signf(b.x - a.x); b.face = -a.face
	b.en = 100.0 if randf() < .3 else 0.0
	for i in int(randf() * 20): _tick()
	if game.ph != "fight" or a.st != "idle" and a.st != "walk":
		game.set_st(a, "idle")
	a.en = 100.0
	a.hp = a.hpmax
	Specials.start(game, a, b)
	_last_mem = a.spx.mem
	var hp0: float = a.hp
	var struck := false
	var steps := 0
	while a.st == "spec" and a.spk == "water" and a.t < Specials.WATER.dur and game.ph == "fight":
		if mode == "still":
			a.spx.cd = 1.0; a.spx.dir = 0.0
		_tick()
		steps += 1
		if a.hp < hp0 or a.spk != "water":
			struck = true
			break
		if steps > 600: break
	_last_dm = maxf(0.0, hp0 - a.hp)
	# let it finish reforming so learning from a survived form happens
	var k := 0
	while a.st == "spec" and k < 80:
		_tick(); k += 1
	return struck

func _tick() -> void:
	var dt := DT
	game.now += dt
	if game.hitstop > 0:
		game.hitstop -= dt
		return
	if game.slow > 0:
		game.slow -= dt
		dt *= .3
	game.step(dt)
