extends SceneTree
## New fighters: Tiger (berserk), Mantis (fast), Volt (lightning, high jumps), Knight (crossbow) and their finishers.
var game
var fails = 0
const Fighter := preload("res://scripts/fighter.gd")
const D := preload("res://scripts/data.gd")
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
	game.ai = {cd=99.0, mv="none", blk=0.0, read="", counter=0.0, mode="", mode_t=0.0, pend=null}
func _pair(pid: int, eid: int) -> void:
	game.F = [Fighter.new(0, pid), Fighter.new(1, eid)]
	game.F[0].x = 400.0; game.F[1].x = 480.0
	game.F[0].face = 1.0; game.F[1].face = -1.0
	game.ph = "fight"; game.pT = 0.0; game.msg = ""
	game.fin = null; game.grab = null; game.cut = null; game.proj = []
	game.timer = 60.0
	_calm()
func _id(key: String) -> int:
	for i in D.CHARS.size():
		if D.CHARS[i].key == key: return i
	return -1

func _run() -> void:
	await frames(10)
	game.diff = 1     # tests use normal difficulty whatever the player picked
	root.get_node("Lang").set_lang("ru")
	var tiger = _id("tiger"); var mantis = _id("mantis"); var volt = _id("volt"); var knight = _id("knight")
	check(D.roster(0).size() >= 7 and D.roster(1).size() >= 7, "7+ fighters per side: " + str(D.roster(0)) + " / " + str(D.roster(1)))
	game.bunty = 300
	game.ui._on_go()
	game.ui._pick(0, mantis)
	game.ui._pick(1, knight)
	game.buy = "crossbow"
	game.ui._refresh()
	await frames(30)
	_shot("z_select")
	game.map_mode = "canyon"
	game.ui._on_fight()
	await until(func(): return game.ph == "fight" and game.loading == null)
	game.boss_plan = {}
	var a = game.F[0]; var b = game.F[1]
	check(a.thr != null and a.thr.type == "crossbow" and a.thr.n == 6, "bought crossbow with 6 bolts")
	check(b.thr != null and b.thr.type == "crossbow", "Knight enters with a crossbow")
	await frames(30)
	_shot("z_knight_mantis")
	# Knight shoots the player from range
	_calm(); a.shield_t = 0.0
	a.x = 200.0; b.x = 700.0; a.hp = a.hpmax
	var hp0 = a.hp
	game.ai.cd = 0.0
	var shot = await until(func(): return not game.proj.is_empty(), 300)
	await frames(8)
	_shot("z_knight_shoot")
	await until(func(): return game.proj.is_empty(), 200)
	check(shot and a.hp < hp0, "Knight's crossbow bolt hits (" + str(int(hp0)) + " -> " + str(int(a.hp)) + ")")
	# Mantis attacks faster than the Fox and walks faster
	_pair(mantis, 5)
	game.start_atk(game.F[0], "p", 0)
	var dm_ = game.F[0].A.d
	_pair(0, 5)
	game.start_atk(game.F[0], "p", 0)
	var df = game.F[0].A.d
	check(dm_ < df * .7, "Mantis punch is faster (%.2f s vs %.2f s)" % [dm_, df])
	check(D.CHARS[mantis].spd > 1.4, "Mantis walks fast (spd %.2f)" % D.CHARS[mantis].spd)
	# Tiger berserk (the bot must not block these two punches: they compare damage)
	game.no_block = true
	_pair(tiger, 5)
	var t = game.F[0]
	var r_full = game.rage(t)
	t.hp = t.hpmax * .15
	var r_low = game.rage(t)
	await frames(3)
	check(r_full == 1.0 and r_low > 1.9, "Tiger berserk ×%.2f at full HP, ×%.2f at 15%%" % [r_full, r_low])
	check(t.rage_said, "berserk callout shown")
	game.F[1].hp = game.F[1].hpmax
	var e0 = game.F[1].hp
	game.start_atk(t, "p", 0)
	await until(func(): return t.atk == "", 60)
	var low_dmg = e0 - game.F[1].hp
	_shot("z_tiger_rage")
	_pair(tiger, 5)
	e0 = game.F[1].hp
	game.start_atk(game.F[0], "p", 0)
	await until(func(): return game.F[0].atk == "", 60)
	var full_dmg = e0 - game.F[1].hp
	check(low_dmg > full_dmg * 1.6, "berserk punch hits harder (%.1f vs %.1f)" % [low_dmg, full_dmg])
	game.no_block = false
	# Volt: high jump and lightning
	_pair(0, volt)
	var v = game.F[1]
	v.vy = -660 * v.ch.jmp
	var top = 0.0
	for i in 60:
		top = min(top, v.y)
		await process_frame
	_pair(0, 5)
	var g2 = game.F[1]
	g2.vy = -660 * g2.ch.jmp
	var top2 = 0.0
	for i in 60:
		top2 = min(top2, g2.y)
		await process_frame
	check(top < top2 * 1.8, "Volt jumps much higher (%d px vs %d px)" % [int(-top), int(-top2)])
	_pair(0, volt)
	v = game.F[1]; var p = game.F[0]
	p.x = 200.0; v.x = 620.0; v.sp_cd = 0.0; p.shield_t = 0.0
	hp0 = p.hp
	game.ai.cd = 0.0
	var z = await until(func(): return game.proj.any(func(q): return q.type == "zap"), 200)
	await frames(10)
	_shot("z_volt_zap")
	await until(func(): return game.proj.is_empty(), 200)
	check(z and p.hp < hp0, "Volt's lightning ball hits (" + str(int(hp0)) + " -> " + str(int(p.hp)) + ")")
	_pair(0, volt)
	game.F[1].x = 470.0
	game.start_atk(game.F[1], "k", 0)
	await until(func(): return not game.fin_fx.is_empty() or game.F[1].atk == "", 60)
	check(not game.fin_fx.is_empty(), "Volt's melee hits crackle with lightning")
	# finishers of the new fighters
	for cid in [tiger, mantis, volt, knight]:
		var ps = D.CHARS[cid].side == 0
		_pair(cid if ps else 0, 5 if ps else cid)
		game.round_n = 2
		var at = game.F[0] if ps else game.F[1]
		var df2 = game.F[1] if ps else game.F[0]
		df2.hp = df2.hpmax * .2
		game.start_finish(at, df2)
		var started = game.fin != null and game.fin.kind == at.ch.key
		await until(func(): return game.fin == null or game.fin.t > 1.2, 300)
		_shot("z_fin_" + at.ch.key)
		await until(func(): return game.fin == null, 300)
		await frames(3)
		check(started and df2.finished and df2.st == "ko", "finisher " + at.ch.key + " (" + root.get_node("Lang").t("fin_" + at.ch.key) + ")")
	print("ROSTER TEST ", "OK" if fails == 0 else "FAILS=" + str(fails))
	quit()
