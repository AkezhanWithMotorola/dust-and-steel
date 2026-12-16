extends SceneTree
## 1.11 test: fighters bought with Bunty, the Gunner's turret (ammo, magazines from the sky), Panda's regeneration,
## Raven's double jump, the two sea bosses (entrances, specials, deaths) and co-op against a boss (played locally).
## Run: godot --headless --fixed-fps 60 --path . -s tools/extra_test.gd

const Fighter := preload("res://scripts/fighter.gd")
const D := preload("res://scripts/data.gd")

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
	game.fin = null; game.grab = null; game.cut = null; game.proj = []; game.drops = []; game.turrets = []
	game.boss_fight = false; game.coop = false
	game.timer = 60.0
	game.drop_t = 99.0
	game.loading = null
	_calm()

func _run() -> void:
	await frames(10)
	game.diff = 1
	root.get_node("Lang").set_lang("ru")
	var save = root.get_node("Save")
	var keep_bunty = save.get_value("bunty", D.BUNTY_START)
	var keep_owned = save.get_value("owned", [])
	var gunner = _id("gunner"); var panda = _id("panda"); var raven = _id("raven")
	# ---------- shop
	game.bunty = 400
	game.owned = []
	check(not game.owns(panda) and not game.owns(raven) and game.owns(gunner), "Panda and Raven locked, Gunner free")
	check(game.buy_char(panda) and game.owns(panda) and game.bunty == 400 - D.price(panda), "Panda bought for %d (left %d)" % [D.price(panda), game.bunty])
	check(not game.buy_char(raven) and not game.owns(raven), "Raven too expensive with %d" % game.bunty)
	game.ui._on_go()
	await frames(5)
	game.ui._pick(0, raven)
	game.ui._on_fight()
	await frames(5)
	check(game.sel[0] != raven, "a locked fighter cannot go to fight (sel %d)" % game.sel[0])
	game.quit_to_menu()
	await frames(5)
	# ---------- turret
	_pair(gunner, 5)
	var g = game.F[0]; var e = game.F[1]
	game.start_deploy(g)
	await until(func(): return game.has_turret(g), 120)
	check(game.has_turret(g), "Gunner sets up the turret")
	var a0: int = g.ammo
	var hp0: float = e.hp
	await until(func(): return e.hp < hp0, 300)
	check(e.hp < hp0 and g.ammo < a0, "turret fires (ammo %d -> %d, enemy hp %d -> %d)" % [a0, g.ammo, hp0, e.hp])
	g.ammo = 0
	await until(func(): return game.drops.any(func(d): return d.type == "mag"), 400)
	var mag = null
	for d in game.drops:
		if d.type == "mag": mag = d
	check(mag != null, "out of ammo: a magazine drops from the sky")
	if mag != null:
		await until(func(): return mag.landed, 400)
		g.x = mag.x
		g.y = 0.0
		game.set_st(g, "idle")
		await frames(4)
		check(g.ammo >= D.TURRET.mag - D.TURRET.burst, "magazine picked up (ammo %d)" % g.ammo)
	# ---------- Panda regeneration
	_pair(panda, 5)
	var p = game.F[0]
	game.F[1].x = 900.0
	p.hp = p.hpmax * .4
	var ph0: float = p.hp
	await frames(60 * 5)
	check(p.hp > ph0 + 3 and p.hp <= p.hpmax * .76, "Panda heals itself (%d -> %d of %d)" % [ph0, p.hp, p.hpmax])
	# ---------- Raven double jump
	_pair(raven, 5)
	var r = game.F[0]
	game.F[1].x = 900.0
	Input.action_press("jump"); await frames(2); Input.action_release("jump")
	await frames(14)
	var y1: float = r.y
	Input.action_press("jump"); await frames(2); Input.action_release("jump")
	await frames(2)
	check(y1 < -20 and r.air_j and r.vy < 0, "Raven jumps again in the air (y %d, vy %d)" % [y1, r.vy])
	await until(func(): return r.y >= 0, 200)
	game.quit_to_menu()
	await frames(5)
	# ---------- sea bosses
	for bid in [106, 107]:
		game.sel = [0, 5]
		game.start_boss(bid)
		await until(func(): return game.ph == "fight" and game.loading == null, 2400)
		var b = game.F[1]
		check(b.boss and b.st != "enter" and not b.hidden, "%s arrives its own way and fights (st %s)" % [b.bkey, b.st])
		var seen = {}
		b.sp_cd = 0.0
		for i in 900:
			seen[b.st] = true
			if b.st in ["dive", "wavecall", "cannon", "anchor"] and seen.size() > 2: break
			if b.st == "idle" or b.st == "walk": b.sp_cd = min(b.sp_cd, 0.0)
			game.F[0].hp = game.F[0].hpmax
			await process_frame
		var sp = seen.keys().filter(func(k): return k in ["dive", "wavecall", "cannon", "anchor"])
		check(sp.size() > 0, "%s uses a special: %s" % [b.bkey, sp])
		await until(func(): return not (b.st in game.BOSS_STATES), 600)
		b.hp = 1.0
		game.knock_out(game.F[0], b)
		await until(func(): return b.flee_done, 900)
		check(b.flee_done, "%s's own death (%s) plays out" % [b.bkey, D.char_of(bid).death])
		game.quit_to_menu()
		await frames(5)
	# ---------- co-op against a boss (locally: player 2 stands still)
	game.sel = [0, gunner]
	game.coop = true; game.boss_mode = true; game.boss_id = 101
	game.match_map = D.char_of(101).arena
	game.start_round()
	game.loading = {t=0.0, ph="in", n=0, done=0.0, boss=true}
	await until(func(): return game.ph == "fight" and game.loading == null, 2400)
	var bb = game.F[1]
	check(game.F.size() == 3 and bb.boss and bb.hpmax >= bb.ch.hp * 1.99, "co-op: two players against %s with %d HP (base %d)" % [bb.bkey, bb.hpmax, bb.ch.hp])
	game.F[0].hp = 0.0
	game.set_st(game.F[0], "ko")
	await frames(30)
	check(game.ph == "fight" and game.boss_tgt == 2, "one player down: the fight goes on, the boss turns on player 2")
	await until(func():
		game.F[2].hp = maxf(game.F[2].hp, 40.0)
		return game.F[0].hp > 0, int(game.COOP_UP * 60) + 120)
	check(game.F[0].hp > 0 and game.ph == "fight", "player 1 gets up again (hp %d)" % game.F[0].hp)
	game.F[0].hp = 0.0; game.set_st(game.F[0], "ko")
	game.F[2].hp = 0.0; game.set_st(game.F[2], "ko")
	await frames(10)
	check(game.ph == "end", "both players down: the boss wins (ph %s)" % game.ph)
	game.quit_to_menu()
	check(not game.coop and game.F.size() == 2, "back in the menu: co-op cleared")
	game.bunty = int(keep_bunty)
	game.owned = keep_owned
	save.set_value("bunty", keep_bunty)
	save.set_value("owned", keep_owned)
	print("EXTRA TEST ", "OK" if fails == 0 else "FAILS=" + str(fails))
	quit(0 if fails == 0 else 1)
