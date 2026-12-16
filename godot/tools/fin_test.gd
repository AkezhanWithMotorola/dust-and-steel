extends SceneTree
## Grab button, finishers for all ten fighters, Hamilion boss (forms, stolen combos and finishers, molt).
var game
var fails = 0
const Fighter := preload("res://scripts/fighter.gd")
func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_run()
func frames(n: int) -> void:
	for i in n: await process_frame
func until(cond: Callable, limit := 3000) -> bool:
	var i = 0
	while not cond.call() and i < limit:
		await process_frame
		i += 1
	return i < limit
func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1
func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	DirAccess.make_dir_recursive_absolute("user://shots")
	root.get_texture().get_image().save_png("user://shots/%s.png" % name)
func _calm() -> void:
	game.bot_grab_escape = false
	game.ai = {cd=99.0, mv="none", blk=0.0, read="", counter=0.0, mode="", mode_t=0.0, pend=null}
func _pair(pid: int, eid: int) -> void:
	game.F = [Fighter.new(0, pid), Fighter.new(1, eid)]
	game.F[0].x = 400.0; game.F[1].x = 480.0
	game.F[0].face = 1.0; game.F[1].face = -1.0
	game.ph = "fight"; game.pT = 0.0; game.msg = ""
	game.fin = null; game.grab = null; game.cut = null
	game.timer = 60.0
	_calm()
func _press(acts: Array, n := 2) -> void:
	for a in acts: Input.action_press(a)
	await frames(n)
	for a in acts: Input.action_release(a)
	await frames(1)

func _run() -> void:
	await frames(10)
	game.diff = 1     # tests use normal difficulty whatever the player picked
	root.get_node("Lang").set_lang("ru")
	game.map_mode = "canyon"
	game.sel = [0, 5]
	game.ui._on_go()
	game.ui._on_fight()
	await until(func(): return game.ph == "fight" and game.loading == null)
	game.boss_plan = {}
	# ---- separate grab button
	_pair(0, 5)
	game.F[0].grab_cd = 0.0
	await _press(["grab"])
	check(game.grab != null, "grab button (E) starts a grab")
	var gap0: float = absf(game.F[0].x - game.F[1].x)
	var fl := 0
	var f0: float = game.F[0].face
	while game.grab != null:
		await process_frame
	for i in 90:
		_calm()
		if game.F[0].face != f0: fl += 1
		f0 = game.F[0].face
		await process_frame
	check(gap0 >= 70 and fl == 0 and game.F[1].x > game.F[0].x, "grab: an arm's length apart (" + str(int(gap0)) + " px), thrown forward, nobody turns round (" + str(fl) + " turns)")
	# a boss grabbing lifts the victim off its feet by the collar
	_pair(0, 5)
	game.F[1].boss = true; game.F[1].ch = game.F[1].ch.duplicate(); game.F[1].ch["scale"] = 1.4
	game.start_grab(game.F[1], game.F[0])
	await frames(30)
	check(game.F[0].y < -30 and absf(game.F[0].x - game.F[1].x) >= 85, "boss grab lifts the victim (y " + str(int(game.F[0].y)) + ", gap " + str(int(absf(game.F[0].x - game.F[1].x))) + ")")
	await until(func(): return game.grab == null, 200)
	# the touch buttons stay up during an ultra (parry / breaker) and fade for a grab
	_pair(0, 5)
	game.start_ult(game.F[1], game.F[0])
	await frames(30)
	var pa_ult: float = game.pad_a
	await until(func(): return game.cut == null, 400)
	_pair(0, 5)
	game.F[0].grab_cd = 0.0
	game.start_grab(game.F[0], game.F[1])
	await frames(30)
	check(pa_ult > .9 and game.pad_a < .2, "touch pad stays during an ultra (" + str(snappedf(pa_ult, .01)) + "), fades for a grab (" + str(snappedf(game.pad_a, .01)) + ")")
	await until(func(): return game.grab == null, 200)
	_pair(0, 5)
	game.F[0].grab_cd = 0.0
	Input.action_press("block")
	await frames(4)
	check(game.grab == null and game.F[0].st == "block", "block alone no longer grabs")
	Input.action_release("block")
	await frames(2)
	# ---- finisher gating
	_pair(0, 5)
	game.round_n = 1
	game.F[1].hp = game.F[1].hpmax * .2
	check(not game.can_finish(game.F[0], game.F[1]), "no finisher in round 1")
	game.round_n = 2
	game.F[1].hp = game.F[1].hpmax * .5
	check(not game.can_finish(game.F[0], game.F[1]), "no finisher at 50% HP")
	game.F[1].hp = game.F[1].hpmax * .2
	check(game.can_finish(game.F[0], game.F[1]), "finisher available in round 2 at 20% HP")
	# punch a hair before block (how it goes on a touch screen): still a finisher, not a jab
	Input.action_press("punch")
	await frames(2)
	Input.action_press("block")
	await frames(3)
	Input.action_release("punch"); Input.action_release("block")
	check(game.fin != null, "finisher with punch pressed just before block")
	await until(func(): return game.fin == null, 600)
	await until(func(): return game.ph == "fight", 600)
	await frames(5)
	_shot("w_fin_prompt")
	# ---- every fighter's finisher (player side: Punch + Block keys; enemy side: the bot finishes the player)
	for cid in 10:
		var player_side = cid < 5
		_pair(cid if player_side else 0, 5 if player_side else cid)
		game.round_n = 2
		var a = game.F[0] if player_side else game.F[1]
		var d = game.F[1] if player_side else game.F[0]
		d.hp = d.hpmax * .2
		if player_side:
			Input.action_press("block")
			await frames(1)
			await _press(["punch"], 1)
			Input.action_release("block")
		else:
			game.start_finish(a, d)
		var started = game.fin != null and game.fin.kind == a.ch.key
		await until(func(): return game.fin == null or game.fin.t > 1.25, 300)
		_shot("x_fin_" + a.ch.key)
		await until(func(): return game.fin == null, 300)
		await frames(4)
		check(started and d.finished and d.st == "ko" and d.hp <= 0, "finisher " + a.ch.key + " (" + root.get_node("Lang").t("fin_" + a.ch.key) + ")")
		if not player_side:
			await until(func(): return game.ph == "end" or game.ph == "revive", 60)
			check(game.ph == "end", "no revive offer after being finished (" + game.ph + ")")
	# ---- the spinning knockout turns the body round instead of flipping it like a mirror
	_pair(0, 5)
	var kv = game.F[1]
	kv.hp = 1.0
	game.knock_out(game.F[0], kv)
	kv.ko_style = 2; kv.koV = 2.5
	var kf0: float = kv.face
	var kflips := 0
	var max_spin := 0.0
	for i in 400:
		if kv.ko_land or kv.t > game.KO_SPIN + .1: break   # the knockout slow-motion stretches the turn
		_calm()
		game.ph = "fight"
		if kv.face != kf0: kflips += 1; kf0 = kv.face
		max_spin = maxf(max_spin, kv.spin_a)
		await process_frame
	check(kflips == 0 and max_spin > 3.0 and kv.spin_a == 0.0, "spinning knockout: one real turn (%.1f rad), no mirror flips (%d)" % [max_spin, kflips])
	# ---- corner: pinning, wall recoil, the corner finisher
	_pair(0, 5)
	game.map = "canyon"
	var ca = game.F[0]; var cd = game.F[1]
	cd.x = 60.0; ca.x = 140.0; ca.face = -1.0; cd.face = 1.0
	var crossed = false
	Input.action_press("left")
	for i in 90:
		_calm()
		await process_frame
		if ca.x < cd.x - 1 and ca.y > -20: crossed = true
	Input.action_release("left")
	check(not crossed and ca.x - cd.x >= 44, "walking into a cornered enemy never passes through it (gap " + str(int(ca.x - cd.x)) + ")")
	_pair(0, 5)
	ca = game.F[0]; cd = game.F[1]
	cd.x = 52.0; ca.x = 120.0; ca.face = -1.0; cd.face = 1.0
	game.start_atk(ca, "p", 0)
	await until(func(): return ca.hit_done, 30)
	await frames(2)
	check(ca.vx > 20, "hitting a fighter against the wall pushes the attacker back (vx " + str(int(ca.vx)) + ")")
	# every one of the five corner finishers, against both walls
	for cv in 5:
		for wall in [-1.0, 1.0]:
			_pair(0, 5)
			ca = game.F[0]; cd = game.F[1]
			var wx: float = 60.0 if wall < 0 else 900.0
			cd.x = wx; ca.x = wx - wall * 65.0; ca.face = wall; cd.face = -wall
			var hp0 = cd.hp
			game.corner_force = cv
			for i in 4:
				cd.cpress_t = game.clk
				game._corner_press(ca, cd)
			var ok_start: bool = game.fin != null and game.fin.kind == "corner" and game.fin.cv == cv
			var maxy := 0.0
			while game.fin != null:
				maxy = minf(maxy, cd.y)
				if cv == 0 and wall < 0 and absf(game.fin.t - 1.6) < .02: _shot("x_corner_drag")
				if cv > 0 and wall < 0 and absf(game.fin.t - 1.3) < .02: _shot("x_corner_" + str(cv))
				await process_frame
			await frames(3)
			var dist: float = absf(cd.x - wx)
			check(ok_start and dist > 180 and cd.hp < hp0 and cd.hp > 0 and cd.st != "ko" and ca.koA == 0.0 and cd.koA == 0.0 and absf(ca.y) < 1,
				"corner finisher " + str(cv) + " (" + root.get_node("Lang").t("fin_corner_drag" if cv == 0 else "fin_cv" + str(cv)) + ", wall " + str(int(wx)) + ") takes the victim " + str(int(dist)) + " px out, hp " + str(int(hp0)) + " -> " + str(int(cd.hp)) + ", up to " + str(int(-maxy)) + " px high")
	game.corner_force = -1
	_pair(0, 5)
	ca = game.F[0]; cd = game.F[1]
	cd.x = 60.0; ca.x = 125.0; ca.face = -1.0; cd.face = 1.0; cd.hp = 15.0
	for i in 4:
		cd.cpress_t = game.clk
		game._corner_press(ca, cd)
	await until(func(): return game.fin == null, 400)
	await frames(3)
	check(cd.st == "ko" and cd.finished, "corner finisher on a low-HP fighter knocks it out")
	# ---- Hamilion
	game.quit_to_menu()
	await frames(5)
	game.sel = [1, 5]
	game.start_boss(104)
	await until(func(): return game.ph == "fight" and game.loading == null)
	var a2 = game.F[0]; var b2 = game.F[1]
	check(b2.bkey == "chameleon" and game.map == "canyon", "Hamilion boss in canyon")
	a2.hpmax = 5000.0; a2.hp = 5000.0; game.revives = 99
	await frames(20)
	_shot("y_cham_self")
	var forms = {}
	var heads = {}
	b2.sp_cd = 99.0
	a2.shield_t = 999.0
	for i in 5:
		_calm()
		b2.form_t = 0.0
		game.ai.cd = 0.0
		await until(func(): return b2.st == "morph", 120)
		await until(func(): return b2.st != "morph", 120)
		await frames(40)
		forms[b2.form] = true
		heads[b2.ch.head] = true
		if b2.form != "": _shot("y_cham_" + b2.form)
	print("   forms seen: ", forms.keys(), " heads: ", heads.keys())
	check(forms.size() >= 2 and heads.size() >= 2, "Hamilion changes form and look")
	# boss specials while copying (start both standing: the bot may have grabbed during the form changes)
	await until(func(): return game.grab == null and b2.atk == "", 200)
	game.set_st(a2, "idle"); game.set_st(b2, "idle"); b2.hidden = false   # out of a half-done Shade vanish too
	b2.form = "frost"; b2.form_t = 9.0; b2.sp_cd = 0.0; b2.sp2_cd = 99.0
	a2.shield_t = 0.0; a2.x = 300.0; b2.x = 640.0
	game.ai.cd = 0.0
	var ok = await until(func(): return not game.spikes.is_empty(), 200)
	if not ok: print("   dbg frost: cut=", game.cut != null, " fin=", game.fin != null, " hidden=", b2.hidden, " ko=", b2.hp, " ph=", game.ph, " timer=", game.timer, " cd=", game.ai.cd, " sp_cd=", b2.sp_cd, " form_t=", b2.form_t, " st=", b2.st, " atk=", b2.atk, " d=", absf(a2.x - b2.x), " y=", b2.y, " grab=", game.grab != null, " a.st=", a2.st, " form=", b2.form)
	check(ok, "Hamilion as Frost casts ice spikes")
	await until(func(): return game.spikes.is_empty(), 200)
	a2.hp = a2.hpmax
	b2.form = "thunder"; b2.form_t = 9.0; b2.sp_cd = 0.0; b2.sp2_cd = 99.0
	a2.x = 250.0; b2.x = 650.0; game.set_st(b2, "idle")
	ok = await until(func(): return b2.st == "rush", 200)
	check(ok, "Hamilion as Thunder charges")
	await until(func(): return b2.st == "idle", 300)
	# stolen combo
	a2.hp = a2.hpmax
	b2.form = ""; b2.form_t = 9.0; b2.sp_cd = 0.0
	a2.x = b2.x - 90; a2.shield_t = 999.0; game.set_st(b2, "idle"); b2.atk = ""
	game.ai.cd = 0.0
	ok = await until(func(): return b2.cmb != "", 200)
	if not ok: print("   dbg st=", b2.st, " atk=", b2.atk, " sp_cd=", b2.sp_cd, " form=", b2.form, " d=", absf(a2.x - b2.x), " ph=", game.ph, " hidden=", b2.hidden, " y=", b2.y)
	check(ok, "Hamilion steals a combo: " + b2.cmb)
	await until(func(): return b2.atk == "", 120)
	# stolen finisher on the player (any round)
	a2.hp = a2.hpmax * .2; a2.shield_t = 0.0
	a2.x = b2.x - 90; game.set_st(a2, "idle"); game.set_st(b2, "idle"); b2.atk = ""
	b2.form_t = 9.0; b2.sp_cd = 99.0
	await frames(1)
	print("   dbg can_finish=", game.can_finish(b2, a2), " ph=", game.ph, " a.st=", a2.st, " b.st=", b2.st, " a.hp=", a2.hp, " d=", absf(a2.x - b2.x), " hidden=", b2.hidden, " ai_mode=", game.ai.mode)
	ok = false
	for i in 400:
		if game.fin != null:
			ok = true
			break
		if absf(a2.x - b2.x) > 110: a2.x = b2.x - 90
		await process_frame
	check(ok and game.fin.a == b2, "Hamilion uses a stolen finisher: " + (game.fin.kind if game.fin != null else "-"))
	await until(func(): return game.fin != null and game.fin.t > 1.2, 200)
	_shot("y_cham_fin")
	await until(func(): return game.ph == "end", 400)
	await until(func(): return game.ph == "over", 600)
	# beat it: molt
	game.sel = [1, 5]
	game.start_boss(104)
	await until(func(): return game.ph == "fight" and game.loading == null)
	a2 = game.F[0]; b2 = game.F[1]
	_calm()
	b2.form_t = 99.0; b2.sp_cd = 99.0; b2.hp = 1.0
	a2.x = b2.x - 60; a2.face = 1.0
	for tries in 4:
		_calm(); game.set_st(a2, "idle"); a2.atk = ""
		a2.x = b2.x - 60
		game.start_atk(a2, "p", 0)
		if await until(func(): return b2.st == "molt", 50): break
	await frames(80)
	_shot("y_cham_molt")
	check(b2.st == "molt" and game.lizard != null, "Hamilion sheds its skin and a lizard runs off")
	await until(func(): return game.ph == "end", 400)
	check(game.msg.contains("Хамилион"), "Hamilion defeat message: " + game.msg)
	print("FIN TEST ", "OK" if fails == 0 else "FAILS=" + str(fails))
	quit()
