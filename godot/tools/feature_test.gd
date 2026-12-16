extends SceneTree
## Feature test: shop, real loading, combos, boss leap (hit + dodge), revive, boss bonus round, win poses.
## Run: godot --fixed-fps 60 --path . -s tools/feature_test.gd

var game

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_run()

func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute("user://shots")
	root.get_texture().get_image().save_png("user://shots/%s.png" % name)
	print("shot ", name, " drawn=", Engine.get_frames_drawn(), " ph=", game.ph, " map=", game.map, " load=", game.loading != null)

func frames(n: int) -> void:
	for i in n:
		await process_frame

func until(cond: Callable, limit := 3000) -> bool:
	var i = 0
	while not cond.call() and i < limit:
		await process_frame
		i += 1
	return i < limit

func _calm() -> void:
	game.ai = {cd=99.0, mv="none", blk=0.0, read="", counter=0.0, mode="", mode_t=0.0, pend=null}

func _run() -> void:
	await frames(10)
	root.get_node("Lang").set_lang("ru")
	game.bunty = 200
	game.ui._on_go()
	game.buy = "sword"
	game.ui._refresh()
	await frames(20)
	_shot("a_select_shop")
	game.map_mode = "canyon"
	game.sel = [2, 7]
	game.ui._on_fight()
	await until(func(): return game.loading != null)
	var seen = []
	while game.loading != null:
		var p = snappedf(game.load_progress(), .01)
		if seen.is_empty() or seen[-1] != p: seen.append(p)
		if game.loading.ph == "hold" and not seen.has(-1.0):
			seen.append(-1.0)
			_shot("b_loading_selected")
		await process_frame
	print("loading progress steps: ", seen.size(), " sounds loaded=", root.get_node("Sfx").is_loaded(), " bunty after buy=", game.bunty)
	await until(func(): return game.ph == "fight")
	game.boss_plan = {} # the test summons its own boss below
	var a = game.F[0]
	var b = game.F[1]
	print("player weapon: ", a.wp.type if a.wp != null else "none")
	a.inv = []; a.cur = -1; a.equip()
	# --- combos
	for spec in [["whirl", ["p", "p"], "k"], ["ram", ["k", "k"], "p"], ["launch", ["p", "k"], "k"], ["hammer", ["k", "p"], "p"]]:
		_calm()
		b.hp = b.hpmax; a.hp = a.hpmax
		a.x = 400.0; b.x = 470.0; a.face = 1.0
		game.set_st(b, "idle"); game.set_st(a, "idle"); a.atk = ""
		a.seq = spec[1].duplicate()
		game.start_atk(a, spec[2], 2)
		await until(func(): return a.t >= a.A.a0 * .98, 60)
		_shot("c_combo_" + spec[0])
		await until(func(): return a.atk == "", 90)
		print("combo ", spec[0], " cmb ok, enemy hp=", int(b.hp), "/", int(b.hpmax))
	# --- strike variants
	var vs = {}
	for i in 30:
		a.seq = []
		game.start_atk(a, "p", 0)
		vs[a.av] = true
		a.atk = ""
	print("punch variants seen: ", vs.keys())
	# --- enemy haptics: soft nudge on the wind-up, one beat per combo strike on its impact frame
	var H = root.get_node("Haptics")
	_calm()
	a.hp = a.hpmax; b.hp = b.hpmax
	a.x = 400.0; b.x = 470.0; b.face = -1.0
	game.set_st(a, "idle"); game.set_st(b, "idle"); a.atk = ""; b.atk = ""
	await frames(30)
	H.played.clear()
	b.seq = []
	game.start_atk(b, "p", 0)
	print("enemy swing haptic: ", H.played.has("foe_swing"))
	await until(func(): return b.atk == "", 90)
	await frames(30)
	H.stop()
	H.played.clear()
	# The first punch may have knocked the player out of reach.
	a.x = 400.0; b.x = 460.0; b.face = -1.0
	a.vx = 0.0; a.vy = 0.0; a.y = 0.0
	b.vx = 0.0; b.vy = 0.0; b.y = 0.0
	b.seq = ["p", "p"]
	game.set_st(a, "idle"); a.atk = ""
	game.start_atk(b, "p", 2)
	var f0 = Engine.get_process_frames()
	var landed = await until(func(): return b.beat_done, 60)
	var on_impact: bool = landed and b.t >= b.A.a0 and H.played.count("foe_beat2") == 1 and not H.played.has("foe_swing")
	if not on_impact:
		push_error("Expected one third-hit beat on contact")
		quit(1)
		return
	print("enemy combo beat: ", H.played, " on impact=", on_impact, " frames=", Engine.get_process_frames() - f0)
	await until(func(): return b.atk == "", 90)
	# --- boss
	var duel_hp = [a.hp, b.hp]
	var duel_time = game.timer
	var duel_inv = a.inv.duplicate(true)
	game.boss_plan = {id=100}
	game.boss_summon()
	await until(func(): return game.map == "hell" and game.ph == "fight")
	a = game.F[0]; b = game.F[1]
	print("boss fight: wins before=", game.wins, " round=", game.round_n)
	# leap: stand still -> hit
	_calm()
	a.x = 300.0; b.x = 700.0; b.leap_cd = 0.0; a.hp = a.hpmax
	await until(func(): return b.st == "leap", 200)
	await frames(18)
	_shot("d_leap_prep")
	await until(func(): return b.leap.get("ph", "") == "air", 100)
	await frames(22)
	_shot("e_leap_air")
	var hp0 = a.hp
	await until(func(): return b.st != "leap", 120)
	await frames(4)
	_shot("f_leap_land")
	print("leap stand still: hp ", int(hp0), " -> ", int(a.hp), " st=", a.st)
	# leap: move away after take-off -> dodge
	await frames(70)
	_calm()
	game.set_st(a, "idle"); a.x = 300.0; b.x = 700.0; b.leap_cd = 0.0; a.hp = a.hpmax
	var bun0 = game.bunty
	await until(func(): return b.st == "leap" and b.leap.get("ph", "") == "air", 300)
	Input.action_press("left")
	await until(func(): return b.st != "leap", 120)
	Input.action_release("left")
	print("leap dodge: hp=", int(a.hp), "/", int(a.hpmax), " player x=", int(a.x), " bunty +", game.bunty - bun0)
	# --- revive
	await frames(30)
	game.bunty = 200
	_calm()
	game.knock_out(b, a)
	await until(func(): return game.ph == "revive", 120)
	await until(func(): return game.pT > 1.0, 400)
	_shot("g_revive_panel")
	Input.action_press("punch")
	await frames(3)
	Input.action_release("punch")
	await frames(30)
	_shot("h_rise")
	print("revive: ph=", game.ph, " st=", a.st, " hp=", int(a.hp), " bunty=", game.bunty, " revives=", game.revives)
	await until(func(): return game.ph == "fight", 200)
	# --- boss flees -> bonus, the interrupted duel resumes
	var wins_before = game.wins.duplicate()
	var round_before = game.round_n
	b.hp = 1.0
	game.knock_out(a, b)
	await until(func(): return game.loading != null, 600)
	await frames(70)
	_shot("i_back_loading")
	await until(func(): return game.loading == null and game.ph == "fight", 900)
	print("after boss: map=", game.map, " wins ", wins_before, " -> ", game.wins, " round ", round_before, " -> ", game.round_n, " enemy=", game.F[1].ch.key)
	if game.wins != wins_before or game.round_n != round_before or game.F[0].inv != duel_inv or [game.F[0].hp, game.F[1].hp] != duel_hp or not is_equal_approx(game.timer, duel_time):
		push_error("Interrupted duel lost progress")
		quit(1)
		return
	print("PASS interrupted duel resumed")
	# --- win poses
	for v in [1, 3, 4]:
		_calm()
		game.end_round(0, "test")
		game.F[0].win_v = v
		await frames(50)
		_shot("j_win_%d" % v)
		game.ph = "fight"; game.set_st(game.F[0], "idle")
	print("FEATURE TEST DONE")
	quit()
