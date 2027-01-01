extends SceneTree
## 1.26: health bars, the sore part at 20 HP, falls by the blow, looks that never match, the multiplayer level,
## and player 2's playback and prediction (netplay.gd) on a made-up network.
##   godot --headless --path . --fixed-fps 60 -s tools/v126_test.gd

var Fighter
var NetPlay
var NetSync
var Codec
var Deimas
var Render
var game
var fails := 0

func ok(c: bool, what: String) -> void:
	print(("PASS " if c else "FAIL ") + what)
	if not c: fails += 1

func _initialize() -> void:
	# loaded here, not preloaded: they use the autoloads, which exist only now
	Fighter = load("res://scripts/fighter.gd")
	NetPlay = load("res://scripts/netplay.gd")
	NetSync = load("res://scripts/netsync.gd")
	Codec = load("res://scripts/netcodec.gd")
	Deimas = load("res://scripts/deimas.gd")
	Render = load("res://scripts/render.gd")
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_run()

func fr(n: int) -> void:
	for i in n: await process_frame

func fight(a: int, b: int) -> void:
	game.sel = [a, b]
	game.start_match()
	game.match_map = "snow"; game.map = "snow"
	game.boss_plan = {}
	game.loading = null
	game.ph = "fight"; game.pT = 5.0; game.msg = ""
	game.ai["passive"] = true
	game.drop_t = 99.0
	await fr(3)

func _run() -> void:
	await fr(10)
	game.ui.hide_all()
	await _bars()
	await _sore()
	await _falls()
	_looks()
	await _maximum()
	_level()
	_events()
	await _playback()
	print("V126 TEST " + ("OK" if fails == 0 else "FAILED (%d)" % fails))
	quit(0 if fails == 0 else 1)

func _bars() -> void:
	await fight(3, 4)
	var f = game.F[1]
	var b: Dictionary = game.bar_of(f)
	var calm: Color = Render.bar_colors(game, f, b)[0]
	f.hp -= 25
	var biggest := 0.0
	var before: float = b.hp
	var reddest := 0.0
	var darkest := 9.0
	var steps := []
	for i in 90:
		await fr(1)
		biggest = maxf(biggest, before - b.hp)
		before = b.hp
		reddest = maxf(reddest, b.red)
		var c: Color = Render.bar_colors(game, f, b)[0]
		darkest = minf(darkest, c.v)
		if steps.size() > 0: steps[0] = maxf(steps[0], absf(c.g - steps[1]))
		steps = [steps[0] if steps.size() > 0 else 0.0, c.g]
	ok(absf(b.hp - f.hp) < .1 and biggest < 8.0, "the bar glides: 25 HP lost, at most %.1f a frame" % biggest)
	ok(reddest > .6 and darkest < calm.v - .15, "a hit darkens it into red (red %.2f, brightness %.2f -> %.2f)" % [reddest, calm.v, darkest])
	ok(steps[0] < .2, "the colour never jumps (largest step %.2f)" % steps[0])
	await fr(60)
	ok(b.red < .05, "and it recovers")
	f.hp = 12.0
	await fr(90)
	ok(b.low > .95 and Render.bar_colors(game, f, b)[0].r > Render.bar_colors(game, f, b)[0].g * 2.5, "nearly empty: it stays red")

func _sore() -> void:
	await fight(3, 4)
	var f = game.F[0]
	f.hp = 21.0
	await fr(90)
	ok(f.sore_k < .05, "21 HP: no red part yet")
	f.hp = 20.0
	await fr(90)
	ok(f.sore_k > .9, "20 HP: the sorest part is red")
	f.sore = {"leg": 9.0, "head": 14.0}
	ok(f.sorest() == "head", "the part that took the most: head")
	f.hp = 60.0
	await fr(120)
	ok(f.sore_k < .05, "healed above 20: the red is gone")

func _strike(cmb: String, k: String, av: int, hp: float):
	await fight(3, 4)
	var a = game.F[0]
	var b = game.F[1]
	a.x = 380; b.x = 450; b.hp = hp
	a.atk = k; a.av = av; a.cmb = cmb; a.combo = 2 if cmb != "" else 0
	a.A = game.D.COMBOS[cmb].duplicate() if cmb != "" else game.D.ATK[k].duplicate()
	a.st = "atk"; a.t = a.A.a0; a.hit_done = false; a.last_b = game.clk; a.last_p = -9.0
	game.do_hit(a, b)
	return b

func _falls() -> void:
	var got := {}
	for c in [["launch", "p", 0, 5], ["ram", "p", 0, 7], ["whirl", "k", 0, 8], ["hammer", "p", 0, 9], ["", "k", 1, 6], ["", "k", 2, 8], ["", "p", 2, 5]]:
		var b = await _strike(c[0], c[1], c[2], 3.0)
		got[c[3]] = true
		var good: bool = b.st == "ko" and b.ko_style == c[3]
		game.ph = "fight"
		var was: float = b.koA
		var most := 0.0
		for i in 240:
			await fr(1)
			most = maxf(most, absf(b.koA - was))
			was = b.koA
			if b.ko_land and b.koV == 0.0: break
		ok(good and b.ko_land and absf(b.koA - 1.5) < .01 and b.spin_a == 0.0, "%s: fall %d, ends lying down (largest tilt %.2f a frame)" % [c[0] if c[0] != "" else c[1] + str(c[2]), c[3], most])
	ok(got.size() == 5, "five falls that depend on the blow")
	for c in ["launch", "ram", "whirl", "hammer"]:
		var b = await _strike(c, "p", 0, 90.0)
		var turned := 0.0
		for i in 80:
			await fr(1)
			turned = maxf(turned, absf(b.tumble_angle()))
		ok(turned > .9 and b.st != "hurt" and b.tumble_angle() == 0.0 and b.hp > 60, "%s without a knockout: the body tumbles (%.1f rad) and stands up" % [c, turned])
	# any other blow: random falls, the new "sits down" among them, never twice in a row
	var seen := {}
	var last := -1
	var twice := false
	var f = Fighter.new(1, 4)
	for i in 200:
		game._pick_fall(f, false)
		twice = twice or f.ko_style == last
		last = f.ko_style
		seen[last] = true
	ok(seen.size() == 6 and seen.has(10) and not twice, "other blows: %d falls at random, never the same twice in a row" % seen.size())

func _looks() -> void:
	var a = Fighter.new(0, 0)
	var b = Fighter.new(1, Deimas.ID)
	Fighter.dress([a, b])
	ok(not a.alt and not b.alt, "different fighters: their own costumes")
	b.sigil.form = 0
	Fighter.dress([a, b])
	ok(b.ch.key == a.ch.key and b.alt and not a.alt and b.ch.main != a.ch.main, "Deimas turned into the rival's fighter wears the second costume")
	b.sigil.form = -1
	Fighter.dress([a, b])
	ok(b.ch.key == "deimas" and not b.alt, "back in his own body and costume")
	# player 1 is Deimas and turns into player 2's fox: the fox keeps its own look
	a = Fighter.new(0, Deimas.ID); b = Fighter.new(1, 0)
	a.sigil.form = 0
	Fighter.dress([a, b])
	ok(a.alt and not b.alt, "the one who is really that fighter keeps the first costume")
	# a mirror match of two Deimas, one copies the other's form
	a = Fighter.new(0, Deimas.ID); b = Fighter.new(1, Deimas.ID)
	Fighter.dress([a, b])
	ok(not a.alt and b.alt, "mirror match: player 2 in the second costume")
	a.sigil.form = 17; b.sigil.form = 17
	Fighter.dress([a, b])
	ok(a.ch.key == b.ch.key and a.alt != b.alt, "both turned into the raven: still two different looks")
	# co-op: the second player turns into the first
	var F = [Fighter.new(0, 0), Fighter.new(1, game.D.BOSS_IDS[0]), Fighter.new(2, Deimas.ID)]
	F[2].sigil.form = 0
	Fighter.dress(F)
	ok(F[2].alt and not F[0].alt, "co-op: a copy of the partner is told apart too")

## Deimas against a boss: the MAXIMUM button and his powers want the same place.
func _maximum() -> void:
	await fight(Deimas.ID, 5)
	game.boss_fight = true
	game.max_cd = 0.0
	game.F[1] = Fighter.new(1, game.D.BOSS_IDS[1])
	await fr(20)
	ok(game.ui.max_btn.visible and game.ui.max_btn.position.y == 100.0, "MAXIMUM is under the clock")
	game.F[0].sigil.menu = 5.0
	await fr(30)
	ok(game.ui.max_btn.position.y >= Deimas.TOP + 84, "while the powers are open it stands below them")
	game.F[0].sigil.menu = 0.0
	await fr(30)
	ok(game.ui.max_btn.position.y == 100.0, "and goes back")

func _level() -> void:
	var net = root.get_node("Net")
	var save = root.get_node("Save")
	var foe0 = save.get_value("foe", "bot"); var diff0 = save.get_value("diff", 1); var mp0 = save.get_value("mp_level", "")
	game.set_opponent("bot", 1)
	net.role = "host"
	game.set_mp_level("ai")
	ok(game.brain_level() == "ai" and game.diff == 2 and game.brain.level == "ai" and net.host_ai.lvl == "ai", "host picks the AI for the room")
	game.set_mp_level("easy")
	ok(game.brain_level() == "easy" and game.diff == 0 and game.brain.level == "easy", "host picks the easy Bot")
	ok(str(save.get_value("foe", "")) == "bot" and int(save.get_value("diff", -1)) == 1, "the menu's own setting is untouched")
	net.role = "client"
	game.set_mp_level("ai")
	ok(game.brain_level() == "easy", "player 2 cannot change it")
	net.role = ""
	net.changed.emit()
	ok(game.brain_level() == "medium", "the room closed: the menu's opponent is back")
	save.set_value("foe", foe0); save.set_value("diff", diff0); save.set_value("mp_level", mp0)

## Sounds and numbers survive lost packets; bad sparks are refused.
func _events() -> void:
	var e = Codec.Enc.new()
	var d = Codec.Dec.new()
	var heard := []
	for i in 40:
		var pk: PackedByteArray = e.encode({v=i}, {sfx=[["s%d" % i, null, 0.0]], hap=[], parts=[], pops=[]}, {ts=i * 33.0, iq=i})
		if i % 5 in [1, 2]: continue   # lost
		var s = d.decode(bytes_to_var(pk), pk.size())
		for x in s.sfx: heard.append(x[0])
		if i % 5 == 4: e.ack = d.last   # not every ack comes back either
	var want := range(40).map(func(i): return "s%d" % i)
	ok(heard == want.slice(0, heard.size()) and heard.size() == 40, "40 %% of packets lost: all %d sounds heard once, in order" % heard.size())
	ok(d.ts == 39 * 33.0 and d.iq == 39, "the host's clock and the last used input arrive with the snapshot")
	ok(NetSync.good_part({k="spark", x=1.0, y=2.0, vx=0.0, vy=0.0, l=1.0, t=0.0, c=Color.RED}) and not NetSync.good_part({k="chunk", x=1.0, y=2.0, vx=0.0, vy=0.0, l=1.0, t=0.0, c=Color.RED}), "a spark without the fields its drawing needs is refused")

## A walking fighter, 30 snapshots a second, jitter and holes: on the screen it moves evenly.
func _playback() -> void:
	await fight(3, 4)
	game.F[0].x = 100.0
	var shots := []
	seed(5)
	var t := 0.0
	for i in 90:
		var s: Dictionary = NetSync.snapshot(game, true)
		s.F[0].x = 100.0 + i * 7.0; s.F[0].st = "walk"; s.F[0].vx = 210.0
		s["sfx"] = []; s["hap"] = []
		if randf() > .06: shots.append([i * 33.3 + 20.0 + randf() * 40.0 + (90.0 if i % 30 == 29 else 0.0), i, i * 33.3, s])
	for i in range(1, shots.size()): shots[i][0] = maxf(shots[i][0], shots[i - 1][0])
	var p = NetPlay.new()
	var last := -1.0
	var frozen := 0
	var back := 0
	var worst := 0.0
	var n := 0
	while t < 2900.0:
		t += 16.67
		while not shots.is_empty() and shots[0][0] <= t:
			var q = shots.pop_front()
			p.push(q[3], q[1], q[2], -1, q[0])
		if p.play(game, .01667, t) == null: continue
		var x: float = game.F[0].x
		if t > 500:
			n += 1
			if absf(x - last) < .05: frozen += 1
			if x < last - .5: back += 1
			worst = maxf(worst, absf(x - last))
		last = x
	ok(n > 100 and frozen <= 3 and back <= 1 and worst < 26.0, "uneven network: %d frames, %d frozen, %d backwards, largest step %.1f px (3.5 is even)" % [n, frozen, back, worst])
	# every arena travels: a snapshot refused here is a frozen picture for player 2
	var refused := []
	for id in game.D.MAP_IDS + ["ship", "circus", "hell"]:
		var s: Dictionary = NetSync.snapshot(game, true)
		s.map = id; s.match_map = id
		if not NetSync.apply(game, s): refused.append(id)
	ok(refused.is_empty(), "snapshots of every arena are accepted (refused: %s)" % [refused])
	# prediction repeats the host's own rules: the same second of input gives the same place
	await fight(3, 4)
	var f = game.F[0]
	f.x = 300.0; f.vx = 0.0; f.st = "idle"; f.atk = ""
	game.F[1].x = 850.0
	var start: Dictionary = NetSync.snapshot(game, true)
	var host: Array = []
	var np = NetPlay.new()
	for i in 60:
		var I = game._empty_input()
		I.r = i < 35; I.l = i >= 45; I.up = i == 20
		np.hist.append({q=i, dt=1.0 / 60, l=I.l, r=I.r, u=I.up, b=false, p=false, k=false, av=0})
		game.upd(f, game.F[1], I, 1.0 / 60)
		host = [f.x, f.y]
	var m: Dictionary = np._run(game, {iq=-1, q=0, f=start.F[0]}, f, game.F[1])
	ok(absf(m.x - host[0]) < 1.0 and absf(m.y - host[1]) < 1.0, "predicted a second ahead: x %.1f y %.1f, the host's x %.1f y %.1f" % [m.x, m.y, host[0], host[1]])
