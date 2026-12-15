extends RefCounted
## Background (sky, sun/moon, canyon, campfire, living scenery), effects, HUD and loading screen.

const D := preload("res://scripts/data.gd")
const Pen := preload("res://scripts/pen.gd")
const Art := preload("res://scripts/draw.gd")
const Landscapes := preload("res://scripts/landscapes.gd")
const SeaDraw := preload("res://scripts/sea_draw.gd")
const Maps := preload("res://scripts/maps.gd")
const Specials := preload("res://scripts/specials.gd")
const W := D.W
const H := D.H
const GY := D.GY
const INK := Color("#14110f")
const PAPER := Color("#fbf7ef")
const CHT := [.3, .68, 1.06, 1.44, 1.82]
const PW := .1

static var SC := {}
static var _font_b: FontVariation

static func bold() -> Font:
	if _font_b == null:
		_font_b = FontVariation.new()
		_font_b.base_font = ThemeDB.fallback_font
		_font_b.variation_embolden = .9
	return _font_b

static func text(ci: CanvasItem, pos: Vector2, s: String, size: int, col: Color, align := 0, outline := 0, ocol := Color("#2a120c"), font: Font = null) -> void:
	if font == null:
		font = bold()
	var w = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x = pos.x - (w / 2.0 if align == 0 else (0.0 if align < 0 else w))
	var p = Vector2(x, pos.y + size * .36)
	if outline > 0:
		ci.draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, ocol)
	ci.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

static func _init_scenery() -> void:
	if not SC.is_empty():
		return
	var clouds = []
	for i in 5: clouds.append({x=i * 210 + randf() * 80, y=60 + randf() * 130, s=.7 + randf() * .7, v=6 + randf() * 8})
	var dust = []
	for i in 26: dust.append({x=randf() * W, y=300 + randf() * 200, v=8 + randf() * 18, s=1 + randf() * 2.5})
	var flies = []
	for i in 16: flies.append({x=randf() * W, y=330 + randf() * 170, p=randf() * 9})
	var tw = []
	for i in 22: tw.append({x=float((i * 331 + 50) % int(W)), y=float((i * 97) % 260 + 10), p=randf() * 9})
	SC = {clouds=clouds, dust=dust, flies=flies, twinkle=tw, birds=[], bird_t=3.0, shoot=null, tumble=null, tumble_t=6.0, embers=[]}

static func _band(ci: CanvasItem, y0: float, y1: float, c0: Color, c1: Color) -> void:
	ci.draw_polygon(PackedVector2Array([Vector2(-60, y0), Vector2(W + 60, y0), Vector2(W + 60, y1), Vector2(-60, y1)]), PackedColorArray([c0, c0, c1, c1]))

# =============================== background ===============================
static func background(g, pn: Pen) -> void:
	_init_scenery()
	var ci = pn.ci
	var T: Dictionary = g.T
	var dt: float = 0.0 if g.paused else min(.033, ci.get_process_delta_time())
	var now: float = g.now
	if g.map in ["snow", "bamboo", "port", "beach", "ship", "circus", "steppe", "grotto"] or Maps.is_xml(g.map):
		if g.map not in ["beach", "ship"]:
			_alt_sky(g, pn)
			_orbs(g, pn)
		match g.map:
			"steppe", "grotto":
				var mood: float = g.mood_v.get(g.map, g.mood_of(g.map))
				if g.map == "steppe": Landscapes.steppe(pn, now, mood, g.cam_x)
				else: Landscapes.grotto(pn, now, mood, g.cam_x)
				_ground(g, pn)
				Landscapes.floor_detail(pn, g.map, now)
			"snow": _snow(g, pn, dt, now)
			"bamboo": _bamboo(g, pn, dt, now)
			"port": _port(g, pn, dt, now)
			"circus": _circus(g, pn, dt, now)
			"beach": SeaDraw.beach(g, pn, dt, now)
			"ship": SeaDraw.ship(g, pn, dt, now)
			_:
				# an arena that came as an XML file
				var xd: Dictionary = Maps.defs[g.map]
				Landscapes.generic(pn, xd, now, g.mood_v.get(g.map, g.mood_of(g.map)), g.cam_x)
				_ground(g, pn)
				Landscapes.generic_floor(pn, xd)
		SeaDraw.mood(g, pn, now)
		pn.alpha = g.obj_a
		_arena(g, pn, now, 0)
		pn.alpha = 1.0
		if g.dim > .005:
			pn.rect(-60, -60, W + 120, H + 120, Color(.03, .016, .05, g.dim))
		_ground_life(g, pn, dt, now)
		if not g.quake.is_empty():
			_cracks(g, pn, now)
		pn.alpha = g.obj_a
		for d in g.drops:
			Art.drop(pn, d, now, 0)
		pn.alpha = 1.0
		pass   # fighters' ground shadows: game.under_n, above the lit objects layer
		return
	if g.map == "hell":
		_hell(g, pn, dt, now)
		if g.dim > .005:
			pn.rect(-60, -60, W + 120, H + 120, Color(.03, .016, .05, g.dim))
		_ground_life(g, pn, dt, now)
		_leap_fx(g, pn, now)
		pn.alpha = g.obj_a
		for d in g.drops:
			Art.drop(pn, d, now, 0)
		pn.alpha = 1.0
		pass   # fighters' ground shadows: game.under_n, above the lit objects layer
		return
	# sky gradient
	var sky: Array = T.sky
	var stops = [0.0, .45 * 430, .78 * 430, 430.0]
	for i in 3:
		_band(ci, stops[i], stops[i + 1], sky[i], sky[i + 1])
	_band(ci, 430, 445, sky[3], sky[3])
	# stars
	if T.star > .02:
		for i in 70:
			var x = float((i * 197) % 960)
			var y = float((i * 83) % (300 if T.star > .9 else 150))
			var sz = 1.5 if i % 7 != 0 else 2.5
			pn.rect(x, y, sz, sz, Color(1, 1, 1, (.2 + (i % 5) * .12) * T.star))
	_orbs(g, pn)
	_sky_life(g, pn, dt, now)
	_land(g, pn)
	_campfire(g, pn, dt, now)
	_cacti(g, pn, now)
	SeaDraw.mood(g, pn, now)
	_tumble(pn, dt)
	pn.alpha = g.obj_a
	_arena(g, pn, now, 0)
	pn.alpha = 1.0
	if g.dim > .005:
		pn.rect(-60, -60, W + 120, H + 120, Color(.03, .016, .05, g.dim))
	_ground_life(g, pn, dt, now)
	if not g.quake.is_empty():
		_cracks(g, pn, now)
	pn.alpha = g.obj_a
	for d in g.drops:
		Art.drop(pn, d, now, 0)
	pn.alpha = 1.0
	pass   # fighters' ground shadows: game.under_n, above the lit objects layer

## The lit layer under the fighters: arena objects and dropped items, shaded by the same light shader.
static func lit_props(g, pn: Pen) -> void:
	var now: float = g.now
	if g.map != "hell":
		_arena(g, pn, now, 1)
	for d in g.drops:
		Art.drop(pn, d, now, 1)
	pn.tint = Color(0, 0, 0, 0)
	for q in g.turrets:
		if q.ph == "set" and q.owner < g.F.size():
			Art.turret(pn, q, g.F[q.owner].ch, now)
	for q in g.golems:
		if q.owner < g.F.size():
			Art.golem(pn, q, g.F[q.owner].ch, now)

## Riptide's fin and waves, the Captain's cannon fire, anchor chain and rope, and the other bosses' entrances.
static func _sea_boss_fx(g, pn: Pen, now: float) -> void:
	for f in g.F:
		if not f.boss:
			continue
		var sc: float = f.ch.get("scale", 1.0)
		# a fin cutting through the sand (dive, sink) or the surf (entrance)
		if f.hidden and (f.st == "dive" or f.st == "sink" or (f.st == "enter" and f.bkey == "shark")):
			var fx0 = Vector2(f.x, GY + 2)
			var wob: float = sin(now * 12.0) * 2.0
			pn.poly(PackedVector2Array([fx0 + Vector2(-f.face * 26, 0), fx0 + Vector2(f.face * 6 + wob, -46 * sc), fx0 + Vector2(f.face * 22, 0)]), f.ch.mainD)
			pn.line(fx0 + Vector2(-f.face * 4, -30 * sc), fx0 + Vector2(f.face * 8 + wob, -44 * sc), f.ch.main, 3)
			pn.ellipse(fx0, 40, 6, Color("#c8aa6a") if g.map == "beach" and f.st != "enter" else Color(.85, .95, 1, .7))
		if f.st == "enter":
			match f.bkey:
				"boss":
					if not f.sp.get("hit", false):
						var mc = Vector2(f.x, GY + f.y - 100 * sc)
						pn.circ(mc, 90, Color(1, .45, .1, .25))
						pn.circ(mc, 60, Color(1, .7, .2, .35))
						for i in 5:
							var tl = mc + Vector2(60 + i * 30, -50 - i * 26)
							pn.circ(tl, 30 - i * 5, Color(1, .5 + i * .08, .15, .4 - i * .06))
				"frost":
					if f.hidden:
						var k: float = clampf(f.t / 1.0, 0, 1)
						var ic = Vector2(f.sp.tx, GY)
						var hh: float = 230.0 * k
						pn.poly(PackedVector2Array([ic + Vector2(-60, 0), ic + Vector2(-70, -hh * .6), ic + Vector2(-30, -hh), ic + Vector2(40, -hh * .9), ic + Vector2(70, -hh * .5), ic + Vector2(60, 0)]), Color(.75, .92, 1, .75))
						pn.line(ic + Vector2(-30, -hh * .8), ic + Vector2(-10, -hh * .2), Color(1, 1, 1, .7), 3)
				"thunder":
					if f.y < -2:
						for d2 in [-1.0, 1.0]:
							var jp = Vector2(f.x + d2 * 22 * sc + 10, GY + f.y - 160 * sc)
							pn.tri(jp + Vector2(-9, 0), jp + Vector2(9, 0), jp + Vector2(0, 50 + sin(now * 40.0) * 10), Color(1, .75, .3, .85))
							pn.tri(jp + Vector2(-5, 0), jp + Vector2(5, 0), jp + Vector2(0, 30), Color(1, 1, .8, .9))
				"confetti":
					# the circus cannon at the edge of the arena
					var cb = Vector2(W - 20, GY)
					var rec: float = 10.0 if f.sp.get("shot", false) and f.t < .45 else 0.0
					pn.circ(cb + Vector2(-10, -18), 20, Color("#3a2a4a"))
					pn.push(Transform2D(-2.6, cb + Vector2(rec, -40)))
					pn.rrect(-16, -18, 90, 36, 10, Color("#e8443a"))
					for i in 3:
						pn.rect(6 + i * 24, -18, 8, 36, Color("#ffd23a"))
					pn.rect(78, -21, 10, 42, Color("#3a2a4a"))
					pn.pop()
				"captain":
					if not f.sp.get("let_go", false):
						pn.line(f.sp.anchor, f.hand_pos if f.hand_pos != Vector2.ZERO else Vector2(f.x, GY + f.y - 200), Color("#8a6a3a"), 4)
		# the anchor's chain, from the Captain's hand to the flying anchor
		if f.bkey == "captain":
			for pr in g.proj:
				if pr.type == "anchor" and pr.owner == f.i:
					var h0: Vector2 = f.hand_pos
					var h1 = Vector2(pr.x, pr.y)
					var n: int = int(h0.distance_to(h1) / 14.0)
					for i in n:
						pn.ring(h0.lerp(h1, float(i) / max(1, n)), 4, Color("#3a3e46"), 2)
	for wv in g.waves:
		# a curling wave with a foam crest, leaning the way it rolls
		var b0 = Vector2(wv.x, GY + 2)
		var dr: float = wv.dir
		var hh2: float = D.WAVE.h + sin(now * 10.0) * 4.0
		var body = PackedVector2Array([b0 + Vector2(-dr * 70, 0), b0 + Vector2(-dr * 50, -hh2 * .5), b0 + Vector2(-dr * 10, -hh2), b0 + Vector2(dr * 20, -hh2 * .95), b0 + Vector2(dr * 34, -hh2 * .7), b0 + Vector2(dr * 22, -hh2 * .55), b0 + Vector2(dr * 30, 0)])
		pn.poly(body, Color(.25, .6, .85, .85))
		pn.poly(PackedVector2Array([b0 + Vector2(-dr * 50, -hh2 * .5), b0 + Vector2(-dr * 10, -hh2), b0 + Vector2(dr * 20, -hh2 * .95), b0 + Vector2(-dr * 6, -hh2 * .8)]), Color(.55, .82, 1, .9))
		for i in 5:
			pn.circ(b0 + Vector2(dr * (-6 + i * 9), -hh2 * (.98 - i * .05) + sin(now * 14.0 + i) * 2), 7 - i * .6, Color(1, 1, 1, .9))
	for sh in g.shells:
		if sh.t > 0 and not sh.fired:
			var k2: float = clampf(sh.t / D.CANNON.warn, 0, 1)
			pn.ellipse(Vector2(sh.x, GY + 2), D.CANNON.r * (1.5 - k2 * .5), 10, Color(0, 0, 0, .2 + k2 * .3))
			pn.ring(Vector2(sh.x, GY + 2), D.CANNON.r * (1.5 - k2 * .5), Color(1, .4, .2, .8), 2)
			pn.line(Vector2(sh.x - 10, GY - 6), Vector2(sh.x + 10, GY + 8), Color(1, .4, .2, .9), 3)
			pn.line(Vector2(sh.x + 10, GY - 6), Vector2(sh.x - 10, GY + 8), Color(1, .4, .2, .9), 3)
			if sh.t > D.CANNON.warn - .45:
				var fall: float = (sh.t - (D.CANNON.warn - .45)) / .45
				var by = lerpf(-60.0, GY - 14, fall * fall)
				pn.circ(Vector2(sh.x - 40 * (1.0 - fall), by), 13, Color("#1c1c20"))
				pn.circ(Vector2(sh.x - 40 * (1.0 - fall) - 4, by - 4), 4, Color(1, 1, 1, .3))

## Glowing cracks spreading across the floor during the boss summon (Inferno), or a swirling portal in the sky /
## a whirlpool rising from the sea (the other bosses).
static func _cracks(g, pn: Pen, now: float) -> void:
	if g.quake.get("kind", "lava") != "lava":
		var k: float = clampf(g.pT / 1.2, 0, 1)
		var pc := Vector2(g.quake.cx, 130.0)
		var tint: Color = g.quake.tint
		var acc: Color = g.quake.acc
		for i in 6:
			var r: float = (150.0 - i * 22.0) * k
			var rot: float = now * (1.5 + i * .4) * (1.0 if i % 2 == 0 else -1.0)
			pn.push(Transform2D(rot, pc))
			pn.ellipse(Vector2.ZERO, r * 1.4, r * .55, Color(tint.darkened(.2 + i * .1), .55 * k))
			pn.ring(Vector2(r * .3, 0), r * .9, Color(acc, .35 * k), 3, 0.0, PI * 1.2)
			pn.pop()
		pn.circ(pc, 22 * k, Color(0, 0, 0, .8 * k))
		pn.ring(pc, 30 * k + sin(now * 9.0) * 4, Color(acc, .7 * k), 3)
		if g.quake.kind == "sea":
			# a column of water climbing from the floor to the whirlpool
			pn.rect(pc.x - 26 * k, pc.y, 52 * k, GY - pc.y, Color(.55, .8, 1, .25 * k))
			pn.rect(pc.x - 10 * k, pc.y, 20 * k, GY - pc.y, Color(.85, .95, 1, .35 * k))
		return
	var glow = clampf(g.pT / 1.5, 0, 1)
	for c in g.quake.cracks:
		var k = clampf((g.pT - c.d) / .7, 0, 1)
		if k <= 0: continue
		var pts: PackedVector2Array = c.pts
		var n = 1.0 + (pts.size() - 1) * k
		var vis = PackedVector2Array()
		for i in int(n):
			vis.append(pts[i])
		var fr = n - int(n)
		if int(n) < pts.size() and fr > 0:
			vis.append(pts[int(n) - 1].lerp(pts[int(n)], fr))
		if vis.size() < 2: continue
		var fl = .75 + .25 * sin(now * 13 + c.d * 40)
		pn.polyline(vis, Color(.08, .02, .02), c.w + 3)
		pn.polyline(vis, Color(1, .3, .05, .4 * glow * fl), c.w + 10)
		pn.polyline(vis, Color(1, .55 + .3 * glow, .2, glow * fl), c.w * .6)
	if glow > .2:
		pn.ellipse(Vector2(g.quake.cx, GY), 220 * glow, 26 * glow, Color(1, .3, .05, .12 * glow))

static func _orbs(g, pn: Pen) -> void:
	var day: Dictionary = g.day
	if day.sun != null:
		var p: Vector2 = day.sun
		var low = clampf((p.y - 250) / 200, 0, 1)
		var c = Color(1, .97, .86).lerp(Color(1, .75, .43), low)
		for i in 6:
			pn.circ(p, 240 - i * 30, Color(1, .85 - low * .1, .55, .05 + i * .012))
		pn.circ(p, 70 + low * 20, c)
	if day.moon != null:
		var m: Vector2 = day.moon
		for i in 5:
			pn.circ(m, 140 - i * 20, Color(.66, .78, 1, .05 + i * .02))
		pn.circ(m, 42, Color("#eef3ff"))
		for cr in [Vector3(-12, -8, 9), Vector3(14, 6, 6), Vector3(-4, 16, 5), Vector3(10, -16, 4)]:
			pn.circ(m + Vector2(cr.x, cr.y), cr.z, Color("#c9d4ee"))

static func _sky_life(g, pn: Pen, dt: float, now: float) -> void:
	var T: Dictionary = g.T
	if T.star > .3:
		for s in SC.twinkle:
			var a = .5 + .5 * sin(now * 2.5 + s.p)
			pn.rect(s.x, s.y, 2.5, 2.5, Color(1, 1, 1, a * T.star))
		if SC.shoot == null and randf() < dt * .15 and T.star > .9:
			SC.shoot = {x=100 + randf() * 600, y=40 + randf() * 80, t=0.0}
		if SC.shoot != null:
			var sh: Dictionary = SC.shoot
			sh.t += dt
			var k: float = sh.t / .7
			var head = Vector2(sh.x + k * 260, sh.y + k * 90)
			pn.line(head, head - Vector2(60, 21), Color(1, 1, 1, max(0.0, 1 - k)), 2)
			if k >= 1: SC.shoot = null
	for c in SC.clouds:
		c.x += c.v * dt
		if c.x > W + 140: c.x = -140
		for b in [Vector3(0, 0, 26), Vector3(24, -10, 30), Vector3(52, 0, 24), Vector3(26, 8, 26)]:
			pn.circ(Vector2(c.x + b.x * c.s, c.y + b.y * c.s), b.z * c.s, T.cloud)
	if T.bird > .05:
		SC.bird_t -= dt
		if SC.bird_t <= 0:
			SC.bird_t = 6 + randf() * 8
			var y = 80 + randf() * 120
			var n = 3 + randi() % 3
			for i in n: SC.birds.append({x=-30.0 - i * 26, y=y + (i % 2) * 14 + i * 4, p=randf() * 6})
	var bc = Color(.2, .16, .23, T.bird)
	for b in SC.birds:
		b.x += 70 * dt; b.p += dt * 10
		var f = sin(b.p) * 5
		pn.polyline(PackedVector2Array([Vector2(b.x - 8, b.y - f), Vector2(b.x, b.y), Vector2(b.x + 8, b.y - f)]), bc, 2)
	SC.birds = SC.birds.filter(func(b): return b.x < W + 40)

static func _land(g, pn: Pen) -> void:
	var T: Dictionary = g.T
	var P = func(a: Array) -> PackedVector2Array:
		var o = PackedVector2Array()
		for v in a: o.append(Vector2(v[0], v[1]))
		return o
	pn.poly(P.call([[-60, 330], [60, 330], [80, 298], [190, 298], [210, 335], [330, 335], [350, 282], [420, 276], [440, 330], [560, 330], [600, 310], [700, 310], [720, 342], [820, 342], [840, 294], [920, 294], [940, 330], [1020, 330], [1020, 430], [-60, 430]]), T.far)
	pn.poly(P.call([[-60, 382], [40, 360], [150, 358], [172, 388], [300, 388], [330, 348], [384, 343], [404, 382], [620, 384], [652, 338], [762, 334], [792, 382], [1020, 382], [1020, 440], [-60, 440]]), T.mid)
	for s in [[340, 362, 390], [660, 352, 780], [660, 366, 770], [50, 372, 140]]:
		pn.line(Vector2(s[0], s[1]), Vector2(s[2], s[1]), T.strata, 3, false)
	# moonlit / sunlit top edges of the mesas: a soft highlight that follows the time of day
	var hl = Color(T.rim, .18)
	for e in [[80, 298, 190, 298], [350, 282, 420, 276], [600, 310, 700, 310], [840, 294, 920, 294], [652, 338, 762, 334], [330, 348, 384, 343]]:
		pn.line(Vector2(e[0], e[1] + 1), Vector2(e[2], e[3] + 1), hl, 2, false)
	var gr: Array = T.gr
	var ci = pn.ci
	_band(ci, 420, 420 + 120 * .4, gr[0], gr[1])
	_band(ci, 420 + 120 * .4, H + 60, gr[1], gr[2])
	pn.rect(-60, 420, W + 120, 5, Color(1, 1, 1, .13))
	var rock: Color = T.rock
	for r in [Vector3(120, 500, 14), Vector3(260, 520, 8), Vector3(520, 512, 10), Vector3(760, 498, 12), Vector3(880, 525, 9), Vector3(400, 490, 6), Vector3(610, 530, 7)]:
		pn.ellipse(Vector2(r.x, r.y), r.z, r.z * .45, Color(rock, .67))
	pn.ring(Vector2(560, 418), 46, T.strata, 20, PI, TAU)
	pn.ring(Vector2(560, 418), 40, T.mid, 8, PI * 1.1, PI * 1.9)
	pn.rect(505, 410, 16, 26, T.strata)
	pn.rect(600, 410, 16, 26, T.strata)
	for b in [[230, 428, 22, 12], [250, 432, 12, 7], [700, 430, 18, 9]]:
		pn.ellipse(Vector2(b[0], b[1]), b[2], b[3], rock, 0.0, PI, TAU)
	pn.poly(P.call([[-60, 600], [-60, 500], [40, 488], [90, 505], [110, 600]]), rock)
	pn.poly(P.call([[840, 600], [870, 508], [920, 500], [1020, 512], [1020, 600]]), rock)

## Night campfire: the light source the fighter shader uses at night.
static func _campfire(g, pn: Pen, dt: float, now: float) -> void:
	var k: float = g.T.fire
	if k < .02:
		return
	var p: Vector2 = D.FIRE_POS
	var flick = .85 + .15 * sin(now * 17.0) * sin(now * 7.3)
	for i in 6:
		pn.circ(p + Vector2(0, -14), 190 - i * 28, Color(1, .55, .2, (.025 + i * .01) * k * flick))
	pn.ellipse(p + Vector2(0, 6), 46, 8, Color(1, .6, .3, .25 * k))
	pn.line(p + Vector2(-22, 4), p + Vector2(20, -2), Color("#4a2a18"), 7)
	pn.line(p + Vector2(-18, -3), p + Vector2(22, 5), Color("#5a321c"), 7)
	for i in 3:
		var sway = sin(now * (9 + i * 3) + i) * 4
		var h = (30 - i * 8) * flick
		var w = 13.0 - i * 3.5
		var cols = [Color(1, .45, .15), Color(1, .72, .25), Color(1, .95, .7)]
		pn.poly(PackedVector2Array([p + Vector2(-w, 0), p + Vector2(sway, -h - 6), p + Vector2(w, 0), p + Vector2(0, 3)]), Color(cols[i], k))
	if randf() < dt * 8 * k:
		SC.embers.append({x=p.x + (randf() - .5) * 16, y=p.y - 20, vx=(randf() - .5) * 20, vy=-40 - randf() * 50, t=0.0})
	for e in SC.embers:
		e.t += dt; e.x += e.vx * dt + sin(e.t * 6) * .4; e.y += e.vy * dt
		pn.circ(Vector2(e.x, e.y), 1.6, Color(1, .7, .3, max(0.0, 1 - e.t / 1.6) * k))
	SC.embers = SC.embers.filter(func(e): return e.t < 1.6)

static func _cacti(g, pn: Pen, now: float) -> void:
	var off: float = -(g.cam_x - W / 2)
	for c in [Vector4(300, 424, .42, .06), Vector4(690, 422, .36, .06), Vector4(150, 446, .62, .1), Vector4(34, 472, 1.1, .2), Vector4(930, 462, .9, .2)]:
		var x: float = c.x + off * c.w
		var s: float = c.z
		var sw = sin(now * .9 + c.x) * .035
		pn.push(Transform2D(sw, Vector2(x, c.y)))
		var cc: Color = g.T.cac
		var cl: Color = g.T.cacL
		for r in [[-14, -150, 28, 150], [-48, -110, 20, 60], [-48, -66, 40, 18], [28, -130, 20, 70], [10, -78, 38, 18]]:
			pn.rrect(r[0] * s - 1.5, r[1] * s - 1.5, r[2] * s + 3, r[3] * s + 3, r[2] * s / 2 + 1.5, cl)
			pn.rrect(r[0] * s, r[1] * s, r[2] * s, r[3] * s, r[2] * s / 2, cc)
		pn.pop()

static func _tumble(pn: Pen, dt: float) -> void:
	if SC.tumble == null:
		SC.tumble_t -= dt
		if SC.tumble_t <= 0:
			SC.tumble = {x=-40.0, r=14 + randf() * 8, rot=0.0, v=90 + randf() * 80, ph=0.0}
		return
	var tw: Dictionary = SC.tumble
	tw.x += tw.v * dt; tw.rot += tw.v * dt / tw.r; tw.ph += dt * 6
	var y: float = GY - tw.r - absf(sin(tw.ph)) * 18
	for i in 6:
		var pts = Pen.ellipse_pts(Vector2(tw.x, y), tw.r, tw.r * .55, tw.rot + i * .52, 0, TAU, 20)
		pts.append(pts[0])
		pn.polyline(pts, Color("#8a5a2e"), 2)
	if tw.x > W + 50:
		SC.tumble = null
		SC.tumble_t = 10 + randf() * 12

static func _ground_life(g, pn: Pen, dt: float, now: float) -> void:
	var T: Dictionary = g.T
	for d in SC.dust:
		d.x += d.v * dt
		if d.x > W + 5: d.x = -5
		pn.circ(Vector2(d.x, d.y + sin(now * 1.4 + d.x) * 6), d.s, T.dust)
	if T.night > .05:
		for f in SC.flies:
			f.p += dt
			f.x += sin(f.p * .7) * 20 * dt
			f.y += cos(f.p * 1.1) * 14 * dt
			var a: float = (.4 + .6 * max(0.0, sin(f.p * 2.3))) * T.night
			pn.circ(Vector2(f.x, f.y), 7, Color(.82, 1, .47, a * .25))
			pn.circ(Vector2(f.x, f.y), 2, Color(.92, 1, .67, a))
	for q in g.puddles:
		var a = min(1.0, q.life / 2.0)
		var c: Color = Color.from_hsv(fmod(now * .2, 1.0), .7, 1.0) if q.rain else q.c
		a *= g.obj_a
		pn.ellipse(Vector2(q.x, GY + 3), q.w, q.w * .22, Color(c, .65 * a))
		pn.ellipse(Vector2(q.x - q.w * .3, GY + 2), q.w * .25, q.w * .05, Color(1, 1, 1, .45 * a))

# =============================== effects ===============================
static func effects(g, pn: Pen) -> void:
	for f in g.F:
		Art.glow(pn, f)
	for f in g.F:
		if f.ice: Art.ice_block(pn, f, g.now)
		else: Art.vines(pn, f, g.now)
		Art.status(pn, f, g.now)
	for q in g.spfx:
		Art.spfx(pn, q, g.now)
	for p in g.parts:
		var a: float = max(0.0, 1 - p.t / p.l)
		match p.k:
			"cloud":
				pn.circ(Vector2(p.x, p.y), p.cl * (1 + p.t * 2), Color(p.c, p.c.a * a))
			"chunk":
				pn.push(Transform2D(p.r + p.t * 12, Vector2(p.x, p.y)))
				pn.rect(-p.w / 2 - 1, -4, p.w + 2, 8, Color(.16, .07, .05, a))
				pn.rect(-p.w / 2, -3, p.w, 6, Color(p.c, a))
				pn.pop()
			"coco":
				# half a coconut shell: brown outside, white flesh inside, spinning away
				pn.push(Transform2D(p.r + p.t * p.sp, Vector2(p.x, p.y)))
				var hp3 = PackedVector2Array()
				for k in 10:
					var an: float = PI * k / 9.0
					hp3.append(Vector2(cos(an) * 13, sin(an) * 13))
				pn.poly(hp3, Color(p.c, a))
				var fl3 = PackedVector2Array()
				for k in 10:
					var an2: float = PI * k / 9.0
					fl3.append(Vector2(cos(an2) * 9.5, sin(an2) * 9.5))
				pn.poly(fl3, Color(.98, .96, .9, a))
				pn.line(Vector2(-13, 0), Vector2(13, 0), Color(.42, .26, .12, a), 2)
				pn.pop()
			"bubble":
				pn.ring(Vector2(p.x, p.y), 3.0 + p.t * 4.0, Color(p.c, a), 1.5)
			"plus":
				pn.rect(p.x - 5, p.y - 1.5, 10, 3, Color(p.c, a))
				pn.rect(p.x - 1.5, p.y - 5, 3, 10, Color(p.c, a))
			"conf":
				var cw = absf(cos(p.r)) * 6.0 + 1.0
				pn.push(Transform2D(p.ph + p.t * 2.0, Vector2(p.x, p.y)))
				pn.rect(-cw / 2, -3, cw, 6, Color(p.c, a))
				pn.pop()
			"crow":
				var fl2 = sin(p.t * 22.0 + p.ph) * 9.0
				var cp = Vector2(p.x, p.y)
				pn.ellipse(cp, 8, 4, Color(p.c, a))
				pn.tri(cp, cp + Vector2(-10, -fl2), cp + Vector2(-2, -2), Color(p.c, a))
				pn.tri(cp, cp + Vector2(10, -fl2), cp + Vector2(2, -2), Color(p.c, a))
				pn.circ(cp + Vector2(6 * signf(p.vx + .01), -2), 1.5, Color(1, .23, .36, a))
			_:
				pn.line(Vector2(p.x, p.y), Vector2(p.x - p.vx * .03, p.y - p.vy * .03), Color(p.c, a), 3)
	_rise_fx(g, pn)
	# coconut milk on the head of whoever caught a coconut: a white cap with drips, fading out smoothly
	for f in g.F:
		if f.milk_t > 0 and not f.hidden and f.head_pos != Vector2.ZERO:
			var ma: float = clampf(f.milk_t / 1.5, 0, 1)
			ma = ma * ma * (3.0 - 2.0 * ma)
			var hp4: Vector2 = f.head_pos + Vector2(0, -10)
			pn.ellipse(hp4, 17, 8, Color(1, 1, .97, .8 * ma))
			pn.ellipse(hp4 + Vector2(-5, -3), 6, 2.5, Color(1, 1, 1, .9 * ma))
			for k in 4:
				var run: float = fposmod(g.now * (14.0 + k * 3.0) + k * 7.0, 30.0)
				var dx: float = -12.0 + k * 8.0
				pn.line(hp4 + Vector2(dx, 3), hp4 + Vector2(dx, 3 + run), Color(1, 1, .97, .7 * ma), 3.0 - run * .05)
				pn.circ(hp4 + Vector2(dx, 4 + run), 2.6, Color(1, 1, .97, .75 * ma * (1.0 - run / 34.0)))
	_boss_fx(g, pn, g.now)
	SeaDraw.fx(g, pn, g.now)
	for f in g.F:
		if f.armor_t > 0 and not f.hidden:
			var a = clampf(f.armor_t, 0, 1) * (.6 + .3 * sin(g.now * 12.0))
			var sc: float = f.ch.get("scale", 1.0)
			pn.ring(Vector2(f.x + f.face * 34 * sc, D.GY + f.y - 110 * sc), 90 * sc, Color(.75, .95, 1, a), 6, (0.0 if f.face > 0 else PI) - 1.0, (0.0 if f.face > 0 else PI) + 1.0)
		var rg: float = g.rage(f)
		if rg > 1.25 and not f.hidden and f.st != "ko":
			var pr2 = .6 + .4 * sin(g.now * 9.0)
			pn.circ(Vector2(f.x, D.GY + f.y - 100), 70, Color(1, .2, .08, (rg - 1.0) * .14 * pr2))
			if randf() < .3:
				pn.line(Vector2(f.x + (randf() - .5) * 60, D.GY + f.y - 20), Vector2(f.x + (randf() - .5) * 60, D.GY + f.y - 60 - randf() * 120), Color(1, .3, .1, .35), 3)
		if f.slow_t > 0 and not f.hidden:
			pn.circ(Vector2(f.x, D.GY + f.y - 100), 40, Color(.7, .9, 1, .12 * min(1.0, f.slow_t)))
	for pr in g.proj:
		Art.projectile(pn, pr)
	_parry_ring(g, pn)
	for p in g.pops:
		var a: float = max(0.0, 1 - p.t / 1.2)
		text(pn.ci, Vector2(p.x, p.y), p.txt, 22, Color(p.c, a), 0, 6, Color(.16, .07, .05, a))

static func _parry_ring(g, pn: Pen) -> void:
	var c = g.cut
	if c == null or c.stage != "combo" or c.d.wp != null or c.n >= CHT.size():
		return
	var d = c.d
	var hit: float = CHT[c.n]
	var start: float = CHT[c.n - 1] if c.n > 0 else 0.0
	var k: float = min(1.0, (c.t2 - start) / (hit - start))
	var in_win: bool = absf(c.t2 - hit) < PW
	var p = Vector2(d.x, GY - 100)
	var r = 26 + (1 - k) * 80
	for i in 12:
		var a0 = i * TAU / 12
		pn.ring(p, 26, Color(1, 1, 1, .67), 4, a0, a0 + TAU / 24)
	var col = Color("#ff5a3a") if c.lock == c.n else (Color("#7dff8a") if in_win else Color("#ffcf6b"))
	pn.ring(p, r, col, 7 if in_win else 4)
	if d.i == g.me():
		text(pn.ci, p - Vector2(0, r + 14), Lang.t("ring_hit"), 18, Color("#fff3e4"), 0, 4)

# =============================== overlay ===============================
static func overlay(g, pn: Pen) -> void:
	var ci = pn.ci
	if g.white > 0:
		pn.rect(0, 0, W, H, Color(1, .98, .92, min(.7, g.white * 2)))
	if g.lb > .5:
		pn.rect(0, 0, W, g.lb, Color("#0a0510"))
		pn.rect(0, H - g.lb, W, g.lb, Color("#0a0510"))
	if not (g.ph in ["menu", "sel", "over"]) and g.loading == null:
		_hud(g, pn)
		_calls(g, pn)
	if g.loading != null:
		_loading(g, pn)

static func _bar(g, pn: Pen, x: float, w: float, f, dir: int) -> void:
	var ci = pn.ci
	var y = 22.0
	var o = g.foe(f)
	pn.rrect(x - 4, y - 4, w + 8, 38, 8, Color(.1, .06, .11, .8))
	var fw = func(v: float) -> float: return w * max(0.0, v) / f.hpmax
	var ox = func(v: float) -> float: return x if dir > 0 else x + w - fw.call(v)
	pn.rect(ox.call(f.lag), y, fw.call(f.lag), 14, Color(1, .95, .89, .67))
	var low: bool = f.hp < f.hpmax * .3
	var pul = .55 + .45 * absf(sin(g.now * 5.5)) if low else 1.0
	var c0: Color = Color(1, .47 * pul, .35 * pul) if low else f.ch.bar[0]
	var c1: Color = Color("#c21a28") if low else f.ch.bar[1]
	var hx: float = ox.call(f.hp)
	var hw: float = fw.call(f.hp)
	if hw > 0:
		ci.draw_polygon(PackedVector2Array([Vector2(hx, y), Vector2(hx + hw, y), Vector2(hx + hw, y + 14), Vector2(hx, y + 14)]), PackedColorArray([c0, c0, c1, c1]))
	var mini = func(yy: float, val: float, col: Color, ww: float) -> void:
		var ex = x if dir > 0 else x + w - ww
		pn.rect(ex, yy, ww, 5, Color(1, 1, 1, .13))
		var vw = ww * val / 100.0
		pn.rect(ex if dir > 0 else ex + ww - vw, yy, vw, 5, col)
	var en_c = Color.from_hsv(170.0 / 360, .8, .75 + sin(g.now * 8) * .2) if f.en >= 100 else Color("#2fd1b8")
	mini.call(y + 18, f.en, en_c, w * .5)
	var locked: bool = g.ult_used or (o.ul >= 100 and f.ul < 100)
	var ul_c = Color.from_hsv((20 + sin(g.now * 11) * 20) / 360.0, 1, 1) if f.ul >= 100 else (Color("#7a5a5a") if locked else Color("#ff5a3a"))
	mini.call(y + 26, f.ul, ul_c, w * .75)
	var al = -1 if dir > 0 else 1
	text(ci, Vector2(x + w * .5 + 6 if dir > 0 else x + w - w * .5 - 6, y + 20), Lang.t("spec_ready") if f.en >= 100 else Lang.t("spec"), 11, Color("#8ffff0"), al, 0, Color.BLACK, ThemeDB.fallback_font)
	var ut = Lang.t("ult_spent") if g.ult_used else (Lang.t("ult_ready") if f.ul >= 100 else (Lang.t("ult_enemy") if locked else Lang.t("ult_pct", {n=int(f.ul)})))
	text(ci, Vector2(x + w * .75 + 6 if dir > 0 else x + w - w * .75 - 6, y + 28), ut, 11, Color("#ffb09c"), al, 0, Color.BLACK, ThemeDB.fallback_font)
	var nx = x if dir > 0 else x + w
	var nm: String = Lang.t("n_" + f.ch.key) + (" II" if f.alt else "")
	if f.nick != "": nm = f.nick + " · " + nm
	text(ci, Vector2(nx + 2, y + 50), nm, 20, Color("#1b0f1c"), al)
	text(ci, Vector2(nx, y + 48), nm, 20, Color("#fff3e4"), al)
	var tags = []
	if f.inv.size() > 0:
		tags.append(("▸" if f.cur < 0 else "") + Lang.t("fists"))
		for i in f.inv.size():
			var it: Dictionary = f.inv[i]
			var s: String = g.iname(it)
			if D.WP.has(it.type) and D.WP[it.type].uses > 0: s += " " + str(D.WP[it.type].uses - it.hits)
			if it.has("n"): s += " ×" + str(it.n)
			if it.type == "gloves": s += " " + str(int(ceil(it.t))) + Lang.t("sec")
			tags.append(("▸" if i == f.cur else "") + s)
	if f.boots > 0 and not f.boss: tags.append(Lang.t("boots_t", {n=int(ceil(f.boots))}))
	if f.ch.get("turret", false):
		var tt: String = Lang.t("ammo", {n=f.ammo, m=D.TURRET.ammo})
		if f.tur_cd > 0: tt += " · " + Lang.t("tur_wait") + " " + str(int(ceil(f.tur_cd)))
		tags.append(tt)
	tags.append(Lang.t("grab_cd", {n=int(ceil(f.grab_cd))}) if f.grab_cd > 0 else Lang.t("grab_ready"))
	var name_w = bold().get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 12
	var tx = x + name_w if dir > 0 else x + w - name_w
	var tag_s = " · ".join(PackedStringArray(tags))
	# A full inventory can run into the clock. Keep the equipped item and status visible.
	if f.inv.size() > 0 and ThemeDB.fallback_font.get_string_size(tag_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x > w - name_w:
		var active: String = tags[f.cur + 1]
		tags = tags.slice(f.inv.size() + 1)
		tags.push_front(active + " (+" + str(f.inv.size()) + ")")
		tag_s = " · ".join(PackedStringArray(tags))
	text(ci, Vector2(tx, y + 49), tag_s, 12, Color("#ffcf6b"), al, 0, Color.BLACK, ThemeDB.fallback_font)
	if f.i == 1 and not g.mp_playing:
		var bits = []
		var pct: int = g.brain.read_pct()
		if pct >= 0: bits.append(Lang.t("reads", {n=pct}))
		if g.ai.get("counter", 0.0) > 0: bits.append(Lang.t("blockstrike_tag"))
		elif g.no_block: bits.append(Lang.t("noblock_tag"))
		if bits.size() > 0:
			text(ci, Vector2(x + w, y + 66), " · ".join(PackedStringArray(bits)), 12, Color("#8ffff0"), 1, 0, Color.BLACK, ThemeDB.fallback_font)
	for i in (0 if g.coop else 2):
		var px: float = W / 2 + (-1 if dir > 0 else 1) * (16 + i * 20)
		pn.push(Transform2D(.785, Vector2(px, y + 60)))
		pn.rect(-6, -6, 12, 12, Color("#ffcf6b") if g.wins[f.i] > i else Color(.1, .06, .11, .6))
		pn.outline(PackedVector2Array([Vector2(-6, -6), Vector2(6, -6), Vector2(6, 6), Vector2(-6, 6)]), Color("#ffcf6b"), 2)
		pn.pop()

## Health bars, timer and balance: drawn on their own node, which fades out while a cutscene plays.
static func hud_bars(g, pn: Pen) -> void:
	var ci = pn.ci
	if g.ph in ["menu", "sel", "over"] or g.loading != null or g.cine > .99:
		return
	_bar(g, pn, 40, 360, g.F[0], 1)
	_bar(g, pn, 560, 360, g.F[1], -1)
	if g.coop and g.F.size() > 2:
		_coop_bar(g, pn, 40, 92, 260, g.F[2])
		var dn = g.coop_down.get("0", -1.0)
		if dn >= 0: _down_tag(g, pn, Vector2(40 + 180, 30), dn)
	pn.rrect(W / 2 - 40, 14, 80, 52, 12, Color(.1, .06, .11, .87))
	pn.outline(Pen.rrect_pts(W / 2 - 40, 14, 80, 52, 12), Color(1, .81, .42, .53), 2)
	text(ci, Vector2(W / 2, 40), str(int(ceil(g.timer))), 32, Color("#ff8f7a") if (g.timer < 10 and g.ph == "fight") else Color("#fff3e4"))
	if not g.mp_playing and not g.coop:
		_coin(pn, Vector2(48, 112), 8)
		text(ci, Vector2(60, 112), Lang.t("balance", {n=g.bunty}), 13, Color("#ffd24a"), -1, 5, Color(.12, .05, .03))

## Co-op: player 2's smaller bar under player 1's.
static func _coop_bar(g, pn: Pen, x: float, y: float, w: float, f) -> void:
	var ci = pn.ci
	pn.rrect(x - 4, y - 4, w + 8, 34, 8, Color(.1, .06, .11, .8))
	var fw: float = w * max(0.0, f.lag) / f.hpmax
	pn.rect(x, y, fw, 10, Color(1, .95, .89, .6))
	var hw: float = w * max(0.0, f.hp) / f.hpmax
	var low: bool = f.hp < f.hpmax * .3
	if hw > 0:
		pn.rect(x, y, hw, 10, Color("#c21a28") if low else f.ch.bar[0])
	pn.rect(x, y + 13, w * .5, 4, Color(1, 1, 1, .13))
	pn.rect(x, y + 13, w * .5 * f.en / 100.0, 4, Color("#2fd1b8"))
	var nm: String = Lang.t("n_" + f.ch.key) + (" II" if f.alt else "")
	if f.nick != "": nm = f.nick + " · " + nm
	text(ci, Vector2(x, y + 36), nm, 15, Color("#fff3e4"), -1, 3, Color(.1, .05, .08))
	if f.ch.get("turret", false):
		text(ci, Vector2(x + w * .5 + 6, y + 19), Lang.t("ammo", {n=f.ammo, m=D.TURRET.ammo}), 11, Color("#ffcf6b"), -1, 0, Color.BLACK, ThemeDB.fallback_font)
	var dn = g.coop_down.get(str(f.i), -1.0)
	if dn >= 0: _down_tag(g, pn, Vector2(x + w * .5, y + 6), dn)

## Co-op: seconds until a fallen player gets up.
static func _down_tag(g, pn: Pen, p: Vector2, t: float) -> void:
	var left: int = int(ceil(max(0.0, g.COOP_UP - t)))
	var pul: float = .6 + .4 * absf(sin(g.now * 6.0))
	text(pn.ci, p, "✚ " + str(left), 16, Color(1, .55, .5, pul), 0, 3, Color(.2, 0, 0))

static func _hud(g, pn: Pen) -> void:
	var ci = pn.ci
	if g.mp_playing and not g.bot_live.is_empty() and g.ph in ["fight", "end", "intro"]:
		# the bot trains on the host during the match; both players see how far it got
		var bl: Dictionary = g.bot_live
		var pulse: float = .65 + .25 * sin(g.now * 3.0)
		text(ci, Vector2(14, H - 16), Lang.t("bot_live", {w=int(bl.get("w", 0)), l=int(bl.get("l", 0))}), 12, Color(.7, 1, .7, pulse), -1, 4, Color(.05, .1, .05, .7))
	if g.ph == "revive":
		_revive_panel(g, pn)
	if g.clash != null:
		_clash_panel(g, pn)
	if g.msg != "" and g.msg_t < 2.6:
		var k := smoothstep(0.0, .18, g.msg_t)
		var warn: bool = g.msg_kind == "warn"
		var a: float = k * (1.0 - smoothstep(2.3, 2.6, g.msg_t))
		if g.ph == "intro":
			var stop: float = g.ready_time() + (.55 if g.msg_kind == "go" else 0.0)
			a *= 1.0 - smoothstep(stop - .13, stop, g.pT)
		if warn: a *= .78 + .22 * cos(g.msg_t * TAU * 4.0)
		var size = 48 if g.msg.length() > 14 else 60
		var width := bold().get_string_size(g.msg, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 28
		var sc := minf(1.0 + (1.0 - k) * .32, (W - 48) / width)
		ci.draw_set_transform(Vector2(W / 2, H * .36), 0, Vector2(sc, sc))
		var col = Color("#ff6a3a") if (warn or g.msg_kind == "ult") else Color("#ffb25c")
		text(ci, Vector2(0, 2), g.msg, size, Color(.16, .07, .05, a), 0, 14, Color(.16, .07, .05, a))
		text(ci, Vector2(0, 0), g.msg, size, Color(col.lerp(Color("#fff3c4"), .35), a))
		ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	if g.rate != null and g.ph == "end" and g.pT > .5:
		var k2 := smoothstep(.5, .75, g.pT)
		var s2 = 1 + (1 - k2) * .5
		ci.draw_set_transform(Vector2(W / 2, H * .52), 0, Vector2(s2, s2))
		text(ci, Vector2.ZERO, g.rate[0], 44, Color(g.rate[1], k2), 0, 12, Color(.16, .07, .05, k2))
		ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

## The clash: the screen splits into blue (player 1) and red (player 2 / the bot). Tap your own colour;
## the line between them is pushed by whoever taps more, and the loser of the duel loses 15 HP.
static func _clash_panel(g, pn: Pen) -> void:
	var ci = pn.ci
	var C: Dictionary = g.clash
	var CL: Dictionary = Specials.CLASH
	var blue: int = C.n[0] if C.ia == 0 else C.n[1]
	var red: int = C.n[1] if C.ia == 0 else C.n[0]
	var live: bool = C.t >= CL.intro and not C.done
	var fade: float = 1.0
	if C.done: fade = clampf(g.clash_end_t / CL.outro, 0, 1)
	var a0: float = smoothstep(0.0, .3, C.t) * fade
	var tug: float = clampf(float(blue - red) / float(blue + red + 6), -1, 1)
	var mx: float = W / 2 + tug * W * .3
	var pulse: float = .5 + .5 * sin(g.now * 14.0)
	pn.rect(0, 0, mx, H, Color(.12, .45, 1, .2 * a0 + (.06 * pulse if live else 0.0)))
	pn.rect(mx, 0, W - mx, H, Color(1, .18, .15, .2 * a0 + (.06 * pulse if live else 0.0)))
	pn.line(Vector2(mx, 0), Vector2(mx, H), Color(1, 1, 1, .7 * a0), 4)
	var mine_blue: bool = g.me() == 0
	text(ci, Vector2(W * .25, 170), str(blue), 64, Color(.6, .85, 1, a0), 0, 10, Color(0, .05, .2, a0))
	text(ci, Vector2(W * .75, 170), str(red), 64, Color(1, .7, .65, a0), 0, 10, Color(.2, 0, 0, a0))
	if C.t < CL.intro:
		var k: float = smoothstep(0.0, .25, C.t)
		ci.draw_set_transform(Vector2(W / 2, H * .3), 0, Vector2.ONE * (1.6 - .6 * k))
		text(ci, Vector2.ZERO, Lang.t("c_clash"), 56, Color(1, .95, .7, k), 0, 14, Color(.16, .07, .05, k))
		ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
		text(ci, Vector2(W / 2, H * .3 + 50), Lang.t("clash_hint_b" if mine_blue else "clash_hint_r"), 20, Color(1, 1, 1, k), 0, 6, Color(0, 0, 0, k))
	elif live:
		var left: float = clampf(1.0 - (C.t - CL.intro) / CL.dur, 0, 1)
		pn.rect(W / 2 - 160, 96, 320, 10, Color(0, 0, 0, .4))
		pn.rect(W / 2 - 160, 96, 320 * left, 10, Color(1, .9, .5))
		var tx: float = W * .25 if mine_blue else W * .75
		ci.draw_set_transform(Vector2(tx, H * .62), 0, Vector2.ONE * (1.0 + .12 * pulse))
		text(ci, Vector2.ZERO, Lang.t("clash_tap"), 44, Color(1, 1, 1, .9), 0, 10, Color(0, 0, 0, .7))
		ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	else:
		var wtxt: String = Lang.t("clash_tie") if C.win < 0 else Lang.t("clash_blue" if C.win == 0 else "clash_red")
		text(ci, Vector2(W / 2, 248), wtxt, 40, Color(1, 1, 1, fade), 0, 12, Color(0, 0, 0, fade))

static func _calls(g, pn: Pen) -> void:
	var ci = pn.ci
	for c in g.calls:
		var k := smoothstep(0.0, .18, c.t)
		var a := k * (1.0 - smoothstep(1.1, 1.38, c.t))
		var left: bool = c.side != 1
		var x: float = 40 - (1 - k) * 200 if left else W - 40 + (1 - k) * 200
		var cy: float = 146.0 if left and not g.mp_playing else 124.0
		if g.coop and left: cy = 168.0 + (48.0 if c.side == 2 else 0.0)   # below player 2's bar
		ci.draw_set_transform_matrix(Transform2D(Vector2(1, 0), Vector2(-.2, 1), Vector2(x, cy)))
		var w = bold().get_string_size(c.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 28
		var bx = 0.0 if left else -w
		ci.draw_rect(Rect2(bx, -20, w, 40), Color(.08, .03, .04, .87 * a))
		ci.draw_rect(Rect2(0.0 if left else -6.0, -20, 6, 40), Color(c.col, a))
		text(ci, Vector2(16 if left else -16, 1), c.txt, 26, Color(c.col, a), -1 if left else 1)
		ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

static var _boss_f = null
static var _spar = null

## Loading-screen sparring: the two picked fighters, driven by a tiny AI, trade punches, kicks, blocks and jumps.
static func _spar_step(g, pn: Pen, a: float) -> void:
	var FT = preload("res://scripts/fighter.gd")
	var ids = [int(g.sel[0]), int(g.sel[1])]
	if _spar == null or _spar.ids != ids:
		var fa = FT.new(0, ids[0]); var fb = FT.new(1, ids[1])
		fa.x = -130.0; fb.x = 130.0
		for f in [fa, fb]:
			f.inv = []; f.cur = -1; f.equip()
			f.st = "idle"; f.t = 0.0; f.y = 0.0
		_spar = {ids=ids, F=[fa, fb], cd=[.6, 1.1], fx=[], blk=[0.0, 0.0]}
	var dt: float = min(.033, pn.ci.get_process_delta_time())
	var SF: Array = _spar.F
	for i in 2:
		var f = SF[i]
		var o = SF[1 - i]
		f.anim += dt
		f.t += dt
		f.flash = max(0.0, f.flash - dt)
		var d = absf(o.x - f.x)
		if f.st != "hurt":
			f.face = 1.0 if o.x > f.x else -1.0
		match f.st:
			"atk":
				f.vx *= exp(-10 * dt)
				if not f.hit_done and f.t >= f.A.a0 and f.t <= f.A.a1 and d < f.A.r + 10 and absf(o.y - f.y) < 70:
					f.hit_done = true
					var hp = Vector2((f.x + o.x) / 2, -110.0 + (30.0 if f.atk == "k" else 0.0))
					if o.st == "block":
						_spar.fx.append({p=hp, t=0.0, c=Color("#8ffff0"), b=true})
						o.vx = f.face * 90
						Sfx.play("blk", null, -16.0)
					else:
						o.st = "hurt"; o.t = 0.0; o.atk = ""
						o.hurt_v = "low" if f.atk == "k" and randf() < .5 else "high"
						o.vx = f.face * (f.A.kb * .9)
						o.flash = .1
						_spar.fx.append({p=hp, t=0.0, c=Color("#ffe14a"), b=false})
						Sfx.play(f.atk, null, -14.0)
				if f.t >= f.A.d:
					# chain into a follow-up now and then, like a real combo
					if f.hit_done and f.combo < 2 and randf() < .55:
						_spar_atk(f, "k" if randf() < .4 else "p", f.combo + 1)
					else:
						f.st = "idle"; f.atk = ""; f.t = 0.0
			"hurt":
				f.vx *= exp(-6 * dt)
				if f.t > .32: f.st = "idle"; f.t = 0.0
			"block":
				f.vx *= exp(-8 * dt)
				_spar.blk[i] -= dt
				if _spar.blk[i] <= 0: f.st = "idle"; f.t = 0.0
			_:
				_spar.cd[i] -= dt
				var want = 120.0 + (i * 12.0)
				# block a swing that is about to land
				if o.st == "atk" and o.t < o.A.a0 and d < o.A.r + 20 and randf() < .45 and f.y >= 0:
					f.st = "block"; f.t = 0.0; _spar.blk[i] = .35 + randf() * .25; f.vx = 0.0
				elif _spar.cd[i] <= 0 and f.y >= 0:
					_spar.cd[i] = .45 + randf() * .9
					var r = randf()
					if d > want + 40:
						f.vx = f.face * 230.0
					elif r < .55:
						_spar_atk(f, "k" if randf() < .35 else "p", 0)
					elif d < 90:
						f.vx = -f.face * 220.0
					elif r < .7:
						f.vy = -640.0; f.vx = f.face * 40.0
					elif r < .85:
						f.vx = -f.face * 180.0
					else:
						f.st = "block"; f.t = 0.0; _spar.blk[i] = .4
				elif d > want + 40 and f.y >= 0:
					f.vx = lerpf(f.vx, f.face * 200.0, min(1.0, dt * 6))
				elif f.y >= 0:
					f.vx *= exp(-5 * dt)
				f.st = "walk" if absf(f.vx) > 40 and f.st == "idle" or (f.st == "walk" and absf(f.vx) > 40) else ("idle" if f.st == "walk" else f.st)
		# simple physics on a small stage
		f.vy += 1900.0 * dt
		f.x = clampf(f.x + f.vx * dt, -250.0, 250.0)
		f.y = min(0.0, f.y + f.vy * dt)
		if f.y >= 0: f.vy = 0.0
		f.advance_stride(dt)
		var tg: Dictionary = f.target(false)
		var k = min(1.0, dt * 18.0)
		for key in D.POSE_KEYS:
			f.pose[key] += (tg[key] - f.pose[key]) * k
	# keep them apart
	if absf(SF[0].x - SF[1].x) < 80 and SF[0].y > -60 and SF[1].y > -60:
		var mid = (SF[0].x + SF[1].x) / 2
		var s0 = -1.0 if SF[0].x <= SF[1].x else 1.0
		SF[0].x = mid + s0 * 40; SF[1].x = mid - s0 * 40
	# draw: stage shadow, the two fighters, hit sparks
	var sc = .58
	var floor_y = 372.0
	var cx = W / 2
	pn.ellipse(Vector2(cx, floor_y + 4), 220, 16, Color(0, 0, 0, .07 * a))
	for f in SF:
		var sh = 1.0 - clampf(-f.y / 300.0, 0, .6)
		pn.ellipse(Vector2(cx + f.x * sc, floor_y + 2), 34 * sh, 6 * sh, Color(0, 0, 0, .16 * a))
	for f in SF:
		pn.push(Transform2D(0, Vector2(sc, sc), 0, Vector2(cx, floor_y - D.GY * sc)))
		Art.fighter(pn, f, false)
		pn.pop()
	for q in _spar.fx:
		q.t += dt
		var k2 = q.t / .25
		var p = Vector2(cx + q.p.x * sc, floor_y + q.p.y * sc)
		for j in 8:
			var ang = j * TAU / 8 + q.p.x
			pn.line(p + Vector2(cos(ang), sin(ang)) * (6 + k2 * 22), p + Vector2(cos(ang), sin(ang)) * (12 + k2 * 34), Color(q.c, (1 - k2) * a), 3)
		if not q.b:
			pn.circ(p, 10 * (1 - k2) + 2, Color(1, 1, 1, (1 - k2) * a))
	_spar.fx = _spar.fx.filter(func(q): return q.t < .25)

static func _spar_atk(f, k: String, c: int) -> void:
	f.atk = k
	f.A = D.ATK[k]
	f.t = 0.0
	f.hit_done = false
	f.combo = c
	f.cmb = ""
	f.av = randi() % 3
	f.st = "atk"
	f.vx = f.face * (70.0 if k == "p" else 30.0)

## Loading screen background: two families of slanted stripes (20 deg and 30 deg from the ground) that run
## forward without end, the steeper ones faster, like speed lines behind the sparring card.
static func _load_stripes(pn: Pen) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	for fam in [[20.0, 64.0, 14.0, 70.0, Color("#e9e1cf")], [30.0, 46.0, 6.0, 130.0, Color("#ddd3bd")]]:
		var run: float = H / tan(deg_to_rad(fam[0]))   # how far right a stripe leans over the screen height
		var gap: float = fam[1]
		var wd: float = fam[2]
		var off: float = fmod(now * fam[3], gap)
		var x: float = -run - gap + off
		while x < W + gap:
			pn.poly(PackedVector2Array([Vector2(x, H), Vector2(x + wd, H), Vector2(x + wd + run, 0), Vector2(x + run, 0)]), fam[4])
			x += gap

static func _loading(g, pn: Pen) -> void:
	var Ld: Dictionary = g.loading
	if Ld.get("boss", false):
		_loading_boss(g, pn)
		return
	if Ld.get("ship", false):
		SeaDraw.loading(g, pn, text)
		return
	var ci = pn.ci
	var e = func(t: float) -> float: return t * t * (3 - 2 * t)
	var k = 1.0
	var cl = 0.0
	var cr = W
	if Ld.ph == "in":
		k = e.call(min(1.0, Ld.t / .55)); cr = W * k
	elif Ld.ph == "out":
		k = e.call(min(1.0, Ld.t / .55)); cl = W * k
	if cl >= cr:
		return
	pn.rect(cl, 0, cr - cl, H, PAPER)
	var full = cl <= 0 and cr >= W
	if full:
		_load_stripes(pn)
		pn.rect(40, 40, W - 80, H - 80, Color(PAPER, .9))
		pn.outline(PackedVector2Array([Vector2(40, 40), Vector2(W - 40, 40), Vector2(W - 40, H - 40), Vector2(40, H - 40)]), INK, 3)
	var a = 1.0
	if Ld.ph == "in": a = clampf((Ld.t - .5) / .3, 0, 1)
	elif Ld.ph == "out": a = max(0.0, 1 - k * 3)
	if a <= 0:
		return
	pn.alpha = a
	text(ci, Vector2(W / 2, 98), Lang.t("tip_n", {n=Ld.n + 1}), 15, Color(.42, .39, .34, a), 0, 0)
	_spar_step(g, pn, a)
	var tip: String = Lang.arr("tips")[Ld.n].format(g.names())
	var font = ThemeDB.fallback_font
	var words = tip.split(" ")
	var line = ""
	var lines = []
	for w in words:
		var t2 = (line + " " + w) if line != "" else w
		if font.get_string_size(t2, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x > W - 200:
			lines.append(line); line = w
		else:
			line = t2
	lines.append(line)
	for i in lines.size():
		text(ci, Vector2(W / 2, 404 + i * 25), lines[i], 17, Color(INK, a), 0, 0, Color.BLACK, font)
	var p: float = min(1.0, Ld.done)
	pn.rect(W / 2 - 150, H - 86, 300, 8, Color("#ded5c4"))
	pn.rect(W / 2 - 150, H - 86, 300 * p, 8, INK)
	var lt = Lang.t("load_assets", {n=int(p * 100)}) if p < 1.0 else Lang.t("load_ready")
	text(ci, Vector2(W / 2, H - 64), lt, 13, Color(.42, .39, .34, a), 0, 0, Color.BLACK, font)
	# VS strip with the selected fighters' names in their colours
	var c0: Dictionary = D.CHARS[g.sel[0]]
	var c1: Dictionary = D.CHARS[g.sel[1]]
	var vs_y = 68.0
	var sub = Lang.t("boss_back", g.names()) if Ld.get("back", false) else ""
	text(ci, Vector2(W / 2 - 48, vs_y), Lang.t("n_" + c0.key), 24, Color(c0.acc.darkened(.3), a), 1)
	text(ci, Vector2(W / 2, vs_y), Lang.t("vs"), 13, Color(.42, .39, .34, a), 0)
	text(ci, Vector2(W / 2 + 48, vs_y), Lang.t("n_" + c1.key), 24, Color(c1.acc.darkened(.3), a), -1)
	if sub != "":
		text(ci, Vector2(W / 2, 376), sub, 13, Color(.42, .39, .34, a), 0, 0, Color.BLACK, font)
	pn.alpha = 1.0

# =============================== hell map ===============================
static func _hell(g, pn: Pen, dt: float, now: float) -> void:
	var ci = pn.ci
	var T: Dictionary = g.T
	var sky: Array = T.sky
	var stops = [0.0, 150.0, 300.0, 430.0]
	for i in 3:
		_band(ci, stops[i], stops[i + 1], sky[i], sky[i + 1])
	_band(ci, 430, 445, sky[3], sky[3])
	var pulse = .8 + .2 * sin(now * 1.7)
	for i in 6:
		pn.circ(Vector2(480, 470), 520 - i * 70, Color(1, .3, .05, .035 * pulse))
	if not SC.has("hell"):
		var ash = []
		for i in 40: ash.append({x=randf() * W, y=randf() * H, v=20 + randf() * 30, s=1 + randf() * 1.6, p=randf() * 9})
		var smoke = []
		for i in 6: smoke.append({x=i * 180 + randf() * 60, y=40 + randf() * 120, s=.8 + randf() * .9, v=8 + randf() * 10})
		SC["hell"] = {ash=ash, smoke=smoke, sparks=[], bubbles=[], erupt=[]}
	var HS: Dictionary = SC.hell
	# volcanoes with glowing lava streams
	var far = PackedVector2Array([Vector2(-60, 430), Vector2(40, 360), Vector2(120, 300), Vector2(170, 252), Vector2(222, 254), Vector2(262, 300), Vector2(380, 360), Vector2(520, 336), Vector2(640, 276), Vector2(702, 232), Vector2(760, 234), Vector2(830, 286), Vector2(1020, 370), Vector2(1020, 430)])
	pn.poly(far, T.far)
	for v in [[196.0, 253.0, -1.0], [731.0, 233.0, 1.0]]:
		var pts = PackedVector2Array()
		for i in 12:
			pts.append(Vector2(v[0] + v[2] * (i * 7 + sin(i * 1.3) * 6), v[1] + i * 15))
		var lg = .6 + .4 * sin(now * 2 + v[0])
		pn.polyline(pts, Color(1, .35, .05, .35 * lg), 9)
		pn.polyline(pts, Color(1, .7, .2, .8 * lg), 3)
		pn.ellipse(Vector2(v[0], v[1] + 2), 26, 6, Color(1, .55, .1, .8))
		if randf() < dt * 6:
			HS.erupt.append({x=v[0], y=v[1], vx=(randf() - .5) * 120, vy=-140 - randf() * 160, t=0.0})
	for e in HS.erupt:
		e.t += dt; e.vy += 260 * dt; e.x += e.vx * dt; e.y += e.vy * dt
		pn.circ(Vector2(e.x, e.y), 3.0, Color(1, .6 + .3 * randf(), .15, max(0.0, 1 - e.t / 1.6)))
	HS.erupt = HS.erupt.filter(func(e): return e.t < 1.6)
	# drifting smoke
	for c in HS.smoke:
		c.x += c.v * dt
		if c.x > W + 160: c.x = -160
		for b in [Vector3(0, 0, 30), Vector3(28, -12, 34), Vector3(58, 0, 26), Vector3(30, 10, 28)]:
			pn.circ(Vector2(c.x + b.x * c.s, c.y + b.y * c.s), b.z * c.s, T.cloud)
	# black spires with red rim light
	var mid = PackedVector2Array([Vector2(-60, 440), Vector2(-60, 360), Vector2(30, 350), Vector2(60, 300), Vector2(86, 352), Vector2(260, 370), Vector2(300, 320), Vector2(330, 372), Vector2(600, 380), Vector2(640, 316), Vector2(668, 300), Vector2(690, 372), Vector2(880, 364), Vector2(910, 296), Vector2(940, 360), Vector2(1020, 360), Vector2(1020, 440)])
	pn.poly(mid, T.mid)
	for e in [[30, 350, 60, 300], [60, 300, 86, 352], [260, 370, 300, 320], [300, 320, 330, 372], [640, 316, 668, 300], [668, 300, 690, 372], [880, 364, 910, 296], [910, 296, 940, 360]]:
		pn.line(Vector2(e[0], e[1]), Vector2(e[2], e[3]), Color(1, .35, .1, .45), 2, false)
	# lavafalls at the sides
	for lx in [14.0, 946.0]:
		for i in 5:
			var off = fmod(now * 90 + i * 30, 150)
			pn.rect(lx - 10 + i * 4, 300, 4, 205, Color(1, .4 + i * .08, .08, .85))
			pn.rect(lx - 10 + i * 4, 300 + off, 4, 18, Color(1, .9, .5, .7))
	# obsidian floor with pulsing cracks
	var gr: Array = T.gr
	_band(ci, 420, 470, gr[0], gr[1])
	_band(ci, 470, 520, gr[1], gr[2])
	pn.rect(-60, 420, W + 120, 3, Color(1, .4, .1, .45))
	var cp = .55 + .45 * sin(now * 3.0)
	for c in [[[40, 440], [90, 452], [130, 446], [170, 470]], [[300, 430], [330, 450], [380, 455], [400, 482]], [[560, 438], [600, 460], [590, 488]], [[700, 450], [760, 445], [800, 470], [860, 476]], [[200, 495], [240, 488], [290, 500]], [[640, 498], [690, 492], [740, 502]]]:
		var pts = PackedVector2Array()
		for q in c: pts.append(Vector2(q[0], q[1]))
		pn.polyline(pts, Color(1, .35, .05, .35 * cp), 6)
		pn.polyline(pts, Color(1, .75, .25, .9 * cp), 2)
	# lava river in the foreground
	var top = PackedVector2Array()
	for i in 41:
		var x = -60 + i * 27.0
		top.append(Vector2(x, 512 + sin(x * .035 + now * 2.2) * 4 + sin(x * .09 - now * 3.1) * 2))
	var river = top.duplicate()
	river.append(Vector2(1020, 620))
	river.append(Vector2(-60, 620))
	pn.poly(river, Color("#d8400c"))
	_band(ci, 524, 600, Color(1, .45, .08, .0), Color(.75, .12, .02, .8))
	pn.polyline(top, Color(1, .85, .4), 3)
	for i in 9:
		var cx2 = fmod(i * 131.0 + now * (18 + i * 3), W + 80) - 40
		pn.ellipse(Vector2(cx2, 528 + (i % 3) * 6), 18 + (i % 4) * 6, 3, Color(.35, .06, .02, .55))
	if randf() < dt * 5:
		HS.bubbles.append({x=randf() * W, t=0.0, r=4 + randf() * 6})
	for b in HS.bubbles:
		b.t += dt
		var k = b.t / .6
		if k < .7:
			pn.circ(Vector2(b.x, 520 - k * 6), b.r * (k / .7), Color(1, .75, .3, .9))
		else:
			pn.ring(Vector2(b.x, 516), b.r * (1 + (k - .7) * 4), Color(1, .8, .4, 1 - k), 2)
	HS.bubbles = HS.bubbles.filter(func(b): return b.t < .6)
	# rising sparks and falling ash
	if randf() < dt * 14:
		HS.sparks.append({x=randf() * W, y=520.0, vx=(randf() - .5) * 30, vy=-60 - randf() * 90, t=0.0})
	for e in HS.sparks:
		e.t += dt; e.x += e.vx * dt + sin(e.t * 5 + e.x) * .5; e.y += e.vy * dt
		pn.circ(Vector2(e.x, e.y), 1.8, Color(1, .65, .2, max(0.0, 1 - e.t / 3.0)))
	HS.sparks = HS.sparks.filter(func(e): return e.t < 3.0)
	for a in HS.ash:
		a.y += a.v * dt; a.x += sin(now + a.p) * 10 * dt
		if a.y > 512: a.y = -5; a.x = randf() * W
		pn.circ(Vector2(a.x, a.y), a.s, Color(.55, .5, .5, .5))


## Loading screen into the hell pit: burgundy wipe, the boss portrait in flames, a throwables tip.
static func _loading_boss(g, pn: Pen) -> void:
	var Ld: Dictionary = g.loading
	var ci = pn.ci
	var e = func(t: float) -> float: return t * t * (3 - 2 * t)
	var k = 1.0
	var cl = 0.0
	var cr = W
	if Ld.ph == "in":
		k = e.call(min(1.0, Ld.t / .55)); cr = W * k
	elif Ld.ph == "out":
		k = e.call(min(1.0, Ld.t / .55)); cl = W * k
	if cl >= cr:
		return
	var bch: Dictionary = D.char_of(g.boss_id)
	var GL: Color = bch.acc
	var BG = bch.tint.darkened(.85)
	var INK2 = GL.lightened(.35)
	pn.rect(cl, 0, cr - cl, H, BG)
	# burning edge of the wipe
	if Ld.ph == "in" and cr < W:
		pn.rect(cr - 6, 0, 6, H, GL)
		pn.rect(cr - 22, 0, 16, H, Color(GL, .35))
	elif Ld.ph == "out" and cl > 0:
		pn.rect(cl, 0, 6, H, GL)
	var full = cl <= 0 and cr >= W
	var now: float = g.now
	if full:
		for i in range(int(-H), int(W), 26):
			pn.line(Vector2(i, H), Vector2(i + H, 0), BG.lightened(.06), 2, false)
		pn.rect(40, 40, W - 80, H - 80, BG)
		pn.outline(PackedVector2Array([Vector2(40, 40), Vector2(W - 40, 40), Vector2(W - 40, H - 40), Vector2(40, H - 40)]), GL.darkened(.45), 3)
		# rising embers
		for i in 34:
			var x = 60.0 + fmod(i * 137.0, W - 120)
			var y = H - 50 - fmod(now * (40 + (i % 5) * 18) + i * 57, H - 110)
			pn.circ(Vector2(x, y), 1.5 + (i % 3), Color(GL.lightened((i % 4) * .1), .7))
	var a = 1.0
	if Ld.ph == "in": a = clampf((Ld.t - .5) / .3, 0, 1)
	elif Ld.ph == "out": a = max(0.0, 1 - k * 3)
	if a <= 0:
		return
	pn.alpha = a
	text(ci, Vector2(W / 2, 80), Lang.t("arena_" + bch.arena), 30, Color(INK2, a), 0, 0)
	if _boss_f == null or _boss_f.id != g.boss_id:
		_boss_f = preload("res://scripts/fighter.gd").new(1, g.boss_id)
		_boss_f.x = 0.0
		_boss_f.face = -1.0
	_boss_f.anim = now
	if bch.key == "confetti":
		_confetti_intro(g, pn, Ld, GL, a)
		text(ci, Vector2(W / 2, 118), Lang.t("n_" + bch.key) + " · " + Lang.t("d_" + bch.key), 16, Color(GL, a), 0, 0)
		_boss_tip(g, pn, Ld, bch, BG, GL, a)
		return
	_boss_f.pose = _boss_f.target(false)
	var pulse = .8 + .2 * sin(now * 3)
	for i in 7:
		pn.circ(Vector2(W / 2, 255), 150 - i * 18, Color(GL.lightened(i * .04), .07 * pulse))
	for i in 5:
		pn.ellipse(Vector2(W / 2, 360), 190 - i * 30, 28 - i * 4, Color(GL, .12 * pulse))
	var sc = .72
	pn.push(Transform2D(0, Vector2(sc, sc), 0, Vector2(W / 2, 362 - D.GY * sc)))
	Art.fighter(pn, _boss_f, false)
	pn.pop()
	text(ci, Vector2(W / 2, 118), Lang.t("n_" + bch.key) + " · " + Lang.t("d_" + bch.key), 16, Color(GL, a), 0, 0)
	_boss_tip(g, pn, Ld, bch, BG, GL, a)

## Boss loading screen footer: the how-to-beat-it tip and the progress bar.
static func _boss_tip(g, pn: Pen, Ld: Dictionary, bch: Dictionary, BG: Color, GL: Color, a: float) -> void:
	var ci = pn.ci
	var font = ThemeDB.fallback_font
	var words = Lang.t("btip_" + bch.key).split(" ")
	var line = ""
	var lines = []
	for w in words:
		var t2 = (line + " " + w) if line != "" else w
		if font.get_string_size(t2, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x > W - 200:
			lines.append(line); line = w
		else:
			line = t2
	lines.append(line)
	for i in lines.size():
		text(ci, Vector2(W / 2, 404 + i * 25), lines[i], 17, Color(1, .9, .8, a), 0, 0, Color.BLACK, font)
	var p: float = min(1.0, Ld.done)
	pn.rect(W / 2 - 150, H - 86, 300, 8, BG.lightened(.1))
	pn.rect(W / 2 - 150, H - 86, 300 * p, 8, GL)
	var la = g.names()
	la["a"] = Lang.t("arena_" + bch.arena)
	text(ci, Vector2(W / 2, H - 64), Lang.t("boss_load", la), 13, Color(GL.lightened(.3), a * .8), 0, 0, Color.BLACK, font)
	pn.alpha = 1.0

## Confetti's entrance, played on the loading screen: a gift box shakes, the lid blows off in a burst of confetti,
## the clown springs out, winds up a teeth box that runs off chattering, then shows off the toy blaster.
static func _confetti_intro(g, pn: Pen, Ld: Dictionary, GL: Color, a: float) -> void:
	var ct: float = Ld.t if Ld.ph == "in" else (Ld.t + .95 if Ld.ph == "hold" else 9.0)
	var now: float = g.now
	var bf = _boss_f
	var sc = .55
	var floor_y = 368.0
	var cx = W / 2 - 60.0
	var to_scr = func(p: Vector2) -> Vector2: return Vector2(cx + p.x * sc, floor_y + p.y * sc)
	# stage: spotlight cone and a round rug
	var spot = clampf(ct / .6, 0, 1)
	pn.poly(PackedVector2Array([Vector2(cx - 20, 40), Vector2(cx + 20, 40), Vector2(cx + 150, floor_y), Vector2(cx - 150, floor_y)]), Color(1, .95, .7, .07 * spot))
	pn.ellipse(Vector2(cx, floor_y + 4), 170, 22, Color(1, .95, .7, .12 * spot))
	pn.ellipse(Vector2(cx, floor_y + 4), 140, 16, Color("#b8283a"))
	pn.ellipse(Vector2(cx, floor_y + 2), 128, 12, Color("#ffd23a").darkened(.2))
	var pop_t = 1.5
	# the gift box (before the pop) / the open box with a spring (after)
	var shake_k = clampf(ct / pop_t, 0, 1)
	var jig = sin(now * (20.0 + 30.0 * shake_k)) * 4.0 * shake_k * shake_k
	var box_w = 100.0
	var box_h = 84.0
	var bx = cx - box_w / 2 + jig
	var by = floor_y - box_h
	if ct < 2.6:
		var fade = 1.0 if ct < 2.3 else 1.0 - (ct - 2.3) / .3
		pn.rect(bx, by, box_w, box_h, Color(Color("#ff6aa8"), fade))
		pn.rect(bx + box_w / 2 - 9, by, 18, box_h, Color(Color("#ffd23a"), fade))
		pn.rect(bx, by + 12, box_w, 6, Color(Color("#ffffff"), .25 * fade))
		if ct < pop_t:
			# lid with a bow
			var lift = -absf(sin(now * 22.0)) * 6.0 * shake_k
			pn.rect(bx - 8, by - 20 + lift, box_w + 16, 22, Color("#ff4a8a"))
			pn.rect(bx + box_w / 2 - 9, by - 20 + lift, 18, 22, Color("#ffd23a"))
			pn.ellipse(Vector2(bx + box_w / 2 - 16, by - 30 + lift), 16, 10, Color("#ffd23a"), -.4)
			pn.ellipse(Vector2(bx + box_w / 2 + 16, by - 30 + lift), 16, 10, Color("#ffd23a"), .4)
			if shake_k > .4:
				text(pn.ci, Vector2(bx + box_w + 20, by - 40 - sin(now * 6) * 4), "?", 30, Color(GL, a * (shake_k - .4) / .6), 0, 4, Color(.1, 0, .1))
		else:
			# the lid flies off spinning
			var lt = ct - pop_t
			var lp = Vector2(bx + box_w / 2 + lt * 260, by - 30 - lt * 520 + lt * lt * 700)
			pn.push(Transform2D(lt * 9.0, lp))
			pn.rect(-(box_w + 16) / 2, -11, box_w + 16, 22, Color("#ff4a8a"))
			pn.rect(-9, -11, 18, 22, Color("#ffd23a"))
			pn.pop()
	# the clown: springs out of the box, hops down, winds a teeth box, then fires the blaster
	if ct >= pop_t:
		var u = ct - pop_t
		var spring_h = 0.0
		if u < .9:
			spring_h = (1.0 - exp(-u * 6.0) * cos(u * 22.0)) * 40.0
			bf.st = "hurt" if u < .15 else "idle"
			bf.hurt_v = "high"
			bf.x = 0.0
			bf.y = 0.0
			var top = Vector2(cx, by)
			var pts = PackedVector2Array()
			for i in 13:
				pts.append(top + Vector2((8.0 if i % 2 == 0 else -8.0) if i > 0 and i < 12 else 0.0, -spring_h * i / 12.0))
			pn.polyline(pts, Color("#c8c8d0"), 4)
			_draw_bf(pn, bf, Vector2(cx, by - spring_h), sc)
		else:
			var v = u - .9
			if v < .45:
				# hop down in front of the box
				var k = v / .45
				var hp = Vector2(cx, by - 40.0).lerp(Vector2(cx + 110.0, floor_y), k) + Vector2(0, -sin(k * PI) * 90.0)
				bf.st = "idle"; bf.y = -40.0; bf.vy = -300.0 if k < .5 else 300.0
				_draw_bf(pn, bf, hp, sc)
			else:
				var w = v - .45
				bf.y = 0.0; bf.vy = 0.0
				var px = Vector2(cx + 110.0, floor_y)
				if w < 1.0:
					bf.st = "wind"; bf.t = w * .8 / .8 if w < .8 else .85
					bf.face = -1.0
				elif w < 2.3:
					bf.st = "blast"; bf.t = .2 + fmod(w - 1.0, .6) if w < 2.2 else .2
					bf.face = -1.0
				else:
					bf.st = "idle"; bf.t = 0.0
					bf.face = -1.0
				_draw_bf(pn, bf, px, sc)
				# the wound-up box runs off to the left, chattering
				if w >= .8:
					var bt = w - .8
					var bpx = px.x - 70 - bt * 120.0
					if bpx > 60:
						Art.teeth_box(pn, Vector2(bpx, floor_y - absf(sin(bt * 14.0)) * 5.0), -1.0, bt, bt * 16.0, .9)
				# laser shots streaking left across the stage
				if w >= 1.0 and w < 2.6:
					for k2 in 4:
						var lt2 = fmod(w - 1.0 - k2 * .15, .6)
						if w - 1.0 - k2 * .15 < 0 or w - 1.0 - k2 * .15 > 1.4: continue
						var hx = px.x - 70 - lt2 * 1400.0
						var hy = floor_y - 96 + k2 % 2 * 8
						if hx > 50:
							pn.line(Vector2(hx + 60, hy), Vector2(hx, hy), Color(.3, 1, .8, .35 * a), 12)
							pn.line(Vector2(hx + 60, hy), Vector2(hx, hy), Color(.6, 1, .9, a), 4)
		# the burst of confetti from the box
		for i in 70:
			var h1 = fmod(sin(i * 12.9898) * 43758.5453, 1.0)
			var h2 = fmod(sin(i * 78.233) * 12345.678, 1.0)
			var ang = -PI / 2 + (absf(h1) - .5) * 2.2
			var sp = 260.0 + absf(h2) * 420.0
			var cp = Vector2(cx + cos(ang) * sp * u * .6 + sin(u * 5.0 + i) * 14.0, by + sin(ang) * sp * min(u, .7) + max(0.0, u - .3) * 120.0)
			if cp.y > floor_y or u > 4.0: continue
			var col = [Color("#ff4a6a"), Color("#ffd23a"), Color("#4ad8ff"), Color("#7aff6a"), Color("#c46aff"), Color("#ffffff")][i % 6]
			pn.push(Transform2D(u * 6.0 + i, cp))
			var cw = absf(cos(u * 9.0 + i)) * 6.0 + 1.0
			pn.rect(-cw / 2, -3, cw, 6, Color(col, a * clampf(4.0 - u, 0, 1)))
			pn.pop()
		if u < .25:
			pn.circ(Vector2(cx, by), 40 + u * 400, Color(1, 1, .8, (1.0 - u / .25) * .5))
	# the name slams in once the blaster is out
	var nt = ct - (pop_t + 2.35)
	if nt > 0:
		var bump = 1.0 + max(0.0, .5 - nt) * 1.4
		text(pn.ci, Vector2(W / 2 + 250, 230), Lang.t("n_confetti").to_upper(), int(40 * bump), Color("#fff27a", a * clampf(nt / .15, 0, 1)), 0, 8, Color("#a8282a"))

static func _draw_bf(pn: Pen, bf, feet: Vector2, sc: float) -> void:
	var y0 = bf.y
	bf.y = 0.0 if bf.st != "idle" or y0 >= -2 else y0
	bf.pose = bf.target(false)
	bf.y = 0.0
	pn.push(Transform2D(0, Vector2(sc, sc), 0, feet - Vector2(0, D.GY * sc)))
	Art.fighter(pn, bf, false)
	pn.pop()
	bf.y = y0


static func _coin(pn: Pen, c: Vector2, r: float) -> void:
	pn.circ(c, r, Color("#b8860b"))
	pn.circ(c, r * .78, Color("#ffd24a"))
	pn.rect(c.x - r * .18, c.y - r * .5, r * .36, r, Color("#b8860b"))

## Revive offer: fixed price, a countdown and the revives left for this match.
static func _revive_panel(g, pn: Pen) -> void:
	var ci = pn.ci
	var k := smoothstep(0.0, .35, g.pT)
	pn.rect(0, 0, W, H, Color(.05, .02, .03, .5 * k))
	var w = 420.0
	var h = 190.0
	var x = W / 2 - w / 2
	var y = H / 2 - h / 2 + (1 - k) * 30
	pn.rrect(x, y, w, h, 16, Color(.1, .05, .08, .94 * k))
	pn.outline(Pen.rrect_pts(x, y, w, h, 16), Color(1, .82, .3, k), 2)
	var left = max(0.0, D.REVIVE_WAIT - g.pT)
	var frac = left / D.REVIVE_WAIT
	var c = Vector2(W / 2, y + 62)
	pn.ring(c, 34, Color(1, 1, 1, .15 * k), 6)
	pn.ci.draw_arc(c, 34, -PI / 2, -PI / 2 + TAU * frac, 48, Color(1, .82, .3, k), 6, true)
	text(ci, c, str(int(ceil(left))), 34, Color(1, .95, .8, k))
	text(ci, Vector2(W / 2, y + 122), Lang.t("revive_q", {b=Lang.bunty(D.REVIVE_PRICE)}), 20, Color("#ffd24a", k))
	text(ci, Vector2(W / 2, y + 150), Lang.t("revive_keys_touch" if g.ui.touch else "revive_keys"), 14, Color(1, .9, .85, k))
	text(ci, Vector2(W / 2, y + 172), Lang.t("revive_left", {n=D.REVIVE_MAX - g.revives}) + "   ·   " + Lang.t("balance", {n=g.bunty}), 12, Color(.8, .7, .7, k))

## Boss leap target (on the ground) and landing shockwaves.
static func _leap_fx(g, pn: Pen, now: float) -> void:
	for f in g.F:
		if f.st == "leap" and not f.leap.is_empty():
			var L: Dictionary = f.leap
			var r: float = D.LEAP.r
			var k = clampf(L.t / D.LEAP.prep, 0, 1) if L.ph == "prep" else 1.0
			var air_k = clampf(L.t / D.LEAP.air, 0, 1) if L.ph == "air" else 0.0
			var pulse = .6 + .4 * sin(now * (14.0 + air_k * 20.0))
			pn.ellipse(Vector2(L.tx, GY + 2), r * k, 16 * k, Color(1, .15, .05, .4 * pulse))
			pn.ellipse(Vector2(L.tx, GY + 2), r * k * air_k, 16 * k * air_k, Color(1, .3, .05, .35))
			var pts = Pen.ellipse_pts(Vector2(L.tx, GY + 2), r * k, 16 * k, 0.0, 0.0, TAU, 40)
			pn.outline(pts, Color(1, .45, .15, pulse), 5)
			text(pn.ci, Vector2(L.tx, GY - 18 - 6 * pulse), "!", 26, Color(1, .4, .2, k), 0, 6, Color(.2, .03, .02))
	for sw in g.shock:
		var q = sw.t / .6
		pn.ellipse(Vector2(sw.x, GY + 2), 40 + q * 260, 10 + q * 26, Color(1, .55, .2, .0))
		var pts2 = Pen.ellipse_pts(Vector2(sw.x, GY + 2), 40 + q * 260, 10 + q * 26, 0.0, 0.0, TAU, 48)
		pn.outline(pts2, Color(1, .6, .25, 1 - q), 6 * (1 - q) + 1)

## Revive: a pillar of light over the rising fighter.
static func _rise_fx(g, pn: Pen) -> void:
	for f in g.F:
		if f.st == "rise":
			var k = clampf(1.0 - absf(f.t - .55) / .6, 0, 1)
			for i in 6:
				var w = 90 - i * 14
				pn.rect(f.x - w / 2, 0, w, GY, Color(1, .92, .55, .07 * k))
			pn.ellipse(Vector2(f.x, GY), 90, 14, Color(1, .9, .5, .35 * k))
		if f.shield_t > 0 and f.st != "rise":
			var a = clampf(f.shield_t, 0, 1) * (.5 + .5 * sin(Time.get_ticks_msec() * .02))
			pn.ellipse(Vector2(f.x, GY + f.y - 110), 70, 130, Color(1, .9, .5, .07 * a))


# =============================== other arenas ===============================
static func _alt_sky(g, pn: Pen) -> void:
	var sky: Array = g.T.sky
	var stops = [0.0, .45 * 430, .78 * 430, 430.0]
	for i in 3:
		_band(pn.ci, stops[i], stops[i + 1], sky[i], sky[i + 1])
	_band(pn.ci, 430, 445, sky[3], sky[3])
	if g.T.star > .02:
		for i in 60:
			pn.rect(float((i * 197) % 960), float((i * 83) % 220), 1.5, 1.5, Color(1, 1, 1, (.2 + (i % 5) * .12) * g.T.star))

static func _ground(g, pn: Pen) -> void:
	var gr: Array = g.T.gr
	_band(pn.ci, 420, 420 + 120 * .4, gr[0], gr[1])
	_band(pn.ci, 420 + 120 * .4, H + 60, gr[1], gr[2])
	pn.rect(-60, 420, W + 120, 5, Color(1, 1, 1, .13))

static func _hills(pn: Pen, base: float, amp: float, seed: float, col: Color, step := 40.0) -> void:
	var pts = PackedVector2Array([Vector2(-60, H)])
	var x = -60.0
	while x <= W + 60:
		var y = base - amp * (.55 + .45 * sin(x * .011 + seed) * cos(x * .0047 + seed * 2.0)) - absf(sin(x * .031 + seed)) * amp * .25
		pts.append(Vector2(x, y))
		x += step
	pts.append(Vector2(W + 60, H))
	pn.poly(pts, col)

## Snow pass: jagged blue peaks, pine forest, frozen lake, steady snowfall.
static func _snow(g, pn: Pen, dt: float, now: float) -> void:
	var T: Dictionary = g.T
	# distant peaks with snow caps
	for pk in [[80, 250, 170], [260, 200, 200], [470, 230, 190], [690, 190, 220], [900, 240, 180]]:
		var x: float = pk[0]; var y: float = pk[1]; var w: float = pk[2]
		pn.poly(PackedVector2Array([Vector2(x - w, 440), Vector2(x, y), Vector2(x + w, 440)]), T.far)
		pn.poly(PackedVector2Array([Vector2(x - w * .28, y + (440 - y) * .28), Vector2(x, y), Vector2(x + w * .28, y + (440 - y) * .28), Vector2(x + w * .1, y + (440 - y) * .22), Vector2(x - w * .05, y + (440 - y) * .3)]), Color(1, 1, 1, .85))
	_hills(pn, 400, 50, 1.7, T.mid)
	# pines
	for i in 16:
		var px = float((i * 137) % 1000) - 20
		var ph = 60.0 + float((i * 53) % 50)
		var py = 395.0 + float((i * 29) % 18)
		pn.rect(px - 3, py - 8, 6, 12, Color("#2a2420"))
		for l in 3:
			var ly = py - 6 - l * ph * .28
			var lw = (22.0 - l * 6) * ph / 80.0
			pn.tri(Vector2(px - lw, ly), Vector2(px, ly - ph * .42), Vector2(px + lw, ly), Color("#2c4a3e"))
			pn.tri(Vector2(px - lw * .8, ly - 2), Vector2(px, ly - ph * .42), Vector2(px - lw * .1, ly - ph * .25), Color(1, 1, 1, .7))
	_ground(g, pn)
	# frozen lake strip with glints
	pn.ellipse(Vector2(480, 500), 380, 22, Color(.75, .9, 1, .45))
	for i in 6:
		var gx = 180.0 + i * 110 + sin(now * .7 + i) * 10
		pn.line(Vector2(gx, 496), Vector2(gx + 26, 496), Color(1, 1, 1, .5 + .3 * sin(now * 2 + i)), 2)
	for r in [Vector3(130, 520, 16), Vector3(560, 515, 12), Vector3(830, 528, 18)]:
		pn.ellipse(Vector2(r.x, r.y), r.z, r.z * .4, Color("#ffffff"))
	# snowfall
	if not SC.has("snow"):
		SC["snow"] = []
		for i in 110:
			SC.snow.append({x=randf() * W, y=randf() * H, s=1.0 + randf() * 2.5, v=30 + randf() * 50, p=randf() * 6})
	for f in SC.snow:
		f.y += f.v * dt
		f.x += sin(now + f.p) * 18 * dt - 12 * dt
		if f.y > H + 5: f.y = -5; f.x = randf() * W
		if f.x < -5: f.x = W + 5
		pn.circ(Vector2(f.x, f.y), f.s, Color(1, 1, 1, .8))

## Confetti's big top: striped tent walls, string lights, sweeping spotlights, a crowd in the stands, a sawdust ring.
static func _circus(g, pn: Pen, dt: float, now: float) -> void:
	var T: Dictionary = g.T
	# tent canvas: alternating stripes converging to the centre pole
	for i in 14:
		var x0 = -80.0 + i * 80
		var c = Color("#b8283a") if i % 2 == 0 else Color("#f0e2c8")
		pn.poly(PackedVector2Array([Vector2(480, -40), Vector2(x0, 330), Vector2(x0 + 80, 330)]), Color(c.lerp(T.sky[1], .55), 1))
	# scalloped valance under the roof
	for i in 17:
		var x = -20.0 + i * 60
		pn.ellipse(Vector2(x + 30, 330), 30, 16, Color("#ffd23a").darkened(.35), 0, 0, PI)
		pn.ellipse(Vector2(x + 30, 328), 26, 12, Color("#ff4a6a").darkened(.3), 0, 0, PI)
	# string lights in sagging arcs
	for row in 2:
		var y0 = 120.0 + row * 90
		for i in 24:
			var x = 20.0 + i * 40
			var sag = sin((x / W) * PI) * 40.0 + y0
			var on = int(now * 3.0 + i + row) % 3 != 0
			var lc = [Color("#ff4a6a"), Color("#ffd23a"), Color("#4ad8ff"), Color("#7aff6a")][(i + row) % 4]
			pn.circ(Vector2(x, sag), 9 if on else 5, Color(lc, .25 if on else .1))
			pn.circ(Vector2(x, sag), 3.5, lc if on else lc.darkened(.5))
	# tent poles
	for px in [150.0, 810.0]:
		pn.rect(px - 7, 60, 14, 380, Color("#5a3a2a"))
		pn.rect(px - 7, 60, 4, 380, Color(1, 1, 1, .12))
	# stands with a bobbing crowd
	pn.rect(-60, 340, W + 120, 90, T.mid)
	for r in 3:
		pn.rect(-60, 350 + r * 26, W + 120, 4, T.strata)
		for i in 34:
			var x = -10.0 + i * 30 + (r % 2) * 15
			var bob = absf(sin(now * (3.0 + (i % 5)) + i * 1.7 + r)) * (5.0 if g.ph == "fight" else 2.0)
			var hc = T.far.lightened(.05 + (i % 4) * .04)
			pn.circ(Vector2(x, 340 + r * 26 - bob), 8, hc)
			pn.rect(x - 9, 346 + r * 26 - bob, 18, 14, hc)
	# sweeping spotlights
	for k in 2:
		var ang = sin(now * (.6 + k * .25) + k * 2.0) * .45
		var top = Vector2(300.0 + k * 360, -10)
		var hit = top + Vector2(sin(ang), cos(ang)) * 470.0
		pn.poly(PackedVector2Array([top + Vector2(-8, 0), top + Vector2(8, 0), hit + Vector2(70, 0), hit + Vector2(-70, 0)]), Color(1, .95, .7, .07))
		pn.ellipse(Vector2(hit.x, 440), 80, 14, Color(1, .95, .7, .12))
	# sawdust ring
	_ground(g, pn)
	pn.ellipse(Vector2(480, 470), 470, 46, Color(.9, .75, .5, .25))
	pn.rect(-60, 420, W + 120, 8, Color("#b8283a"))
	pn.rect(-60, 420, W + 120, 3, Color("#ffd23a"))
	for i in 40:
		var sx = float((i * 157) % 1000) - 20
		var sy = 440.0 + float((i * 71) % 90)
		pn.rect(sx, sy, 3, 2, Color(1, .9, .6, .35))
	# loose balloons drifting up
	if not SC.has("balloons"):
		SC["balloons"] = []
		for i in 7:
			SC.balloons.append({x=randf() * W, y=randf() * 400, v=14 + randf() * 14, c=i % 4, p=randf() * 6})
	for b in SC.balloons:
		b.y -= b.v * dt
		if b.y < -60: b.y = 460; b.x = randf() * W
		var bc = [Color("#ff4a6a"), Color("#ffd23a"), Color("#4ad8ff"), Color("#7aff6a")][b.c]
		var bx = b.x + sin(now * .9 + b.p) * 12
		pn.line(Vector2(bx, b.y + 16), Vector2(bx + sin(now * 2 + b.p) * 5, b.y + 46), Color(1, 1, 1, .4), 1)
		pn.ellipse(Vector2(bx, b.y), 12, 16, Color(bc, .85))
		pn.ellipse(Vector2(bx - 4, b.y - 6), 3, 5, Color(1, 1, 1, .5))

## Bamboo temple at dusk: blood moon, pagoda, swaying bamboo, falling leaves, lanterns.
static func _bamboo(g, pn: Pen, dt: float, now: float) -> void:
	var T: Dictionary = g.T
	pn.circ(Vector2(700, 150), 70, Color(1, .42, .35, .18))
	pn.circ(Vector2(700, 150), 52, Color("#ffb09a"))
	pn.circ(Vector2(684, 140), 12, Color(1, .8, .7, .5))
	_hills(pn, 360, 90, .4, T.far, 60.0)
	# pagoda silhouette
	var px = 250.0
	for l in 4:
		var y = 380.0 - l * 52
		var w = 90.0 - l * 16
		pn.rect(px - w * .55, y - 30, w * 1.1, 30, T.mid)
		pn.poly(PackedVector2Array([Vector2(px - w - 18, y - 26), Vector2(px - w * .6, y - 44), Vector2(px + w * .6, y - 44), Vector2(px + w + 18, y - 26), Vector2(px + w + 26, y - 34)]), Color("#120c16"))
		if l < 3:
			pn.rect(px - 6, y - 24, 12, 14, Color(1, .7, .35, .7))
	pn.line(Vector2(px, 170), Vector2(px, 130), Color("#120c16"), 4)
	_hills(pn, 418, 22, 3.1, T.strata, 30.0)
	_ground(g, pn)
	# stone path tiles
	for i in 12:
		var tx = 20.0 + i * 82
		pn.rrect(tx, 440, 70, 14, 4, Color(0, 0, 0, .15))
	# bamboo stalks (back layer and front layer)
	for layer in 2:
		for i in 9:
			var bx = float((i * 113 + layer * 57) % 980)
			if layer == 1 and bx > 140 and bx < 820:
				continue
			var sway = sin(now * .8 + i + layer) * (4.0 + layer * 4)
			var w = 9.0 + layer * 5
			var c = Color("#2e5232") if layer == 1 else Color("#22392a")
			var top = -20.0
			var base = 440.0 + layer * 60
			pn.push(Transform2D(sway * .004, Vector2(bx, base)))
			pn.rect(-w / 2, top - base, w, base - top, c)
			for k in 9:
				var ky = -base + k * 60 + 30
				pn.rect(-w / 2 - 1, ky, w + 2, 3, c.lightened(.25))
				if k % 3 == 1:
					pn.ellipse(Vector2(w * 1.6, ky - 4), 14, 3.5, c.lightened(.15), -.5)
			pn.pop()
	# falling leaves
	if not SC.has("leaves"):
		SC["leaves"] = []
		for i in 26:
			SC.leaves.append({x=randf() * W, y=randf() * H, v=30 + randf() * 40, p=randf() * 6, r=randf() * 6})
	for l in SC.leaves:
		l.y += l.v * dt
		l.x += sin(now * 1.3 + l.p) * 40 * dt + 15 * dt
		l.r += dt * 3
		if l.y > H + 5: l.y = -5; l.x = randf() * W
		if l.x > W + 5: l.x = -5
		pn.ellipse(Vector2(l.x, l.y), 6, 2.5, Color(.95, .38, .35, .85), l.r)

## Storm port: dark sea with rolling waves, a lighthouse beam, crane and moored ship, rain and lightning flashes.
static func _port(g, pn: Pen, dt: float, now: float) -> void:
	var T: Dictionary = g.T
	# heavy clouds
	for i in 7:
		var cx = fposmod(i * 170.0 + now * 12.0, W + 300) - 150
		pn.ellipse(Vector2(cx, 70 + (i % 3) * 30), 140, 40, Color(.12, .15, .2, .8))
	# lighthouse on the right cliff
	pn.poly(PackedVector2Array([Vector2(780, 420), Vector2(820, 330), Vector2(960, 320), Vector2(1020, 420)]), T.far)
	pn.poly(PackedVector2Array([Vector2(860, 330), Vector2(868, 220), Vector2(892, 220), Vector2(900, 330)]), Color("#d8d2c4"))
	for k in 3:
		pn.rect(864 + k * 1.2, 248 + k * 28, 32 - k * 2.4, 10, Color("#b8322a"))
	pn.rect(864, 206, 32, 16, Color("#2a2a30"))
	var lit: float = clampf(float(g.mood_v.get("port", g.mood_of("port"))) + 1.0, 0, 1)
	if lit > .05:
		pn.circ(Vector2(880, 212), 7, Color(1, .9, .55, lit))
		var ba = sin(now * .9)
		var tip = Vector2(880 + ba * -700, 212 + absf(ba) * 60)
		pn.poly(PackedVector2Array([Vector2(880, 208), tip + Vector2(0, -60), tip + Vector2(0, 60), Vector2(880, 216)]), Color(1, .9, .6, .08 * lit))
	else:
		pn.circ(Vector2(880, 212), 6, Color("#3a3a44"))
		for k in 4:
			var st = fposmod(now * .5 + k * .25, 1.0)
			pn.circ(Vector2(880 + st * 24 + sin(st * 6) * 5, 200 - st * 60), 3 + st * 9, Color(.5, .5, .55, .35 * (1 - st)))
	# crane and ship
	pn.line(Vector2(120, 420), Vector2(120, 210), Color("#1a1e26"), 10)
	pn.line(Vector2(80, 230), Vector2(330, 230), Color("#1a1e26"), 8)
	pn.line(Vector2(120, 210), Vector2(330, 230), Color("#1a1e26"), 3)
	var hook_x = 280.0 + sin(now * .6) * 6
	pn.line(Vector2(280, 230), Vector2(hook_x, 300), Color("#1a1e26"), 2)
	pn.rect(hook_x - 22, 300, 44, 30, Color("#7a3a2a"))
	pn.poly(PackedVector2Array([Vector2(420, 360), Vector2(700, 360), Vector2(680, 400), Vector2(440, 400)]), Color("#232a34"))
	pn.rect(520, 320, 90, 40, Color("#2c3440"))
	pn.line(Vector2(560, 320), Vector2(560, 250), Color("#232a34"), 5)
	for k in 3:
		pn.rect(530 + k * 26, 332, 10, 8, Color(1, .85, .5, .6))
	# sea with waves
	for row in 4:
		var y0 = 392.0 + row * 9
		var pts = PackedVector2Array([Vector2(-60, 430)])
		var x = -60.0
		while x <= W + 60:
			pts.append(Vector2(x, y0 + sin(x * .03 + now * (1.6 + row * .3) + row) * (3 + row)))
			x += 20
		pts.append(Vector2(W + 60, 430))
		pn.poly(pts, Color("#1c2c3c").lerp(Color("#2c4458"), row / 3.0))
	_ground(g, pn)
	# dock planks and posts
	for i in 24:
		pn.line(Vector2(i * 42 - 10, 424), Vector2(i * 42 - 10, H + 20), Color(0, 0, 0, .18), 2, false)
	for x2 in [60.0, 480.0, 900.0]:
		pn.rect(x2 - 8, 404, 16, 24, Color("#3a2c1e"))
		pn.ellipse(Vector2(x2, 404), 8, 3, Color("#5c4530"))
	# rain
	if not SC.has("rain"):
		SC["rain"] = []
		for i in 140:
			SC.rain.append({x=randf() * W, y=randf() * H, v=700 + randf() * 300})
	for r in SC.rain:
		r.y += r.v * dt
		r.x -= r.v * .25 * dt
		if r.y > H: r.y = -10; r.x = randf() * (W + 200)
		pn.line(Vector2(r.x, r.y), Vector2(r.x + 4, r.y - 16), Color(.7, .8, .95, .35), 1.5, false)
	if g.flash_t > 0:
		pn.rect(-60, -60, W + 120, H + 120, Color(.85, .9, 1, g.flash_t * 2.5))

# =============================== arena objects ===============================
## Arena objects in two passes: 0 = shadows, rubble and ground telegraphs (flat, in the background),
## 1 = the objects themselves, drawn into the lit layer so they get the same light shader as the fighters.
static func _arena(g, pn: Pen, now: float, pass_ := 0) -> void:
	for p in g.props:
		# splashed with rainbow coolant: the object shimmers through the colours, then fades back to normal
		var rb: float = p.get("rb", 0.0)
		pn.tint = Color.from_hsv(fmod(now * .6 + p.x * .004, 1.0), .75, 1.0, min(1.0, rb) * .7) if rb > 0 else Color(0, 0, 0, 0)
		var wob = sin(now * 30.0) * p.wob * .12
		var x: float = p.x
		if p.broken or p.taken:
			# rubble / empty spot while it respawns
			if p.broken and pass_ == 0:
				pn.ellipse(Vector2(x, GY + 2), 26, 6, Color(0, 0, 0, .25))
				for k in 3:
					pn.rect(x - 20 + k * 14, GY - 6, 10, 6, D.HAZARD[p.type].c.darkened(.3))
			continue
		if p.type == "coconut" and p.get("ft", g.COCO_T) < g.COCO_T:
			# dropping from the palm: drawn where it is in its fall, with a shadow that grows as it nears the sand
			var cp: Vector3 = g.coco_pos(p, now)
			var hgt: float = clampf((GY - 14 - cp.y) / 160.0, 0, 1)
			if pass_ == 0:
				pn.ellipse(Vector2(cp.x, GY + 3), 16 * (1.0 - hgt * .6), 4 * (1.0 - hgt * .6), Color(0, 0, 0, .25 * (1.0 - hgt * .7)))
			else:
				Art.throwable(pn, "coconut", Vector2(cp.x, cp.y), cp.z)
			continue
		if pass_ == 0:
			pn.ellipse(Vector2(x, GY + 3), 30, 7, Color(0, 0, 0, .25))
			continue
		pn.push(Transform2D(wob, Vector2(x, GY)))
		match p.type:
			"hay": Landscapes.hay(pn)
			"crystal": Landscapes.crystals(pn, now, 1.0)
			"cactus":
				var cc: Color = Color("#4f8a3c")
				var cl: Color = Color("#2f5a26")
				for r in [[-13, -128, 26, 128], [-44, -92, 18, 52], [-44, -54, 36, 16], [26, -110, 18, 60], [10, -66, 34, 16]]:
					pn.rrect(r[0] - 2, r[1] - 2, r[2] + 4, r[3] + 4, r[2] / 2.0 + 2, cl)
					pn.rrect(r[0], r[1], r[2], r[3], r[2] / 2.0, cc)
				for k in 10:
					var sy = -120 + k * 11
					pn.line(Vector2(-13, sy), Vector2(-19, sy - 3), Color("#f0f0c8"), 1.5)
					pn.line(Vector2(13, sy + 5), Vector2(19, sy + 2), Color("#f0f0c8"), 1.5)
				pn.circ(Vector2(0, -130), 6, Color("#ff6a8a"))
				if g.mood_of("canyon") > 0:
					for fp in [Vector2(-35, -96), Vector2(35, -114), Vector2(-6, -84), Vector2(14, -70)].slice(0, g.mood_of("canyon") + 1):
						for k in 5:
							pn.circ(fp + Vector2(cos(k * 1.256), sin(k * 1.256)) * 4, 3.2, Color("#ff9ad0"))
						pn.circ(fp, 2.5, Color("#ffe04a"))
			"snowman":
				pn.circ(Vector2(0, -30), 30, Color("#f4f9ff"))
				pn.circ(Vector2(0, -80), 22, Color("#f4f9ff"))
				pn.circ(Vector2(0, -118), 16, Color("#f4f9ff"))
				pn.tri(Vector2(0, -118), Vector2(18, -114), Vector2(0, -112), Color("#ff8a3a"))
				pn.circ(Vector2(-5, -123), 2, INK); pn.circ(Vector2(6, -123), 2, INK)
				pn.rect(-14, -136, 28, 5, Color("#2a2420")); pn.rect(-9, -152, 18, 16, Color("#2a2420"))
				pn.line(Vector2(-20, -84), Vector2(-46, -104), Color("#5a3a20"), 3)
				pn.line(Vector2(20, -84), Vector2(44, -96), Color("#5a3a20"), 3)
				pn.line(Vector2(-16, -100), Vector2(16, -100), Color("#c8323a"), 5)
			"lantern":
				pn.rect(-4, -150, 8, 150, Color("#2a1c18"))
				pn.rect(-26, -150, 52, 6, Color("#2a1c18"))
				var fl = (.8 + .2 * sin(now * 9.0)) * (.08 if g.mood_of("bamboo") < 0 else 1.0)
				pn.circ(Vector2(0, -112), 46, Color(1, .6, .25, .08 * fl))
				pn.rrect(-20, -138, 40, 48, 12, Color("#d8402a"))
				pn.rrect(-14, -132, 28, 36, 10, Color(1, .75, .35, fl))
				pn.line(Vector2(-20, -114), Vector2(20, -114), Color("#8a2a1a"), 2)
			"crates":
				for c in [[-36, -44, 44], [6, -40, 40], [-20, -82, 38]]:
					pn.rect(c[0], c[1], c[2], c[2], Color("#a57a4c"))
					pn.outline(Pen.rrect_pts(c[0], c[1], c[2], c[2], 1), Color("#5c4024"), 3)
					pn.line(Vector2(c[0], c[1]), Vector2(c[0] + c[2], c[1] + c[2]), Color("#5c4024"), 3)
			"palm":
				var sw = sin(now * .9 + x) * .05
				pn.push(Transform2D(sw, Vector2.ZERO))
				var trunk = PackedVector2Array()
				for k in 9:
					trunk.append(Vector2(sin(k * .35) * 14 * (1 if x < 480 else -1), -k * 22))
				pn.polyline(trunk, Color("#8a6a3a"), 16)
				for k in 8:
					pn.line(trunk[k] + Vector2(-8, 0), trunk[k] + Vector2(8, -2), Color("#6a4a24"), 2)
				var top: Vector2 = trunk[8]
				for k in 6:
					var a = -PI / 2 + (k - 2.5) * .55
					var tip2 = top + Vector2(cos(a) * 80, sin(a) * 40 + 46)
					pn.polyline(Pen.qcurve(top, top + Vector2(cos(a) * 50, sin(a) * 50 - 10), tip2, 8), Color("#3f8a3a"), 9)
				for k in 3:
					pn.circ(top + Vector2(-8 + k * 8, 8), 7, Color("#6a4424"))
				pn.pop()
			"coconut":
				var bob2 = sin(now * 3.0 + x) * 2.0
				Art.throwable(pn, "coconut", Vector2(0, -14 + bob2), now)
			"rock", "snowball", "pot", "barrel":
				var bob = sin(now * 3.0 + x) * 2.0
				Art.throwable(pn, p.type, Vector2(0, -16 + bob), 0.0)
				if p.type == "rock":
					pn.ellipse(Vector2(0, -10), 18, 12, Color("#7d756a"))
					pn.circ(Vector2(-5, -15), 4, Color("#a49a8c"))
		pn.pop()
	pn.tint = Color(0, 0, 0, 0)
	if pass_ != 0:
		return
	# boss ground telegraphs: ice cracks before spikes, rings before lightning
	for s in g.spikes:
		if s.t > -.2 and s.t < .35:
			pn.ellipse(Vector2(s.x, GY + 2), 24, 5, Color(.75, .95, 1, .7))
	for s in g.strikes:
		if s.t > 0 and s.t < D.STRIKE.warn:
			var k = s.t / D.STRIKE.warn
			pn.ellipse(Vector2(s.x, GY + 2), D.STRIKE.r * (1.4 - k * .4), 9, Color(.6, .9, 1, .3 + k * .5))
			pn.ring(Vector2(s.x, GY + 2), D.STRIKE.r * (1.4 - k * .4), Color(.8, .95, 1, .8), 2)

## Spikes, lightning bolts and the ejected pilot drawn above the fighters.
	pn.tint = Color(0, 0, 0, 0)

static func _boss_fx(g, pn: Pen, now: float) -> void:
	var me = g.F[g.me()]
	var pickup = g._near_pickable(me) if g.obj_a > .9 and g._can_swap(me) else null
	if pickup != null:
		text(pn.ci, Vector2(pickup.x, GY - 214), Lang.t("pick_hint"), 15, Color("#ffe9a8"), 0, 4, Color(.1, .05, .05, .85))
	for s in g.spikes:
		var up = s.t - .35
		if up < 0:
			continue
		var k = clampf(up / .08, 0, 1) * clampf((D.SPIKE.up - up) / .12, 0, 1)
		var h = 74.0 * k
		pn.tri(Vector2(s.x - 16, GY + 2), Vector2(s.x - 2, GY - h), Vector2(s.x + 12, GY + 2), Color("#bff4ff"))
		pn.tri(Vector2(s.x - 4, GY + 2), Vector2(s.x + 8, GY - h * .7), Vector2(s.x + 20, GY + 2), Color("#8ec9e2"))
		pn.line(Vector2(s.x - 4, GY - h * .2), Vector2(s.x - 2, GY - h * .9), Color(1, 1, 1, .7 * k), 2)
	for s in g.strikes:
		if s.fired and s.t < D.STRIKE.warn + D.STRIKE.bolt:
			var pts = PackedVector2Array([Vector2(s.x + 40, -20)])
			var y = -20.0
			var x = s.x + 40
			while y < GY:
				y += 40 + randf() * 30
				x = lerpf(x, s.x, .35) + (randf() - .5) * 40
				pts.append(Vector2(x, min(y, GY)))
			pn.polyline(pts, Color(.6, .9, 1, .5), 12)
			pn.polyline(pts, Color(1, 1, 1), 4)
			pn.circ(Vector2(s.x, GY), 40, Color(.8, .95, 1, .4))
	for q in g.fin_fx:
		var a = 1.0 - q.t / q.l
		match q.k:
			"slash":
				pn.line(q.a, q.b, Color(q.c, a * .5), q.w * 2.5)
				pn.line(q.a, q.b, Color(1, 1, 1, a), q.w * .6)
			"bolt":
				var pts = PackedVector2Array([q.a])
				for i in range(1, 6):
					pts.append(q.a.lerp(q.b, i / 6.0) + Vector2((randf() - .5) * 14, (randf() - .5) * 26))
				pts.append(q.b)
				pn.polyline(pts, Color(q.c, .5), 10)
				pn.polyline(pts, Color(1, 1, 1), 3)
			"ring":
				pn.ring(q.a, 30 + (1 - a) * 160, Color(q.c, a), q.w * a + 1)
	_sea_boss_fx(g, pn, now)
	for b in g.boxes:
		var hop = 0.0 if b.ph != "walk" else -absf(sin(b.t * 14.0)) * 7.0
		var bp = Vector2(b.x, GY + b.y + hop)
		if b.ph == "walk":
			pn.ellipse(Vector2(b.x, GY + 3), 22, 5, Color(0, 0, 0, .25))
		var warn = b.ph == "walk" and b.life < 1.0
		pn.push(Transform2D(sin(b.t * 30.0) * .08 if b.ph == "walk" else b.t * 9.0 * b.dir, bp + Vector2(0, -12)))
		Art.teeth_box(pn, Vector2(0, 12), b.dir, b.t, b.t * 16.0, 1.15, b.bite / .25)
		pn.pop()
		if warn and fmod(b.life, .2) < .1:
			pn.circ(bp + Vector2(0, -20), 26, Color(1, 1, .6, .25))
	if g.lizard != null:
		var lz = g.lizard
		var p0 = Vector2(lz.x, GY - 10)
		var dd: float = lz.dir
		var leg = sin(lz.t * 30.0) * 6
		pn.ellipse(p0, 22, 8, Color("#5fae5a"))
		pn.circ(p0 + Vector2(dd * 22, -3), 8, Color("#5fae5a"))
		pn.circ(p0 + Vector2(dd * 24, -6), 3, Color("#ffd23a"))
		pn.polyline(PackedVector2Array([p0 + Vector2(-dd * 20, 0), p0 + Vector2(-dd * 34, -6), p0 + Vector2(-dd * 40, -16), p0 + Vector2(-dd * 34, -22)]), Color("#3b7a3e"), 4)
		for s2 in [-1.0, 1.0]:
			pn.line(p0 + Vector2(s2 * 10, 4), p0 + Vector2(s2 * 10 + leg * s2, 12), Color("#3b7a3e"), 3)
	# finisher prompt over a low-HP enemy
	if g.can_finish(g.F[g.me()], g.foe(g.F[g.me()])):
		var e = g.foe(g.F[g.me()])
		var pulse = .6 + .4 * sin(now * 10.0)
		var hp2 = Vector2(e.x, GY + e.y - 250)
		pn.circ(hp2 + Vector2(0, -26), 14 * pulse + 4, Color(.9, .1, .1, .35))
		text(pn.ci, hp2 + Vector2(0, -26), "☠", 22, Color(1, .9, .9), 0, 3, Color(.3, 0, 0))
		text(pn.ci, hp2, Lang.t("fin_hint_touch" if g.ui.touch else "fin_hint"), 17, Color(1, .85, .85, .7 + .3 * pulse), 0, 5, Color(.35, 0, 0, .9))
	if g.pilot != null:
		var p = g.pilot
		var pos = Vector2(p.x, GY + p.y)
		if p.y < -20:
			# parachute
			pn.ellipse(pos + Vector2(0, -70), 40, 22, Color("#d8323a"), 0, PI, TAU)
			pn.line(pos + Vector2(-38, -70), pos + Vector2(0, -26), Color(1, 1, 1, .6), 1)
			pn.line(pos + Vector2(38, -70), pos + Vector2(0, -26), Color(1, 1, 1, .6), 1)
		var run = sin(p.t * 20.0) * 8.0 if p.y >= 0 else 0.0
		pn.line(pos + Vector2(0, -30), pos + Vector2(-6 + run, 0), Color("#3b2f24"), 5)
		pn.line(pos + Vector2(0, -30), pos + Vector2(6 - run, 0), Color("#3b2f24"), 5)
		pn.line(pos + Vector2(0, -30), pos + Vector2(0, -56), Color("#b8892f"), 9)
		pn.line(pos + Vector2(0, -52), pos + Vector2(p.dir * 12, -44 - run), Color("#b8892f"), 4)
		pn.circ(pos + Vector2(0, -66), 9, Color("#e0b48a"))
		pn.rect(pos.x - 9, pos.y - 75, 18, 6, Color("#6b3a1e"))
