extends RefCounted
## Every fighter's own Special (one per fighter, no two alike), Aquarius's water form, and the clash tap duel.
## A Special costs the full energy bar. While it runs the fighter is in state "spec" with `spk` naming it;
## `step` moves it frame by frame. Effects that outlive the fighter's move (ground waves, steam, a lightning
## call, slashes) live in `g.spfx` and are stepped by `fx_step`. Projectiles go through the game's own `proj`.

const D := preload("res://scripts/data.gd")
const NN := preload("res://scripts/nn.gd")
const GY := D.GY
const W := D.W

## How long each Special keeps its fighter busy (s).
const DUR := {flame=.62, howl=.8, dive=1.2, quake=.75, ball=.5, stance=1.0, boomer=.55, blink=.75, steam=.6,
	iaido=.85, claws=.8, sweep=.55, bolt=.6, charge=.85, roll=.9, flock=.6, water=4.2, backstab=1.15}
const STANCE_T := .85      # Guard: the window in which a hit is turned into a counter
const WATER := {dur=4.0, spd=300.0, reform=.7, dm=3.0}
const CLASH := {intro=.7, dur=3.0, outro=.9, dm=15.0, cd=12.0}
const WATER_NET := "res://ai/water.json"
const DEATH := ["shatter", "crows", "eject", "molt", "deflate", "sink", "plunge"]
const WATER_IN := 12
const WATER_ACTS := [-1.0, 0.0, 1.0]   # flow left, stay, flow right

static var _wnet = null   # Aquarius's trained dodge network (shared by every water form)
static var water_eps := -1.0   # exploration override for training / evaluation (-1 = the game's own)

# ---------------------------------------------------------------- start
## The kind of Special a fighter has ("" = the plain dash strike).
static func kind(f) -> String:
	return D.SPEC.get(f.ch.key, {}).get("k", "") if not f.boss else ""

static func range_ok(f, d: float) -> bool:
	var s: Dictionary = D.SPEC.get(f.ch.key, {})
	return d >= s.get("rmin", 0.0) and d <= s.get("rmax", 215.0)

## Starts f's Special. Returns false when it has none of its own (the caller then does the dash strike).
static func start(g, f, o) -> bool:
	var k := kind(f)
	if k == "echo":
		g.cast_echo(f, o)
		return true
	if k == "" or k == "turret" or k == "golems":
		return false
	f.en = 0.0
	f.atk = ""
	g.set_st(f, "spec")
	f.spk = k
	f.spx = {hit=[], n=0}
	f.face = 1.0 if o.x > f.x else -1.0
	g.callout(f, Lang.t("spn_" + k), f.ch.acc)
	if f == g.F[0]: Haptics.play("hit")
	match k:
		"dive":
			f.vy = -980.0 * f.ch.jmp
			f.vx = f.face * 120.0
			g.sfx("whoosh", f)
		"ball", "flock", "boomer":
			g.sfx("throw", f)
		"stance":
			g.sfx("blk", f)
		"blink":
			g.sfx("whoosh", f, -2.0)
			g._smoke(f.x, GY + f.y - 90, 8)
		"steam":
			g.sfx("whirr", f, -4.0)
		"bolt":
			g.sfx("laser", f, -6.0)
		"water":
			f.spx = {hit=[], n=0, hp0=f.hp, dir=f.face, cd=0.0, mem=[], tw=0.0}
			g.sfx("splash", f)
			for i in 14:
				g.parts.append({x=f.x + (randf() - .5) * 40, y=GY - 40 - randf() * 120, vx=(randf() - .5) * 260, vy=-60 - randf() * 120, l=.6, t=0.0, c=Color(.55, .85, 1, .85), k="spark"})
	return true

# ---------------------------------------------------------------- per frame
static func step(g, f, o, dt: float) -> void:
	var t: float = f.t
	var dir: float = f.face
	var gr: bool = f.y >= 0
	match f.spk:
		"flame":   # Fox: a burning dash that sets the enemy alight
			if t > .1 and t < .42:
				f.vx = dir * 640.0
				if randf() < dt * 50:
					g.parts.append({x=f.x - dir * 20, y=GY + f.y - 30 - randf() * 80, vx=-dir * 80, vy=-60 - randf() * 80, l=.45, t=0.0, c=Color(1, .45 + randf() * .4, .1), k="spark"})
				for v in _near(g, f, 0, 86):
					if hit(g, f, v, 10.0, dir, 420.0, -260.0, .6, Color("#ff7b22")):
						v.burn_t = 2.0
						g.sfx("fire", v, -4.0)
			elif gr:
				f.vx *= exp(-12 * dt)
		"howl":    # Wolf: a howl that stuns whoever is in front
			f.vx = 0.0
			if t >= .28 and not f.spx.get("done", false):
				f.spx.done = true
				g.spfx.append({k="howl", x=f.x + dir * 40, y=GY + f.y - 150, t=0.0, l=.7, dir=dir, c=f.ch.acc})
				g.sfx("roar", f)
				g.shake = max(g.shake, 6.0)
				for v in _near(g, f, -30, 270):
					if v.y > -160 and hit(g, f, v, 5.0, dir, 140.0, 0.0, 1.15, f.ch.acc):
						v.dazed_t = 1.15
		"dive":    # Crane: up high, then a diving kick at the enemy
			if f.vy < 0 and not f.spx.get("down", false):
				f.vx = move_toward(f.vx, dir * 60.0, 900 * dt)
			else:
				if not f.spx.get("down", false):
					f.spx.down = true
					var tx: float = o.x - f.x
					var fall: float = maxf(.15, -f.y / 980.0)   # time to the ground at the dive's speed
					f.vx = clampf(tx / fall, -900, 900)
					f.face = 1.0 if tx >= 0 else -1.0
					g.sfx("whoosh", f)
				f.vy = 980.0
				if randf() < dt * 40:
					g.parts.append({x=f.x, y=GY + f.y - 40, vx=-f.vx * .2, vy=-140.0, l=.3, t=0.0, c=Color(1, 1, 1, .7), k="spark"})
				for v in _near(g, f, -40, 80):
					if absf(v.y - f.y) < 140:
						hit(g, f, v, 14.0, f.face, 420.0, -320.0, .7, Color("#ffcf3a"))
			if gr and f.spx.get("down", false):
				g.puff(f.x, 8)
				_end(g, f)
		"quake":   # Boulder: a stomp; a crack in the ground runs both ways (jump it)
			f.vx = 0.0
			if t >= .32 and not f.spx.get("done", false):
				f.spx.done = true
				for s in [-1.0, 1.0]:
					g.spfx.append({k="quake", x=f.x + s * 30, dir=s, t=0.0, l=1.1, owner=f.i, hit=[]})
				g.shake = max(g.shake, 14.0)
				g.sfx("boom", f, -2.0)
				g.chunks(f.x, GY - 6, Color("#8d8577"), 8)
				g.puff(f.x, 10)
		"ball":    # Spark: a crackling ball of lightning
			f.vx = 0.0
			if t >= .2 and not f.spx.get("done", false):
				f.spx.done = true
				_shoot(g, f, o, "sparkball", 0.0)
		"stance":  # Guard: a parry stance; a blow landing on it is answered by a counter
			f.vx = 0.0
			if f.spx.get("countered", false) and t > f.spx.ct + .35:
				_end(g, f)
		"boomer":  # Hammer: throws his club; it flies out and comes back
			f.vx = 0.0
			if t >= .22 and not f.spx.get("done", false):
				f.spx.done = true
				_shoot(g, f, o, "boomer", 0.0)
		"blink":   # Phantom: gone in smoke, out again behind the enemy with a kick
			if t < .3:
				f.vx = 0.0
				if t > .12: f.hidden = true
			elif not f.spx.get("out", false):
				f.spx.out = true
				var behind: float = clampf(o.x - o.face * 70.0, 60, 900)
				f.x = behind
				f.hidden = false
				f.face = 1.0 if o.x > f.x else -1.0
				g._smoke(f.x, GY - 90, 8)
				g.sfx("whoosh", f)
			elif t > .38 and t < .55:
				for v in _near(g, f, -10, 96):
					hit(g, f, v, 13.0, f.face, 380.0, -240.0, .7, Color("#c08cff"), true)
		"steam":   # Boiler: vents scalding steam around itself
			f.vx = 0.0
			if t >= .2 and not f.spx.get("done", false):
				f.spx.done = true
				g.spfx.append({k="steam", x=f.x, t=0.0, l=3.2, owner=f.i, tick=0.0, r=135.0})
				g.sfx("whirr", f)
		"iaido":   # Blade: a flash through the enemy, the cut lands a moment later
			if t > .12 and t < .3:
				f.vx = dir * 1300.0
				f.spx.pass = true
				for v in _near(g, f, -60, 60):
					if not v in f.spx.hit:
						f.spx.hit.append(v)
						g.spfx.append({k="slash", x=v.x, y=GY + v.y - 110, t=0.0, l=.55, owner=f.i, v=v.i, dir=dir, done=false})
			elif gr:
				f.vx *= exp(-14 * dt)
		"claws":   # Tiger: three quick claw swipes, moving in
			f.vx = dir * 160.0 if t < .6 else f.vx * exp(-10 * dt)
			for n in 3:
				var at: float = .14 + n * .2
				if t >= at and f.spx.n == n:
					f.spx.n = n + 1
					f.spx.hit = []
					g.sfx("s", f, -4.0)
					for v in _near(g, f, -10, 100):
						hit(g, f, v, 6.0 if n < 2 else 8.0, dir, 160.0 if n < 2 else 460.0, -80.0 if n < 2 else -300.0, .4 if n < 2 else .7, Color("#ffd23a"))
		"sweep":   # Mantis: a low scythe sweep; anyone standing is knocked down (jump it)
			f.vx = dir * 120.0 if t < .3 else f.vx * exp(-12 * dt)
			if t > .16 and t < .34:
				for v in _near(g, f, -10, 120):
					if v.y > -25 and hit(g, f, v, 9.0, dir, 260.0, -340.0, 1.1, Color("#7fd04a")):
						v.hurt_v = "low"
		"bolt":    # Volt: calls lightning down where the enemy stands
			f.vx = 0.0
			if t >= .25 and not f.spx.get("done", false):
				f.spx.done = true
				for i in 2:
					g.strikes.append({x=clampf(o.x + i * o.vx * .35, 60, 900), t=-i * .3, fired=false, owner=f.i})
		"charge":  # Knight: a shield charge; strikes don't stop it and it shoves the enemy far
			if t > .15 and t < .7:
				f.vx = dir * 700.0
				if randf() < dt * 30: g.puff(f.x - dir * 30, 2)
				for v in _near(g, f, -10, 70):
					if hit(g, f, v, 10.0, dir, 760.0, -220.0, .8, Color("#d8323a")):
						v.slide_t = .7
			elif gr:
				f.vx *= exp(-12 * dt)
		"roll":    # Panda: curls up and rolls across the floor, bowling the enemy over
			if t < .2:
				f.vx = 0.0
			elif t < .8:
				f.vx = dir * 620.0
				f.spin_a += dt * 18.0
				if randf() < dt * 20: g.puff(f.x - dir * 20, 1)
				for v in _near(g, f, -20, 70):
					if v.y > -70 and hit(g, f, v, 12.0, dir, 520.0, -380.0, .9, Color("#6ad86a")):
						v.hurt_v = "low"
			else:
				f.vx *= exp(-12 * dt)
				f.spin_a = lerpf(f.spin_a, round(f.spin_a / TAU) * TAU, 1.0 - exp(-20 * dt))
		"flock":   # Raven: sends a flock of crows
			f.vx = 0.0
			for n in 5:
				if t >= .14 + n * .07 and f.spx.n == n:
					f.spx.n = n + 1
					_shoot(g, f, o, "crow", (n - 2) * .09)
		"water":
			_water_step(g, f, o, dt)
			return
		"backstab":   # Aquarius after his grab: melts, flows round behind the frozen enemy, rises and strikes
			var X: Dictionary = f.spx
			if t < .3:
				f.vx = 0.0
			elif t < .62:
				var tx: float = clampf(o.x + X.side * 70.0, 60, 900)
				f.x = lerpf(f.x, tx, 1.0 - exp(-14 * dt))
				f.vx = 0.0
				if randf() < dt * 30:
					g.parts.append({x=f.x + (randf() - .5) * 50, y=GY - 6, vx=(randf() - .5) * 80, vy=-60 - randf() * 80, l=.4, t=0.0, c=Color(.55, .85, 1, .8), k="spark"})
			else:
				f.face = 1.0 if o.x > f.x else -1.0
				if t > .8 and not X.get("done", false):
					X.done = true
					o.roots_t = 0.0
					o.ice = false
					g.chunks(o.x, GY + o.y - 100, Color("#d8f4ff"), 10)
					g.sfx("clang", o)
					if hit(g, f, o, D.AQUA.dm, f.face, 460.0, -300.0, .8, Color("#7ff3ff"), true):
						g.callout(f, Lang.t("c_backstab"), f.ch.acc)
						g.white = max(g.white, .2)
	if f.st == "spec" and t >= DUR.get(f.spk, .6) and f.spk != "dive":
		_end(g, f)
	if f.spk == "dive" and t > 2.0:
		_end(g, f)

static func _end(g, f) -> void:
	f.hidden = false
	f.spin_a = 0.0
	f.spk = ""
	f.spx = {}
	if f.st == "spec":
		g.set_st(f, "idle")

## Foes of f standing between `lo` and `hi` pixels in front of it.
static func _near(g, f, lo: float, hi: float) -> Array:
	var out := []
	for v in g.foes_of(f.i):
		var dx: float = (v.x - f.x) * f.face
		if dx >= lo and dx <= hi and absf(v.y - f.y) < 120:
			out.append(v)
	return out

static func _shoot(g, f, o, typ: String, spread: float) -> void:
	var spec: Dictionary = D.THROW[typ]
	var p0 = Vector2(f.x + f.face * 34, GY + f.y - 120)
	var dir = (Vector2(o.x, GY + o.y - 100) - p0).normalized().rotated(spread)
	if dir.x * f.face < .35:
		dir = Vector2(f.face, -.05).normalized().rotated(spread)
	var pr = {type=typ, x=p0.x, y=p0.y, vx=dir.x * spec.v, vy=dir.y * spec.v, g=spec.g, rot=dir.angle(), spin=0.0, dm=spec.dm * f.ch.dm, t=0.0, dead=false, snd=null, owner=f.i}
	if typ == "boomer":
		pr.dir = f.face
		pr.vy = 0.0
		pr.y = GY + f.y - 100
		pr.spin = 18.0 * f.face
		pr.hit_cd = 0.0
		pr.snd = Sfx.play("whirr", pr, -6.0)
	if typ == "crow":
		pr.ph = randf() * TAU
	g.proj.append(pr)

## A Special's blow. Returns true when it landed (blocked blows land too, for less).
static func hit(g, f, v, dm: float, dir: float, kbx: float, kby: float, stun: float, col: Color, unblockable := false, hl = null) -> bool:
	if hl == null: hl = f.spx.get("hit", null)
	if hl != null and v in hl:
		return false
	if g.ph != "fight" or v.hp <= 0 or v.hidden or v.shield_t > 0 or v.st in ["ko", "rise", "ult", "flee", "fin", "fin_d"] or v.st in DEATH:
		return false
	if g.cut != null or g.grab != null or g.fin != null:
		return false
	if hl != null: hl.append(v)
	if guard_counter(g, v, f):
		return false
	if v.armor_t > 0 and signf(f.x - v.x) == v.face:
		g._armor_block(v, (f.x + v.x) / 2, GY + v.y - 110)
		return false
	if v.st == "spec" and v.spk == "water":
		water_hit(g, v)
	var blocked: bool = not unblockable and v.st == "block" and v.face == -dir
	var real: float = dm * f.ch.dm * (.3 if blocked else 1.0)
	v.hp -= real
	v.flash = .1
	g.pop(v.x, GY + v.y - 190, "-" + str(int(round(real))), col)
	if blocked:
		v.vx = dir * kbx * .3
		g.sparks(v.x - dir * 20, GY + v.y - 110, Color("#8ffff0"), 10, -dir)
		g.sfx("blk", v)
	else:
		v.atk = ""; v.extra = null
		g.set_st(v, "hurt")
		v.hurt_v = "high"
		v.stun = stun * (.6 if v.boss else 1.0)
		v.vx = dir * kbx * (.6 if v.boss else 1.0)
		v.vy = kby if not v.boss else kby * .5
		g.sparks(v.x - dir * 16, GY + v.y - 110, col, 18, -dir, 4)
		g.sfx("k", v)
		g.add_ul(f, 3); g.add_ul(v, 2)
		v.en = min(100.0, v.en + 5)
		if not v.ch.org:
			v.leak = 3.0
			g.leak_splash(v, dir, 8)
	if v == g.F[0]: Haptics.play("hurt_heavy")
	elif f == g.F[0]: Haptics.play("hit_heavy")
	g.shake = max(g.shake, 9.0)
	g.hitstop = max(g.hitstop, .06)
	if v.hp <= 0:
		g.knock_out(f, v)
	return true

## Guard's stance: a blow that lands inside the window is answered at once. Returns true when it was countered.
static func guard_counter(g, v, att) -> bool:
	if not (v.st == "spec" and v.spk == "stance" and v.t < STANCE_T and not v.spx.get("countered", false)):
		return false
	v.spx.countered = true
	v.spx.ct = v.t
	v.face = 1.0 if att.x > v.x else -1.0
	att.atk = ""; att.extra = null
	var dmv: float = 16.0 * v.ch.dm
	att.hp -= dmv
	att.flash = .1
	g.set_st(att, "hurt")
	att.hurt_v = "high"
	att.stun = .8 * (.6 if att.boss else 1.0)
	att.vx = v.face * 520.0 * (.6 if att.boss else 1.0)
	att.vy = -300.0
	g.pop(att.x, GY + att.y - 190, "-" + str(int(dmv)), Color("#5ff3ff"))
	g.sparks((att.x + v.x) / 2, GY - 110, Color("#5ff3ff"), 30, v.face, 6.3)
	g.sfx("parry", v); g.sfx("k", att)
	g.white = .25; g.shake = 12; g.hitstop = .1
	g.callout(v, Lang.t("c_spcounter"), Color("#5ff3ff"))
	if v == g.F[0] or att == g.F[0]: Haptics.play("parry")
	if att.hp <= 0:
		g.knock_out(v, att)
	return true

# ---------------------------------------------------------------- effects
static func fx_step(g, dt: float) -> void:
	for q in g.spfx:
		q.t += dt
		match q.k:
			"quake":
				q.x += q.dir * 560.0 * dt
				if randf() < dt * 40:
					g.parts.append({x=q.x, y=GY - 4, vx=(randf() - .5) * 80, vy=-120 - randf() * 140, l=.5, t=0.0, c=Color("#8d8577"), r=randf() * 6, w=4.0, k="chunk"})
				for v in g.foes_of(q.owner):
					if not q.hit.has(v.i) and absf(v.x - q.x) < 36 and v.y > -30:
						q.hit.append(v.i)
						hit(g, g.F[q.owner], v, 12.0, q.dir, 220.0, -520.0, .8, Color("#ffb25c"), true, [])
			"steam":
				q.tick -= dt
				if randf() < dt * 30:
					var a := randf() * TAU
					g.parts.append({x=q.x + cos(a) * q.r * randf(), y=GY - 20 - randf() * 150, vx=(randf() - .5) * 40, vy=-30 - randf() * 30, l=1.0, t=0.0, c=Color(1, 1, 1, .35), cl=10 + randf() * 10, k="cloud"})
				if q.tick <= 0:
					q.tick = .45
					for v in g.foes_of(q.owner):
						if absf(v.x - q.x) < q.r and v.y > -180 and not v.hidden and v.hp > 0 and g.ph == "fight" and v.st != "ko":
							v.hp -= 2.0 * g.F[q.owner].ch.dm
							v.slow_t = max(v.slow_t, .6)
							v.flash = .06
							g.pop(v.x, GY + v.y - 190, "-2", Color("#d8f4ff"))
							if v.hp <= 0: g.knock_out(g.F[q.owner], v)
			"slash":
				if q.t >= .3 and not q.done:
					q.done = true
					var own2 = g.F[q.owner]
					var v2 = g.F[q.v] if q.v < g.F.size() else null
					if v2 != null:
						if hit(g, own2, v2, 15.0, q.dir, 300.0, -260.0, .8, Color.WHITE, false, []):
							g.white = max(g.white, .2)
							g.sfx("sword", v2)
	g.spfx = g.spfx.filter(func(q): return q.t < q.l)

## Burning (Fox) and dazed (Wolf) tick every frame.
static func status_step(g, f, dt: float) -> void:
	if f.burn_t > 0:
		f.burn_t -= dt
		f.burn_k += dt
		if randf() < dt * 30:
			g.parts.append({x=f.x + (randf() - .5) * 40, y=GY + f.y - 30 - randf() * 120, vx=(randf() - .5) * 40, vy=-90 - randf() * 60, l=.4, t=0.0, c=Color(1, .4 + randf() * .4, .1), k="spark"})
		if f.burn_k >= .5:
			f.burn_k = 0.0
			if f.hp > 0 and f.st != "ko" and g.ph == "fight":
				f.hp -= 2.0
				f.flash = .05
				g.pop(f.x, GY + f.y - 200, "-2", Color("#ff7b22"))
				if f.hp <= 0: g.knock_out(g.foe(f), f)
	if f.dazed_t > 0:
		f.dazed_t -= dt

# ---------------------------------------------------------------- Aquarius: water form
## The puddle drifts over the arena on its own for a few seconds, dodging the enemy's blows with its trained
## network, then gathers back into a body. Special again reforms it early.
static func _water_step(g, f, o, dt: float) -> void:
	var t: float = f.t
	var X: Dictionary = f.spx
	var dur: float = WATER.dur
	if t < dur:
		if t > .5 and X.get("again", false):
			f.t = dur   # reform now
			return
		X.cd -= dt
		if X.cd <= 0:
			X.cd = .12
			var x := water_features(g, f, o)
			var a := water_pick(x, water_eps if water_eps >= 0 else (.05 if f.i == 0 else .1))
			X.dir = WATER_ACTS[a]
			X.mem.append({x=x, a=a})
		var want: float = X.dir * WATER.spd * f.ch.spd
		f.vx = move_toward(f.vx, want, 2400 * dt)
		f.face = signf(f.vx) if absf(f.vx) > 20 else f.face
		f.vy = 0.0; f.y = 0.0
		# flowing under the enemy's feet splashes it once a second
		X.tw -= dt
		if absf(o.x - f.x) < 40 and o.y > -40 and X.tw <= 0 and o.hp > 0 and o.st != "ko" and not o.hidden:
			X.tw = 1.0
			o.hp -= WATER.dm
			o.slow_t = max(o.slow_t, 1.0)
			o.flash = .06
			g.pop(o.x, GY + o.y - 180, "-" + str(int(WATER.dm)), Color("#7fd8ff"))
			g.sfx("splash", o, -6.0)
			if o.hp <= 0: g.knock_out(f, o)
		if randf() < dt * 14:
			g.parts.append({x=f.x + (randf() - .5) * 70, y=GY - 6, vx=(randf() - .5) * 90 + f.vx * .3, vy=-80 - randf() * 120, l=.45, t=0.0, c=Color(.55, .85, 1, .8), k="spark"})
		return
	# gathering back into a body
	f.vx *= exp(-10 * dt)
	if not X.get("rose", false):
		X.rose = true
		g.sfx("splash", f, -2.0)
		_learn_water(X.mem, 0.0)
	if t >= dur + WATER.reform:
		_end(g, f)

## Aquarius pressed Special again: gather back now.
static func water_again(f) -> void:
	if f.st == "spec" and f.spk == "water":
		f.spx["again"] = true

## A blow landed on the puddle: it splashes up and reforms at once (the damage is dealt as usual).
static func water_hit(g, f) -> void:
	_learn_water(f.spx.get("mem", []), -1.0)
	for i in 16:
		g.parts.append({x=f.x + (randf() - .5) * 60, y=GY - 20 - randf() * 50, vx=(randf() - .5) * 320, vy=-120 - randf() * 220, l=.6, t=0.0, c=Color(.55, .85, 1, .85), k="spark"})
	g.sfx("splash", f)
	f.spk = ""
	f.spx = {}

## 0..1 how much of the body has gathered back (0 = puddle, 1 = whole).
static func water_body(f) -> float:
	if f.st != "spec":
		return 1.0
	if f.spk == "water":
		if f.t < .35: return 1.0 - f.t / .35
		return clampf((f.t - WATER.dur) / WATER.reform, 0, 1)
	if f.spk == "backstab":
		if f.t < .3: return 1.0 - f.t / .3
		if f.t < .62: return 0.0
		return clampf((f.t - .62) / .18, 0, 1)
	return 1.0

## Aquarius's grab: water wraps the enemy and freezes it in ice; he then flows round behind it (backstab).
static func aqua_bind(g, f, o) -> void:
	if o.boss and o.st != "idle" and o.st != "walk" and o.st != "block" and o.st != "hurt":
		return
	f.grab_cd = D.AQUA.cd
	f.atk = ""
	f.face = 1.0 if o.x > f.x else -1.0
	var fr: float = D.AQUA.freeze_boss if o.boss else D.AQUA.freeze
	o.atk = ""; o.extra = null
	o.roots_t = fr
	o.ice = true
	o.vx = 0.0
	if o.y >= 0: o.vy = 0.0
	g.set_st(o, "hurt")
	o.hurt_v = "high"
	o.stun = fr
	g.callout(f, Lang.t("sp_freeze"), f.ch.acc)
	g.sfx("splash", o); g.sfx("crank", o, -6.0)
	Haptics.play("grab")
	for k in 18:
		var a := randf() * TAU
		g.parts.append({x=o.x + cos(a) * 50, y=GY + o.y - 90 + sin(a) * 70, vx=-sin(a) * 180, vy=cos(a) * 180, l=.5, t=0.0, c=Color(.55, .85, 1, .9), k="spark"})
	g.set_st(f, "spec")
	f.spk = "backstab"
	f.spx = {hit=[], side=signf(o.x - f.x + .01)}

## Inputs of the dodge network: where the enemy is and what it does, the walls, a coming projectile.
static func water_features(g, f, o) -> PackedFloat32Array:
	var x := PackedFloat32Array()
	x.resize(WATER_IN)
	var dx: float = o.x - f.x
	x[0] = clampf(dx / 400.0, -1.5, 1.5)
	x[1] = 1.0 if absf(dx) < 130 else 0.0
	x[2] = 1.0 if o.atk != "" or (o.st == "spec" and o.spk != "") else 0.0
	x[3] = clampf(o.t / .4, 0, 1) if o.atk != "" else 0.0
	x[4] = o.face * signf(dx + .01) * -1.0   # 1 = the enemy faces the puddle
	x[5] = clampf((f.x - 50.0) / 430.0 - 1.0, -1, 1)   # -1 left wall, 1 right wall
	x[6] = clampf(o.vx / 400.0, -1.5, 1.5)
	x[7] = 0.0; x[8] = 0.0
	var best := 9999.0
	for pr in g.proj:
		if pr.owner == f.i: continue
		var px: float = pr.x - f.x
		if absf(px) < best and px * pr.vx < 0:
			best = absf(px)
			x[7] = clampf(px / 400.0, -1.5, 1.5)
			x[8] = 1.0
	x[9] = clampf(f.vx / 300.0, -1.2, 1.2)
	x[10] = clampf((f.t) / WATER.dur, 0, 1)
	x[11] = 1.0 if o.y < -30 else 0.0
	return x

static func water_net():
	if _wnet == null:
		_wnet = NN.new([WATER_IN, 16, 3])
		_wnet.init_random([WATER_IN, 16, 3], 7)
		if FileAccess.file_exists(WATER_NET):
			var fl := FileAccess.open(WATER_NET, FileAccess.READ)
			var d = JSON.parse_string(fl.get_as_text())
			fl.close()
			if d is Dictionary and d.has("net"):
				_wnet.from_dict(d.net)
	return _wnet

static func water_pick(x: PackedFloat32Array, eps: float) -> int:
	if randf() < eps:
		return randi() % 3
	var q: PackedFloat32Array = water_net().forward(x)
	var b := 0
	for i in 3:
		if q[i] > q[b]: b = i
	return b

## Learning from each water form, the same rule tools/train_water.gd trained the shipped network with
## (Q-learning): struck = -1 and the form ends, every step alive +0.03, plus 0.9 x the next step's value.
## Runs on the device that runs the match, gently; the weights stay only while the game runs.
static var water_learn := true
static func _learn_water(mem: Array, end_r: float) -> void:
	if not water_learn or mem.is_empty():
		return
	var net = water_net()
	var n: int = mem.size()
	var nxt: Array = []
	for i in n:
		if i < n - 1:
			var q2: PackedFloat32Array = net.forward(mem[i + 1].x)
			nxt.append(maxf(q2[0], maxf(q2[1], q2[2])))
	for i in n:
		var e: Dictionary = mem[i]
		var r: float = end_r if i == n - 1 else .03 + .9 * nxt[i]
		var y: PackedFloat32Array = net.forward(e.x)
		net.backward_one(e.a, y[e.a] - r)
	net.apply(.0002, n)
	mem.clear()

# ---------------------------------------------------------------- clash
## Two strikes meet: both fighters lock up and mash; whoever taps less loses 15 HP.
static func clash_start(g, a, b) -> void:
	a.atk = ""; b.atk = ""; a.extra = null; b.extra = null
	var mid: float = clampf((a.x + b.x) / 2.0, 120, 840)
	var l = a if a.x <= b.x else b
	var r = b if l == a else a
	l.x = mid - 46; r.x = mid + 46
	l.face = 1.0; r.face = -1.0
	for f in [a, b]:
		g.set_st(f, "clash")
		f.vx = 0.0; f.vy = 0.0; f.y = 0.0
	g.clash = {t=0.0, n=[0, 0], ia=a.i, ib=b.i, x=mid, done=false, win=-1, bot=[0.0, 0.0]}
	g.ph = "clash"
	g.white = .3; g.shake = 14; g.hitstop = .12
	g.sfx("clang", a); g.sfx("parry", b)
	g.sparks(mid, GY - 110, Color.WHITE, 40, 1.0, 6.3)
	g.callout(a, Lang.t("c_clash"), Color("#ffe27a"))
	Haptics.play("parry")

## One frame of the clash. `ta` / `tb` are the taps of fighters ia / ib this frame (counted by the game).
static func clash_step(g, dt: float, ta: int, tb: int) -> void:
	var C: Dictionary = g.clash
	C.t += dt
	var a = g.F[C.ia]
	var b = g.F[C.ib]
	var live: bool = C.t >= CLASH.intro and C.t < CLASH.intro + CLASH.dur
	if live:
		C.n[0] += ta
		C.n[1] += tb
		if ta > 0 or tb > 0:
			g.sparks(C.x, GY - 110, Color("#8fd8ff") if ta >= tb else Color("#ff8f7a"), 3, 1.0, 6.3)
			if ta > 0 and a == g.F[0]: Haptics.play("hit")
		if randf() < dt * 20:
			g.sparks(C.x, GY - 110 + (randf() - .5) * 20, Color("#fff2b0"), 2, 1.0, 6.3)
	for f in [a, b]:
		f.vx = 0.0
	if C.t >= CLASH.intro + CLASH.dur and not C.done:
		C.done = true
		var na: int = C.n[0]
		var nb: int = C.n[1]
		if na == nb:
			C.win = -1
			for f in [a, b]:
				g.set_st(f, "hurt"); f.hurt_v = "high"; f.stun = .35; f.vx = -f.face * 380.0
			g.callout(a, Lang.t("c_clash_tie"), Color.WHITE)
		else:
			var w = a if na > nb else b
			var l = b if w == a else a
			C.win = w.i
			l.hp -= CLASH.dm
			l.flash = .15
			g.set_st(l, "hurt"); l.hurt_v = "high"; l.stun = .7; l.vx = -l.face * 560.0; l.vy = -280.0
			g.set_st(w, "parry")
			g.pop(l.x, GY + l.y - 200, "-" + str(int(CLASH.dm)), Color("#ff5a3a"))
			g.callout(w, Lang.t("c_clash_win"), Color("#8fd8ff") if w.i == 0 else Color("#ff8f7a"))
			g.add_ul(w, 8)
			if l == g.F[0]: Haptics.play("hurt_heavy")
			elif w == g.F[0]: Haptics.play("hit_heavy")
		g.white = .3; g.shake = 16; g.hitstop = .1
		g.sfx("boom", Vector2(C.x, GY - 110), -6.0)
		g.sparks(C.x, GY - 110, Color.WHITE, 40, 1.0, 6.3)
		g.ph = "fight"
		g.clash_cd = CLASH.cd
		g.clash_end_t = CLASH.outro
		for f in [a, b]:
			if f.hp <= 0: g.knock_out(g.foe(f), f)

## Taps a bot makes this frame in a clash: a steady rate by difficulty, with a little jitter.
static func clash_bot_taps(g, dt: float, k: int) -> int:
	var rate: float = [5.0, 7.0, 9.0][clampi(g.diff, 0, 2)] + randf_range(-1.0, 1.0)
	g.clash.bot[k] += dt * rate
	var n := int(g.clash.bot[k])
	g.clash.bot[k] -= n
	return n
