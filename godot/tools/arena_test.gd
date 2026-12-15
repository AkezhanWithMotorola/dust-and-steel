extends SceneTree
## Arena test: all maps, pick-up throws, grab into a hazard, each boss's specials (Confetti too) and its own death.
## Run: godot --fixed-fps 60 --path . -s tools/arena_test.gd

var game
var fails = 0

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_run()

func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute("user://shots")
	root.get_texture().get_image().save_png("user://shots/%s.png" % name)

func frames(n: int) -> void:
	for i in n:
		await process_frame

func until(cond: Callable, limit := 3000) -> bool:
	var i = 0
	while not cond.call() and i < limit:
		await process_frame
		i += 1
	return i < limit

func check(ok: bool, what: String) -> void:
	if not ok: print("   state: ph=", game.ph, " a=", game.F[0].st, " hp=", int(game.F[0].hp), " b=", game.F[1].st, " hp=", int(game.F[1].hp), " spikes=", game.spikes.size())
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1

func _calm() -> void:
	game.bot_grab_escape = false
	# No defensive reflexes for a stationary collision target. Bosses still use their specials.
	game.ai = {passive=not game.F[1].boss, cd=99.0, mv="none", blk=0.0, read="", counter=0.0, mode="", mode_t=0.0, pend=null}

func _fresh(a, b) -> void:
	_calm()
	a.hp = a.hpmax; b.hp = b.hpmax
	a.atk = ""; b.atk = ""
	a.y = 0.0; b.y = 0.0; a.vx = 0.0; b.vx = 0.0; a.vy = 0.0; b.vy = 0.0
	a.shield_t = 0.0; b.shield_t = 0.0
	b.hidden = false; b.armor_t = 0.0; b.sp_cd = 99.0; b.sp2_cd = 99.0; b.slow_t = 0.0; a.slow_t = 0.0
	game.spikes = []; game.strikes = []; game.proj = []; game.boxes = []
	game.set_st(a, "idle"); game.set_st(b, "idle")
	game.grab = null; game.cut = null
	a.grab_cd = 0.0

func _run() -> void:
	await frames(10)
	game.diff = 1     # tests use normal difficulty whatever the player picked
	root.get_node("Lang").set_lang("ru")
	game.ui._on_go()
	await frames(5)
	game.ui._fade_to(game.ui.bossm)
	await frames(30)
	_shot("m_boss_menu")
	game.ui._on_go()
	# ---------- maps + objects
	for m in ["canyon", "snow", "bamboo", "port", "steppe", "grotto"]:
		game.map_mode = m
		game.sel = [0, 6]
		game.ui._on_fight()
		await until(func(): return game.ph == "fight" and game.loading == null)
		game.boss_plan = {}
		check(game.map == m and game.props.size() == 4, "map " + m + " with 4 objects")
		var a = game.F[0]; var b = game.F[1]
		_fresh(a, b)
		await frames(20)
		_shot("n_map_" + m)
		# pick up the first loose object and throw it
		var pk = game.props[2]
		a.x = pk.x; b.x = pk.x + 300; a.face = 1.0
		a.inv = []; a.cur = -1; a.equip()
		game.set_st(a, "hurt")
		check(not game.try_pickup(a) and not pk.taken and not game.avail_of(a, b).swap, m + ": pickup cannot cancel hit stun")
		game.set_st(a, "idle")
		var ok = game.try_pickup(a)
		check(ok and a.thr != null and a.thr.type == pk.type, m + ": picked up " + pk.type)
		await until(func(): return a.st == "idle", 40)
		var hp0 = b.hp
		_calm()
		game.start_throw(a)
		await until(func(): return game.proj.is_empty() and a.atk == "", 150)
		check(b.hp < hp0, m + ": thrown " + pk.type + " hit (" + str(int(hp0)) + " -> " + str(int(b.hp)) + ")")
		# grab near the hazard at x≈112 and throw the enemy into it
		_fresh(a, b)
		var hz = game.props[0]
		a.x = hz.x + 160; b.x = hz.x + 100
		a.face = -1.0; b.face = 1.0
		game.start_grab(a, b)
		hp0 = b.hp
		var broke0 = hz.broken
		await until(func(): return game.grab == null, 200)
		await until(func(): return hz.cd > 0 or b.st == "idle", 120)
		if m == "canyon" or m == "snow":
			await frames(6)
			_shot("o_hazard_" + m)
		check(hz.cd > 0 or hz.broken != broke0, m + ": grab threw enemy into " + hz.type + " (hp " + str(int(hp0)) + " -> " + str(int(b.hp)) + ")")
		if m == "steppe": check(hz.broken, "hay breaks after a collision")
		if m == "grotto": check(b.slow_t > 0, "crystals slow the fighter on contact")
		await until(func(): return b.st == "idle", 120)
		game.quit_to_menu()
		await frames(5)
	# ---------- beach: coconuts drop from the palms, split on a hit; a grab hides the held item
	game.map_mode = "beach"
	game.sel = [0, 6]
	game.ui._on_fight()
	await until(func(): return game.ph == "fight" and game.loading == null)
	game.boss_plan = {}
	var ca = game.F[0]; var cb = game.F[1]
	_fresh(ca, cb)
	var cn = game.props.filter(func(p): return p.type == "coconut")
	check(cn.size() == 2 and cn.all(func(p): return p.has("ft")), "beach coconuts drop from the palms")
	cn[0].ft = -.2   # still hanging in the crown
	ca.x = cn[0].x; ca.face = 1.0
	check(game._near_pickable(ca) == null, "a falling coconut can't be picked up")
	var cp0: Vector3 = game.coco_pos(cn[0], game.now)
	check(cp0.y < game.GY - 100, "coconut hangs in the crown (y " + str(int(cp0.y)) + ")")
	await until(func(): return cn[0].ft >= game.COCO_T, 300)
	var cp1: Vector3 = game.coco_pos(cn[0], game.now)
	ca.x = cn[0].x
	check(absf(cp1.x - cn[0].x) < 1 and game._near_pickable(ca) != null, "coconut rolled to its spot and can be picked up")
	_fresh(ca, cb)
	ca.x = cn[0].x; cb.x = cn[0].x + 300
	ca.inv = []; ca.cur = -1; ca.equip()
	game.try_pickup(ca)
	await until(func(): return ca.st == "idle", 40)
	_calm()
	game.start_throw(ca)
	await until(func(): return cb.milk_t > 0, 150)
	check(cb.milk_t > 0 and cb.hurt_v == "coco" and game.parts.any(func(p): return p.get("k", "") == "coco"), "coconut splits, milk on the head, whiplash")
	await frames(12)
	_shot("o_coco_hit")
	_fresh(ca, cb)
	cb.inv = [{type="snowball", hits=0, n=1}]; cb.cur = 0; cb.equip()
	ca.x = 400; cb.x = 520; cb.face = -1.0; ca.face = 1.0
	game.start_grab(cb, ca)
	check(cb.st in load("res://scripts/draw.gd").STOW_ST and cb.thr != null, "held snowball stowed during the grab")
	await until(func(): return game.grab == null, 200)
	await until(func(): return not (cb.st in load("res://scripts/draw.gd").STOW_ST), 120)
	check(cb.thr != null and cb.thr.type == "snowball" and cb.thr_pop > 0, "snowball back in hand after the grab")
	game.quit_to_menu()
	await frames(5)
	# ---------- bosses
	for bid in [101, 102, 103, 105, 100]:
		game.sel = [1, 5]
		game.start_boss(bid)
		await until(func(): return game.ph == "fight" and game.loading == null)
		var a = game.F[0]; var b = game.F[1]
		check(b.boss and b.id == bid and game.map == b.ch.arena, "boss " + b.bkey + " in arena " + game.map)
		_fresh(a, b)
		a.x = 300.0; b.x = 640.0
		b.sp_cd = 0.0; b.sp2_cd = 99.0
		match b.bkey:
			"frost":
				var hp0 = a.hp
				game.ai.cd = 0.0
				await until(func(): return b.st == "cast", 120)
				await until(func(): return not game.spikes.is_empty() and game.spikes[0].t > .4, 120)
				_shot("p_frost_spikes")
				await until(func(): return game.spikes.is_empty(), 200)
				check(a.hp < hp0 and a.slow_t > 0 or a.hp < hp0, "frost spikes hit (" + str(int(hp0)) + " -> " + str(int(a.hp)) + ")")
				# jump over them
				_fresh(a, b); a.x = 300.0; b.x = 640.0; b.sp_cd = 0.0
				game.ai.cd = 0.0
				await until(func(): return not game.spikes.is_empty(), 120)
				_calm(); b.sp_cd = 99.0; b.x = 700.0
				hp0 = a.hp
				var guard = 0
				while not game.spikes.is_empty() and guard < 300:
					guard += 1
					var near = false
					for s in game.spikes:
						if absf(s.x - a.x) < 45 and s.t > .22 and s.t < .35: near = true
					if near and a.y >= 0: a.vy = -700.0
					await process_frame
				check(a.hp == hp0, "frost spikes dodged by jumping")
				# armour
				_fresh(a, b); _calm(); b.grab_cd = 99.0   # no grab: the boss is only a target here
				b.armor_t = 3.0; b.face = -1.0; a.x = b.x - 80; a.face = 1.0
				hp0 = b.hp
				game.start_atk(a, "p", 0)
				await until(func(): return a.atk == "", 60)
				_shot("q_frost_armor")
				check(b.hp == hp0, "ice armour blocks a front hit")
				_calm()   # a reactive block above set the bot's cooldown short again
				a.x = b.x + 80; a.face = -1.0
				game.start_atk(a, "p", 0)
				await until(func(): return a.atk == "", 60)
				check(b.hp < hp0, "hit from behind gets through armour")
			"shade":
				game.ai.cd = 0.0
				await until(func(): return b.st == "vanish", 120)
				await until(func(): return b.hidden, 60)
				_shot("p_shade_vanish")
				a.face = 1.0
				await until(func(): return not b.hidden, 120)
				check(signf(b.x - a.x) == -a.face, "shade reappears behind the player")
				_shot("q_shade_behind")
				_fresh(a, b); a.x = 300.0; b.x = 640.0; b.sp_cd = 99.0; b.sp2_cd = 0.0
				var hp0 = a.hp
				game.ai.cd = 0.0
				await until(func(): return b.st == "kunai", 120)
				await until(func(): return not game.proj.is_empty(), 60)
				_shot("r_shade_kunai")
				await until(func(): return game.proj.is_empty(), 120)
				check(a.hp < hp0, "kunai fan hits (" + str(int(hp0)) + " -> " + str(int(a.hp)) + ")")
			"thunder":
				var hp0 = a.hp
				game.ai.cd = 0.0
				await until(func(): return b.st == "rush" and b.t > .8, 120)
				_shot("p_thunder_rush")
				await until(func(): return b.st == "stun", 320)
				check(a.hp < hp0, "rush hits (" + str(int(hp0)) + " -> " + str(int(a.hp)) + ")")
				check(b.st == "stun", "thunder stunned after hitting the wall")
				_fresh(a, b); a.x = 300.0; b.x = 640.0; b.sp_cd = 99.0; b.sp2_cd = 0.0
				hp0 = a.hp
				game.ai.cd = 0.0
				await until(func(): return not game.strikes.is_empty(), 120)
				await until(func(): return game.strikes.any(func(s): return s.fired), 120)
				_shot("q_thunder_lightning")
				await until(func(): return game.strikes.is_empty(), 120)
				check(a.hp < hp0, "lightning hits a standing player (" + str(int(hp0)) + " -> " + str(int(a.hp)) + ")")
			"confetti":
				var hp0 = a.hp
				game.ai.cd = 0.0
				await until(func(): return b.st == "wind", 120)
				await until(func(): return game.boxes.any(func(q): return q.ph == "walk"), 160)
				_shot("p_confetti_box")
				check(not game.boxes.is_empty(), "confetti throws a wind-up teeth box")
				await until(func(): return game.boxes.is_empty(), 400)
				check(a.hp < hp0, "teeth box bites (" + str(int(hp0)) + " -> " + str(int(a.hp)) + ")")
				# smash a box with a punch
				_fresh(a, b); a.x = 250.0; b.x = 700.0; b.sp_cd = 0.0; b.sp2_cd = 99.0
				game.ai.cd = 0.0
				await until(func(): return game.boxes.any(func(q): return q.ph == "walk"), 200)
				_calm(); b.sp_cd = 99.0
				var bx0 = game.boxes[0]
				a.x = bx0.x - 75; a.face = 1.0; a.atk = ""; game.set_st(a, "idle")
				game.start_atk(a, "p", 0)
				await until(func(): return game.boxes.is_empty(), 30)
				check(game.boxes.is_empty(), "a punch smashes the teeth box")
				# toy blaster
				_fresh(a, b); a.x = 300.0; b.x = 640.0; b.sp_cd = 99.0; b.sp2_cd = 0.0
				hp0 = a.hp
				game.ai.cd = 0.0
				await until(func(): return b.st == "blast", 120)
				await until(func(): return game.proj.any(func(q): return q.type == "laser"), 60)
				_shot("q_confetti_laser")
				await until(func(): return b.st != "blast" and game.proj.is_empty(), 160)
				check(a.hp < hp0, "toy blaster lasers hit (" + str(int(hp0)) + " -> " + str(int(a.hp)) + ")")
			"boss":
				pass
		# death
		_fresh(a, b); _calm()
		b.hp = 1.0
		b.x = 600.0; a.x = b.x - 70; a.face = 1.0
		for tries in 4:
			_calm(); b.armor_t = 0.0; b.leap_cd = 99.0
			a.x = b.x - 60; a.face = 1.0; a.atk = ""; game.set_st(a, "idle")
			game.start_atk(a, "p", 0)
			if await until(func(): return b.st in ["shatter", "crows", "eject", "flee", "deflate"], 50):
				break
		var dst = b.st
		await frames(70)
		_shot("s_death_" + b.bkey)
		await until(func(): return game.ph == "end", 400)
		check(game.ph == "end" and game.msg != "", "boss " + b.bkey + " death '" + dst + "': " + game.msg)
		var bal = game.bunty
		await until(func(): return game.ph == "over", 400)
		check(game.ph == "over", "boss fight result screen shown")
		await frames(20)
		if bid == 101: _shot("t_result")
		print("   result: ", game.ui.result_title, " / ", game.ui.result_text)
	print("ARENA TEST ", "OK" if fails == 0 else "FAILS=" + str(fails))
	quit(1 if fails else 0)
