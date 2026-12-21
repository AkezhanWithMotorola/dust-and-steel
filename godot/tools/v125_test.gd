extends SceneTree
## 1.25 features: the MAXIMUM recharge, the ship that leaves when nobody presses "Board!", touch buttons that
## fade out in cutscenes, Deimas's forms with their own health, Hamilion's arena changing with its skin.
## Run: godot --headless --path . --fixed-fps 60 -s tools/v125_test.gd

const D := preload("res://scripts/data.gd")
const Fighter := preload("res://scripts/fighter.gd")
var game
var fails := 0

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_run()

func frames(n: int) -> void:
	for i in n: await process_frame

func until(cond: Callable, limit := 1200) -> bool:
	var i := 0
	while not cond.call() and i < limit:
		await process_frame
		i += 1
	return i < limit

func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1

func _calm() -> void:
	game.ai = {cd=99.0, mv="none", blk=0.0, read="", counter=0.0, mode="", mode_t=0.0, pend=null, passive=true}

func _run() -> void:
	await frames(10)
	root.get_node("Lang").set_lang("ru")
	game.diff = 1
	await _maximum()
	await _ship()
	await _pad()
	await _deimas()
	await _hamilion()
	print("V125 TEST " + ("OK" if fails == 0 else "FAILED (%d)" % fails))
	quit(0 if fails == 0 else 1)

# ---------------------------------------------------------------- MAXIMUM
func _maximum() -> void:
	game.sel = [0, 5]
	game.start_boss(101)
	await until(func(): return game.ph == "fight" and game.loading == null, 2400)
	var b = game.F[1]
	await until(func(): return not (b.st in game.BOSS_STATES) and b.st != "enter", 600)
	_calm()
	check(game.can_maximum() and game.ui.max_btn.visible and not game.ui.max_btn.disabled, "MAXIMUM is charged at the start of a boss fight")
	var h0: float = b.hp
	game.want_max = true
	await frames(3)
	check(b.hp < h0 * .6 and not game.can_maximum() and game.max_cd > 20.0, "MAXIMUM used: boss %d -> %d, recharging %.1f s" % [h0, b.hp, game.max_cd])
	await frames(2)
	check(game.ui.max_btn.visible and game.ui.max_btn.disabled and "·" in game.ui.max_btn.text, "the button stays, greyed, with the seconds left (%s)" % game.ui.max_btn.text)
	var cd0: float = game.max_cd
	await frames(60)
	check(game.max_cd < cd0 - .5, "it recharges while fighting (%.1f -> %.1f; MAXIMUM's slow motion slows it at first)" % [cd0, game.max_cd])
	game.max_cd = .02
	b.hp = maxf(b.hp, 60.0)
	await frames(3)
	check(game.can_maximum(), "recharged: MAXIMUM can be pressed again")
	game.want_max = true
	await frames(3)
	check(game.max_uses == 2 and game.max_cd > D.MAXIMUM.cd + D.MAXIMUM.cd_step - 1, "the second recharge is longer (%.1f s)" % game.max_cd)
	game.quit_to_menu()
	await frames(5)

# ---------------------------------------------------------------- the ship
func _beach() -> void:
	game.ui.hide_all()
	game.sel = [0, 5]
	game.match_map = "beach"
	game.boss_plan = {}
	game.boss_mode = false
	game.reset_fighters()
	game.sea.new_match()
	game.ph = "intro"
	game.start_round()
	game.loading = null
	game.ph = "fight"
	_calm()
	game.F[0].x = 300.0; game.F[1].x = 520.0

func _ship() -> void:
	_beach()
	check(game.map == "beach" and game.sea.ship.st == "wait", "beach: the ship will come")
	game.sea.ship.at = 0.0
	await until(func(): return game.sea.ship.st == "call", 1200)
	game.sea.ship.bot_go = false   # the bot does not want to fight aboard
	await frames(3)
	check(game.sea.can_board() and game.ui.board_btn.visible, "the ship waits with «%s»" % game.ui.board_btn.text)
	var left := await until(func(): return game.sea.ship.st == "leave", 60 * 7)
	check(left and game.ph == "fight" and game.map == "beach", "nobody pressed «Board!»: the ship leaves, the fight stays on the beach (%s)" % game.msg)
	await frames(3)
	check(not game.ui.board_btn.visible, "the button is gone with the ship")
	var x0: float = game.sea.ship.x
	await until(func(): return game.sea.ship.st == "gone", 60 * 6)
	check(game.sea.ship.st == "gone" and game.sea.ship.x > x0 + 300, "the ship sailed out of sight (x %d -> %d)" % [x0, game.sea.ship.x])
	await frames(120)
	check(game.sea.ship.st == "gone", "it does not come back in this match")
	# the bot can take the fight aboard too
	_beach()
	game.sea.ship.at = 0.0
	await until(func(): return game.sea.ship.st == "call", 1200)
	game.sea.ship.bot_go = true
	game.sea.ship.bot_t = .5
	var voy := await until(func(): return game.ph == "voyage", 200)
	check(voy and game.sea.ship.init == 1, "the bot pressed «Board!»: everyone goes aboard")
	await until(func(): return game.loading == null and game.map == "ship", 1200)
	game.quit_to_menu()
	await frames(5)

# ---------------------------------------------------------------- touch buttons in cutscenes
func _pad() -> void:
	_beach()
	game.match_map = "canyon"; game.map = "canyon"
	game.sea.ship = {st="gone", x=1400.0, t=0.0}
	await frames(30)
	check(not game.pad_hidden() and game.pad_a > .9, "fighting: the buttons are up")
	var a = game.F[0]
	var b = game.F[1]
	game.cut = {a=a, d=b, t=0.0, stage="wind", n=0, t2=0.0, fin=false, ai_dec=-1, ai_par=-1, lock=-1}
	check(game.pad_hidden(), "my own ultra: the buttons fade out")
	game.cut = {a=b, d=a, t=0.0, stage="wind", n=0, t2=0.0, fin=false, ai_dec=-1, ai_par=-1, lock=-1}
	check(not game.pad_hidden(), "an ultra thrown at me: the buttons stay for the parry")
	game.cut = null
	game.ph = "end"
	game.pT = 0.0
	var faded := await until(func(): return game.pad_a < .05, 120)
	check(faded, "the end of a round: the buttons fade out smoothly (%.2f)" % game.pad_a)
	game.ph = "fight"
	var back := await until(func(): return game.pad_a > .95, 120)
	check(back, "and come back smoothly afterwards")
	game.quit_to_menu()
	await frames(5)

# ---------------------------------------------------------------- Deimas's forms
func _deimas() -> void:
	_beach()
	game.match_map = "canyon"; game.map = "canyon"
	game.sea.ship = {st="gone", x=1400.0, t=0.0}
	game.F = [Fighter.new(0, 20), Fighter.new(1, 5)]
	var f = game.F[0]
	var o = game.F[1]
	f.x = 330.0; o.x = 610.0
	_calm()
	f.hp = 70.0
	f.en = 100.0
	f.sigil.choice = 4   # the fox form
	game.Deimas.cast(game, f, o)
	check(f.sigil.form == 0 and f.hpmax == game.Deimas.form_hp(0) and f.hp == f.hpmax and f.sigil.keep.hp == 70.0,
		"the fox form has its own health (%d), Deimas's 70 wait" % f.hpmax)
	f.hp -= 30.0
	game.knock_out(o, f) if f.hp <= 0 else null
	check(f.sigil.form == 0 and f.hp == f.hpmax - 30.0, "a blow wears the form down, not Deimas")
	f.hp = 0.0
	game.knock_out(o, f)
	check(f.sigil.form == -1 and f.hp == 70.0 and f.hpmax == 96.0 and f.st != "ko", "the form breaks at zero: Deimas is back with his own 70 HP, not knocked out")
	# Hamilion's copies keep one health bar
	var h = Fighter.new(1, 104)
	var hp0: float = h.hp
	game.F[1] = h
	game._morph(h, "frost")
	check(h.hp == hp0 and h.hpmax == hp0, "Hamilion copying a boss keeps its own health (%d)" % h.hp)
	game.quit_to_menu()
	await frames(5)

# ---------------------------------------------------------------- Hamilion's arenas
func _hamilion() -> void:
	game.sel = [0, 5]
	game.start_boss(104)
	await until(func(): return game.ph == "fight" and game.loading == null, 2400)
	var h = game.F[1]
	check(h.bkey == "chameleon" and game.view_map == "", "Hamilion's fight starts on its own arena (%s)" % game.map)
	game._morph(h, "frost")
	check(game.view_map == "snow" and game.view_from == "canyon" and game.view_k < .1, "copying Frost: the arena starts gliding to the snow")
	await frames(30)
	check(game.bg2.visible and game.bg2.modulate.a > .2 and game.bg2.modulate.a < .95, "half way: both arenas show (old one at %.2f)" % game.bg2.modulate.a)
	await frames(100)
	check(game.view_k >= 1.0 and not game.bg2.visible, "the snow arena has taken over")
	check(game.map == "canyon", "only the picture changed: the fight keeps its arena")
	var seen := {"snow": true}
	for i in 8:
		game._morph(h, "" if i % 2 == 0 else D.MIMIC_FORMS[(i / 2) % 4])
		seen[game.view_map] = true
		await frames(5)
	check(seen.size() >= 5, "a long fight passes through many arenas: %s" % [seen.keys()])
	game._view_home()
	await frames(120)
	check(game.view_map == game.map and game.view_k >= 1.0, "beaten: back home to %s" % game.map)
	game.quit_to_menu()
	await frames(5)
