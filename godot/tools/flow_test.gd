extends SceneTree
## Run with a test profile: godot --headless --fixed-fps 60 --path . -s tools/flow_test.gd
const DT := 1.0 / 60.0
const Sync := preload("res://scripts/netsync.gd")
var game
var fails := 0

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	run()

func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: fails += 1

func fresh(arena := "canyon") -> void:
	game.ui.hide_all()
	game.sel = [0, 5]
	game.ph = "intro"
	game.boss_plan = {}
	game.boss_mode = false
	game.round_n = 1
	game.wins = [0, 0]
	game.match_map = arena
	game.start_round()
	game.ph = "fight"

func run() -> void:
	for i in 4: await process_frame
	var lang = root.get_node("Lang")
	var net = root.get_node("Net")
	var previous = lang.lang
	net.connected = true
	net.stage = "vote"
	net.picks = [0, 5]
	net.votes = ["grotto", "bamboo"]
	for l in ["en", "ru", "en"]:
		lang.set_lang(l)
		game.ui._on_go()
		await process_frame
		game.ui.show_mp()
		for i in 18: await process_frame
		var card: Rect2 = game.ui.mp_box.get_global_rect()
		check(game.ui.mp.visible and game.ui.mp.modulate.a > .99 and not game.ui.sel.visible and
			Rect2(0, 0, game.W, game.H).encloses(card), "vote card visible after quick switch to " + l)
	net.connected = false
	lang.set_lang(previous)
	game.set_process(false)
	seed(3177)
	game.map_mode = "random"
	var last = ""
	var repeated = false
	for i in 80:
		var next = game._choose_map()
		if next == last: repeated = true
		last = next
	check(not repeated, "random selection excludes the last draw")
	for m in ["steppe", "grotto"]:
		fresh(m)
		var map = Sync.parse_map(Sync.map_xml(game))
		check(map.id == m and map.props == game.props, m + " round trips through arena XML")
	game.diff = 1
	game.no_block = false
	fresh()
	var a = game.F[0]
	var b = game.F[1]
	game.ai.cd = 0
	var move = game.ai_input(b, a, DT)
	check(move.l and not move.pp and not move.kp, "closes a large gap without swinging")
	a.x = b.x - 87
	a.st = "walk"
	a.vx = -240.0
	check(not game._ai_contact(b, a, .15, 92), "accounts for a retreat during startup")
	a.vx = 240.0
	check(game._ai_contact(b, a, .15, 92), "intercepts the same opponent moving in")
	a.vx = 0.0
	game.set_st(a, "block")
	a.t = 1.0
	b.grab_cd = 0.0
	game.ai.mode = "grab"
	game.ai.mode_t = .4
	a.x = b.x - 80
	check(game.ai_input(b, a, DT).gb, "follows through on a close grab against guard")
	game.ai.mode = ""
	game.ai.mode_t = 0.0
	game.ai.cd = .5
	game.ai.mv = "r"
	b.x = 909
	a.x = 820
	check(not game.ai_input(b, a, DT).r, "does not keep backing into a corner")
	fresh()
	game.shake = 10
	game._process(DT)
	game.toggle_pause()
	var frozen = [game.now, game.timer, game.fworld.transform]
	for i in 10: game._process(DT)
	check(frozen == [game.now, game.timer, game.fworld.transform], "pause freezes the clock and camera shake")
	game.toggle_pause()
	a = game.F[0]
	b = game.F[1]
	a.x = 50
	b.x = 120
	b.face = -1
	game.knock_out(b, a)
	game.upd(a, b, game._empty_input(), DT)
	check(absf(a.x - 50) < 20, "no wall teleport on the first knockout frame")
	for winner in [0, 1, -1]:
		fresh()
		game.boss_mode = true
		game.boss_id = 100
		game.boss_enter()
		game.ph = "fight"
		game.ai.passive = true
		game.timer = .001
		if winner >= 0: game.F[1 - winner].hp *= .5
		game.step(DT)
		var balance = game.bunty
		var title = game.msg
		game.end_round(0, "duplicate")
		check(game.ph == "end" and game.round_winner == winner and game.wins == [0, 0] and
			game.bunty == balance and game.msg == title, "boss timeout settled once for outcome " + str(winner))
	print("FLOW TEST ", "OK" if fails == 0 else "FAILS=" + str(fails))
	quit(1 if fails else 0)
