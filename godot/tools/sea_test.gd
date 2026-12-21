extends SceneTree
## Beach (gulls, eggs, chicks), the ship (sail in, voyage, rocking, waves, fish, overboard), arena mood, haptics.
var game
var fails = 0
var H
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

func _run() -> void:
	await frames(10)
	game.diff = 1     # tests use normal difficulty whatever the player picked
	root.get_node("Lang").set_lang("ru")
	H = root.get_node("Haptics")
	H.enabled = false     # record patterns only
	game.mood = {}
	game.map_mode = "beach"
	game.ui._on_go()
	game.ui._on_fight()
	await until(func(): return game.ph == "fight" and game.loading == null)
	check(game.map == "beach" and game.boss_plan.is_empty(), "beach arena, no surprise boss")
	check(game.props.any(func(p): return p.type == "palm") and game.props.any(func(p): return p.type == "coconut"), "palms and coconuts on the beach")
	var a = game.F[0]; var b = game.F[1]
	game.sea.ship.at = 999.0
	_calm()
	# haptics on hits
	H.played.clear()
	a.x = 440.0; b.x = 500.0; a.face = 1.0
	game.start_atk(a, "p", 0)
	await until(func(): return a.atk == "", 60)
	check(H.played.has("hit") or H.played.has("hit_heavy") or H.played.has("block"), "vibration on your hit: " + str(H.played))
	H.played.clear()
	_calm(); b.face = -1.0; a.st = "idle"
	game.start_atk(b, "k", 0)
	await until(func(): return b.atk == "", 60)
	check(H.played.has("hurt") or H.played.has("hurt_heavy") or H.played.has("block"), "vibration when hit: " + str(H.played))
	# a gull drops an egg on the player's head
	_calm()
	game.props = game.props.filter(func(p): return p.type == "palm")
	game.proj = []
	b.inv = []; b.cur = -1; b.equip()
	a.x = 300.0; b.x = 700.0; a.vx = 0.0; game.set_st(a, "idle"); a.hp = a.hpmax
	await frames(20)
	game.sea.gulls = [{x=120.0, y=90.0, vx=200.0, ph=0.0, tgt=a, egg=true, cry=9.0}]
	game.sea.gull_t = 99.0
	var hp0 = a.hp
	H.played.clear()
	var hit = await until(func(): return a.yolk_t > 0, 240)
	await frames(6)
	_shot("s_egg")
	check(hit and a.hp < hp0, "egg on the head: %d -> %d HP, yolk %.1f s" % [hp0, a.hp, a.yolk_t])
	check(H.played.has("egg"), "egg vibration")
	# eggs that land sometimes hatch a chick that runs away
	var hatched = false
	for i in 30:
		game.sea.eggs.append({x=480.0, y=GY() - 40, vx=0.0, vy=200.0, r=0.0, land=false, t=0.0})
		await frames(4)
		if not game.sea.chicks.is_empty():
			hatched = true
			break
	check(hatched, "a chick hatched from an egg")
	var cx0: float = game.sea.chicks[0].x if hatched else 0.0
	await frames(100)
	_shot("s_chick")
	check(hatched and (game.sea.chicks.is_empty() or absf(game.sea.chicks[0].x - cx0) > 40), "the chick runs away")
	# the ship sails in, docks, someone calls, the fight moves aboard
	game.sea.eggs = []
	game.sea.ship.at = 0.0
	var sailed = await until(func(): return game.sea.ship.st == "sail", 120)
	await frames(150)
	_shot("s_ship_sail")
	var docked = await until(func(): return game.sea.ship.st == "call", 900)
	_shot("s_ship_call")
	check(sailed and docked, "the ship sails in and docks")
	game.sea.ship.bot_go = false   # the bot keeps out of it: the player presses
	await frames(5)
	check(game.sea.can_board() and game.ui.board_btn.visible, "the ship waits with a «Board!» button (%s)" % game.ui.board_btn.text)
	game.want_board = true
	var voy = await until(func(): return game.ph == "voyage", 200)
	await frames(70)
	_shot("s_voyage")
	check(voy, "voyage: fighters go to the gangplank")
	var ld = await until(func(): return game.loading != null and game.loading.get("ship", false), 200)
	await until(func(): return game.loading != null and game.loading.ph == "hold", 200)
	await frames(20)
	_shot("s_ship_loading")
	check(ld, "sea loading screen with ship tips")
	await until(func(): return game.loading == null, 1200)
	check(game.map == "ship" and game.ph == "fight", "fighting on the ship")
	a = game.F[0]; b = game.F[1]
	_calm()
	var lo = 1.0; var hi = -1.0
	for i in 240:
		lo = min(lo, game.sea.tilt); hi = max(hi, game.sea.tilt)
		if i == 90: _shot("s_ship_deck")
		await process_frame
	check(hi - lo > .02, "the deck rocks (tilt %.3f .. %.3f)" % [lo, hi])
	H.played.clear()
	game.sea.big_wave()
	await frames(20)
	_shot("s_wave")
	check(H.played.has("wave"), "big wave shakes everyone and vibrates")
	await until(func(): return a.y >= 0 and b.y >= 0, 120)
	# a fish on the deck: walking onto it makes you slip
	_calm()
	a.x = 300.0; b.x = 700.0; a.vx = 0.0; b.vx = 0.0
	game.set_st(a, "idle"); game.set_st(b, "idle")
	game.sea.fish = [{x=340.0, y=GY() - 6, vx=0.0, vy=0.0, air=false, t=1.0, life=9.0, flop=1.0, r=0.0, c=Color("#6fb8e0")}]
	game.sea.fish_t = 99.0
	H.played.clear()
	var slipped = false
	Input.action_press("right")
	for i in 90:
		await process_frame
		if a.st == "hurt": slipped = true; break
	Input.action_release("right")
	_shot("s_fish_slip")
	check(slipped and H.played.has("slip"), "slipped on a fish")
	await until(func(): return a.st != "hurt", 120)
	# overboard: a knocked fighter flies over the side and loses the round
	_calm()
	game.sea.fish = []
	b.x = 790.0; b.face = -1.0; b.y = 0.0; b.hp = b.hpmax
	var w0 = game.wins[0]
	game.set_st(b, "hurt"); b.stun = .6; b.vx = 700.0; b.vy = -200.0
	var over = await until(func(): return b.overboard, 60)
	await frames(14)
	_shot("s_overboard")
	await until(func(): return game.ph == "end", 120)
	check(over and game.ph == "end" and game.wins[0] == w0 + 1 and b.hidden, "overboard: the enemy fell into the sea, round won")
	check("море" in game.msg, "message: " + game.msg)
	check(game.mood_of("ship") == 1, "a win on the ship raises your flag (mood %d)" % game.mood_of("ship"))
	# a loss on the beach puts the lighthouse out
	game.end_round(0, "duplicate")
	check(game.wins[0] == w0 + 1, "duplicate result ignored")
	game.match_map = "beach"
	game.start_round()
	game.ph = "fight"
	game.mood["beach"] = 0
	game.calls = []
	game.end_round(1, "test")
	check(game.mood_of("beach") == -1 and game.calls.any(func(c): return "Маяк" in str(c)), "a loss on the beach: the lighthouse goes dark")
	for i in 90:
		game.mood_v["beach"] = -1.0
		await process_frame
	_shot("s_beach_dark")
	game.start_round()
	game.ph = "fight"
	game.mood["beach"] = 2
	game.end_round(0, "test")
	check(game.mood_of("beach") == 3, "wins build the sandcastle and relight the lighthouse")
	for i in 60:
		game.mood_v["beach"] = 3.0
		await process_frame
	_shot("s_beach_lit")
	game.mood = {}
	root.get_node("Save").set_value("mood", {})
	print("SEA TEST ", "OK" if fails == 0 else "FAILS=" + str(fails))
	quit()

func GY() -> float:
	return 468.0
