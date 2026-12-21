extends SceneTree
## Trains the AI's hidden retreat network (`res://ai/retreat.json`) in real downed/wakeup fights inside the game.
## Scenario: the opponent (fighter 0) is knocked down / rising / shielded in random positions (including when the AI
## is cornered behind itself) and tries to punish if the AI stays too close on wakeup. The AI (fighter 1) learns by
## Q-learning with replay memory to back off to safe neutral spacing or jump over the downed enemy to escape corners.
##
## Run: godot --headless --path . -s tools/train_retreat.gd -- [episodes=1200] [eval=120] [fresh] [out=res://ai/retreat.json] [seed=1]

const D := preload("res://scripts/data.gd")
const Retreat := preload("res://scripts/retreat.gd")
const DT := 1.0 / 60.0

var game
var opt := {}
var t_start := 0
var replay: Array = []
var target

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
	game.set_process(false)
	game.ui.visible = false
	for c in game.get_children():
		if c is CanvasItem: c.visible = false
	game.diff = 2
	game.sim_fast = true
	game.bot_grab_escape = false
	game.brain.frozen = true
	game.brain.no_save = true
	Retreat.no_save = true
	Retreat.learn_online = false
	t_start = Time.get_ticks_msec()
	var out: String = opt.get("out", "res://ai/retreat.json")
	var net = Retreat.net()
	if opt.has("fresh") or not FileAccess.file_exists(out):
		net.init_random([Retreat.N_IN, 16, Retreat.N_ACT], int(opt.get("seed", "1")) + 31)
	var ev_n := int(opt.get("eval", "120"))
	var report := {}
	report["stand_still"] = _evaluate(ev_n, "still")
	report["random"] = _evaluate(ev_n, "random")
	report["before"] = _evaluate(ev_n, "net")
	var episodes := int(opt.get("episodes", "1200"))
	target = net.copy()
	var best = null
	var best_score := -999.0
	var win_sum := 0.0
	var curve := []
	for n in episodes:
		Retreat.eps_override = lerpf(0.45, 0.05, float(n) / float(episodes))
		var res := _episode("net")
		win_sum += res.score
		_remember(res.mem, res.end_r)
		_replay(net, 6)
		if (n + 1) % 60 == 0:
			target = net.copy()
		if (n + 1) % 300 == 0:
			var keep_eps := Retreat.eps_override
			var ck := _evaluate(100, "net")
			Retreat.eps_override = keep_eps
			if ck.score > best_score:
				best_score = ck.score
				best = net.copy()
				print("    best so far: score=%.2f safe=%.2f hit=%.2f" % [ck.score, ck.safe, ck.hit])
		if (n + 1) % 100 == 0:
			curve.append(snappedf(win_sum / 100.0, 0.01))
			print("  episodes %d: avg_score %.2f  (%ds)" % [n + 1, win_sum / 100.0, (Time.get_ticks_msec() - t_start) / 1000])
			win_sum = 0.0
	if best != null:
		net.from_dict(best.to_dict())
	report["after"] = _evaluate(ev_n, "net")
	report["curve"] = curve
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify({net=net.to_dict(), meta={episodes=episodes, eval=ev_n, report=report, trained_with="tools/train_retreat.gd"}}, "\t"))
	f.close()
	print("RETREAT DONE episodes=%d time=%ds  score: still %.2f random %.2f before %.2f after %.2f  hit: still %.2f after %.2f" % [
		episodes, (Time.get_ticks_msec() - t_start) / 1000,
		report.stand_still.score, report.random.score, report.before.score, report.after.score,
		report.stand_still.hit, report.after.hit])
	quit(0)

func _evaluate(n: int, mode: String) -> Dictionary:
	Retreat.learn_online = false
	Retreat.eps_override = 0.0 if mode == "net" else 1.0
	seed(7777)
	var score := 0.0
	var safe := 0
	var hits := 0
	for i in n:
		var r := _episode(mode)
		score += r.score
		if r.safe: safe += 1
		if r.hit: hits += 1
	seed(int(opt.get("seed", "1")) + Time.get_ticks_msec())
	var out := {score=snappedf(score / n, 0.01), safe=snappedf(float(safe) / n, 0.01), hit=snappedf(float(hits) / n, 0.01)}
	print("  eval %s: score %.2f  safe %.2f  hit %.2f" % [mode, out.score, out.safe, out.hit])
	return out

func _remember(mem: Array, end_r: float) -> void:
	for i in mem.size():
		var last: bool = i == mem.size() - 1
		var tr := {x=mem[i].x, a=mem[i].a, r=end_r if last else float(mem[i].r), x2=null, done=last}
		if not last:
			tr.x2 = mem[i + 1].x
		if replay.size() < 24000:
			replay.append(tr)
		else:
			replay[randi() % replay.size()] = tr

func _replay(net, batches: int) -> void:
	if replay.size() < 400:
		return
	for b in batches:
		for k in 32:
			var tr: Dictionary = replay[randi() % replay.size()]
			var y: float = tr.r
			if not tr.done:
				var q2: PackedFloat32Array = target.forward(tr.x2)
				var mx := q2[0]
				for j in range(1, Retreat.N_ACT):
					if q2[j] > mx: mx = q2[j]
				y += Retreat.GAMMA * mx
			var q: PackedFloat32Array = net.forward(tr.x)
			net.backward_one(tr.a, q[tr.a] - y)
		net.apply(0.0004, 32)

func _episode(mode: String) -> Dictionary:
	var pool: Array = D.roster(0) + D.roster(1)
	game.sel = [pool[randi() % pool.size()], pool[randi() % pool.size()]]
	game.match_map = ["canyon", "snow", "bamboo", "steppe", "grotto", "ship"][randi() % 6]
	game.round_n = 1
	game.boss_fight = false; game.coop = false; game.mp_playing = false
	game.start_round()
	game.ph = "fight"; game.pT = 3.0; game.loading = null; game.msg = ""
	game.drop_t = 99.0; game.clash_cd = 99.0
	game.ai = {cd=0.2, mv="none", blk=0.0, read="", counter=0.0, mode="", mode_t=0.0, pend=null}
	var a = game.F[0]
	var b = game.F[1]
	var ed := Retreat._edges(game)
	# Place downed opponent (a) and AI (b) close together, including cornered cases (35% cornered).
	if randf() < 0.35:
		var left_side := randf() < 0.5
		b.x = (ed.x + randf_range(18.0, 65.0)) if left_side else (ed.y - randf_range(18.0, 65.0))
		a.x = b.x + (randf_range(55.0, 125.0) * (1.0 if left_side else -1.0))
	else:
		a.x = randf_range(ed.x + 120.0, ed.y - 120.0)
		b.x = clampf(a.x + randf_range(55.0, 140.0) * (1.0 if randf() < 0.5 else -1.0), ed.x + 25.0, ed.y - 25.0)
	a.face = 1.0 if b.x >= a.x else -1.0
	b.face = -a.face
	# Start opponent lying on floor (ko -> rise), rising, shielded, or skidding on the ground.
	var kind := randi() % 4
	var ko_wait := 0
	if kind == 0:
		game.ph = "revive"; game.pT = 0.0
		game.set_st(a, "ko"); a.koA = 1.5; a.ko_land = true; a.hp = 0.0
		ko_wait = randi_range(25, 45)
	elif kind == 1:
		game.set_st(a, "rise")
		a.shield_t = 1.5
	elif kind == 2:
		game.set_st(a, "idle")
		a.shield_t = 1.1
	else:
		game.set_st(a, "hurt")
		a.stun = 0.55
		a.slide_t = 0.65
		a.vx = -a.face * 220.0
	var hp0: float = b.hp
	var wake_atk := false
	# Opponent autopilot: once awake, rushes and swings at the AI to punish bad spacing.
	game.autopilot = func(_dt):
		var I: Dictionary = game._empty_input()
		if a.st == "rise" or a.st == "ko" or a.st == "hurt":
			return I
		var d: float = absf(b.x - a.x)
		if d > 86.0:
			I["r" if b.x > a.x else "l"] = true
		else:
			I.pp = not wake_atk
			I.kp = wake_atk
			wake_atk = not wake_atk
		return I
	var mem: Array = []
	for step_i in 125:
		if kind == 0 and step_i == ko_wait and a.st == "ko":
			a.hp = a.hpmax * 0.5
			game.set_st(a, "rise")
			a.shield_t = 1.2
			game.ph = "rise"
		if mode == "still" and game.ai.has("ret"):
			game.ai.ret.act = 1
			game.ai.ret.cd = 1.0
		if not Retreat.is_downed(a) and step_i > ko_wait + 15:
			# Let the opponent get 0.35s of wakeup punish window after shield/rise ends.
			for j in 22:
				_tick()
				if b.hp < hp0: break
			break
		_tick()
		if game.ai.has("ret"):
			mem = game.ai.ret.mem.duplicate()
		if b.hp < hp0:
			break
	var d_end: float = absf(a.x - b.x)
	var toward := 1.0 if a.x >= b.x else -1.0
	var room_back: float = (b.x - ed.x) if toward > 0.0 else (ed.y - b.x)
	var hit: bool = b.hp < hp0 - 0.5
	var safe: bool = (not hit) and d_end >= 175.0 and room_back >= 55.0
	var end_r := 0.0
	if hit:
		end_r = -1.2
	elif safe and d_end <= 390.0:
		end_r = 1.0
	elif not hit and d_end >= 160.0:
		end_r = 0.35
	else:
		end_r = -0.6
	return {mem=mem, end_r=end_r, score=end_r, safe=safe, hit=hit}

func _tick() -> void:
	game.now += DT
	if game.hitstop > 0:
		game.hitstop -= DT
		return
	game.step(DT)
