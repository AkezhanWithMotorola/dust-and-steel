extends SceneTree
## 1.13 test: Chrysanthemum (vines, golems, thorn breaker, finisher), medicine, the MAXIMUM button,
## the Captain's bull charge from a corner, sliding after a boss throw, dead bodies sinking in the sea
## (five variants) and the parachute styles.
## Run: godot --headless --fixed-fps 60 --path . -s tools/new_test.gd

const Fighter := preload("res://scripts/fighter.gd")
const D := preload("res://scripts/data.gd")
const Art := preload("res://scripts/draw.gd")
var Sea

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
	game.ai = {cd=99.0, mv="none", blk=0.0, read="", counter=0.0, mode="", mode_t=0.0, pend=null}

func _pair(pid: int, eid: int) -> void:
	game.F = [Fighter.new(0, pid), Fighter.new(1, eid)]
	game.F[0].x = 300.0; game.F[1].x = 620.0
	game.F[0].face = 1.0; game.F[1].face = -1.0
	game.ph = "fight"; game.pT = 0.0; game.msg = ""
	game.fin = null; game.grab = null; game.cut = null; game.proj = []; game.drops = []; game.turrets = []; game.golems = []
	game.boss_fight = false; game.coop = false
	game.timer = 60.0
	game.drop_t = 99.0
	game.loading = null
	game.map = "canyon"
	_calm()

func _press(act: String, n := 2) -> void:
	Input.action_press(act)
	await frames(n)
	Input.action_release(act)

func _run() -> void:
	await frames(10)
	Sea = load("res://scripts/sea.gd")
	game.diff = 1
	root.get_node("Lang").set_lang("ru")
	var chrys = _id("chrys")
	check(chrys >= 0 and D.price(chrys) == 0 and game.owns(chrys) and D.CHARS[chrys].side == 0, "Chrysanthemum is a free player fighter (id %d)" % chrys)
	check("chrys" in D.FIN_KEYS, "Chrysanthemum has a finisher")
	# ---------- vines: the grab roots the enemy
	_pair(chrys, 5)
	var c = game.F[0]; var e = game.F[1]
	e.x = 370.0
	c.grab_cd = 0.0
	var hp0: float = e.hp
	await _press("grab")
	await frames(2)
	check(e.roots_t > 1.0 and e.hp < hp0 and game.grab == null, "grab roots the enemy instead of a normal grab (roots %.1f s, hp %d -> %d)" % [e.roots_t, hp0, e.hp])
	var x0: float = e.x
	for i in 60:
		e.vx = 300.0   # anything that tries to move it
		await process_frame
	check(absf(e.x - x0) < 4.0 and e.roots_t > 0, "a rooted enemy stays put (x %d -> %d)" % [x0, e.x])
	await until(func(): return e.roots_t <= 0, 400)
	check(e.roots_t <= 0, "the roots let go")
	# ---------- golems
	_pair(chrys, 5)
	c = game.F[0]; e = game.F[1]
	c.en = 100.0
	await _press("special")
	await until(func(): return game.golems.size() > 0, 120)
	check(game.golems.size() == 2 and c.en < 1.0, "Special grows two golems (%d)" % game.golems.size())
	hp0 = e.hp
	e.x = 520.0
	await until(func(): return e.hp < hp0 - 8, 600)
	check(e.hp <= hp0 - D.GOLEM.dm * .9, "a golem hits hard (hp %d -> %d)" % [hp0, e.hp])
	var gq: Dictionary = game.golems[0]
	gq.hp = 1
	e.x = gq.x - 50.0; e.face = 1.0; e.y = 0.0
	game.set_st(e, "idle")
	game.start_atk(e, "k")
	await until(func(): return gq.ph == "crumble" or gq.ph == "dead", 60)
	check(gq.ph == "crumble" or gq.ph == "dead", "golems can be smashed")
	# ---------- thorn breaker: pinned against the wall she throws the enemy off
	_pair(chrys, 5)
	c = game.F[0]; e = game.F[1]
	c.x = 60.0; c.face = 1.0
	e.x = 120.0; e.face = -1.0
	game.start_atk(e, "p")
	await until(func(): return c.brk_cd > 0, 60)
	await frames(10)
	check(c.brk_cd > 0 and e.x > 150.0, "pinned in the corner she breaks out with thorns (enemy x %d)" % e.x)
	# ---------- finisher
	_pair(chrys, 5)
	c = game.F[0]; e = game.F[1]
	e.x = 380.0
	game.round_n = D.FIN_ROUND
	e.hp = e.hpmax * .2
	check(game.can_finish(c, e), "finisher available")
	game.start_finish(c, e)
	await until(func(): return game.fin == null, 400)
	check(e.st == "ko" or e.hp <= 0, "Deadly Bloom finishes the enemy (st %s)" % e.st)
	game.round_n = 1
	# ---------- medicine
	_pair(0, 5)
	var p = game.F[0]
	game.F[1].x = 900.0
	p.hp = 40.0
	game.drops = [{type="medkit", x=p.x, y=0.0, vy=0.0, landed=true, t=0.0, life=10.0}]
	await frames(3)
	var h1: float = p.hp
	await frames(60)
	var h2: float = p.hp
	await frames(60 * 4)
	check(h1 < 44.0 and h2 > h1 + 3 and p.hp >= 40.0 + D.MEDKIT.hp - 1, "medicine raises HP smoothly (40 -> %d -> %d -> %d)" % [h1, h2, p.hp])
	game.quit_to_menu()
	await frames(5)
	# ---------- MAXIMUM, Captain's bull charge, slide after a boss throw
	game.sel = [0, 5]
	game.start_boss(107)
	await until(func(): return game.ph == "fight" and game.loading == null, 2400)
	var b = game.F[1]
	await until(func(): return not (b.st in game.BOSS_STATES) and b.st != "enter", 600)
	check(game.can_maximum(), "the MAXIMUM button is offered in a boss fight")
	var bh: float = b.hp
	game.want_max = true
	await frames(3)
	check(absf(b.hp - bh * D.MAXIMUM.k) < 1.0 and not game.can_maximum(), "MAXIMUM halves the boss's HP once (%d -> %d)" % [bh, b.hp])
	var pl = game.F[0]
	b.x = Sea.DECK_L + 30.0; b.face = 1.0; b.bull_cd = 0.0
	pl.x = b.x + 120.0
	b.sp_cd = 99.0
	var seen_bull := false
	for i in 200:
		pl.hp = pl.hpmax
		if b.st == "bull": seen_bull = true; break
		b.x = Sea.DECK_L + 30.0
		pl.x = b.x + 120.0
		await process_frame
	check(seen_bull, "the Captain pinned in a corner charges like a bull")
	await until(func(): return pl.st == "hurt" or pl.slide_t > 0, 120)
	check(pl.slide_t > 0, "the bull's hit sends the player sliding (slide %.2f)" % pl.slide_t)
	var px: float = pl.x
	await frames(12)
	check(absf(pl.x - px) > 10, "the slide carries on along the ground (x %d -> %d)" % [px, pl.x])
	await until(func(): return b.st != "bull", 200)
	# ---------- a dead body sinks in the sea: five variants
	check(Sea.SINK_N == 5 and Sea.SINK_POSE.size() == 5, "five ways to sink")
	game.quit_to_menu()
	await frames(5)
	for v in Sea.SINK_N:
		_pair(0, 5)
		game.map = "ship"
		game.sea.falling = []
		var dv = game.F[0]
		dv.x = Sea.DECK_R - 20.0
		game.F[1].x = dv.x - 90.0; game.F[1].face = 1.0
		dv.hp = 0.0
		game.knock_out(game.F[1], dv)
		dv.vx = 340.0; dv.vy = -420.0   # whatever fall it picked, this one goes over the rail
		await until(func(): return game.sea.falling.size() > 0, 30)
		if game.sea.falling.is_empty():
			check(false, "sink %d: the body goes overboard" % v)
			continue
		dv.sink_v = v
		var fq: Dictionary = game.sea.falling[0]
		await until(func(): return fq.under, 200)
		var y0: float = dv.y
		var bub0: int = game.parts.filter(func(pp): return pp.k == "bubble").size()
		var bubbles := 0
		for fr in 90:
			bubbles = maxi(bubbles, game.parts.filter(func(pp): return pp.k == "bubble").size())
			await process_frame
		check(fq.under and dv.y > Sea.WATER_Y and Sea.sunk_alpha(fq) < .75 and bubbles + bub0 > 0, "sink %d: under water, sinking (y %d -> %d), fading, bubbles %d" % [v, y0, dv.y, bubbles])
		await until(func(): return fq.get("done", false), 300)
		check(fq.get("done", false), "sink %d: the body is gone" % v)
	# ---------- parachutes
	var styles := {}
	for i in D.CHARS.size():
		styles[Art.chute_style(D.CHARS[i])] = true
	check(styles.size() >= 4, "parachutes come in different styles (%d)" % styles.size())
	game.quit_to_menu()
	await frames(5)
	print("NEW TEST ", "OK" if fails == 0 else "FAILS=" + str(fails))
	quit(0 if fails == 0 else 1)
