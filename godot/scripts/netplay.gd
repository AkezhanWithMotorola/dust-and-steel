extends RefCounted
## Player 2's side of a multiplayer fight: turns the host's snapshots, which arrive unevenly, into smooth motion.
##
## - Playback: snapshots carry the host's clock. They are shown a moment later (one snapshot gap plus the jitter
##   of this network, 18..160 ms) and everything that moves is blended between two of them. When the next one is
##   late, fighters keep going at their speed for up to 120 ms instead of freezing.
## - Prediction: my own fighter does not wait for the network. Walking, jumps, blocks and the first strike start
##   at once: the newest snapshot says where it was, and the inputs the host had not seen yet are played over it.
##   When the host disagrees the difference melts away within a few frames. Damage is always the host's.

const NetSync := preload("res://scripts/netsync.gd")
const D := preload("res://scripts/data.gd")
const Sea := preload("res://scripts/sea.gd")

const DELAY_MIN := 18.0
const DELAY_MAX := 160.0
const EXTRA := 120.0          # ms a fighter keeps moving when the next snapshot is late
const SNAP := 150.0           # px: a correction larger than this is shown at once (thrown, teleported)
const FREE := ["idle", "walk", "block", "atk"]   # states my fighter can be in while I steer it
## Numbers blended between two snapshots; everything else changes when its snapshot is shown.
const F_KEYS := ["x", "y", "koA", "spin_a", "chute", "lag", "grab_k", "grab_up", "stride_weight"]
const F_TIME := ["t", "anim"]
const LIST_KEYS := ["x", "y", "rot", "r", "t", "h", "w", "a", "k"]
const G_TIME := ["clk", "pT", "msg_t", "day_p"]
const LISTS := ["proj", "drops", "props", "calls", "waves", "shells", "strikes", "spikes", "shock"]
const BOT_LISTS := ["boxes", "turrets", "golems"]
const SEA_KEYS := ["tilt", "heave", "drift", "wave_k", "voyage_t"]
const SEA_LISTS := ["gulls", "eggs", "chicks", "fish"]
const CUTS := ["cut", "grab", "fin"]

var buf: Array = []           # [{ts, at, q, iq, s, ev}] oldest first; buf[0] is the one on the screen
var shown := -1               # q of the snapshot applied last
var off := INF                # host clock -> this clock: the smallest delay seen
var delay := 50.0             # ms between a snapshot's arrival at its earliest and its place on the screen
var gap := 33.0               # ms between the host's snapshots
var _late: Array = []         # how much later than the earliest the last packets came
var _was := 0.0
# my fighter
var hist: Array = []          # my inputs the host may not have seen: [{q, dt, l, r, u, b, p, k, av}]
var base = null               # the newest snapshot my fighter was free in: {iq, f}
var err := Vector2.ZERO       # what is left of the last correction
var pos = null                # Vector2: where my fighter is drawn
var steering := false         # my fighter is being predicted right now
var pose := {}
var keep := {}
var stats := {frames=0, late=0, fix=0.0}

func reset() -> void:
	buf = []; shown = -1; off = INF; delay = 50.0; gap = 33.0; _late = []; _was = 0.0
	hist = []; base = null; err = Vector2.ZERO; pos = null; steering = false; pose = {}; keep = {}
	strike = {}
	stats = {frames=0, late=0, fix=0.0}

static func ms() -> float:
	return Time.get_ticks_usec() / 1000.0

# ---------------------------------------------------------------- arrival
## A rebuilt snapshot has come. ts: the host's clock when it was taken (-1 from a host older than 1.26).
func push(s: Dictionary, q: int, ts: float, iq: int, now := ms()) -> void:
	if ts < 0: ts = now
	if not buf.is_empty() and ts <= buf[-1].ts: ts = buf[-1].ts + .1
	if not buf.is_empty():
		gap = lerpf(gap, clampf(ts - buf[-1].ts, 5.0, 100.0), .1)
	var d := now - ts
	if off == INF or absf(d - off) > 4000.0: off = d
	off = minf(off + .02, d)   # creeps up, so it follows a slow drift between the two clocks
	_late.append(d - off)
	if _late.size() > 60: _late.pop_front()
	buf.append({ts=ts, q=q, iq=iq, s=s, ev={sfx=s.get("sfx", []), hap=s.get("hap", []), parts=s.get("sp", []), pops=s.get("pp", [])}})
	if buf.size() > 60: buf.pop_front()

## How much the network makes packets wait, without the rarest spikes.
func jitter() -> float:
	if _late.is_empty(): return 0.0
	var a := _late.duplicate()
	a.sort()
	return a[int((a.size() - 1) * .9)]

# ---------------------------------------------------------------- playback
## Brings the game to the moment that belongs on the screen. Returns the events (sounds, vibrations, sparks,
## numbers) of the snapshots passed on the way, or null when nothing has arrived yet.
func play(g, rdt: float, now := ms()):
	if buf.is_empty(): return null
	var want := clampf(gap + jitter() + 2.0, DELAY_MIN, DELAY_MAX)
	# a longer delay is taken quickly (the picture is about to stall), a shorter one slowly (nobody notices)
	delay = move_toward(delay, want, (120.0 if want > delay else 15.0) * rdt)
	var at := maxf(now - off - delay, _was)
	_was = at
	var ev := {sfx=[], hap=[], parts=[], pops=[]}
	var i := 0
	while i + 1 < buf.size() and buf[i + 1].ts <= at: i += 1
	for j in range(0, i + 1):
		if buf[j].q <= shown: continue
		for k in ev: ev[k].append_array(buf[j].ev[k])
	buf = buf.slice(i)
	var a: Dictionary = buf[0]
	var fresh: bool = a.q > shown
	if fresh:
		_save(g)
		if not NetSync.apply(g, a.s):
			buf.pop_front()
			return null
		_load(g)
		shown = a.q
	stats.frames += 1
	if buf.size() > 1:
		var b: Dictionary = buf[1]
		tween(g, a.s, b.s, clampf((at - a.ts) / maxf(.1, b.ts - a.ts), 0.0, 1.0))
	else:
		var over := clampf(at - a.ts, 0.0, EXTRA) / 1000.0
		if at - a.ts > gap: stats.late += 1
		coast(g, a.s, over)
	return ev

static func _num(a, b, k: float, far := 1e9):
	if not (a is float or a is int) or not (b is float or b is int): return null
	if absf(float(b) - float(a)) > far: return null
	return lerpf(float(a), float(b), k)

static func _lists(to: Array, a: Array, b: Array, k: float) -> void:
	if a.size() != b.size() or to.size() != a.size(): return   # something came or went: shown with its snapshot
	for i in a.size():
		var p = a[i]
		var q = b[i]
		if not p is Dictionary or not q is Dictionary or not to[i] is Dictionary: continue
		if p.get("type") != q.get("type") or p.get("st") != q.get("st"): continue
		for key in LIST_KEYS:
			if not p.has(key) or not q.has(key): continue
			if key == "t" and q.t is float and p.t is float and q.t < p.t: continue
			var v = _num(p[key], q[key], k, 160.0)
			if v != null and to[i].get(key) is float: to[i][key] = v

## Everything that moves, k of the way from snapshot a to snapshot b.
static func tween(g, a: Dictionary, b: Dictionary, k: float) -> void:
	if a.F.size() == b.F.size():
		for i in a.F.size():
			var p: Dictionary = a.F[i]
			var q: Dictionary = b.F[i]
			var f = g.F[i]
			if absf(float(q.x) - float(p.x)) > SNAP: continue
			for key in F_KEYS:
				var v = _num(p.get(key), q.get(key), k)
				if v != null: f.set(key, v)
			for key in F_TIME:
				var v = _num(p.get(key), q.get(key), k)
				if v != null and p.st == q.st and float(q[key]) >= float(p[key]): f.set(key, v)
			if p.get("pose") is Dictionary and q.get("pose") is Dictionary:
				for key in D.POSE_KEYS:
					var v = _num(p.pose.get(key), q.pose.get(key), k)
					if v != null: f.pose[key] = v
	for key in LISTS:
		if a.get(key) is Array and b.get(key) is Array: _lists(g.get(key), a[key], b[key], k)
	for key in SEA_LISTS:
		if a.bots.get(key) is Array and b.bots.get(key) is Array: _lists(g.sea.get(key), a.bots[key], b.bots[key], k)
	for key in BOT_LISTS:
		if a.bots.get(key) is Array and b.bots.get(key) is Array: _lists(g.get(key), a.bots[key], b.bots[key], k)
	for key in SEA_KEYS:
		if a.sea.get(key) is float and b.sea.get(key) is float: g.sea.set(key, _num(a.sea[key], b.sea[key], k))
	for key in G_TIME:
		if a.get(key) is float and b.get(key) is float and b[key] >= a[key]: g.set(key, lerpf(a[key], b[key], k))
	for key in CUTS:   # the clock of a cutscene
		if a.get(key) is Dictionary and b.get(key) is Dictionary and g.get(key) is Dictionary:
			if a[key].get("stage") == b[key].get("stage") and a[key].get("ph") == b[key].get("ph"):
				var p = a[key].get("t")
				var q = b[key].get("t")
				if p is float and q is float and q >= p: g.get(key)["t"] = lerpf(p, q, k)

## The next snapshot is late: fighters go on at their speed for a moment.
static func coast(g, a: Dictionary, over: float) -> void:
	if float(a.get("hitstop", 0.0)) > 0: return
	for i in a.F.size():
		var p: Dictionary = a.F[i]
		if p.st in ["ko", "grab", "grabbed", "ult", "fin", "fin_d"] or p.get("overboard", false): continue
		var f = g.F[i]
		var x := float(p.x) + float(p.vx) * over
		f.x = clampf(x, minf(50.0, float(p.x)), maxf(910.0, float(p.x)))
		if float(p.y) < 0: f.y = minf(0.0, float(p.y) + float(p.vy) * over + 950.0 * over * over)
		if p.t is float: f.t = p.t + over
		if p.anim is float: f.anim = p.anim + over

# ---------------------------------------------------------------- my fighter
## The steps and the trail of my fighter are worked out here, not taken from the snapshot.
const MINE := ["stride", "stride_x", "stride_weight", "trail"]
func _save(g) -> void:
	keep = {}
	if steering and g.F.size() > g.me() and g.F[g.me()] != null:
		for k in MINE: keep[k] = g.F[g.me()].get(k)

func _load(g) -> void:
	for k in keep: g.F[g.me()].set(k, keep[k])

static func _open(g_ph, s: Dictionary) -> bool:
	return g_ph == "fight" and s.get("cut") == null and s.get("grab") == null and s.get("fin") == null \
		and s.get("clash") == null and s.get("loading") == null and int(s.get("stopper", -1)) < 0

static func _free(fs: Dictionary) -> bool:
	return fs.st in FREE and float(fs.hp) > 0 and float(fs.get("roots_t", 0.0)) <= 0 and float(fs.get("dazed_t", 0.0)) <= 0 \
		and not fs.get("overboard", false) and not fs.get("hidden", false) and fs.get("atk", "") in ["", "p", "k", "w"]

## This frame's input, remembered until the host has seen it.
func input(q: int, dt: float, held: Dictionary, was: Dictionary, av: int) -> void:
	var e := func(a: String) -> bool: return held.get(a, false) and not was.get(a, false)
	hist.append({q=q, dt=dt, l=held.get("left", false), r=held.get("right", false), u=e.call("jump"),
		b=held.get("block", false), p=e.call("punch"), k=e.call("kick"), av=av})
	if hist.size() > 90: hist.pop_front()

## Draws my fighter where my inputs have already taken it. Call after play().
func steer(g, rdt: float) -> void:
	var i: int = g.me()
	if buf.is_empty() or g.F.size() <= i: return
	var f = g.F[i]
	var foe = g.foe(f)
	var newest: Dictionary = buf[-1]
	var seen: Dictionary = buf[0].s
	var old = base
	if _open(newest.s.ph, newest.s) and newest.iq >= 0 and _free(newest.s.F[i]):
		if base == null or base.iq <= newest.iq: base = {iq=newest.iq, q=newest.q, f=newest.s.F[i]}
	var on: bool = base != null and _open(seen.ph, seen) and _free(seen.F[i])
	var from := Vector2(f.x, f.y)
	var to := from
	var m := {}
	if on:
		m = _run(g, base, f, foe)
		to = Vector2(m.x, m.y)
		if steering and old != null and old.q != base.q:
			var before := _run(g, old, f, foe)
			err += Vector2(before.x, before.y) - to
			stats.fix = maxf(stats.fix, absf(before.x - m.x))
	if on != steering and pos != null:
		err = pos - to
	if err.length() > SNAP: err = Vector2.ZERO
	err *= exp(-11.0 * rdt)
	if err.length() < .3: err = Vector2.ZERO
	steering = on
	pos = to + err
	f.x = pos.x
	f.y = minf(0.0, pos.y) if to.y <= 0 else pos.y
	if on:
		f.vx = m.vx; f.vy = m.vy; f.face = m.face
		_no_rewind(m)
		f.st = m.st; f.t = m.t; f.atk = m.atk
		if m.atk != "":
			if m.get("A") != null: f.A = m.A
			f.av = m.av; f.combo = m.combo; f.cmb = m.cmb
		if f.advance_stride(rdt) and f.st == "walk":
			Sfx.play("step", f, -4.0)
	# the pose follows my own moves with the same smoothing the host uses
	var tg: Dictionary = f.target(false) if on else f.pose
	if pose.is_empty(): pose = f.pose.duplicate()
	var k := 1.0 - exp(-rdt * (65.0 if (on and f.atk != "") else 40.0))
	for key in D.POSE_KEYS:
		pose[key] += (tg[key] - pose[key]) * k
		f.pose[key] = pose[key]
	# inputs older than anything still needed
	if base != null:
		while hist.size() > 1 and hist[0].q <= base.iq: hist.pop_front()

## The host stops for a moment on every hit, so my strike runs ahead of it. A strike on the screen never goes back
## and never starts twice: it waits for the host, and one that has ended stays ended.
var strike := {}     # the strike on the screen: {atk, combo, t, end}
func _no_rewind(m: Dictionary) -> void:
	var now := ms()
	if m.atk == "":
		if strike.get("end", 0.0) == 0.0: strike["end"] = now
		return
	var same: bool = strike.get("atk", "") == m.atk and strike.get("combo", 0) == m.combo and m.t < strike.t and strike.t - m.t < .25
	if same and m.t > .04:
		if strike.end == 0.0:
			m.t = strike.t
		elif now - strike.end < 300.0:
			m.atk = ""; m.st = "idle"; m.t = (now - strike.end) / 1000.0
		return
	strike = {atk=m.atk, combo=m.combo, t=m.t, end=0.0}

## My fighter from a snapshot on, through every input the host had not used in it. The same rules as
## game.gd upd(): walking, jumping, blocking, the first punch or kick.
func _run(g, from: Dictionary, f, foe) -> Dictionary:
	var s: Dictionary = from.f
	var m := {x=float(s.x), y=float(s.y), vx=float(s.vx), vy=float(s.vy), face=float(s.face), st=s.st, t=float(s.t),
		atk=s.get("atk", ""), A=(s.A if s.get("atk", "") != "" and s.get("A") is Dictionary else null), av=int(s.get("av", 0)),
		combo=int(s.get("combo", 0)), cmb=str(s.get("cmb", ""))}
	var spd: float = (1.6 if f.boots > 0 else 1.0) * f.ch.spd * (.45 if f.slow_t > 0 else 1.0)
	for h in hist:
		if h.q <= from.iq or h.dt <= 0: continue
		_move(m, h, f, foe, spd)
	var ship: bool = g.map == "ship"
	m.x = clampf(m.x, Sea.DECK_L + 14 if ship else 50.0, Sea.DECK_R - 14 if ship else 910.0)
	# never through the opponent
	if foe != null and foe.st != "ko" and not foe.hidden and absf(foe.y - m.y) < 70:
		var room: float = 23.0 * (g._size(f) + g._size(foe))
		var dx: float = m.x - foe.x
		if absf(dx) < room and (float(s.x) - foe.x) * dx > 0: m.x = foe.x + signf(dx) * room
	return m

static func _move(m: Dictionary, h: Dictionary, f, foe, spd: float) -> void:
	var dt: float = h.dt
	var gr: bool = m.y >= 0
	m.t += dt
	if m.atk != "":
		if gr: m.vx *= exp(-14.0 * dt)
		# the end of a strike; a follow-up is the host's call, so its pose waits for the snapshot
		if m.A == null or m.t >= float(m.A.d):
			if (h.p or h.k) and not m.get("new", false): m.t = float(m.A.d) if m.A != null else m.t
			else: m.atk = ""; m.st = "idle"; m.t = 0.0
	else:
		m.face = 1.0 if foe == null or foe.x > m.x else -1.0
		if h.b and gr:
			if m.st != "block": m.st = "block"; m.t = 0.0
			m.vx = 0.0
		else:
			var mv := (1.0 if h.r else 0.0) - (1.0 if h.l else 0.0)
			if gr:
				var tv: float = mv * (240.0 if mv == m.face else 190.0) * spd
				m.vx = move_toward(m.vx, tv, (5800.0 if (mv == 0 or m.vx * tv < 0) else 3900.0) * dt * spd)
				var ns := "walk" if mv != 0 or absf(m.vx) > 10 else "idle"
				if m.st != ns: m.st = ns; m.t = 0.0
				if h.u:
					m.vx = tv
					m.vy = -660.0 * (1.12 if f.boots > 0 else 1.0) * f.ch.jmp
			if (h.k or h.p) and f.thr == null and not (h.p and h.b):
				m.atk = "k" if h.k else ("w" if f.wp != null else "p")
				m.A = D.WP[f.wp.type] if m.atk == "w" else D.ATK[m.atk]
				var asp: float = f.ch.get("aspd", 1.0)
				if asp != 1.0:
					m.A = m.A.duplicate()
					m.A.d /= asp; m.A.a0 /= asp; m.A.a1 /= asp
				m.st = "atk"; m.t = 0.0; m.av = h.av; m.combo = 0; m.cmb = ""; m["new"] = true
				if gr: m.vx *= .2
	m.vy += 1900.0 * dt
	m.y += m.vy * dt
	if m.y >= 0: m.y = 0.0; m.vy = 0.0
	m.x += m.vx * dt
