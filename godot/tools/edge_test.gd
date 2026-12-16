extends SceneTree
## Regression cases at the boundary between combat and arena events.
var game
var fails := 0
const DT := 1.0 / 60.0

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	run()

func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: fails += 1

func fresh(arena: String) -> void:
	game.ph = "intro"
	game.sel = [0, 12]
	game.wins = [0, 0]
	game.match_map = arena
	game.sea.new_match()
	game.start_round()
	game.ph = "fight"
	game.ai.passive = true

func run() -> void:
	await process_frame
	game.set_process(false)
	seed(189)
	fresh("ship")
	var f = game.F[0]
	game.sea.fish = [{x=f.x, y=game.GY - 100, vx=20.0, vy=0.0, t=.4, air=true, life=5.0}]
	for i in 4: game.sea._fish(DT)
	check(f.hp == f.hpmax - 3, "one slap per flight even during prolonged overlap")
	fresh("beach")
	f = game.F[0]
	f.hp = 3
	game.sea.ship.merge({st="call", t=1.2, init=0}, true)
	game.sea.eggs = [{x=f.x, y=game.GY - 150, vx=0.0, vy=0.0, r=0.0, land=false, t=0.0}]
	game.step(DT)
	check(f.hp == 0 and game.ph == "fight", "a lethal egg cancels boarding")
	fresh("ship")
	game.timer = .04
	game.F[0].hp = 10
	var b = game.F[1]
	b.x = 825
	game.set_st(b, "hurt")
	b.stun = .9
	game.step(DT)
	for i in 40: game.step(DT)
	check(game.round_winner == 0 and b.hidden, "overboard before the bell beats timeout")
	fresh("ship")
	for side in 2:
		f = game.F[side]
		f.x = 125 if side == 0 else 835
		game.set_st(f, "hurt")
		f.stun = .9
	for i in 45: game.step(DT)
	check(game.ph == "end" and game.wins == [0, 0], "simultaneous ring-out is a draw")
	fresh("grotto")
	f = game.F[0]
	b = game.F[1]
	b.x = f.x + 60
	b.grab_cd = 0
	b.ul = 100
	f.shield_t = 1
	game.upd(b, f, {gb=true}, DT)
	game.upd(b, f, {ul=true}, DT)
	check(game.grab == null and game.cut == null and b.ul == 100, "revive shield stops grab and ultra")
	fresh("steppe")
	f = game.F[0]
	b = game.F[1]
	b.x = f.x + 60
	game.start_atk(b, "p")
	game.do_hit(b, f)
	check(f.stun >= .3, "Volt keeps the stun bonus")
	b.hp = .4
	b.leak = .5
	game.upd(b, f, {}, DT)
	check(b.hp <= .4, "coolant leak never heals fractional HP")
	b.extra = {o=f, n=2, t=.01, dm=8}
	game.knock_out(f, b)
	var hp = f.hp
	game.upd(b, f, {}, DT)
	check(f.hp == hp and b.extra == null, "KO cancels remaining rage hits")
	quit(1 if fails else 0)
