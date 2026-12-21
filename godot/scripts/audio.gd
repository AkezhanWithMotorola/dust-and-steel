extends Node
## Procedural sound effects (no audio files), synthesised once at start-up.
## Every sound is positional: it is played by an AudioStreamPlayer2D placed where the action
## happens (a fighter, a projectile, the campfire, the lava). While a sound plays it keeps
## following its source, so on a phone or in headphones it glides smoothly across the stereo field.

const RATE := 22050
var _bank = {}
var _pool: Array[AudioStreamPlayer2D] = []
var _follow = {}          # player -> source (fighter object, Dictionary with x/y, or Vector2)
var _next = 0
var _loops = {}
## world position -> screen position; set by the game (camera aware)
var to_screen: Callable = func(p: Vector2) -> Vector2: return p

func _ready() -> void:
	for i in 14:
		_pool.append(_new_player())
	_job("ready", func(): return _mix([["tone", "sine", 660, 660, .45, .22], ["tone", "sine", 990, 990, .5, .16], ["tone", "triangle", 1320, 1320, .6, .1]]))
	_job("coin", func(): return _mix([["tone", "square", 990, 990, .05, .07], ["tone", "square", 1480, 1480, .12, .07]]))
	_job("rise", func(): return _mix([["tone", "sine", 220, 880, .9, .2], ["tone", "triangle", 440, 1760, .9, .08], ["noise", 3000, .6, .08]]))
	_job("whoosh", func(): return _mix([["noise", 1200, .35, .35], ["tone", "sine", 300, 120, .3, .12]]))
	_job("blk", func(): return _mix([["tone", "square", 700, 300, .06, .08]]))
	_job("up", func(): return _mix([["tone", "sine", 420, 980, .15, .15]]))
	_job("snap", func(): return _mix([["noise", 2400, .12, .4], ["tone", "triangle", 300, 90, .1, .2]]))
	_job("ult", func(): return _mix([["tone", "saw", 70, 420, .7, .12], ["noise", 500, .6, .15]]))
	_job("thud", func(): return _mix([["tone", "sine", 90, 35, .25, .45], ["noise", 300, .2, .3]]))
	_job("parry", func(): return _mix([["tone", "triangle", 1400, 600, .18, .2], ["noise", 5000, .12, .3]]))
	_job("p", func(): return _mix([["tone", "sine", 220, 40, .15, .32], ["noise", 1600, .1, .25]]))
	_job("k", func(): return _mix([["tone", "sine", 150, 40, .15, .5], ["noise", 900, .1, .4]]))
	_job("sword", func(): return _mix([["noise", 4200, .1, .3], ["tone", "triangle", 900, 500, .08, .12], ["tone", "sine", 150, 40, .15, .5], ["noise", 900, .1, .4]]))
	_job("ko", func(): return _mix([["tone", "sine", 150, 40, .5, .5], ["noise", 900, .1, .4]]))
	_job("s", func(): return _bank["k"])
	_job("w", func(): return _bank["k"])
	_job("step", func(): return _mix([["noise", 700, .05, .09], ["tone", "sine", 110, 60, .04, .06]]))
	_job("step_boss", func(): return _mix([["tone", "sine", 70, 30, .14, .3], ["noise", 260, .1, .18]]))
	_job("throw", func(): return _mix([["noise", 3000, .16, .22], ["tone", "triangle", 500, 1200, .1, .06]]))
	_job("clang", func(): return _mix([["tone", "triangle", 1800, 900, .12, .16], ["noise", 6000, .06, .25], ["tone", "sine", 180, 50, .1, .3]]))
	_job("boom", func(): return _mix([["noise", 180, .8, .7], ["tone", "sine", 80, 25, .7, .6], ["noise", 900, .3, .4]]))
	_job("roar", func(): return _mix([["tone", "saw", 90, 45, 1.0, .22], ["tone", "saw", 136, 70, .9, .14], ["noise", 400, .9, .3]]))
	_job("laugh", func(): return _mix([["tone", "saw", 160, 120, .12, .15], ["tone", "saw", 150, 110, .12, .15]]))
	_job("gull", func(): return _mix([["tone", "triangle", 1700, 1100, .18, .14], ["tone", "triangle", 1500, 900, .22, .1]]))
	_job("peep", func(): return _mix([["tone", "sine", 2600, 3200, .06, .12], ["tone", "sine", 2800, 3400, .07, .08]]))
	_job("splat", func(): return _mix([["noise", 1400, .12, .35], ["tone", "sine", 300, 120, .08, .15]]))
	_job("splash", func(): return _mix([["noise", 900, .9, .55], ["noise", 3500, .5, .25], ["tone", "sine", 140, 50, .4, .3]]))
	_job("horn", func(): return _mix([["tone", "saw", 110, 104, 1.4, .18], ["tone", "saw", 165, 156, 1.4, .1], ["tone", "sine", 55, 52, 1.4, .25]]))
	_job("wave", func(): return _mix([["noise", 500, 1.1, .4], ["noise", 2200, .7, .12]]))
	_job("flop", func(): return _mix([["noise", 2000, .06, .3], ["tone", "sine", 400, 180, .05, .18]]))
	_job("creak", func(): return _mix([["tone", "saw", 90, 70, .5, .07], ["tone", "saw", 93, 74, .5, .06]]))
	_job("laser", func(): return _mix([["tone", "square", 2200, 380, .16, .1], ["tone", "sine", 1800, 600, .14, .12]]))
	_job("chomp", func(): return _mix([["tone", "square", 520, 260, .04, .1], ["noise", 2600, .04, .25]]))
	_job("crank", func(): return _mix([["tone", "square", 1500, 1400, .02, .06], ["noise", 5000, .02, .15]]))
	_job("pop", func(): return _mix([["noise", 2200, .14, .5], ["tone", "sine", 600, 140, .1, .3], ["tone", "triangle", 1600, 2400, .2, .06]]))
	_job("whirr", func(): return _loop_tone(1200.0, 16.0, .08))
	_job("fire", func(): return _loop_noise(1800.0, .10, true))
	_job("lava", func(): return _loop_noise(140.0, .35, true))
	_build_now(["ready", "up", "blk", "coin"])

## Sound synthesis is real work: it is queued and done on the loading screen, a slice per frame.
## When the queue is empty the loading screen plays the "ready" chime.
var _jobs = []
var _jobs_total = 0

func _job(n: String, c: Callable) -> void:
	_jobs.append([n, c])
	_jobs_total += 1

func _build_now(names: Array) -> void:
	for j in _jobs.duplicate():
		if j[0] in names:
			_bank[j[0]] = j[1].call()
			_jobs.erase(j)

## Builds queued sounds for up to `budget_usec` microseconds.
func load_step(budget_usec := 7000) -> void:
	var t0 = Time.get_ticks_usec()
	while not _jobs.is_empty() and Time.get_ticks_usec() - t0 < budget_usec:
		var j = _jobs.pop_front()
		_bank[j[0]] = j[1].call()

func progress() -> float:
	return 1.0 - float(_jobs.size()) / max(1, _jobs_total)

func jobs_total() -> int:
	return _jobs_total

func is_loaded() -> bool:
	return _jobs.is_empty()

func _new_player() -> AudioStreamPlayer2D:
	var p = AudioStreamPlayer2D.new()
	p.max_distance = 4000.0
	p.attenuation = 0.6
	p.panning_strength = 1.0
	add_child(p)
	return p

func _src_pos(src) -> Vector2:
	if src == null:
		return Vector2(480, 300)
	if src is Vector2:
		return to_screen.call(src)
	if src is Dictionary:
		return to_screen.call(Vector2(src.x, src.y))
	return to_screen.call(Vector2(src.x, 468.0 + src.y - 100.0))

## Plays a one-shot sound at `src` (fighter, {x, y} or world Vector2) and follows it.
func play(kind: String, src = null, vol_db := 0.0) -> AudioStreamPlayer2D:
	if not _bank.has(kind):
		return null
	var p = _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stop()
	p.stream = _bank[kind]
	p.volume_db = vol_db
	p.position = _src_pos(src)
	if src != null and not (src is Vector2):
		_follow[p] = src
	else:
		_follow.erase(p)
	p.play()
	return p

func stop(p) -> void:
	if p != null:
		p.stop()
		_follow.erase(p)

## A persistent looping emitter (campfire, lava). Caller sets volume and position.
func ambient(name: String, kind: String) -> AudioStreamPlayer2D:
	if not _loops.has(name):
		var p = _new_player()
		p.stream = _bank[kind]
		p.volume_db = -80.0
		p.play()
		_loops[name] = p
	return _loops[name]

func set_ambient(name: String, kind: String, world_pos: Vector2, level: float) -> void:
	if not _bank.has(kind):
		return
	var p = ambient(name, kind)
	p.position = to_screen.call(world_pos)
	p.volume_db = linear_to_db(max(level, 0.0001))
	if not p.playing:
		p.play()

func _process(_dt: float) -> void:
	for p in _follow.keys():
		if not p.playing:
			_follow.erase(p)
			continue
		var target = _src_pos(_follow[p])
		p.position = p.position.lerp(target, 0.5)

func _exit_tree() -> void:
	for p in _pool:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	for p in _loops.values():
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	_follow.clear()
	_loops.clear()
	_bank.clear()
	_jobs.clear()

# ------------------------------------------------------------------ synthesis
func _to_wav(buf: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var n = buf.size()
	var data = PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(buf[i] * 0.8, -1.0, 1.0) * 32767.0))
	var w = AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = n
	return w

func _mix(parts: Array) -> AudioStreamWAV:
	var longest = 0.0
	for pt in parts:
		longest = max(longest, (pt[4] if pt[0] == "tone" else pt[2]) + .06)
	var buf = PackedFloat32Array()
	buf.resize(int(longest * RATE))
	buf.fill(0.0)
	for pt in parts:
		if pt[0] == "tone":
			_tone(buf, pt[1], pt[2], pt[3], pt[4], pt[5])
		else:
			_noise(buf, pt[1], pt[2], pt[3])
	return _to_wav(buf)

## Spinning-blade whistle: a tone with tremolo, seamless loop.
func _loop_tone(freq: float, trem: float, vol: float) -> AudioStreamWAV:
	var n = int(RATE * 0.5)
	var buf = PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t = float(i) / RATE
		buf[i] = sin(TAU * freq * t) * vol * (0.6 + 0.4 * sin(TAU * trem * t))
	return _to_wav(buf, true)

## Crackle (fire) or rumble (lava): filtered noise with random pops, seamless loop.
func _loop_noise(freq: float, vol: float, pops: bool) -> AudioStreamWAV:
	var n = RATE * 2
	var buf = PackedFloat32Array()
	buf.resize(n)
	var y1 = 0.0
	var k = clampf(TAU * freq / RATE, 0.0, 1.0)
	for i in n:
		y1 += (randf() * 2.0 - 1.0 - y1) * k
		buf[i] = y1 * vol * 3.0
	if pops:
		for j in 26:
			var at = randi() % (n - 900)
			var f0 = 200.0 + randf() * 900.0
			for i in 800:
				buf[at + i] += sin(TAU * f0 * i / RATE) * vol * 1.2 * (1.0 - i / 800.0)
	# fade the seam
	for i in 400:
		var a = i / 400.0
		buf[i] *= a
		buf[n - 1 - i] *= a
	return _to_wav(buf, true)

func _tone(buf: PackedFloat32Array, wave: String, f0: float, f1: float, dur: float, vol: float) -> void:
	var n: int = min(buf.size(), int((dur + .05) * RATE))
	var ph = 0.0
	for i in n:
		var t = float(i) / RATE
		var k: float = min(1.0, t / dur)
		var f = f0 * pow(f1 / f0, k)
		ph = fmod(ph + f / RATE, 1.0)
		var g = vol * pow(.001 / vol, min(1.0, t / (dur + .02)))
		var s = 0.0
		match wave:
			"sine": s = sin(ph * TAU)
			"square": s = 1.0 if ph < .5 else -1.0
			"triangle": s = 4.0 * absf(ph - .5) - 1.0
			_: s = 2.0 * ph - 1.0
		buf[i] += s * g

func _noise(buf: PackedFloat32Array, freq: float, dur: float, vol: float) -> void:
	var n: int = min(buf.size(), int((dur + .02) * RATE))
	var w0 = TAU * freq / RATE
	var alpha = sin(w0) / 2.0
	var a0 = 1.0 + alpha
	var b0 = alpha / a0
	var b2 = -alpha / a0
	var a1 = -2.0 * cos(w0) / a0
	var a2 = (1.0 - alpha) / a0
	var x1 = 0.0
	var x2 = 0.0
	var y1 = 0.0
	var y2 = 0.0
	for i in n:
		var t = float(i) / RATE
		var x = randf() * 2.0 - 1.0
		var y = b0 * x + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1; x1 = x; y2 = y1; y1 = y
		var g = vol * pow(.001 / vol, min(1.0, t / dur))
		buf[i] += y * g * 2.0
