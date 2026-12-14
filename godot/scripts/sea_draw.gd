extends RefCounted
## Drawing for the beach, the ship, the sea loading screen and the arena "mood" (what wins and losses change).

const D := preload("res://scripts/data.gd")
const Pen := preload("res://scripts/pen.gd")
const Sea := preload("res://scripts/sea.gd")
const Art := preload("res://scripts/draw.gd")
const W := D.W
const H := D.H
const GY := D.GY
const INK := Color("#14110f")

static func _band(ci: CanvasItem, y0: float, y1: float, c0: Color, c1: Color, x0 := -300.0, x1 := W + 300.0) -> void:
	ci.draw_polygon(PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]), PackedColorArray([c0, c0, c1, c1]))

static func _sky(g, pn: Pen, wide: float) -> void:
	var sky: Array = g.T.sky
	var st = [-wide, 170.0, 300.0, 330.0]
	for i in 3:
		_band(pn.ci, st[i], st[i + 1], sky[i], sky[i + 1], -wide, W + wide)

static func _clouds(pn: Pen, now: float, speed: float, wide: float) -> void:
	for i in 6:
		var cx = fposmod(i * 230.0 - now * speed, W + 2 * wide + 200) - wide - 100
		var cy = 60.0 + (i * 37) % 90
		for k in 3:
			pn.ellipse(Vector2(cx + k * 34 - 34, cy - (12 if k == 1 else 0)), 44, 20, Color(1, 1, 1, .78))

## Sea from the horizon down to y_bot, rows of moving waves.
static func _sea(pn: Pen, now: float, y_top: float, y_bot: float, wide: float, scroll: float, dark := false) -> void:
	var c0 = Color("#2f7fb8") if not dark else Color("#1f5a88")
	var c1 = Color("#5ab8d8") if not dark else Color("#2f7aa8")
	_band(pn.ci, y_top, y_bot, c0, c1, -wide, W + wide)
	for row in 6:
		var y0 = y_top + 8 + row * (y_bot - y_top) / 6.0
		var x = -wide - fposmod(scroll * (20 + row * 14), 60.0)
		while x < W + wide:
			var a = .18 + row * .05
			pn.line(Vector2(x, y0 + sin(now * 1.6 + x * .02 + row) * 2), Vector2(x + 18 + row * 3, y0 + sin(now * 1.6 + x * .02 + row) * 2), Color(1, 1, 1, a), 1.5 + row * .3, false)
			x += 60 + row * 8

# =============================================================== lighthouse (beach and port share the idea)
static func lighthouse(pn: Pen, base: Vector2, s: float, lit: float, now: float) -> void:
	var b = base
	pn.poly(PackedVector2Array([b + Vector2(-14, 0) * s, b + Vector2(-9, -110) * s, b + Vector2(9, -110) * s, b + Vector2(14, 0) * s]), Color("#f4efe4"))
	for k in 3:
		var y = -20 - k * 30
		pn.poly(PackedVector2Array([b + Vector2(-13 + k * 1.4, y) * s, b + Vector2(-12 + k * 1.6, y - 12) * s, b + Vector2(12 - k * 1.6, y - 12) * s, b + Vector2(13 - k * 1.4, y) * s]), Color("#c8423a"))
	pn.rect(b.x - 12 * s, b.y - 126 * s, 24 * s, 16 * s, Color("#2a2a30"))
	pn.poly(PackedVector2Array([b + Vector2(-14, -126) * s, b + Vector2(0, -140) * s, b + Vector2(14, -126) * s]), Color("#3a2a2a"))
	var lamp = b + Vector2(0, -118) * s
	if lit > .05:
		var fl = lit * (.85 + .15 * sin(now * 7.0))
		pn.circ(lamp, 34 * s, Color(1, .9, .5, .18 * fl))
		pn.circ(lamp, 6 * s, Color(1, .95, .7, fl))
		var ba = sin(now * .8)
		var tip = lamp + Vector2(ba * 620, absf(ba) * 30)
		pn.poly(PackedVector2Array([lamp + Vector2(0, -4), tip + Vector2(0, -50), tip + Vector2(0, 50), lamp + Vector2(0, 4)]), Color(1, .92, .6, .1 * fl))
	else:
		pn.circ(lamp, 5 * s, Color("#3a3a44"))
		# a thin wisp of smoke from the dead lamp
		for k in 4:
			var t = fposmod(now * .5 + k * .25, 1.0)
			pn.circ(lamp + Vector2(sin(t * 6 + k) * 6 + t * 20, -t * 60), (3 + t * 8) * s, Color(.4, .4, .45, .35 * (1 - t)))

# =============================================================== beach
static func beach(g, pn: Pen, dt: float, now: float) -> void:
	var T: Dictionary = g.T
	var m: float = g.mood_v.get("beach", g.mood_of("beach"))
	_sky(g, pn, 60)
	# sun
	pn.circ(Vector2(780, 90), 70, Color(1, .95, .7, .25))
	pn.circ(Vector2(780, 90), 44, Color("#fff4c4"))
	_clouds(pn, now, 8.0, 60)
	# distant island
	pn.poly(PackedVector2Array([Vector2(330, 300), Vector2(380, 270), Vector2(430, 262), Vector2(480, 280), Vector2(520, 300)]), Color("#5a8aa0"))
	_sea(pn, now, 300, 430, 60, now)
	# ship sailing in / docked behind the arena
	var sh: Dictionary = g.sea.ship
	if sh.get("st", "none") in ["sail", "dock", "call", "board"]:
		var bob = sin(now * 1.4) * 3.0
		ship_side(pn, Vector2(sh.x, 392 + bob), .62, now, sin(now * 1.1) * .02, m, true)
		if sh.st in ["dock", "call", "board"]:
			# gangplank down to the sand
			pn.line(Vector2(sh.x + 70, 372 + bob), Vector2(Sea.PLANK_X + 30, 432), Color("#7a5434"), 6)
			for k in 6:
				var p = Vector2(sh.x + 70, 372 + bob).lerp(Vector2(Sea.PLANK_X + 30, 432), k / 5.0)
				pn.line(p + Vector2(-4, -3), p + Vector2(4, 3), Color("#4a3020"), 2, false)
	# lighthouse on a rocky point at the left: lit while you keep winning here
	pn.poly(PackedVector2Array([Vector2(-60, 430), Vector2(-40, 330), Vector2(40, 316), Vector2(120, 340), Vector2(150, 430)]), Color("#7a7468"))
	pn.poly(PackedVector2Array([Vector2(-40, 330), Vector2(40, 316), Vector2(120, 340), Vector2(60, 346)]), Color("#8e887a"))
	lighthouse(pn, Vector2(56, 324), 1.0, clampf(m + 1.0, 0, 1), now)
	# surf line and sand
	var gr: Array = T.gr
	_band(pn.ci, 420, 470, gr[0], gr[1])
	_band(pn.ci, 470, H + 80, gr[1], gr[2])
	var surf = PackedVector2Array()
	var x = -60.0
	while x <= W + 60:
		surf.append(Vector2(x, 424 + sin(x * .03 + now * 1.3) * 3 + sin(now * .7) * 3))
		x += 20
	pn.polyline(surf, Color(1, 1, 1, .8), 5)
	var wet = surf.duplicate()
	wet.append(Vector2(W + 60, 418)); wet.append(Vector2(-60, 418))
	pn.poly(wet, Color(.6, .85, .95, .5))
	# sandcastle: grows with wins, washed into a lump by losses
	var cx = 250.0
	var lvl = int(round(m))
	if lvl <= -2:
		pn.ellipse(Vector2(cx, 438), 26, 8, Color("#d8bf84"))
	else:
		var n = clampi(lvl + 2, 1, 5)
		pn.rect(cx - 22, 420, 44, 18, Color("#d8bf84"))
		for k in n:
			var tx = cx - 22 + k * (44.0 / max(1, n - 1)) if n > 1 else cx
			pn.rect(tx - 5, 404 - (k % 2) * 6, 10, 18 + (k % 2) * 6, Color("#e2c98a"))
			pn.tri(Vector2(tx - 6, 404 - (k % 2) * 6), Vector2(tx, 396 - (k % 2) * 6), Vector2(tx + 6, 404 - (k % 2) * 6), Color("#c8aa6a"))
		if lvl >= 2:
			pn.line(Vector2(cx, 396), Vector2(cx, 374), INK, 2)
			pn.tri(Vector2(cx, 374), Vector2(cx + 14, 379), Vector2(cx, 384), Color("#ff5a3a"))
	# shells and starfish
	for s in [Vector3(210, 500, 0), Vector3(700, 512, 1), Vector3(420, 526, 0), Vector3(880, 492, 1)]:
		if s.z == 0:
			pn.ellipse(Vector2(s.x, s.y), 7, 5, Color("#f7d8c8"))
		else:
			for k in 5:
				var a = k * TAU / 5 - PI / 2
				pn.line(Vector2(s.x, s.y), Vector2(s.x, s.y) + Vector2(cos(a), sin(a)) * 8, Color("#ff8a5a"), 4)
	# chicks run on the sand
	for c in g.sea.chicks:
		chick(pn, Vector2(c.x, GY + 2 - absf(sin(c.hop)) * 6), signf(c.vx + .001), c.wait > 0, c.t)
	# gulls in the sky
	for q in g.sea.gulls:
		gull(pn, Vector2(q.x, q.y), signf(q.vx), now + q.ph)
	# broken eggs on the sand
	for e in g.sea.eggs:
		if e.land:
			var a = clampf(1.0 - (e.t - 2.2) / .8, 0, 1)
			pn.ellipse(Vector2(e.x, GY - 2), 14, 4, Color(1, 1, 1, .9 * a))
			pn.circ(Vector2(e.x + 2, GY - 3), 5, Color(1, .82, .25, a))
			pn.tri(Vector2(e.x - 12, GY - 2), Vector2(e.x - 8, GY - 10), Vector2(e.x - 4, GY - 2), Color(1, 1, 1, a))

static func gull(pn: Pen, p: Vector2, dir: float, t: float) -> void:
	var fl = sin(t * 9.0) * 10.0
	pn.ellipse(p, 11, 5, Color("#f4f6f8"))
	pn.polyline(PackedVector2Array([p + Vector2(-22, -6 - fl), p + Vector2(-10, -fl * .3 - 2), p]), Color("#e6eaee"), 4)
	pn.polyline(PackedVector2Array([p + Vector2(22, -6 - fl), p + Vector2(10, -fl * .3 - 2), p]), Color("#e6eaee"), 4)
	pn.line(p + Vector2(-22, -6 - fl), p + Vector2(-16, -4 - fl * .7), Color("#2a2a30"), 4)
	pn.line(p + Vector2(22, -6 - fl), p + Vector2(16, -4 - fl * .7), Color("#2a2a30"), 4)
	pn.circ(p + Vector2(dir * 10, -3), 4.5, Color("#f4f6f8"))
	pn.tri(p + Vector2(dir * 13, -4), p + Vector2(dir * 20, -2), p + Vector2(dir * 13, -1), Color("#ffb03a"))
	pn.circ(p + Vector2(dir * 11, -4), 1.2, INK)

static func chick(pn: Pen, p: Vector2, dir: float, shell: bool, t: float) -> void:
	if shell:
		pn.ellipse(p + Vector2(0, -6), 9, 7, Color(1, 1, 1))
	pn.circ(p + Vector2(0, -10), 8, Color("#ffe04a"))
	pn.circ(p + Vector2(dir * 5, -17), 6, Color("#ffe04a"))
	pn.tri(p + Vector2(dir * 10, -18), p + Vector2(dir * 15, -16), p + Vector2(dir * 10, -15), Color("#ff9a2a"))
	pn.circ(p + Vector2(dir * 7, -19), 1.3, INK)
	if not shell:
		var k = sin(t * 30) * 3
		pn.line(p + Vector2(-2, -3), p + Vector2(-2 + k, 2), Color("#ff9a2a"), 2)
		pn.line(p + Vector2(2, -3), p + Vector2(2 - k, 2), Color("#ff9a2a"), 2)

# =============================================================== the ship (seen from the side)
static func ship_side(pn: Pen, p: Vector2, s: float, now: float, rot: float, m: float, sails_up: bool) -> void:
	pn.push(Transform2D(rot, Vector2(s, s), 0, p))
	# hull
	pn.poly(PackedVector2Array([Vector2(-260, -40), Vector2(250, -40), Vector2(300, -70), Vector2(240, 30), Vector2(-220, 30), Vector2(-280, -20)]), Color("#6a4428"))
	pn.rect(-262, -40, 512, 10, Color("#4a2e1a"))
	for k in 7:
		pn.circ(Vector2(-180 + k * 64, -10), 7, Color("#2a1a10"))
	pn.rect(-230, 18, 460, 8, Color("#d8d0c0"))
	# masts and sails
	for mx in [-110.0, 90.0]:
		pn.line(Vector2(mx, -40), Vector2(mx, -330), Color("#4a2e1a"), 8)
		if sails_up:
			var bl = sin(now * 1.2 + mx) * 6
			pn.poly(PackedVector2Array([Vector2(mx - 90, -300), Vector2(mx + 90, -300), Vector2(mx + 96 + bl, -150), Vector2(mx - 84 + bl, -150)]), Color("#f4ecd8"))
			pn.poly(PackedVector2Array([Vector2(mx - 70, -140), Vector2(mx + 70, -140), Vector2(mx + 76 + bl, -60), Vector2(mx - 64 + bl, -60)]), Color("#ebe0c6"))
			pn.line(Vector2(mx - 90, -300), Vector2(mx + 90, -300), Color("#4a2e1a"), 4)
	_flag(pn, Vector2(90, -330), now, m, 1.0)
	pn.pop()

## The flag on the mast: your colours while you win on this map, the black flag after losses.
static func _flag(pn: Pen, top: Vector2, now: float, m: float, s: float) -> void:
	var pts = PackedVector2Array()
	for k in 6:
		pts.append(top + Vector2(k * 12, sin(now * 6 + k) * 3) * s)
	for k in range(5, -1, -1):
		pts.append(top + Vector2(k * 12, 30 + sin(now * 6 + k) * 3) * s)
	if m < 0:
		pn.poly(pts, Color("#1a1a1e"))
		pn.circ(top + Vector2(30, 13) * s, 6 * s, Color("#f4f4f4"))
		pn.line(top + Vector2(22, 24) * s, top + Vector2(38, 18) * s, Color("#f4f4f4"), 2)
		pn.line(top + Vector2(22, 18) * s, top + Vector2(38, 24) * s, Color("#f4f4f4"), 2)
	else:
		pn.poly(pts, Color("#ff7b3a") if m < 2 else Color("#ffcf3a"))
		pn.circ(top + Vector2(30, 15) * s, 6 * s, Color("#fff4c4"))

# =============================================================== on board
static func ship(g, pn: Pen, dt: float, now: float) -> void:
	var sea = g.sea
	var m: float = g.mood_v.get("ship", g.mood_of("ship"))
	var wide = 320.0
	_sky(g, pn, wide)
	pn.circ(Vector2(200, 80), 40, Color("#fff4c4"))
	_clouds(pn, now, 26.0, wide)
	# islands slide past: we are sailing
	for k in 3:
		var ix = fposmod(900.0 - sea.drift * (14 + k * 6) + k * 520, W + 2 * wide + 400) - wide - 200
		pn.poly(PackedVector2Array([Vector2(ix - 90, 300), Vector2(ix - 30, 276 - k * 8), Vector2(ix + 20, 270 - k * 6), Vector2(ix + 90, 300)]), Color("#5a8aa0").darkened(k * .1))
	_sea(pn, now, 300, H + 320, wide, sea.drift * 4.0, false)
	# mast, sails and rigging behind the fighters
	for mx in [300.0, 690.0]:
		pn.line(Vector2(mx, 430), Vector2(mx, -200), Color("#5a3a20"), 14)
		var bl = sin(now * 1.1 + mx) * 8 + sea.tilt * 120
		pn.poly(PackedVector2Array([Vector2(mx - 120, -130), Vector2(mx + 120, -130), Vector2(mx + 130 + bl, 120), Vector2(mx - 110 + bl, 120)]), Color("#f4ecd8"))
		pn.poly(PackedVector2Array([Vector2(mx - 100, 150), Vector2(mx + 100, 150), Vector2(mx + 108 + bl * .7, 300), Vector2(mx - 92 + bl * .7, 300)]), Color("#ebe0c6"))
		pn.line(Vector2(mx - 120, -130), Vector2(mx + 120, -130), Color("#5a3a20"), 6)
		pn.line(Vector2(mx - 100, 150), Vector2(mx + 100, 150), Color("#5a3a20"), 5)
		pn.line(Vector2(mx, -180), Vector2(Sea.DECK_L - 10, 420), Color(.25, .2, .15, .6), 2, false)
		pn.line(Vector2(mx, -180), Vector2(Sea.DECK_R + 10, 420), Color(.25, .2, .15, .6), 2, false)
	if m < 0:
		# torn patch on the sail after losses
		pn.poly(PackedVector2Array([Vector2(640, 40), Vector2(700, 20), Vector2(690, 90), Vector2(650, 80)]), Color(.3, .5, .7, .8))
	_flag(pn, Vector2(690, -200), now, m, 1.6)
	# back rail
	pn.rect(Sea.DECK_L - 30, 396, Sea.DECK_R - Sea.DECK_L + 60, 8, Color("#5a3a20"))
	for k in 12:
		var x = Sea.DECK_L - 20 + k * (Sea.DECK_R - Sea.DECK_L + 40) / 11.0
		pn.rect(x - 3, 400, 6, 24, Color("#4a2e1a"))
	# deck
	var dl = Sea.DECK_L - 30
	var dr = Sea.DECK_R + 30
	pn.poly(PackedVector2Array([Vector2(dl, 420), Vector2(dr, 420), Vector2(dr + 10, GY + 4), Vector2(dl - 10, GY + 4)]), Color("#b08458"))
	for k in 6:
		var y = 424 + k * 8
		pn.line(Vector2(dl - k * 2, y), Vector2(dr + k * 2, y), Color(.35, .22, .12, .35), 1.5, false)
	# wet glints that slide with the roll
	for k in 5:
		var gx = fposmod(k * 157.0 + sea.tilt * 900.0, dr - dl) + dl
		pn.ellipse(Vector2(gx, 450 + (k % 3) * 6), 22, 2, Color(1, 1, 1, .18))
	# hull front face down to the water
	pn.poly(PackedVector2Array([Vector2(dl - 10, GY + 4), Vector2(dr + 10, GY + 4), Vector2(dr + 60, GY - 30), Vector2(dr - 10, H + 300), Vector2(dl + 20, H + 300), Vector2(dl - 40, GY - 10)]), Color("#6a4428"))
	pn.rect(dl - 10, GY + 4, dr - dl + 20, 8, Color("#4a2e1a"))
	pn.rect(dl + 20, GY + 40, dr - dl - 40, 6, Color("#d8d0c0"))
	# edge markers: no rail at the ends, the sea is right there
	for ex in [Sea.DECK_L, Sea.DECK_R]:
		pn.rect(ex - 3, GY - 2, 6, 8, Color("#ffcf3a"))
	# fish lying on the deck
	for q in sea.fish:
		if not q.air:
			fish(pn, Vector2(q.x, q.y), q.r, q.c)
	for q in sea.gulls:
		gull(pn, Vector2(q.x, q.y), signf(q.vx), now + q.ph)

static func fish(pn: Pen, p: Vector2, r: float, c: Color) -> void:
	pn.push(Transform2D(r, p))
	pn.ellipse(Vector2.ZERO, 16, 7, c)
	pn.tri(Vector2(-14, 0), Vector2(-26, -8), Vector2(-26, 8), c.darkened(.2))
	pn.tri(Vector2(-2, -6), Vector2(6, -12), Vector2(8, -5), c.darkened(.15))
	pn.circ(Vector2(9, -2), 2.2, Color.WHITE)
	pn.circ(Vector2(9.5, -2), 1.1, INK)
	pn.pop()

# =============================================================== above the fighters
static func fx(g, pn: Pen, now: float) -> void:
	var sea = g.sea
	for e in sea.eggs:
		if not e.land:
			pn.push(Transform2D(e.r, Vector2(e.x, e.y)))
			pn.ellipse(Vector2.ZERO, 6, 8, Color("#fbf6ea"))
			pn.ellipse(Vector2(-2, -3), 2, 3, Color(1, 1, 1, .8))
			pn.pop()
	# yolk dripping down the head of whoever got the egg
	for f in g.F:
		if f.yolk_t > 0 and not f.hidden and f.head_pos != Vector2.ZERO:
			var a = clampf(f.yolk_t, 0, 1)
			var hp: Vector2 = f.head_pos + Vector2(0, -12)
			pn.ellipse(hp, 15, 7, Color(1, 1, 1, .85 * a))
			pn.circ(hp + Vector2(2, -1), 6, Color(1, .8, .2, a))
			for k in 3:
				var dy = fposmod(now * 18 + k * 9, 26)
				pn.circ(hp + Vector2(-10 + k * 9, 4 + dy), 2.5, Color(1, .85, .3, a * (1 - dy / 26.0)))
	if g.map == "ship":
		for q in sea.fish:
			if q.air:
				fish(pn, Vector2(q.x, q.y), q.r, q.c)
		# water in front of the hull: a falling fighter disappears behind it
		var wide = 320.0
		# only the open water on both sides of the hull (the hull face covers the middle)
		for side in [[-wide, Sea.DECK_L - 40], [Sea.DECK_R + 60, W + wide]]:
			var poly = PackedVector2Array([Vector2(side[0], H + 320)])
			var xx: float = side[0]
			while xx <= side[1]:
				poly.append(Vector2(xx, GY + Sea.WATER_Y + sin(xx * .02 + now * 2.0) * 4 + sin(xx * .05 - now * 3.0) * 2))
				xx += 12
			poly.append(Vector2(side[1], H + 320))
			pn.poly(poly, Color(.24, .55, .78, .92))
			pn.line(Vector2(side[0], GY + Sea.WATER_Y), Vector2(side[1], GY + Sea.WATER_Y), Color(1, 1, 1, .35), 2, false)
		pn.poly(PackedVector2Array([Vector2(Sea.DECK_L - 40, GY + Sea.WATER_Y + 4), Vector2(Sea.DECK_R + 60, GY + Sea.WATER_Y + 4), Vector2(Sea.DECK_R + 60, H + 320), Vector2(Sea.DECK_L - 40, H + 320)]), Color(.24, .55, .78, .55))
		sunk(g, pn)
		for s in sea.splashes:
			var k = s.t / s.l
			pn.ring(Vector2(s.x, GY + Sea.WATER_Y), 20 + k * 60 * s.n, Color(1, 1, 1, .7 * (1 - k)), 3)
			if s.n >= 3:
				pn.ellipse(Vector2(s.x, GY + Sea.WATER_Y - 30 * (1 - k)), 20 + k * 30, 40 * (1 - k), Color(1, 1, 1, .6 * (1 - k)))
		if sea.wave_k > .3:
			pn.rect(-wide, -200, W + 2 * wide, H + 400, Color(.7, .85, 1, (sea.wave_k - .3) * .12))

# =============================================================== mood decorations on the other maps
static func mood(g, pn: Pen, now: float) -> void:
	var m: float = g.mood_v.get(g.map, g.mood_of(g.map))
	match g.map:
		"canyon":
			if m <= -.5:
				# vultures circling high above
				for k in int(clampf(-m, 1, 3)):
					var c = Vector2(480 + k * 120, 90 + k * 20) + Vector2(cos(now * .5 + k * 2), sin(now * .5 + k * 2) * .4) * 90
					var fl = sin(now * 3 + k) * 4
					pn.polyline(PackedVector2Array([c + Vector2(-22, -fl), c + Vector2(-8, 2), c, c + Vector2(8, 2), c + Vector2(22, -fl)]), Color(.12, .08, .08, .85), 4)
		"snow":
			if m >= .5:
				# northern lights
				for k in 3:
					var pts = PackedVector2Array()
					var x = -40.0
					while x <= W + 40:
						pts.append(Vector2(x, 70 + k * 22 + sin(x * .008 + now * .4 + k) * 26))
						x += 30
					pn.polyline(pts, Color(.4, 1, .7, .16 * clampf(m, 0, 2)) if k != 1 else Color(.6, .5, 1, .12 * clampf(m, 0, 2)), 22 - k * 4)
			elif m <= -.5:
				for k in 40:
					var y = fposmod(k * 53.0 + now * 260, H + 40) - 20
					var x = fposmod(k * 97.0 - now * 340, W + 80) - 40
					pn.line(Vector2(x, y), Vector2(x + 22, y + 6), Color(1, 1, 1, .45), 2, false)
		"bamboo":
			if m >= 1.5:
				for k in 18:
					var y = fposmod(k * 71.0 + now * 40, H)
					var x = fposmod(k * 113.0 + sin(now + k) * 30, W)
					pn.ellipse(Vector2(x, y), 4, 2.5, Color(1, .75, .85, .85), now + k)

## Ship loading screen: night-blue sea, a rocking ship, sea tips.
static func loading(g, pn: Pen, text_fn: Callable) -> void:
	var Ld: Dictionary = g.loading
	var e = func(t: float) -> float: return t * t * (3 - 2 * t)
	var k = 1.0
	var cl = 0.0
	var cr = W
	if Ld.ph == "in":
		# the sea rises from the bottom instead of a side wipe
		k = e.call(min(1.0, Ld.t / .7))
	elif Ld.ph == "out":
		k = 1.0 - e.call(min(1.0, Ld.t / .55))
	var sea_rect: ColorRect = g.load_sea
	if k <= 0:
		sea_rect.visible = false
		return
	var top = H * (1.0 - k)
	var ci = pn.ci
	var now: float = g.now
	# the curtain (sky, sea, its wavy edge) is one shader rect that moves with the curtain, so nothing stays behind
	sea_rect.visible = true
	sea_rect.position = Vector2(0, top - 14)
	sea_rect.size = Vector2(W, H - top + 16)
	var sm: ShaderMaterial = sea_rect.material
	sm.set_shader_parameter("t", now)
	sm.set_shader_parameter("rect_size", sea_rect.size)
	sm.set_shader_parameter("horizon", 262.0 + 14.0)
	pn.push(Transform2D(0, Vector2(0, top)))
	var a = clampf((Ld.t - .5) / .3, 0, 1) if Ld.ph == "in" else (1.0 if Ld.ph == "hold" else k)
	pn.alpha = a
	text_fn.call(ci, Vector2(W / 2, 40 + top), Lang.t("ship_load"), 28, Color(1, .95, .8, a), 0, 6, Color(.04, .1, .18, a))
	# the ship sails through the swell: it pitches and heaves, the bow throws spray, a wake trails behind
	var heave: float = sin(now * 1.6 + 1) * 6
	var rot = sin(now * 1.6) * .06
	var sp = Vector2(W / 2 + sin(now * .35) * 26, 262 + heave)
	for k2 in 7:
		var wt: float = fposmod(now * .9 + k2 / 7.0, 1.0)
		var wx: float = sp.x - 140 - wt * 260
		pn.ellipse(Vector2(wx, 268 + wt * 4), 26 + wt * 50, 3 + wt * 2, Color(.85, .95, 1, .35 * (1.0 - wt)))
	ship_side(pn, sp, .5, now, rot, g.mood_v.get("ship", g.mood_of("ship")), true)
	# lantern glow at the stern, reflected in the water
	var lan = sp + Vector2(-128, -32).rotated(rot)
	var lf: float = .8 + .2 * sin(now * 7.0) * sin(now * 3.1)
	pn.circ(lan, 18, Color(1, .75, .35, .18 * lf))
	pn.circ(lan, 4, Color(1, .9, .6, lf))
	pn.ellipse(Vector2(lan.x, 280), 6, 14, Color(1, .75, .35, .12 * lf))
	# bow spray
	var bow = sp + Vector2(150, -6).rotated(rot)
	for k3 in 9:
		var st2: float = fposmod(now * 1.7 + k3 * .113, 1.0)
		var dirv = Vector2(30 + k3 * 6, -60 - (k3 % 3) * 20)
		var pp = bow + dirv * st2 + Vector2(0, 160 * st2 * st2)
		pn.circ(pp, 2.5 + (1.0 - st2) * 2, Color(.9, .97, 1, .7 * (1.0 - st2) * maxf(0.0, -sin(now * 1.6 + 1) * .5 + .6)))
	pn.ellipse(bow + Vector2(6, 12), 22, 4, Color(.9, .97, 1, .45))
	for q in 3:
		gull(pn, Vector2(fposmod(now * 90 + q * 300, W + 100) - 50, 120 + q * 20), 1.0, now + q)
	text_fn.call(ci, Vector2(W / 2, 352 + top), Lang.t("ship_tip", {n=Ld.n + 1}), 15, Color(.65, .82, .95, a), 0, 0)
	var tip: String = Lang.arr("ship_tips")[Ld.n % Lang.arr("ship_tips").size()]
	var font = ThemeDB.fallback_font
	var lines = []
	var line = ""
	for w in tip.split(" "):
		var t2 = (line + " " + w) if line != "" else w
		if font.get_string_size(t2, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x > W - 220:
			lines.append(line); line = w
		else:
			line = t2
	lines.append(line)
	for i in lines.size():
		text_fn.call(ci, Vector2(W / 2, 384 + i * 26 + top), lines[i], 18, Color(1, 1, 1, a), 0, 0, Color.BLACK, font)
	var p: float = min(1.0, Ld.done)
	pn.rrect(W / 2 - 150, H - 74, 300, 8, 4, Color(1, 1, 1, .2))
	pn.rrect(W / 2 - 150, H - 74, 300 * p, 8, 4, Color("#8ad8ff"))
	var lt = Lang.t("load_assets", {n=int(p * 100)}) if p < 1.0 else Lang.t("load_ready")
	text_fn.call(ci, Vector2(W / 2, H - 52 + top), lt, 13, Color(.65, .82, .95, a), 0, 0, Color.BLACK, font)
	pn.alpha = 1.0
	pn.pop()

## Bodies going under: drawn over the water, tinted sea-blue and fading with depth (Sea._sink moves them).
static func sunk(g, pn: Pen) -> void:
	for q in g.sea.falling:
		if not q.get("under", false) or q.get("done", false):
			continue
		var f = q.f
		var a: float = Sea.sunk_alpha(q)
		if a <= .01:
			continue
		var c := Vector2(f.x, GY + f.y - 70)
		var sx: float = f.x; var sy: float = f.y
		f.x = 0.0; f.y = 0.0; f.hidden = false
		pn.push(Transform2D(q.rot, c) * Transform2D(0, Vector2(0, -(GY - 70))))
		pn.alpha = a
		pn.tint = Color(.16, .42, .62, .55)
		Art.fighter(pn, f, false)
		pn.tint = Color(0, 0, 0, 0)
		pn.alpha = 1.0
		pn.pop()
		f.x = sx; f.y = sy; f.hidden = true
