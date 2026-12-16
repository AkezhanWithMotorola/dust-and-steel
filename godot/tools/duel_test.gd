extends SceneTree
## Deterministic checks of fight input, retreat and knockout motion at either wall.
const DT := 1.0 / 60.0
var game
var p
var b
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
	game.round_n = 1
	game.wins = [0, 0]
	game.match_map = arena
	game.start_round()
	game.ph = "fight"
	p = game.F[0]
	b = game.F[1]

func wall_falls() -> void:
	for arena in ["canyon", "ship"]:
		var edge := 164.0 if arena == "ship" else 50.0
		var drift := 0.0
		var early := 0
		var crowded := 0
		var outside := 0
		var unsettled := 0
		for side in [-1, 1]:
			for trial in 15:
				fresh(arena)
				p.x = edge if side < 0 else game.W - edge
				if trial % 2: p.y = -120.0
				var start: float = p.x
				b.x = p.x - side * 60.0
				b.face = side
				game.knock_out(b, p)
				game.offer_revive()
				b.win_v = 0
				for frame in 165:
					game.upd(p, b, {}, DT)
					game.upd(b, p, {}, DT)
					drift = maxf(drift, absf(p.x - start))
					if p.ko_land and p.y < 0: early += 1
					var head: float = p.x - p.face * p.ko_dir() * 165 * sin(p.koA)
					if head < edge - .1 or head > game.W - edge + .1: outside += 1
				var end: float = p.x - p.face * p.ko_dir() * 165
				var gap := absf(b.x - clampf(b.x, minf(p.x, end), maxf(p.x, end)))
				if gap < 115 or absf(b.vx) > 1.0: crowded += 1
				if not p.ko_land or p.y != 0 or p.koA < 1.45: unsettled += 1
		check(drift < 1.0, "%s feet stay near wall (max %.2f px)" % [arena, drift])
		check(early == 0 and unsettled == 0, "%s lands only on ground (%d early frames, %d unsettled)" % [arena, early, unsettled])
		check(outside == 0, "%s head stays in bounds" % arena)
		check(crowded == 0, "%s winner clears body (%d stuck)" % [arena, crowded])

func input_checks() -> void:
	fresh()
	p.grab_cd = 0.0
	check(not game.avail_of(p, b).grab, "no grab prompt outside reach")
	p.x = b.x - 78
	p.ul = 100
	check(game.avail_of(p, b).grab and game.avail_of(p, b).ultra, "close actions available")
	b.shield_t = 1.0
	check(not game.avail_of(p, b).grab and not game.avail_of(p, b).ultra, "shield removes stale prompts")
	b.shield_t = 0
	p.y = -30
	check(not game.avail_of(p, b).grab and not game.avail_of(p, b).ultra, "airborne restrictions")
	p.y = 0
	game.set_st(p, "hurt")
	p.chain = 2
	p.en = 50
	check(game.avail_of(p, b).block and not game.avail_of(p, b).kick, "combo breaker still available")
	game.toggle_pause()
	Input.action_press("punch")
	game.toggle_pause()
	check(not game._read_input().pp, "pause swallows a fresh punch")
	Input.action_release("punch")
	game._read_input()

func adaptation() -> void:
	fresh()
	game.diff = 1
	game.brain.new_match()
	p.x = b.x - 70
	# A grab pressed during cooldown is never visible to the opponent.
	Input.action_press("grab")
	game.step(DT)
	Input.action_release("grab")
	check(game.brain.hist == "--" and game.ai.heat == 0, "ignores an invalid input")
	var quiet_open := true
	for i in 44:
		game.step(DT)
		if b.atk != "" or b.st == "grab": quiet_open = false
	check(quiet_open, "observes a quiet player at the start")
	Input.action_press("kick")
	game.step(DT)
	Input.action_release("kick")
	check(game.ai.quiet == 0 and game.ai.heat > .35 and game.brain.hist == "-k", "visible kick ends study and raises heat")
	game.step(DT)
	check(game.brain.hist == "-k", "learns one event per attack")
	fresh()
	game.ai.passive = true
	for i in 155: game.step(DT)
	check(game.ai.quiet == game.PRESS_TIME, "idle time reaches pressure threshold")
	game.ai.passive = false
	game.ai.cd = 0.0
	game.ai.blk = .3
	game.ai.mode = "bait"
	game.ai.mode_t = .4
	check(game.ai_input(b, p, DT).l, "closes in instead of baiting a passive player")
	p.x = b.x - 70
	var act = game.ai_input(b, p, DT)
	check((act.pp or act.kp) and not act.b and not act.r, "commits to the attack in range")
	game.set_st(p, "hurt")
	game.ai.quiet = 0.0
	game._observe_player(p, b, .4)
	check(game.ai.quiet == 0, "stun is not counted as passivity")
	fresh("ship")
	game.ai.elapsed = 2.0
	b.x = 766.0
	b.vx = 245.0
	p.x = 636.0
	game.ai.cd = .3
	game.ai.mv = "r"
	check(not game.ai_input(b, p, DT).r, "brakes near the rail")
	b.x = 500.0
	p.x = 370.0
	game.props = [{hz=true, broken=false, x=563.0}]
	game.ai.mv = "r"
	check(not game.ai_input(b, p, DT).r, "brakes before a hazard")
	game.props[0].broken = true
	game.ai.mv = "r"
	check(game.ai_input(b, p, DT).r, "backstep stays possible on open ground")

func interface_edges() -> void:
	fresh()
	p.x = b.x - 75.0
	game.round_n = 2
	b.hp = b.hpmax * .1
	check(game.avail_of(p, b).finish, "finisher prompt on a valid opening")
	game.start_atk(p, "p", 1)
	check(not game.avail_of(p, b).finish, "no finisher during an ongoing combo")
	fresh()
	p.inv = [{type="rock"}, {type="rock"}, {type="rock"}, {type="rock"}]
	game.props = [{type="rock", hz=false, taken=false, x=p.x}]
	check(not game.try_pickup(p) and p.inv.size() == 4 and not game.props[0].taken, "pickup cannot overflow a full bag")
	fresh()
	game.cut = {stage="combo", d=p, a=b, n=0, lock=-1}
	game.set_st(p, "hurt")
	var ring = game.avail_of(p, b)
	check(ring.parry and ring.block and not ring.grab and not ring.jump, "only the defender gets combo prompts")
	game.cut.lock = 0
	check(not game.avail_of(p, b).parry and game.avail_of(p, b).block, "early punch locks only the current parry")
	game.cut = null
	game.ui.touch = true
	game.ph = "end"
	for i in 42: game._process(DT)
	check(not game.ui.pad.visible, "touch controls clear the knocked out fighter")
	fresh()
	game.mp_playing = true
	game.toggle_pause()
	Input.action_press("kick")
	Input.action_press("left")
	var controls = game._read_input()
	check(not controls.kp and not controls.l and not game.held.kick, "network pause sends neutral controls")
	game.toggle_pause()
	check(not game._read_input().kp, "no queued guest kick on resume")
	Input.action_release("kick")
	Input.action_release("left")
	game.mp_playing = false
	game._read_input()

func quick_revive() -> void:
	var save = root.get_node("Save")
	var balance = save.get_value("bunty", null)
	for arena in ["canyon", "ship"]:
		fresh(arena)
		p.x = 164.0 if arena == "ship" else 50.0
		b.x = p.x + 58
		b.face = -1
		game.bunty = game.D.REVIVE_PRICE
		game.knock_out(b, p)
		game.offer_revive()
		for i in 20: game.step(DT)
		game.revive_button(true)
		for i in 68: game.step(DT)
		check(game.ph == "fight" and p.shield_t > 0 and b.x - p.x >= 145 and p.y == 0,
			"%s quick revive at safe distance (%.1f)" % [arena, b.x - p.x])

	save.set_value("bunty", balance)

func hot_exchange() -> void:
	fresh()
	game.ai.elapsed = 3.0
	var intervals := []
	for heat in [0.0, 1.0]:
		seed(786)
		game.ai.cd = 0
		game.ai.heat = heat
		game.ai_input(b, p, DT)
		intervals.append(game.ai.cd)
	check(is_equal_approx(intervals[1], intervals[0] * .75), "a hot exchange shortens the decision interval")
	for i in 20: game._observe_player(p, b, .25)
	check(game.ai.heat == 0, "temperature cools when attacks stop")

func run() -> void:
	for i in 4: await process_frame
	game.set_process(false)
	seed(14518)
	wall_falls()
	input_checks()
	adaptation()
	interface_edges()
	quick_revive()
	hot_exchange()
	print("DUEL TEST ", "OK" if fails == 0 else "FAILED")
	quit(1 if fails else 0)
