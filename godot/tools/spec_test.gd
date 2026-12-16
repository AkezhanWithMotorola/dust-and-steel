extends SceneTree
## 1.15 test: every fighter's own Special lands, the clash tap duel (the loser drops 15 HP), shoving out of a
## grab, Aquarius (freeze + backstab, water form that reforms, a blow on the puddle ends it), Sentry's rocket.
## Run: godot --headless --fixed-fps 60 --path . -s tools/spec_test.gd

const Fighter := preload("res://scripts/fighter.gd")
const D := preload("res://scripts/data.gd")
var Specials

var game
var fails = 0

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_run()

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
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1

func _id(key: String) -> int:
	for i in D.CHARS.size():
		if D.CHARS[i].key == key: return i
	return -1

func _calm() -> void:
	game.ai = {passive=true, cd=99.0, mv="none", blk=0.0, read="", counter=0.0, mode="", mode_t=0.0, pend=null}
	game.bot_grab_escape = false

func _pair(pid: int, eid: int, gap := 140.0) -> void:
	game.F = [Fighter.new(0, pid), Fighter.new(1, eid)]
	game.F[0].x = 400.0; game.F[1].x = 400.0 + gap
	game.F[0].face = 1.0; game.F[1].face = -1.0
	game.ph = "fight"; game.pT = 0.0; game.msg = ""
	game.fin = null; game.grab = null; game.cut = null; game.proj = []; game.drops = []; game.turrets = []; game.golems = []
	game.spfx = []; game.clash = null; game.clash_cd = 99.0; game.strikes = []
	game.boss_fight = false; game.coop = false
	game.timer = 60.0
	game.drop_t = 99.0
	game.loading = null
	game.map = "canyon"
	_calm()

func _run() -> void:
	await frames(10)
	Specials = load("res://scripts/specials.gd")
	game.diff = 1
	# ---- every fighter's own Special, against a dummy that stands still
	var kinds := {}
	for key in D.SPEC:
		var k: String = D.SPEC[key].k
		check(not kinds.has(k) or k == "turret", key + ": Special '" + k + "' is its own")
		kinds[k] = true
		if k in ["turret", "golems", "stance", "water"]: continue
		var s: Dictionary = D.SPEC[key]
		var gap: float = clampf((s.rmin + s.rmax) / 2.0, 90.0, 330.0)
		_pair(_id(key), _id("wolf") if key == "fox" else _id("fox"), gap)
		var a = game.F[0]; var b = game.F[1]
		a.en = 100.0
		var hp0: float = b.hp
		var ok: bool = Specials.start(game, a, b) and a.en == 0.0
		await until(func(): return b.hp < hp0 and a.st != "spec" and game.proj.is_empty() and game.strikes.is_empty() and game.spfx.is_empty(), 360)
		check(ok and b.hp < hp0, key + ": " + k + " hits (" + str(int(hp0)) + " -> " + str(int(b.hp)) + ", st " + a.st + ")")
		match k:
			"flame": check(b.burn_t > 0 or b.hp <= hp0 - 12, "flame sets the enemy alight")
			"howl": check(b.dazed_t > 0 or b.st == "hurt", "howl dazes")
		await until(func(): return a.st != "spec", 200)
	# Guard's stance turns a blow into a counter
	_pair(_id("guard"), _id("fox"), 80)
	var g0 = game.F[0]; var f1 = game.F[1]
	g0.en = 100.0
	Specials.start(game, g0, f1)
	var hpg: float = g0.hp
	var hpf: float = f1.hp
	f1.face = -1.0
	game.start_atk(f1, "p")
	await until(func(): return f1.hp < hpf, 90)
	check(g0.hp >= hpg and f1.hp <= hpf - 10, "guard stance counters a punch (guard " + str(int(hpg)) + "->" + str(int(g0.hp)) + ", fox " + str(int(hpf)) + "->" + str(int(f1.hp)) + ")")
	await until(func(): return g0.st != "spec", 200)
	# Sentry's Special sets up a turret that fires rockets
	_pair(_id("sentry"), _id("fox"), 400)
	game.F[0].en = 100.0
	game.F[0].tur_cd = 0.0
	Input.action_press("special")
	await frames(3)
	Input.action_release("special")
	var saw_rocket := false
	for i in 400:
		await process_frame
		for pr in game.proj:
			if pr.type == "rocket": saw_rocket = true
		if saw_rocket: break
	check(saw_rocket, "Sentry's turret fires rockets")
	# ---- clash: two punches meet, the side that taps less drops 15 HP
	_pair(_id("fox"), _id("wolf"), 70)
	var p = game.F[0]; var e = game.F[1]
	game.clash_cd = 0.0
	seed(3)
	for tries in 12:
		game.start_atk(p, "p"); game.start_atk(e, "p")
		await until(func(): return game.clash != null or (p.atk == "" and e.atk == ""), 60)
		if game.clash != null: break
		game.clash_cd = 0.0
		p.hp = p.hpmax; e.hp = e.hpmax
		p.x = 400; e.x = 470; p.face = 1; e.face = -1
		game.set_st(p, "idle"); game.set_st(e, "idle")
		await frames(4)
	check(game.clash != null and game.ph == "clash", "two punches meeting start a clash")
	if game.clash != null:
		var hp_p: float = p.hp
		var hp_e: float = e.hp
		while game.clash != null and not game.clash.done:
			if game.clash.t > Specials.CLASH.intro and Engine.get_process_frames() % 2 == 0: game.clash_taps += 1   # ~30 taps/s
			await process_frame
		check(game.clash != null and game.clash.win == 0, "the player tapping faster wins the clash (" + str(game.clash.n if game.clash else []) + ")")
		check(is_equal_approx(hp_e - e.hp, 15.0) and p.hp == hp_p, "the loser drops 15 HP (" + str(int(hp_e)) + " -> " + str(int(e.hp)) + ")")
		await until(func(): return game.clash == null, 120)
		check(game.ph == "fight" and game.clash_cd > 5, "back to the fight, clash on cooldown")
	# a bot that taps faster beats a player who does nothing
	_pair(_id("fox"), _id("wolf"), 92)
	Specials.clash_start(game, game.F[0], game.F[1])
	var hp0p: float = game.F[0].hp
	await until(func(): return game.clash.done, 400)
	check(game.clash.win == 1 and is_equal_approx(hp0p - game.F[0].hp, 15.0), "idle player loses the clash to the bot")
	await until(func(): return game.clash == null, 120)
	# ---- grab escape: Block during the grab shoves the grabber away, smoothly
	_pair(_id("fox"), _id("wolf"), 80)
	game.F[1].grab_cd = 0.0
	game.start_grab(game.F[1], game.F[0])
	await frames(6)
	var hpe: float = game.F[0].hp
	check(game.avail_of(game.F[0], game.F[1]).push, "Block is offered as a push during the grab")
	Input.action_press("block")
	await frames(3)
	Input.action_release("block")
	var ax0: float = game.F[1].x
	await frames(3)
	var ax1: float = game.F[1].x
	await frames(25)
	check(game.grab == null and game.F[0].hp == hpe and game.F[0].st != "hurt", "the player shoved free of the grab unhurt")
	check(game.F[1].x - ax0 > 20 and game.F[1].x - ax1 > 5 and game.F[1].grab_cd >= 3, "the grabber skids back smoothly (" + str(int(ax0)) + " -> " + str(int(ax1)) + " -> " + str(int(game.F[1].x)) + ")")
	# a bot on hard sometimes shoves free too
	var esc := 0
	game.diff = 2
	for i in 30:
		_pair(_id("fox"), _id("wolf"), 80)
		game.bot_grab_escape = true
		game.ai.passive = false
		game.F[0].grab_cd = 0.0
		game.start_grab(game.F[0], game.F[1])
		await until(func(): return game.grab == null, 200)
		if game.F[0].st == "hurt" and game.F[0].hp == game.F[0].hpmax: esc += 1
	game.diff = 1
	check(esc > 2 and esc < 25, "hard bot shoves free of some grabs (" + str(esc) + "/30)")
	# ---- Aquarius
	_pair(_id("aqua"), _id("fox"), 90)
	var aq = game.F[0]; var fx = game.F[1]
	check(aq.ch.key == "aqua" and aq.ch.get("aqua", false), "Aquarius is in the roster")
	aq.grab_cd = 0.0
	var hp1: float = fx.hp
	Input.action_press("grab")
	await until(func(): return fx.ice, 30)
	Input.action_release("grab")
	check(fx.ice and fx.roots_t > 1.0 and aq.st == "spec" and aq.spk == "backstab", "Aquarius's grab freezes the enemy in ice")
	var side0: float = signf(fx.x - aq.x)
	await until(func(): return aq.t > .7, 60)
	check(signf(fx.x - aq.x) != side0, "Aquarius flowed round behind the enemy (" + str(int(aq.x)) + " vs " + str(int(fx.x)) + ")")
	await until(func(): return fx.hp < hp1, 120)
	check(hp1 - fx.hp >= 12, "and struck it from behind (" + str(int(hp1)) + " -> " + str(int(fx.hp)) + ")")
	check(not fx.ice, "the ice breaks with the blow")
	await until(func(): return aq.st != "spec", 120)
	# water form: a puddle that drifts by itself, then gathers back into a body
	_pair(_id("aqua"), _id("fox"), 200)
	aq = game.F[0]; fx = game.F[1]
	aq.en = 100.0
	check(Specials.start(game, aq, fx) and aq.spk == "water", "Aquarius turns into water")
	await frames(40)
	check(Specials.water_body(aq) < .05, "the body is all puddle (" + str(snappedf(Specials.water_body(aq), .01)) + ")")
	var xs := []
	for i in 12:
		await frames(10)
		xs.append(int(aq.x))
	var moved := 0
	for i in xs.size() - 1: moved += absi(xs[i + 1] - xs[i])
	check(moved > 60, "the puddle wanders on its own (" + str(xs) + ")")
	await until(func(): return Specials.water_body(aq) > .3 and Specials.water_body(aq) < .9, 200)
	check(aq.st == "spec", "it gathers back into a body gradually")
	await until(func(): return aq.st != "spec", 120)
	check(aq.st == "idle" and Specials.water_body(aq) == 1.0, "Aquarius is whole again")
	# a blow on the puddle ends the form
	_pair(_id("aqua"), _id("fox"), 60)
	aq = game.F[0]; fx = game.F[1]
	aq.en = 100.0
	Specials.start(game, aq, fx)
	await frames(25)
	fx.x = aq.x + 60; fx.face = -1.0
	var hpa: float = aq.hp
	game.start_atk(fx, "k")
	await until(func(): return aq.hp < hpa, 60)
	check(aq.hp < hpa and aq.st == "hurt" and aq.spk == "", "a kick on the puddle splashes it and Aquarius reforms")
	print("SPEC TEST " + ("OK" if fails == 0 else "FAILS=" + str(fails)))
	quit(0 if fails == 0 else 1)
