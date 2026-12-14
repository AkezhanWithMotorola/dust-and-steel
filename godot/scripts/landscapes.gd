extends RefCounted
## Two parallax backdrops. Their animation depends on time and arena mood,
## never the random stream used by combat.
const Pen := preload("res://scripts/pen.gd")

static func _hill(p: Pen, y: float, amp: float, offset: float, c: Color) -> void:
	var pts := PackedVector2Array([Vector2(-90, 450)])
	for i in 42:
		var x := -90 + i * 28
		var h := sin(x * .009 + offset) + .36 * sin(x * .015 - offset)
		pts.append(Vector2(x, y - h * amp))
	pts.append(Vector2(1058, 450))
	p.poly(pts, c)

static func _mill(p: Pen, pos: Vector2, size: float, angle: float, light: float) -> void:
	var wood := Color("#66364a")
	var canvas := Color("#ffe1a4")
	p.push(Transform2D(0, Vector2.ONE * size, 0, pos))
	p.poly([Vector2(-32, 0), Vector2(-19, -121), Vector2(18, -121), Vector2(34, 0)], Color("#e99762"))
	p.poly([Vector2(-32, 0), Vector2(-19, -121), Vector2(3, -121), Vector2(-5, 0)], Color("#a9514b"))
	p.tri(Vector2(-31, -108), Vector2(0, -145), Vector2(30, -108), wood)
	p.tri(Vector2(0, -145), Vector2(30, -108), Vector2(14, -108), Color("#b94e45"))
	p.rect(-27, -55, 55, 6, wood)
	p.rrect(-9, -31, 18, 42, 8, wood)
	p.rrect(5, -84, 8, 18, 4, wood.lerp(Color("#fff2a5"), light))
	p.circ(Vector2(9, -75), 17, Color(1, .88, .38, light * .22))
	for i in 4:
		p.push(Transform2D(angle + i * PI / 2, Vector2(0, -111)))
		p.poly([Vector2(0, -96), Vector2(18, -96), Vector2(10, -30), Vector2(0, -22)], canvas)
		p.line(Vector2.ZERO, Vector2(0, -99), wood, 4)
		for k in 4:
			p.line(Vector2(0, -92 + k * 16), Vector2(17 - k * 2, -92 + k * 16), Color("#bf7052"), 1.5)
		p.pop()
	p.circ(Vector2(0, -111), 10, wood)
	p.circ(Vector2(1, -112), 5, Color("#e98646"))
	p.pop()

static func steppe(p: Pen, t: float, mood: float, cam: float) -> void:
	var dx := (480 - cam) * .065
	var sun := Vector2(678, 232)
	for i in 5: p.circ(sun, 142 - i * 16, Color(1, .84, .47, .08))
	p.circ(sun, 64, Color("#fff1ab"))
	for i in 11:
		var x := fposmod(i * 307.0 + t * (5 + i % 4), 1240) - 140
		var y := 100 + i * 47 % 169
		p.ellipse(Vector2(x, y), 34 + i * 31 % 78, 3 + i % 4, Color(1, .9, .75, .38))
		p.ellipse(Vector2(x - 23, y - 5), 28, 5, Color(1, .9, .75, .32))
	_hill(p, 287, 34, 4.0 + dx * .006, Color("#c67368"))
	_hill(p, 319, 32, 1.0 + dx * .008, Color("#a5595c"))
	var light := clampf(.6 + mood * .33, 0, 1)
	_mill(p, Vector2(751 + dx, 342), .58, t * .46 + .3, light)
	_mill(p, Vector2(856 + dx, 328), .38, t * .63, light)
	_hill(p, 350, 27, 2.2 + dx * .01, Color("#804454"))
	_mill(p, Vector2(167 + dx * 1.7, 382), 1.09, t * .32, light)
	_hill(p, 378, 17, .24 + dx * .012, Color("#d27c43"))
	for i in 72:
		var x := -60 + i * 16 + dx * 1.4
		var y := 385.0 + sin(x * .01) * 12 + i * 23 % 15
		var tip := Vector2(x + 6 + 4 * sin(t * 2.6 - x * .02), y - 21)
		p.line(Vector2(x, y + 20), tip, Color("#ac5b36"), 2)
		p.line(tip, tip + Vector2(6, -10), Color("#ffd179"), 4)
	_hill(p, 394, 12, .7 + dx * .013, Color("#9f5039"))
	for i in 16:
		var x := -60.0 + i * 76 + dx * 2
		p.line(Vector2(x, 398), Vector2(x + 76, 398), Color("#663045"), 6)
		p.line(Vector2(x, 423), Vector2(x - 2, 384 + i % 4), Color("#532b42"), 9)
	for i in 18:
		var x := fposmod(118.0 * i + t * (45 + i % 6 * 8), 1050) - 45
		var y := 304.0 + i * 39 % 117 + sin(t * 2 + i) * 13
		p.line(Vector2(x, y), Vector2(x + 7, y - 3 * cos(t * 4 + i)), Color(1, .88, .51, .85), 2)
	if mood < 0: p.rect(-60, -60, 1080, 500, Color(.91, .52, .32, -.065 * mood))

static func hay(p: Pen) -> void:
	for pos in [Vector2(-19, -19), Vector2(19, -19), Vector2(0, -54)]:
		p.circ(pos, 21, Color("#723c33"))
		p.circ(pos, 18, Color("#f1ad39"))
		p.ring(pos, 13, Color("#b86828"), 3, .4, 5.8)
		p.ring(pos, 7, Color("#ffe381"), 3, 3.3, 8.3)
		p.line(pos + Vector2(-13, -14), pos + Vector2(9, -16), Color("#ffe68e"), 2)

static func crystals(p: Pen, t: float, brightness: float) -> void:
	var shine := .5 + .5 * sin(t * 2.7)
	p.circ(Vector2(0, -38), 51, Color(.22, .98, 1, .15 * brightness))
	for i in 3:
		var h: float = [62, 94, 49][i]
		p.push(Transform2D([-.45, .11, .62][i], Vector2((i - 1) * 9, -3)))
		var tip := Vector2(0, -h)
		var l := Vector2(-13, 22 - h)
		var r := Vector2(13, 22 - h)
		var center := Vector2(2, 31 - h)
		p.poly([Vector2(-10, 2), l, center, Vector2(0, 1)], Color("#267499"))
		p.poly([Vector2(0, 1), center, r, Vector2(10, 2)], Color("#34c4c1"))
		p.tri(tip, l, center, Color("#9affef"))
		p.tri(tip, center, r, Color("#58e8f5"))
		p.line(tip, r, Color(.85, 1, 1, (.4 + .6 * shine) * brightness), 2)
		p.pop()
	p.ellipse(Vector2(1, -2), 32, 6, Color("#264d74"))

static func grotto(p: Pen, t: float, mood: float, cam: float) -> void:
	var dx := (480 - cam) * .08
	var light := clampf(.75 + mood * .21, .13, 1.25)
	# Overlapping limestone spires frame the bright lake.
	for i in 17:
		var x := -70 + i * 70 + dx
		var top := 155 + i * 87 % 137
		p.poly([Vector2(x - 45, 369), Vector2(x - 12, top + 16), Vector2(x + 7, top),
			Vector2(x + 22, top + 57), Vector2(x + 55, 369)], Color("#397394"))
	for i in 3:
		var x: float = [208, 266, 756][i] + dx
		var w: float = [50, 11, 28][i]
		p.rect(x, 0, w, 348, Color("#66cdda"))
		p.rect(x + 3, 0, w * .37, 348, Color("#9cece4"))
		for j in 10:
			var y := fposmod(t * (152 + j * 11) + j * 57, 321)
			p.line(Vector2(x + j * .097 * w, y), Vector2(x + j * .097 * w, y + 23), Color(.87, 1, 1, .48), 2)
	p.rect(-60, 345, 1080, 100, Color("#187492"))
	for i in 64:
		var x := i * 217 % 980 - 10 + sin(t * 1.4 + i) * 9
		var y := 346 + i * 19 % 76
		var glow := absf(x - 238 - dx) < 70 or absf(x - 765 - dx) < 40
		p.ellipse(Vector2(x, y), 5 + i % 21, 1 + i % 2, Color(.57, 1, .98, .58 if glow else .17))
	for i in 16:
		var x := (229.0 if i < 9 else 765.0) + dx + 35 * sin(i * 9.5)
		p.circ(Vector2(x, 345 + 3.0 * sin(t * 4.2 + i)), 6 + i % 8, Color(.67, 1, .98, .42))
	# The opening is wider in the middle, leaving headroom over the fighters.
	for side in [-1, 1]:
		p.push(Transform2D(0, Vector2(side, 1), 0, Vector2(480 + dx * 1.4, 0)))
		p.poly([Vector2(-36, -60), Vector2(575, -60), Vector2(575, 428), Vector2(294, 428), Vector2(323, 344),
			Vector2(375, 320), Vector2(355, 227), Vector2(395, 189), Vector2(246, 149), Vector2(145, 92), Vector2(-36, 70)], Color("#142641"))
		p.poly([Vector2(316, 428), Vector2(380, 352), Vector2(408, 236), Vector2(555, 142), Vector2(555, 430)], Color("#101731"))
		for k in 10:
			var x := 12 + k * 43
			var h: int = 54 + k * 10 + (k * 41 + 17 * side + 64) % 73
			p.tri(Vector2(x - 37, 10), Vector2(x + 36, 10), Vector2(x, h), Color("#182a49"))
			p.tri(Vector2(x - 23, h * .46), Vector2(x, h), Vector2(x - 4, h - 45), Color("#265075"))
		for k in 4:
			var sc := .45 + k * .17
			p.push(Transform2D(0, Vector2.ONE * sc, 0, Vector2(292 + k * 55, 418)))
			crystals(p, t + k * 1.7, light)
			p.pop()
		p.pop()
	for i in 26:
		var x := i * 181 % 960 + 8 * sin(t * .72 + i)
		var y := 140 + i * 137 % 260 + 12 * cos(t + i)
		var a := (.48 + .32 * sin(t * 1.4 + i)) * light
		p.circ(Vector2(x, y), 5, Color(.23, 1, .95, a * .23))
		p.circ(Vector2(x, y), 1.8, Color(.6, 1, .93, a))
	p.rect(-60, 0, 1080, 420, Color(.035, .05, .18, .31 - .2 * light))

static func floor_detail(p: Pen, arena: String, t: float) -> void:
	if arena == "steppe":
		for i in 48:
			var pos := Vector2(i * 197 % 970, 426 + i * 47 % 114)
			p.line(pos, pos + Vector2(4 + i % 12, -2 + i % 5), Color(1, .82, .48, .38), 2)
	else:
		for i in 13:
			var x := -20 + i * 86
			p.line(Vector2(x, 420), Vector2(x + (x - 480) * .25, 550), Color(.08, .13, .26, .4), 2)
		for y in [442, 489, 536]:
			p.rect(-60, y, 1080, 2, Color(.1, .14, .28, .42))
		for i in 19:
			var pos := Vector2(i * 229 % 950, 430 + i * 67 % 110)
			p.ellipse(pos, 4 + i % 10, 1.5, Color(.5, 1, 1, .15 + .1 * sin(t * 3 + i)))


## An arena described by an XML file (maps.gd): the sun, drifting clouds, parallax hills, grass, floor specks.
static func generic(p: Pen, d: Dictionary, t: float, mood: float, cam: float) -> void:
	var dx := (480 - cam)
	if not d.sun.is_empty():
		var sp := Vector2(d.sun.x + dx * .02, d.sun.y)
		for i in 5: p.circ(sp, d.sun.r * 2.2 - i * d.sun.r * .25, Color(d.sun.c, .07))
		p.circ(sp, d.sun.r, d.sun.c)
	for i in d.clouds:
		var x: float = fposmod(i * 263.0 + t * (6 + i % 5), 1240) - 140
		var y: float = 70 + (i * 53) % 150
		p.ellipse(Vector2(x, y), 40 + (i * 29) % 60, 7 + i % 4, Color(1, 1, 1, .45))
		p.ellipse(Vector2(x - 26, y - 6), 30, 6, Color(1, 1, 1, .35))
	var hl: Array = d.hills
	for k in hl.size():
		var h: Dictionary = hl[k]
		_hill(p, h.y, h.amp, h.seed + dx * h.par * .01, h.c)
		if k == hl.size() - 2:
			# grass tufts on the second-to-last ridge sway in the wind
			for i in 40:
				var gx: float = -60.0 + i * 27 + dx * h.par
				var gy: float = h.y - (sin(gx * .009 + h.seed) + .36 * sin(gx * .015 - h.seed)) * h.amp + 6
				p.line(Vector2(gx, gy), Vector2(gx + 3 * sin(t * 2.2 + i), gy - 12), h.c.lightened(.25), 2)
	if mood < 0: p.rect(-60, -60, 1080, 500, Color(0, 0, 0, -.05 * mood))
	elif mood > 0: p.rect(-60, -60, 1080, 500, Color(1, .9, .6, .03 * mood))

static func generic_floor(p: Pen, d: Dictionary) -> void:
	var c: Color = (d.pal.gr[0] as Color).lightened(.2)
	for i in 40:
		var pos := Vector2(i * 197 % 970, 428 + i * 47 % 110)
		p.ellipse(pos, 3 + i % 8, 1.4, Color(c, .35))
