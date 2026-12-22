extends SceneTree
## 1.26: the bot's spacing model (spacing.gd) and the sound stage (native/, audio.gd).
##   godot --headless --path . --fixed-fps 60 -s tools/space_test.gd

var fails := 0
func ok(c: bool, what: String) -> void:
	print(("PASS " if c else "FAIL ") + what)
	if not c: fails += 1

func _initialize() -> void:
	_run()

func _run() -> void:
	await process_frame
	_model()
	await _thinking()
	await _sound()
	print("SPACE TEST " + ("OK" if fails == 0 else "FAILED (%d)" % fails))
	quit(0 if fails == 0 else 1)

func _model() -> void:
	var Sp = load("res://scripts/spacing.gd")
	ok(Sp.ready(), "the trained weights load")
	var worst_g := 0.0
	var worst_o := 0.0
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tools/fixtures/spacing_cases.json"))
	for c in cases:
		# the recorded row -> what the bot saw
		var mf: int = 2 + 9 * int(c.me)
		var of: int = 2 + 9 * (1 - int(c.me))
		var looks := []
		for r in c.rows:
			var fly := []
			for k in 3:
				if int(r[21 + 2 * k]) == 1 - int(c.me): fly.append(float(r[20 + 2 * k]))
			looks.append({o=PackedFloat32Array(r.slice(of, of + 9)), fly=fly})
		var x: float = c.rows[0][mf]
		var g: PackedFloat32Array = Sp.grid(x, 1.0 if c.rows[0][of] >= x else -1.0, 50.0, 910.0, looks)
		for i in g.size(): worst_g = maxf(worst_g, absf(g[i] - c.grid[i]))
		var out: PackedFloat32Array = Sp.run(PackedFloat32Array(c.grid))
		for i in out.size(): worst_o = maxf(worst_o, absf(out[i] - c.out[i]))
	ok(worst_g < .01, "the game draws the same picture as the trainer (%d cases, worst %.4f)" % [cases.size(), worst_g])
	ok(worst_o < .01, "and gets the same answer (worst %.4f)" % worst_o)

## A swing in the game: the place in front of it is dangerous, the place behind the bot is not.
func _thinking() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 10: await process_frame
	game.sel = [3, 4]; game.match_map = "steppe"; game.start_match(); game.loading = null; game.boss_plan = {}
	game.ph = "fight"; game.pT = 5.0; game.drop_t = 99.0
	var a = game.F[0]; var b = game.F[1]
	var Sp = load("res://scripts/spacing.gd")
	var here := []
	for thread in [false, true]:
		var s = Sp.new()
		a.x = 400.0; b.x = 475.0; a.face = 1.0
		a.atk = "p"; a.A = game.D.ATK.p.duplicate(); a.st = "atk"; a.t = 0.0
		for i in 40:
			a.t = minf(i * .001, .06)
			s.tick(b, a, 50.0, 910.0, [], 1.0 / 60, not thread)
			OS.delay_msec(2)
		ok(s.age < .3, "an answer arrives (%s)" % ("on another core" if thread else "a piece per frame"))
		here.append(s.at(0.0).x)
		ok(s.at(0.0).x > .5 and s.at(-150.0).x < s.at(0.0).x * .5, "a jab is coming: danger %.2f here, %.2f five steps back" % [s.at(0.0).x, s.at(-150.0).x])
	a.atk = ""; a.st = "idle"
	game.queue_free()
	await process_frame

func _db(a: PackedVector2Array, ear: int) -> float:
	var e := 1e-12
	for v in a: e += v[ear] * v[ear]
	return 10.0 * log(e / a.size()) / log(10.0)

func _sound() -> void:
	var sfx = root.get_node("Sfx")
	ok(ClassDB.class_exists("AmplitudeSpace") and sfx.space != null, "the C++ library is loaded and in use")
	if sfx.space == null: return
	var sp = ClassDB.instantiate("AmplitudeSpace")
	ok(not sp.load_sphere(PackedByteArray([1, 2, 3])), "a broken head file is refused")
	ok(sp.load_sphere(FileAccess.get_file_as_bytes("res://audio/head.amir")), "the head file loads")
	sp.set_room(.3, .5, 0.0)
	var rate := AudioServer.get_mix_rate()
	var pcm := PackedByteArray()
	pcm.resize(int(22050 * .3) * 2)
	seed(3)
	for i in pcm.size() / 2: pcm.encode_s16(i * 2, int(randf_range(-6000, 6000)))
	var n: int = sp.add_sound(pcm, 22050, false)
	var side := {}
	for az in [-68.0, 0.0, 68.0]:
		sp.play(n, az, .8)
		var a: PackedVector2Array = sp.render(int(rate * .3))
		# which ear hears it first: the shift that fits best
		var best := 0
		var most := -1.0
		for lag in range(-50, 51):
			var c := 0.0
			for i in range(2000, 5000): c += a[i].x * a[i + lag].y
			if c > most: most = c; best = lag
		side[az] = [_db(a, 0) - _db(a, 1), best / rate * 1000.0, (_db(a, 0) + _db(a, 1)) / 2]
		sp.render(4096)
	ok(side[-68.0][0] > 6 and side[68.0][0] < -6 and absf(side[0.0][0]) < 2.5, "louder on its own side: %.1f / %.1f / %.1f dB" % [side[-68.0][0], side[0.0][0], side[68.0][0]])
	ok(side[-68.0][1] > .3 and side[68.0][1] < -.3 and absf(side[0.0][1]) < .12, "and earlier: %.2f / %.2f / %.2f ms" % [side[-68.0][1], side[0.0][1], side[68.0][1]])
	# a fighter runs across the screen: no clicks (a steady tone stays smooth)
	var tone := PackedByteArray()
	tone.resize(22050 * 2)
	for i in 22050: tone.encode_s16(i * 2, int(sin(TAU * 220.0 * i / 22050.0) * 12000))
	var t: int = sp.add_sound(tone, 22050, true)
	var id: int = sp.play(t, -68.0, .5)
	sp.render(4096)
	var jump := 0.0
	var last := Vector2.ZERO
	for i in 60:
		sp.place(id, -68.0 + i * 2.3, .5)
		var a: PackedVector2Array = sp.render(int(rate / 60))
		for v in a:
			if last != Vector2.ZERO: jump = maxf(jump, maxf(absf(v.x - last.x), absf(v.y - last.y)))
			last = v
	ok(jump < .035, "it glides across without clicks (largest step %.3f)" % jump)
	sp.stop(id)
	sp.render(512)
	ok(not sp.is_playing(id), "a loop stops when asked")
	# the whole pool at full volume
	for i in 24: sp.play(n, randf_range(-68, 68), 1.0)
	var peak := 0.0
	var t0 := Time.get_ticks_usec()
	var loud: PackedVector2Array = sp.render(int(rate * .25))
	var us := (Time.get_ticks_usec() - t0) / 250.0
	for v in loud: peak = maxf(peak, maxf(absf(v.x), absf(v.y)))
	ok(peak <= .96 and peak > .3, "24 sounds at once do not crackle (peak %.2f)" % peak)
	ok(us < 200.0, "one second of sound takes %.1f ms of one core" % us)
	sp.set_room(.86, .25, .3)
	sp.render(int(rate))
	sp.play(n, 0.0, .8)
	sp.render(int(rate * .35))
	var cave := _db(sp.render(int(rate * .3)), 0)
	sp.set_room(.3, .85, .04)
	sp.render(int(rate * 3))
	sp.play(n, 0.0, .8)
	sp.render(int(rate * .35))
	var field := _db(sp.render(int(rate * .3)), 0)
	ok(cave > field + 12, "the grotto echoes, the steppe does not (%.0f dB / %.0f dB after the sound)" % [cave, field])
	sp.set_headphones(false)
	sp.play(n, 68.0, .8)
	var plain: PackedVector2Array = sp.render(int(rate * .2))
	ok(_db(plain, 1) - _db(plain, 0) > 10, "3D sound off: plain left-right")
	# through the game's own module (its game is gone: positions are given on the screen)
	sfx.to_screen = func(p: Vector2) -> Vector2: return p
	while not sfx.is_loaded(): sfx.load_step(50000)
	var h = sfx.play("k", {x=100.0, y=400.0})
	ok(h is int and h > 0 and sfx._speaker.playing, "the game's sounds go through it")
	sfx.set_ambient("fire", "fire", Vector2(700, 460), .5)
	sfx.set_ambient("fire", "fire", Vector2(700, 460), 0.0)
	ok(not sfx._loops.has("fire"), "a campfire that is out takes no voice")
	for i in 40: await process_frame
	ok(sfx._follow.size() <= 1, "finished sounds are forgotten")
