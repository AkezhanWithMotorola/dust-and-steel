extends SceneTree
## Lose flow: revive buttons (touch/mouse) and the winner leaving after the player loses the match.
var game
var fails = 0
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
func _kill_player() -> void:
	var a = game.F[0]
	a.hp = 1.0
	a.shield_t = 0.0
	game.knock_out(game.F[1], a)
func _run() -> void:
	await frames(10)
	game.diff = 1     # tests use normal difficulty whatever the player picked
	root.get_node("Lang").set_lang("ru")
	game.bunty = 300
	game.map_mode = "canyon"
	game.sel = [0, 6]
	game.ui._on_go()
	game.ui._on_fight()
	await until(func(): return game.ph == "fight" and game.loading == null)
	game.boss_plan = {}
	game.ai.cd = 99.0
	# ---- revive offer shows real buttons; "yes" revives
	game.F[0].hp = 0.0
	await until(func(): return game.ph == "revive", 300)
	await until(func(): return game.ui.rev_box.visible, 300)   # the knockout slow-motion runs first
	await frames(5)
	check(game.ui.rev_box.visible and game.ui.rev_yes.text.contains("50"), "revive buttons shown: '" + game.ui.rev_yes.text + "' / '" + game.ui.rev_no.text + "'")
	_shot("u_revive_buttons")
	game.ui.rev_yes.pressed.emit()
	await frames(3)
	check(game.ph == "rise" and game.bunty == 250, "revive button revives (bunty " + str(game.bunty) + ")")
	await until(func(): return game.ph == "fight", 300)
	check(not game.ui.rev_box.visible, "revive buttons hidden again")
	# ---- "give up" ends the round
	game.ai.cd = 99.0
	game.F[0].hp = 0.0
	await until(func(): return game.ph == "revive", 300)
	await until(func(): return game.ui.rev_box.visible, 300)
	game.ui.rev_no.pressed.emit()
	await frames(3)
	check(game.ph == "end" and game.wins[1] == 1, "give-up button ends the round, wins=" + str(game.wins))
	await until(func(): return game.ph == "intro" or game.ph == "fight", 600)
	await until(func(): return game.ph == "fight", 600)
	# ---- lose the match: winner leaves, then the result screen
	game.ai.cd = 99.0
	game.revives = 99
	game.F[0].hp = 0.0
	await until(func(): return game.ph == "end", 300)
	check(game.wins[1] == 2, "match lost, wins=" + str(game.wins))
	await until(func(): return game.F[1].st == "leave", 300)
	check(game.F[1].st == "leave", "winner starts leaving, variant " + str(game.F[1].leave_v))
	await frames(40)
	_shot("v_leave_a")
	await frames(40)
	_shot("v_leave_b")
	var x0 = game.F[1].x
	await until(func(): return game.ph == "over", 600)
	check(game.ph == "over", "result screen after the winner left (left from x=" + str(int(x0)) + ")")
	# variants pose check
	var f = preload("res://scripts/fighter.gd").new(1, 6)
	for v in 3:
		f.st = "leave"; f.leave_v = v; f.vx = 200.0; f.face = 1.0
		var p = f.target(false)
		check(p.has("fUa") and p.has("bTh"), "leave pose variant " + str(v))
	print("LOSE TEST ", "OK" if fails == 0 else "FAILS=" + str(fails))
	quit()
