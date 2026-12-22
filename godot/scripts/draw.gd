extends RefCounted
## Procedural art: fighters (skeleton + head types + damage), weapons, items, drops.
## Fighters are drawn WITHOUT the heavy ink contour of the HTML version: their edges,
## rim light and shading come from shaders/fighter_light.gdshader, driven by the sun,
## the moon and the campfire.

const D := preload("res://scripts/data.gd")
const Pen := preload("res://scripts/pen.gd")
const INKC := Color("#2a120c")
const CRACK := Color("#3a2420")

static func pose_mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var o = {}
	for key in a:
		o[key] = a[key] + (b.get(key, a[key]) - a[key]) * k
	return o

## Draws the weapon held at `pos`, pointing along `ang`.
const STOW_ST := ["grab", "grabbed", "fin", "fin_d", "ko", "rise"]
const THR_POP := .3

static func weapon(pn: Pen, type: String, pos: Vector2, ang: float) -> void:
	pn.push(Transform2D(ang, pos))
	var L: float = D.WP[type].len
	var dark = Color("#2a1a14")
	match type:
		"dagger":
			pn.line(Vector2(-10, 0), Vector2(2, 0), Color("#2f2a26"), 5)
			pn.rect(0, -9, 5, 18, dark)
			pn.poly(PackedVector2Array([Vector2(5, -4), Vector2(L - 7, -3.4), Vector2(L, 0), Vector2(L - 7, 3.4), Vector2(5, 4)]), Color("#dfe6ef"))
			pn.line(Vector2(8, 0), Vector2(L - 5, 0), Color("#a8b3c2"), 1.2, false)
		"stick":
			pn.line(Vector2(-10, 0), Vector2(L, 0), Color("#a8743f"), 6)
			pn.circ(Vector2(L * .45, 0), 2.5, Color("#6e4523"))
			pn.circ(Vector2(L * .75, 1), 2, Color("#6e4523"))
		"sword":
			pn.line(Vector2(-12, 0), Vector2(6, 0), Color("#3b2a20"), 6)
			pn.rect(4, -13, 8, 26, dark)
			pn.rect(5.5, -11, 5, 22, Color("#ffcf6b"))
			pn.poly(PackedVector2Array([Vector2(12, -4.5), Vector2(L - 12, -4.5), Vector2(L, 0), Vector2(L - 12, 4.5), Vector2(12, 4.5)]), Color("#e9eef5"))
			pn.line(Vector2(14, 0), Vector2(L - 8, 0), Color("#aab6c4"), 1.5, false)
		_:
			pn.line(Vector2(-10, 0), Vector2(L - 24, 0), Color("#7a4a24"), 7)
			pn.ellipse(Vector2(L - 16, 0), 24, 12, Color("#9a6232"))
			for p in [Vector2(-8, -8), Vector2(4, -9), Vector2(14, -4), Vector2(-2, 8), Vector2(10, 7)]:
				pn.circ(Vector2(L - 16 + p.x, p.y * .8), 2.4, Color("#e6ddcf"))
	pn.pop()

static func item(pn: Pen, type: String, pos: Vector2, rot: float) -> void:
	pn.push(Transform2D(rot, pos))
	if D.THROW.has(type):
		match type:
			"knives":
				for i in 3:
					weapon(pn, "dagger", Vector2(-16 + i * 4, 8 - i * 2), -1.2 + i * .35)
			"shuriken":
				throwable(pn, "shuriken", Vector2(-10, -4), .3)
				throwable(pn, "shuriken", Vector2(10, 2), 1.0)
			"crossbow":
				throwable(pn, "crossbow", Vector2(0, -2), 0.0)
			_:
				throwable(pn, "bomb", Vector2(0, -4), 0.0)
	elif type == "mag":
		# an olive ammo box with a row of brass rounds sticking out of the top
		pn.rrect(-16, -12, 32, 22, 3, Color("#5a6a2a"))
		pn.rect(-16, -4, 32, 4, Color("#3e4a1c"))
		for i in 5:
			pn.rrect(-12 + i * 5.5, -20, 4, 9, 1.5, Color("#e8b84a"))
			pn.circ(Vector2(-10 + i * 5.5, -20), 2, Color("#c8783a"))
		pn.rect(-6, 2, 12, 5, Color("#ffd24a"))
	elif type == "medkit":
		# a round flask of green medicine with a cork and a red cross label
		pn.circ(Vector2(0, -6), 15, Color(.85, .95, 1, .55))
		pn.circ(Vector2(0, -3), 12, Color("#46e07a"))
		pn.ellipse(Vector2(0, -10), 10, 3, Color("#9cffb8"))
		pn.rect(-5, -30, 10, 10, Color(.85, .95, 1, .7))
		pn.rrect(-6, -36, 12, 7, 2, Color("#a0703a"))
		pn.rrect(-7, -6, 14, 12, 2, Color(1, 1, 1, .95))
		pn.rect(-1.8, -4.5, 3.6, 9, Color("#e02a3a"))
		pn.rect(-4.5, -1.8, 9, 3.6, Color("#e02a3a"))
		pn.circ(Vector2(-6, -12), 2.5, Color(1, 1, 1, .8))
	elif type == "boots":
		for ox in [-12.0, 12.0]:
			pn.poly(PackedVector2Array([Vector2(ox - 8, -22), Vector2(ox + 4, -22), Vector2(ox + 4, -4), Vector2(ox + 16, -2), Vector2(ox + 16, 6), Vector2(ox - 8, 6)]), D.BOOT)
			pn.poly(PackedVector2Array([Vector2(ox - 8, -18), Vector2(ox - 20, -24), Vector2(ox - 16, -14), Vector2(ox - 8, -12)]), Color.WHITE)
	else:
		for ox in [-13.0, 13.0]:
			pn.circ(Vector2(ox, -4), 12, D.BOOT)
			pn.circ(Vector2(ox - 9, 2), 5, D.BOOT.darkened(.15))
			pn.rect(ox - 8, 7, 16, 7, Color.WHITE)
	pn.pop()

## part: 0 = the markers (glow, arrow, fall streak), 1 = the item itself (lit layer), -1 = both.
static func drop(pn: Pen, d: Dictionary, now: float, part := -1) -> void:
	if d.landed and d.life < 3.0 and int(now / 0.12) % 2 == 1:
		return
	var rb: float = d.get("rb", 0.0)
	if rb > 0:
		pn.tint = Color.from_hsv(fmod(now * .6 + d.x * .004, 1.0), .75, 1.0, min(1.0, rb) * .7)
	_drop(pn, d, now, part)
	pn.tint = Color(0, 0, 0, 0)

static func _drop(pn: Pen, d: Dictionary, now: float, part := -1) -> void:
	var is_w: bool = D.WP.has(d.type)
	if part != 1:
		_drop_marks(pn, d, now, is_w)
	if part == 0:
		return
	if is_w:
		var L: float = D.WP[d.type].len
		weapon(pn, d.type, Vector2(d.x - cos(d.rot) * L / 2, d.y - sin(d.rot) * L / 2), d.rot)
	else:
		item(pn, d.type, Vector2(d.x, d.y - 12), 0.0 if d.landed else d.rot)

static func _drop_marks(pn: Pen, d: Dictionary, now: float, is_w: bool) -> void:
	if d.type == "mag":
		if d.landed:
			pn.ellipse(Vector2(d.x, D.GY + 2), 40, 9, Color("#ffd24a33"))
			var by2: float = D.GY - 46 + sin(now * 5.0) * 5.0
			pn.tri(Vector2(d.x - 7, by2 - 7), Vector2(d.x + 7, by2 - 7), Vector2(d.x, by2 + 2), Color("#ffd24a"))
		else:
			# the little parachute it floats down on
			var top = Vector2(d.x, d.y - 70)
			var cp = Pen.qcurve(top + Vector2(-26, 10), top + Vector2(0, -16), top + Vector2(26, 10), 10)
			cp.append(top + Vector2(0, 4))
			pn.poly(cp, Color("#ff7a2a"))
			pn.tri(top + Vector2(-8, -6), top + Vector2(8, -6), top + Vector2(0, 4), Color("#fff3e4"))
			pn.polyline(PackedVector2Array([top + Vector2(-26, 10), top + Vector2(-13, 2), top + Vector2(0, 4), top + Vector2(13, 2), top + Vector2(26, 10)]), Color("#b84a1a"), 2)
			pn.line(top + Vector2(-26, 10), Vector2(d.x - 10, d.y - 30), Color(1, 1, 1, .6), 1.5)
			pn.line(top + Vector2(26, 10), Vector2(d.x + 10, d.y - 30), Color(1, 1, 1, .6), 1.5)
			pn.line(top + Vector2(0, 4), Vector2(d.x, d.y - 30), Color(1, 1, 1, .6), 1.5)
		return
	if d.landed:
		pn.ellipse(Vector2(d.x, D.GY + 2), 46, 10, Color("#ffcf6b33") if is_w else Color("#ff5a7a33"))
		var by: float = D.GY - 48 + sin(now * 5.0) * 5.0
		pn.tri(Vector2(d.x - 8, by - 8), Vector2(d.x + 8, by - 8), Vector2(d.x, by + 2), Color("#ffcf6b") if is_w else Color("#ff8fa3"))
	else:
		pn.line(Vector2(d.x, d.y - 40), Vector2(d.x, d.y - 90), Color(1, 1, 1, .33), 2, false)

## Ground shadow and aura (drawn under the lit fighter layer, not affected by the light shader).
static func under(pn: Pen, f) -> void:
	if f.hidden:
		return
	var fc: float = f.face
	var k = 1.0 + f.y / 600.0
	pn.ellipse(Vector2(f.x - (fc * f.ko_dir() * f.koA * 40.0 if f.koA > 0 else 0.0), D.GY + 4), (40 + f.koA * 30) * k, 9 * k, Color(.08, .03, .04, .33))

static func glow(pn: Pen, f) -> void:
	var g: Array = f.glows
	for e in g:
		var p: Vector2 = e[0]
		var col: Color = e[1]
		var r: float = e[2]
		pn.circ(p, r * 2.4, Color(col, .12))
		pn.circ(p, r * 1.4, Color(col, .22))
	if f.st == "ult":
		var r = 70.0 + sin(f.anim * 25.0) * 8.0
		pn.circ(f.sh_pos + Vector2(0, 20), r, Color(1, .35, .23, .18))
		pn.circ(f.sh_pos + Vector2(0, 20), r * .6, Color(1, .8, .42, .25))
	if f.rage():
		var r2 = 78.0 + sin(f.anim * 14.0) * 10.0
		pn.circ(f.sh_pos + Vector2(0, 30), r2, Color(1, .24, .16, .12))
		pn.circ(f.sh_pos + Vector2(0, 30), r2 * .55, Color(1, .24, .16, .14))
	if f.atk == "s":
		pn.circ(f.hand_pos, 22 + sin(f.t * 40.0) * 3.0, Color(f.ch.acc, .35))
		pn.circ(f.hand_pos, 13, Color(f.ch.acc, .6))

## Main fighter drawing. `ghost` = motion-trail copy (simplified, translucent).
static func fighter(pn: Pen, f, ghost: bool) -> void:
	if f.hidden:
		return
	var P: Dictionary = f.pose
	var fc: float = f.face
	var pl: Dictionary = f.ch
	var L = 36.0
	var hipH: float = max(max(L * (cos(P.bTh) + cos(P.bSh)), L * (cos(P.fTh) + cos(P.fSh))), 24.0)
	var foot = Vector2(f.x, D.GY + f.y)
	var pushed = false
	var bscale = false
	if f.boss:
		bscale = true
		var bs: float = pl.get("scale", 1.3)
		pn.push(Transform2D(0, Vector2(bs, bs), 0, foot) * Transform2D(0, -foot))
	var turn: float = f.spin_a if f.st in ["ko", "fin", "spec"] else f.tumble_angle()
	var spun: bool = absf(turn) > .001
	if spun:
		var c := Vector2(f.x, D.GY + f.y - 70)
		pn.push(Transform2D(0, c) * Transform2D(turn * fc, Vector2.ZERO) * Transform2D(0, -c))
	if f.koA > 0:
		pushed = true
		pn.push(Transform2D(0, foot) * Transform2D(-fc * f.ko_dir() * f.koA, Vector2.ZERO) * Transform2D(0, -foot - Vector2(0, min(1.0, f.koA / 1.5) * 8.0)))
	var hip = Vector2(f.x, D.GY + f.y - hipH)
	var sl = sin(P.lean)
	var cl = cos(P.lean)
	var neck = hip + Vector2(sl * 56 * fc, -cl * 56)
	var head = hip + Vector2(sl * 78 * fc, -cl * 78)
	var sh = hip + Vector2(sl * 50 * fc, -cl * 50)
	var pt = func(o: Vector2, a: float, l: float) -> Vector2: return o + Vector2(sin(a) * l * fc, cos(a) * l)
	var fl: bool = f.flash > 0 and not ghost
	var hurt1: bool = (f.hp < f.hpmax * .7 or f.skull) and not ghost
	var hurt2: bool = (f.hp < f.hpmax * .35 or f.skull) and not ghost
	var boot_on: bool = f.boots > 0
	var glows: Array = []
	var C = func(col: Color) -> Color: return Color.WHITE if fl else col
	# 20 HP and less: the part that took the most blows glows red, in a slow heartbeat
	var part: String = f.sorest() if f.sore_k > .01 and not ghost else ""
	var red_k: float = f.sore_k * (.68 + .2 * sin(f.anim * 6.0))
	var R = func(where: String, col: Color) -> Color:
		return C.call(col.lerp(Color(.93, .07, .09, col.a), red_k)) if where == part else C.call(col)
	var crack = func(pts: Array, col: Color, w: float) -> void: pn.polyline(PackedVector2Array(pts), col, w)

	var leg = func(th: float, s: float, col: Color, cf: Color) -> void:
		var k: Vector2 = pt.call(hip, th, L)
		var ft: Vector2 = pt.call(k, s, L)
		pn.line(hip, k, C.call(col), 15)
		pn.line(k, ft, C.call(D.BOOT if boot_on else col), 12)
		pn.line(ft, ft + Vector2(fc * 11, 0), C.call(D.BOOT if boot_on else cf), 10 if boot_on else 8)
		if boot_on and not ghost:
			pn.tri(ft + Vector2(-fc * 4, -14), ft + Vector2(-fc * 18, -22), ft + Vector2(-fc * 14, -10), Color.WHITE)

	var arm = func(u: float, fa: float, col: Color, hand_c: Color, wp: String) -> Vector2:
		var e: Vector2 = pt.call(sh, u, 30)
		var h: Vector2 = pt.call(e, fa, 29)
		pn.line(sh, e, C.call(col), 11)
		pn.line(e, h, C.call(col), 9)
		if wp != "" and not ghost:
			var ang = (h - e).angle()
			weapon(pn, wp, h, ang)
			if f.atk == "w" and f.t > f.A.a0 and f.t < f.A.a1 + .05:
				var L2: float = D.WP[wp].len
				var a0 = ang - fc * .9
				pn.ring(e, L2 + 20, Color(1, 1, 1, .35), 14, min(a0, ang), max(a0, ang))
		var gl: bool = f.gl != null and wp == ""
		if pl.head == "mantis" and wp == "" and not ghost:
			var dv: Vector2 = (h - e).normalized()
			var pv: Vector2 = dv.orthogonal() * fc
			pn.poly(PackedVector2Array([h + dv * 4, e.lerp(h, .2) - pv * 18, e.lerp(h, .45) - pv * 6, h - dv * 6]), C.call(pl.skin))
			for k in 3:
				var sp0 = e.lerp(h, .35 + k * .18)
				pn.tri(sp0, sp0 - pv * 7 + dv * 3, sp0 + dv * 5, C.call(pl.mainD))
			pn.circ(h, 5, C.call(hand_c))
			return h
		pn.circ(h, 11.0 if gl else 7.0, C.call(D.BOOT if gl else hand_c))
		return h

	# tail
	if pl.tail != "" and not ghost:
		if pl.tail == "tiger":
			var tt = PackedVector2Array([hip])
			for i in range(1, 7):
				tt.append(hip + Vector2(-fc * i * 10, i * 3 - (i * i) * .9 + sin(f.anim * 5 + i * .7) * 4))
			pn.polyline(tt, pl.main, 7)
			for i in [2, 4, 6]:
				pn.circ(tt[i], 4, Color("#2a1a10"))
		elif pl.tail == "curl":
			var cp = PackedVector2Array([hip])
			for i in range(1, 14):
				var u = i / 13.0
				var rr = 34.0 * (1.0 - u * .75)
				var ang = u * 5.5 + sin(f.anim * 2.0) * .2
				cp.append(hip + Vector2(-fc * (20 + u * 30 + cos(ang) * rr * u), 20 + sin(ang) * rr * u - u * 10))
			pn.polyline(cp, pl.mainD, 8)
			pn.polyline(cp, pl.main, 4)
		elif pl.tail == "scarf":
			var sp2 = PackedVector2Array([neck])
			for i in range(1, 8):
				sp2.append(neck + Vector2(-fc * i * 11, i * 3 + sin(f.anim * 10 + i * .8) * (2 + i * 1.2)))
			pn.polyline(sp2, pl.acc, 7)
			pn.polyline(sp2, pl.acc.darkened(.35), 2)
		elif pl.tail == "demon":
			var tp2 = PackedVector2Array([hip])
			for i in range(1, 7):
				tp2.append(hip + Vector2(-fc * i * 9, i * 4 - i * i * 1.1 + sin(f.anim * 6 + i) * 3))
			pn.polyline(tp2, pl.mainD, 5)
			var tip = tp2[tp2.size() - 1]
			pn.tri(tip + Vector2(-fc * 11, -2), tip + Vector2(0, -8), tip + Vector2(0, 6), pl.acc)
		elif pl.tail == "shark":
			# a dorsal fin between the shoulders, leaning back
			var bk = hip.lerp(neck, .55) + Vector2(-fc * 10, 0)
			pn.poly(PackedVector2Array([bk + Vector2(fc * 10, 8), bk + Vector2(-fc * 30, -24 + sin(f.anim * 3.0) * 2), bk + Vector2(-fc * 14, 12)]), C.call(pl.mainD))
		elif pl.tail == "coat":
			# long coat tails behind the hips, flapping in the sea wind
			for k2 in 2:
				var w2 = sin(f.anim * 5.0 + k2 * 1.3) * 5.0
				var root = hip + Vector2(-fc * (4 + k2 * 6), -2)
				pn.poly(PackedVector2Array([root, root + Vector2(-fc * (18 + w2), 46), root + Vector2(-fc * (4 + w2 * .5), 50), root + Vector2(fc * 6, 4)]), C.call(pl.mainD if k2 == 0 else pl.main))
			pn.line(hip + Vector2(-fc * 10, 40), hip + Vector2(-fc * 22, 44), pl.acc, 2)
		elif pl.tail == "feather" or pl.tail == "raven":
			for i in 3:
				var w = sin(f.anim * 6 + i) * 3
				var pts = Pen.qcurve(hip + Vector2(0, -2), hip + Vector2(-fc * 26, 6 + i * 5 + w), hip + Vector2(-fc * 44, 16 + i * 9 + w), 8)
				pts.append(hip + Vector2(-fc * 38, 6 + i * 9 + w))
				pn.poly(pts, C.call(pl.mainD))
		else:
			var tp = PackedVector2Array([hip])
			for i in range(1, 5):
				tp.append(hip + Vector2(-fc * i * 11, i * 4 + sin(f.anim * 9 + i) * 4))
			pn.polyline(tp, pl.acc, 5)

	# grabs, finishers and knockouts are bare-handed: the weapon hangs at the belt like a sheath, pointing down
	# and back, well away from the head
	var stow: bool = f.wp != null and f.st in STOW_ST
	if stow and not ghost:
		weapon(pn, f.wp.type, hip + Vector2(-fc * 8, -4), Vector2(-fc * .75, 1).angle())
	if pl.head == "deimas":
		var flap := sin(f.anim * 5.0) * 6.0
		pn.tri(neck, hip + Vector2(-fc * (42 + flap), 13), hip + Vector2(8 * fc, -4), C.call(pl.mainD))
		pn.line(neck, hip + Vector2(-fc * (42 + flap), 13), C.call(pl.acc), 2)
	leg.call(P.bTh, P.bSh, R.call("leg", pl.legD), R.call("leg", pl.mainD))
	arm.call(P.bUa, P.bFa, R.call("arm", pl.mainD), R.call("arm", pl.skin if pl.org else pl.mainD), "")
	pn.line(hip, neck, R.call("body", pl.main), 28)
	if pl.org:
		pn.poly(PackedVector2Array([hip + Vector2(-15, -6), hip + Vector2(15, -6), hip + Vector2(19 - fc * 4, 22), hip + Vector2(-19 - fc * 4, 22)]), R.call("body", pl.main))
		pn.line(hip + Vector2(-13, -4), hip + Vector2(13, -4), C.call(pl.acc), 6)
		if pl.head == "deimas" and not ghost:
			pn.line(sh + Vector2(-12*fc,-3), hip + Vector2(11*fc,-6), Color("#673729"), 7)
			pn.line(sh + Vector2(-15,1), sh + Vector2(13,3), pl.mainD, 12)
			var gem: Vector2 = sh + Vector2(-6*fc,9)
			pn.circ(gem, 8, pl.acc)
			pn.circ(gem, 6, pl.legD)
			pn.polyline(PackedVector2Array([gem+Vector2(0,-4),gem,gem+Vector2(3,1)]), pl.acc, 1.6)
		if pl.head == "stone" and not ghost:
			for p in [Vector2(-9, -34), Vector2(6, -30), Vector2(-2, -18)]:
				pn.circ(hip + p, 5, pl.mainD)
		if hurt1:
			for p in [Vector2(-12, 22), Vector2(2, 22), Vector2(13, 21)]:
				var b: Vector2 = hip + p + Vector2(-fc * 4, 0)
				pn.tri(b, b + Vector2(4, -9), b + Vector2(8, 0), Color(0.1, .05, .05, .5))
		if hurt2:
			var m = (hip + neck) / 2
			crack.call([m + Vector2(-10, -12), m + Vector2(8, 2)], Color("#b3202a"), 3)
			crack.call([m + Vector2(-6, -2), m + Vector2(10, 10)], Color("#b3202a"), 3)
	else:
		var core = (hip + neck) / 2 + Vector2(0, -6)
		pn.circ(sh, 10, C.call(pl.mainD))
		if pl.head == "dome" and not ghost:
			pn.ellipse(core + Vector2(0, 6), 19, 22, C.call(pl.mainD))
		if pl.head == "heavy" and not ghost:
			pn.rrect(core.x - 18, core.y - 10, 36, 30, 6, C.call(pl.mainD))
		if hurt1:
			crack.call([core + Vector2(-12, -14), core + Vector2(-4, -8), core + Vector2(-10, 0)], CRACK, 2)
		if not ghost:
			pn.circ(core, 6, pl.acc)
			glows.append([pn.M * core, pl.acc, 6.0])
		if f.bkey == "frost" and not ghost:
			for d in [-1.0, 1.0]:
				var b0 = sh + Vector2(d * 12, -2)
				pn.tri(b0 + Vector2(-6, 0), b0 + Vector2(d * 4, -22), b0 + Vector2(6, 0), Color("#e8fdff"))
				pn.tri(b0 + Vector2(-3, 0), b0 + Vector2(d * 10, -14), b0 + Vector2(4, 2), Color("#9fe9ff"))
			pn.polyline(PackedVector2Array([core + Vector2(-10, -8), core + Vector2(-2, 0), core + Vector2(-8, 10)]), Color(1, 1, 1, .6), 2)
		if f.bkey == "thunder" and not ghost:
			for d in [-1.0, 1.0]:
				pn.rrect(sh.x + d * 10 - 5 - fc * 8, sh.y - 30, 10, 26, 3, pl.legD)
				pn.circ(Vector2(sh.x + d * 10 - fc * 8, sh.y - 32), 5, Color("#3b2f24"))
			if randf() < .06: f.steam = true
			var zap = .5 + .5 * sin(f.anim * 23.0)
			pn.circ(core, 9, Color(.5, .9, 1, .6 * zap))
			glows.append([pn.M * core, pl.acc, 12.0 * zap])
		if f.bkey == "boss" and not ghost:
			var pulse = .65 + .35 * sin(f.anim * 5.0)
			var lc = Color(1, .45 + .2 * pulse, .1, pulse)
			pn.polyline(PackedVector2Array([hip + Vector2(-6, -4), core + Vector2(4, 8), core + Vector2(-5, -6), neck + Vector2(3, 6)]), lc, 3)
			pn.polyline(PackedVector2Array([core + Vector2(4, 8), core + Vector2(12, 2)]), lc, 2)
			glows.append([pn.M * core, Color(1, .5, .1), 9.0 * pulse])

	_head(pn, f, head, fc, pl, ghost, fl, hurt1, hurt2, glows)
	if part == "head":
		# heads are all different: a red glow over the whole head instead of repainting each of them
		for k3 in 3: pn.circ(head + Vector2(0, -2), 23.0 - k3 * 4.0, Color(.95, .06, .08, .24 * red_k))
	if f.alt and not ghost and not f.boss:
		# second costume: a headband with two long tails streaming behind, and a sash across the chest
		var bandc: Color = C.call(pl.acc)
		pn.line(head + Vector2(-fc * 15, -11), head + Vector2(fc * 15, -13), bandc, 6)
		var knot = head + Vector2(-fc * 15, -11)
		for k2 in 2:
			var tail = PackedVector2Array([knot])
			for j in range(1, 6):
				tail.append(knot + Vector2(-fc * j * 8, j * (2.0 + k2 * 2.5) + sin(f.anim * 9.0 + j * .9 + k2) * (1.5 + j)))
			pn.polyline(tail, bandc, 4.0 - k2)
		pn.line(sh + Vector2(-fc * 8, -4), hip + Vector2(fc * 10, -6), Color(bandc, .9), 5)

	leg.call(P.fTh, P.fSh, R.call("leg", pl.leg), R.call("leg", pl.main))
	var hand: Vector2 = arm.call(P.fUa, P.fFa, R.call("arm", pl.main), R.call("arm", pl.skin if pl.org else pl.main), f.wp.type if f.wp != null and not stow else "")
	if f.bkey == "confetti" and not ghost:
		if f.st == "blast":
			toy_blaster(pn, hand, fc, f.t)
		elif f.st == "wind" and f.t < .8:
			teeth_box(pn, hand + Vector2(fc * 18, 4), fc, f.t * 3.0, f.t * 22.0, .8)
	# a held snowball / rock / coconut is tucked away for grabs, finishers and knockouts (no more snowball in the
	# mouth) and pops back into the hand afterwards
	if f.thr != null and not ghost and not (f.atk == "t" and f.released) and not (f.st in STOW_ST):
		var hp2: Vector2 = hand + Vector2(fc * 4, -4)
		var ps: float = 1.0 - clampf(f.thr_pop / THR_POP, 0, 1)
		if ps < 1.0:
			ps = ps * ps * (3.0 - 2.0 * ps) * (1.0 + .25 * sin(ps * PI))   # a little overshoot
			pn.push(Transform2D(0, hp2) * Transform2D(0, Vector2(ps, ps), 0, Vector2.ZERO) * Transform2D(0, -hp2))
		throwable(pn, f.thr.type, hp2, f.anim * (8.0 if f.thr.type == "shuriken" else 0.0) + (0.0 if fc > 0 else PI))
		if ps < 1.0:
			pn.pop()
			pn.ring(hp2, 10 + 14 * (1.0 - ps), Color(1, 1, 1, .6 * (1.0 - ps)), 2)
	if not ghost:
		f.hand_pos = pn.M * hand
		f.head_pos = pn.M * head
		f.sh_pos = pn.M * sh
		f.glows = glows
	if f.chute > 0 and not ghost:
		_chute(pn, f, head, sh, hand, fc, pl)
	if pushed:
		pn.pop()
	if spun:
		pn.pop()
	if bscale:
		pn.pop()

## Gunner / Sentry turret: a tripod with a drum and a barrel. ch is the owner's look (colours).
static func turret(pn: Pen, q: Dictionary, ch: Dictionary, now: float) -> void:
	var fc: float = q.face
	var unf: float = clampf(q.t / .45, 0, 1)
	unf = unf * unf * (3.0 - 2.0 * unf)
	var base = Vector2(q.x, D.GY)
	var sentry: bool = ch.key == "sentry"
	var body_c: Color = ch.main if not sentry else Color("#4a525c")
	var dark: Color = ch.mainD if not sentry else Color("#2a3038")
	# tripod legs open out as it unfolds
	for lx in [-1.0, 0.0, 1.0]:
		pn.line(base + Vector2(0, -26 * unf - 4), base + Vector2(lx * 24 * unf, 0), dark, 4)
	var head = base + Vector2(-fc * q.recoil * 3.0, -30 * unf - 14)
	pn.push(Transform2D(q.aim * .25 * fc, head))
	pn.rrect(-14, -11, 28, 20, 5, body_c)
	pn.rect(-14, 2, 28, 5, dark)
	# drum magazine at the back
	pn.circ(Vector2(-fc * 12, 4), 8, dark)
	pn.circ(Vector2(-fc * 12, 4), 4, Color("#e8b84a") if not q.get("empty", false) else Color("#6a5a3a"))
	# barrel
	var bl: float = 26.0 * unf
	pn.rect(minf(fc * 10, fc * (10 + bl)), -5, absf(bl), 6, Color("#2a2a2e"))
	pn.rect(minf(fc * (6 + bl), fc * (10 + bl)), -7, 4, 10, Color("#2a2a2e"))
	# sight / eye
	var lit: bool = q.ph == "set" and q.t > .45 and not q.get("empty", false)
	var ec: Color = ch.acc if lit else Color("#553a3a")
	if q.get("empty", false) and fmod(now, .5) < .25:
		ec = Color("#ff3a2a")
	pn.circ(Vector2(fc * 4, -4), 3.5, ec)
	if q.recoil > .5:
		pn.circ(Vector2(fc * (16 + bl), -2), 7.0 * q.recoil, Color(1, .85, .35, .8))
	pn.pop()
	# damage: one crack per hit taken
	for k in (D.TURRET.hp - int(q.hp)):
		pn.line(head + Vector2(-8 + k * 6, -10), head + Vector2(-4 + k * 6, 2), Color(0, 0, 0, .55), 2)

## Chrysanthemum's plant golem: a hulk of bark and stone wrapped in moss, with a flower on its head.
static func golem(pn: Pen, q: Dictionary, ch: Dictionary, now: float) -> void:
	var fc: float = q.face
	var grow: float = 1.0
	var a: float = 1.0
	if q.ph == "rise": grow = smoothstep(0.0, .7, q.t)
	if q.ph == "crumble":
		grow = 1.0 - smoothstep(0.0, .7, q.t) * .6
		a = 1.0 - smoothstep(.2, .7, q.t)
	var old_a: float = pn.alpha
	pn.alpha = old_a * a
	var base = Vector2(q.x, D.GY)
	pn.push(Transform2D(0, Vector2(1, grow), 0, base) * Transform2D(0, -base))
	var bark := Color("#5a3a22")
	var barkD := Color("#3a2414")
	var moss := Color("#4f9a3a")
	var bob: float = sin(q.step) * 3.0 if q.ph == "walk" else 0.0
	# legs: two stumps that step in turn
	for s2 in [-1.0, 1.0]:
		var lift: float = maxf(0.0, sin(q.step + (0.0 if s2 < 0 else PI))) * 8.0 if q.ph == "walk" else 0.0
		pn.rrect(q.x + s2 * 16 - 10, D.GY - 46 - lift, 20, 46, 6, barkD)
	# body
	var body = base + Vector2(0, -96 + bob)
	pn.ellipse(body, 38, 46, bark)
	pn.ellipse(body + Vector2(-fc * 8, -14), 26, 18, moss)
	for k in 4:
		pn.line(body + Vector2(-20 + k * 12, 18), body + Vector2(-16 + k * 12, 36), barkD, 3)
	# arms: the front one winds back, then swings down
	var wk: float = 0.0
	if q.ph == "wind":
		wk = -smoothstep(0.0, .45, q.t) if q.t < .5 else lerpf(-1.0, 1.0, clampf((q.t - .5) / .12, 0, 1))
	for s3 in [-1.0, 1.0]:
		var front: bool = s3 == fc
		var sh = body + Vector2(s3 * 30, -18)
		var ang: float = .3 + (wk * 1.6 if front else 0.0)
		var hand = sh + Vector2(s3 * sin(ang) * 22 + (fc * wk * 20 if front else 0.0), cos(ang) * 44)
		pn.line(sh, hand, bark, 16)
		pn.circ(hand, 13, barkD)
		pn.circ(hand + Vector2(0, -4), 6, moss)
	# head: a knot with glowing eyes and a pink bloom
	var head = body + Vector2(fc * 6, -52)
	pn.circ(head, 20, bark)
	pn.ellipse(head + Vector2(-fc * 4, -14), 16, 7, moss)
	var eye: Color = ch.acc if q.ph != "crumble" else Color("#553a3a")
	for e in [-1.0, 1.0]:
		pn.circ(head + Vector2(fc * (6 + e * 6), -2), 3.2, eye)
	for i in 8:
		var an: float = TAU * i / 8.0 + now * .5
		pn.ellipse(head + Vector2(-fc * 10, -20) + Vector2(cos(an), sin(an)) * 7, 5, 2.4, ch.acc, an)
	pn.circ(head + Vector2(-fc * 10, -20), 4, Color("#ffd24a"))
	# cracks for each hit taken
	for k2 in (D.GOLEM.hp - int(q.hp)):
		pn.line(body + Vector2(-14 + k2 * 12, -30), body + Vector2(-8 + k2 * 12, -6), Color(0, 0, 0, .6), 3)
	pn.pop()
	pn.alpha = old_a

## Vines wrapped around a rooted fighter: they grow up quickly, then wither as the roots let go.
static func vines(pn: Pen, f, now: float) -> void:
	if f.roots_t <= 0 or f.hidden:
		return
	var k: float = clampf(f.roots_t / .4, 0, 1)
	var h: float = 150.0 * f.ch.get("scale", 1.0) * k
	var base = Vector2(f.x, D.GY + f.y)
	for v in 4:
		var ph: float = v * 1.6
		var pts = PackedVector2Array()
		for i in 13:
			var y: float = -h * i / 12.0
			var x: float = sin(i * .9 + ph + now * 2.0) * (30.0 - i * .8)
			pts.append(base + Vector2(x, y))
		pn.polyline(pts, Color("#2f6a24") if v % 2 else Color("#3f8a2a"), 5)
		for j in range(2, 12, 3):
			var lp: Vector2 = pts[j]
			pn.ellipse(lp + Vector2(6, -2), 7, 3, Color("#6ac04a"), .6 + v)
		if v == 0:
			pn.circ(pts[12], 5, f.ch.acc if f.ch.key == "chrys" else Color("#ff6ab0"))
	# thorny ring at the feet
	for t in 7:
		var x2: float = -36 + t * 12
		pn.tri(base + Vector2(x2 - 5, 0), base + Vector2(x2, -14 * k), base + Vector2(x2 + 5, 0), Color("#2f6a24"))

## Captain's anchor: a black iron anchor with a ring.
static func anchor(pn: Pen, p: Vector2, rot: float) -> void:
	pn.push(Transform2D(rot, p))
	var c := Color("#2a2e36")
	pn.line(Vector2(-22, 0), Vector2(20, 0), c, 6)
	pn.ring(Vector2(-26, 0), 6, c, 3)
	pn.line(Vector2(-12, -10), Vector2(-12, 10), c, 5)
	var arc = Pen.qcurve(Vector2(16, -18), Vector2(30, 0), Vector2(16, 18), 8)
	pn.polyline(arc, c, 6)
	pn.tri(Vector2(16, -18), Vector2(10, -26), Vector2(22, -22), c)
	pn.tri(Vector2(16, 18), Vector2(10, 26), Vector2(22, 22), c)
	pn.pop()

## Confetti's toy blaster: an orange-and-green ray gun with a glowing bulb tip.
static func toy_blaster(pn: Pen, hand: Vector2, fc: float, t: float) -> void:
	pn.push(Transform2D(0, Vector2(fc, 1), 0, hand))
	pn.rrect(-4, -2, 10, 16, 3, Color("#3aa84a"))
	pn.rrect(-6, -10, 30, 12, 5, Color("#ff8a2a"))
	for i in 3:
		pn.rect(4 + i * 6, -10, 3, 12, Color("#ffd23a"))
	pn.rect(22, -7, 8, 6, Color("#3aa84a"))
	var glow = .5 + .5 * sin(t * 40.0)
	pn.circ(Vector2(32, -4), 5, Color(.5, 1, .85, .6 + .4 * glow))
	pn.circ(Vector2(32, -4), 9, Color(.5, 1, .85, .25 * glow))
	pn.pop()

## A wind-up chattering-teeth box: pink box, big denture lid that snaps, a turning key and two little feet.
## k: walk phase, kr: key angle, s: scale.
static func teeth_box(pn: Pen, p: Vector2, fc: float, k: float, kr: float, s := 1.0, bite := 0.0) -> void:
	pn.push(Transform2D(0, Vector2(fc * s, s), 0, p))
	var open = (.5 + .5 * sin(k * 18.0)) * .35 + bite * 1.6
	for d in [-1.0, 1.0]:
		var st = sin(k * 14.0 + d) * 4.0
		pn.rrect(-14 + d * 10 + st * d, -4, 12, 6, 3, Color("#ffd23a"))
	pn.rrect(-22, -24, 44, 22, 5, Color("#ff6aa8"))
	pn.rect(-22, -16, 44, 4, Color("#ffd23a"))
	# lower gum and teeth
	pn.rrect(-4, -22, 26, 8, 3, Color("#e8404a"))
	for i in 4:
		pn.rect(-2 + i * 6, -26, 5, 6, Color.WHITE)
	# upper jaw on a hinge at the back
	pn.push(Transform2D(-open, Vector2(-8, -24)))
	pn.rrect(0, -10, 32, 10, 4, Color("#e8404a"))
	for i in 4:
		pn.rect(6 + i * 6, -2, 5, 6, Color.WHITE)
	pn.pop()
	# wind-up key on the back
	pn.rect(-30, -16, 8, 3, Color("#a0a0a8"))
	pn.push(Transform2D(kr, Vector2(-32, -15)))
	pn.ellipse(Vector2(0, -7), 4, 6, Color("#c8c8d0"))
	pn.ellipse(Vector2(0, 7), 4, 6, Color("#c8c8d0"))
	pn.pop()
	pn.pop()

## Parachute over a fighter leaving the ship, in the fighter's accent colour. Five cuts, one per fighter
## (`chute` in its data, otherwise picked from its name): striped, starred, checkered, dotted, a square wing.
const CHUTE_N := 5
static func chute_style(pl: Dictionary) -> int:
	return int(pl.get("chute", absi(hash(str(pl.key))) % CHUTE_N))

static func _chute(pn: Pen, f, head: Vector2, sh: Vector2, hand: Vector2, fc: float, pl: Dictionary) -> void:
	var k: float = f.chute
	var sway: float = sin(f.anim * 2.4) * .14
	var c = head + Vector2(-fc * 6.0, -64.0 - 46.0 * k)
	var rx: float = 22.0 + 66.0 * k
	var ry: float = 10.0 + 34.0 * k
	var acc: Color = pl.acc
	var lite: Color = acc.lightened(.55)
	var style := chute_style(pl)
	var lc = Color(1, 1, 1, .75)
	if style == 4:
		# square wing (ram-air): a flat arched panel with cells and ribs
		var pts = PackedVector2Array()
		for i in 13:
			var u: float = -1.0 + i / 6.0
			pts.append(c + Vector2(u * rx * 1.05, -ry * .55 * (1.0 - u * u * .35)).rotated(sway))
		for i in 13:
			var u2: float = 1.0 - i / 6.0
			pts.append(c + Vector2(u2 * rx * 1.05, -ry * .1 * (1.0 - u2 * u2 * .35)).rotated(sway))
		pn.poly(pts, acc)
		for i in 7:
			var u3: float = -1.0 + i / 3.0
			var top = c + Vector2(u3 * rx * 1.05, -ry * .55 * (1.0 - u3 * u3 * .35)).rotated(sway)
			var bot = c + Vector2(u3 * rx * 1.05, -ry * .1 * (1.0 - u3 * u3 * .35)).rotated(sway)
			pn.line(top, bot, pl.mainD, 2.0)
		pn.line(c + Vector2(-rx, -ry * .32).rotated(sway), c + Vector2(rx, -ry * .32).rotated(sway), lite, 2.0)
		for i in 4:
			var p4 = c + Vector2((-1.0 + i * 2.0 / 3.0) * rx * .95, -ry * .08).rotated(sway)
			pn.line(p4, hand if i % 2 == 0 else sh, lc, 1.3)
		return
	var n = 8 if style == 2 else 6
	var cols = [pl.main, acc]
	match style:
		1, 3: cols = [acc, acc.darkened(.12)]
		2: cols = [acc, Color(1, 1, 1)]
	for i in n:
		var a0 = PI + i * PI / n
		var a1 = PI + (i + 1) * PI / n
		var pts = Pen.ellipse_pts(c, rx, ry, sway, a0, a1, 8)
		pts.insert(0, c + Vector2(0, ry * .25).rotated(sway))
		pn.poly(pts, cols[i % 2])
	match style:
		1:   # a big star on the canopy
			var sc = c + Vector2(0, -ry * .5).rotated(sway)
			var st = PackedVector2Array()
			for i in 10:
				var r: float = (ry * .38 if i % 2 == 0 else ry * .16)
				var an: float = -PI / 2 + i * PI / 5 + sway
				st.append(sc + Vector2(cos(an), sin(an)) * r)
			pn.poly(st, lite)
		2:   # checkered: a second, inner row of panels the other way round
			for i in n:
				var b0 = PI + i * PI / n
				var b1 = PI + (i + 1) * PI / n
				var ip = Pen.ellipse_pts(c, rx * .55, ry * .55, sway, b0, b1, 6)
				ip.insert(0, c + Vector2(0, ry * .25).rotated(sway))
				pn.poly(ip, cols[(i + 1) % 2])
		3:   # polka dots
			for i in 7:
				var an2: float = PI + (i + .5) * PI / 7
				var rr: float = .55 + .25 * float(i % 2)
				pn.circ(c + Vector2(cos(an2) * rx * rr, sin(an2) * ry * rr).rotated(sway), 2.0 + 4.0 * k, lite)
	# scalloped hem and a vent at the top
	for i in n:
		var a = PI + (i + .5) * PI / n
		var p = c + Vector2(cos(a) * rx, sin(a) * ry * .1 + ry * .12).rotated(sway)
		pn.ellipse(p, rx / n, ry * .18, cols[(i + 1) % 2], sway, 0.0, PI)
	pn.ellipse(c + Vector2(0, -ry).rotated(sway), 5.0 * k + 1.0, 3.0 * k + 1.0, pl.mainD)
	# lines from the hem to the hands and shoulders
	for i in 4:
		var a = PI + (i + .5) * PI / 4
		var p = c + Vector2(cos(a) * rx * .95, ry * .2).rotated(sway)
		pn.line(p, hand if i % 2 == 0 else sh, lc, 1.4)

static func _head(pn: Pen, f, head: Vector2, fc: float, pl: Dictionary, ghost: bool, fl: bool, hurt1: bool, hurt2: bool, glows: Array) -> void:
	var HD: String = pl.head
	var main_c: Color = Color.WHITE if fl else pl.main
	var ko: bool = f.st == "ko"
	var H = func(x: float, y: float) -> Vector2: return head + Vector2(x, y)
	var HF = func(x: float, y: float) -> Vector2: return head + Vector2(fc * x, y)
	var crack = func(pts: Array, col: Color, w: float) -> void: pn.polyline(PackedVector2Array(pts), col, w)
	match HD:
		"fox", "wolf":
			var w = HD == "wolf"
			var eL = 32.0 if w else 26.0
			var eW = 9.0 if w else 7.0
			for dx in [-8.0 * fc, 6.0 * fc]:
				pn.tri(H.call(dx - eW, -8), H.call(dx + 1, -eL), H.call(dx + eW, -9), main_c)
				pn.tri(H.call(dx - eW * .45, -10), H.call(dx + 1, -eL + 7), H.call(dx + eW * .45, -10), main_c.darkened(.25))
			pn.circ(head, 16.0 if w else 15.0, pl.skin if w else Color("#fff4e6"))
			if not ghost:
				var sn = 30.0 if w else 24.0
				pn.tri(HF.call(sn, 4), HF.call(8, -5), HF.call(8, 10), main_c)
				if w:
					for i in 2:
						pn.tri(HF.call(20 + i * 6, 7), HF.call(23 + i * 6, 14), HF.call(17 + i * 6, 9), Color.WHITE)
				else:
					pn.rect(head.x - fc * 10 - 2, head.y - 9, 4, 10, Color("#d8323a"))
				pn.ellipse(HF.call(7, -4), 4, 1.0 if ko else 2.0, INKC, fc * .3)
				pn.circ(HF.call(sn, 4), 2.5, INKC)
				if hurt1:
					crack.call([HF.call(-2, -15), HF.call(3, -8), HF.call(-1, -3), HF.call(4, 4)], CRACK, 2)
				if hurt2:
					crack.call([HF.call(-12, 2), HF.call(-5, 7), HF.call(-9, 12)], CRACK, 2)
					pn.rect(head.x - 15, head.y - 14, 30, 5, Color("#e8dcc8"))
		"tiger":
			for dx in [-9.0 * fc, 8.0 * fc]:
				pn.circ(H.call(dx, -13), 7, main_c)
				pn.circ(H.call(dx, -13), 3.5, Color("#2a1a10"))
			pn.circ(head, 16, main_c)
			if not ghost:
				pn.ellipse(HF.call(8, 5), 11, 8, pl.skin)
				pn.circ(HF.call(17, 2), 3, Color("#e05a6a"))
				for st2 in [[-4, -15, 0, -6], [2, -16, 4, -8], [-12, -6, -6, -2], [-13, 3, -7, 4]]:
					pn.line(HF.call(st2[0], st2[1]), HF.call(st2[2], st2[3]), Color("#2a1a10"), 3)
				var rage = f.hp < f.hpmax * .5 and pl.get("berserk", false)
				var ey = Color("#ff3a2a") if rage else Color("#2a6a2a")
				pn.ellipse(HF.call(7, -4), 4, 1.0 if ko else 2.5, ey, fc * .2)
				if rage and not ko: glows.append([pn.M * HF.call(7, -4), Color(1, .2, .1), 6.0])
				pn.line(HF.call(12, 8), HF.call(18, 10), Color("#2a1a10"), 2)
				if hurt2: crack.call([HF.call(-12, 2), HF.call(-5, 7), HF.call(-9, 12)], CRACK, 2)
		"mantis":
			pn.poly(PackedVector2Array([H.call(-fc * 14, -10), H.call(fc * 14, -12), H.call(fc * 6, 14)]), main_c)
			if not ghost:
				for d3 in [-1.0, 1.0]:
					var ep2 = H.call(fc * (d3 * 12 + 2), -9)
					pn.circ(ep2, 7, pl.skin)
					pn.circ(ep2 + Vector2(fc * 2, 0), 3, INKC if not ko else Color("#553a3a"))
				for d4 in [-4.0, 4.0]:
					var ab = H.call(fc * d4, -14)
					var sw2 = sin(f.anim * 6 + d4) * 4
					pn.polyline(PackedVector2Array([ab, ab + Vector2(fc * (d4 - 6), -16), ab + Vector2(fc * (d4 - 14) + sw2, -30)]), pl.mainD, 2)
				pn.tri(HF.call(4, 12), HF.call(10, 18), HF.call(8, 10), pl.mainD)
				pn.tri(HF.call(8, 12), HF.call(2, 19), HF.call(4, 10), pl.mainD)
		"bird":
			if not ghost:
				for i in 3:
					var pts = Pen.qcurve(HF.call(-2, -10), HF.call(-(14 + i * 7), -(22 + i * 4)), HF.call(-(22 + i * 9), -(16 + i * 6)), 8)
					pts.append(HF.call(-4, -6))
					pn.poly(pts, pl.mainD)
			pn.circ(head, 14, pl.skin)
			if not ghost:
				pn.tri(HF.call(6, -5), HF.call(38, 3), HF.call(6, 8), Color("#ffcf3a"))
				pn.circ(HF.call(5, -5), 1.4 if ko else 3.0, INKC)
				if hurt1:
					crack.call([HF.call(-6, -12), HF.call(-1, -6), HF.call(-7, -1)], Color("#8a7f6f"), 2)
				if hurt2:
					pn.rect(head.x - 14, head.y - 13, 28, 5, Color("#e8dcc8"))
		"stone":
			var R = 18.0
			pn.poly(PackedVector2Array([H.call(-R + 2, -6), H.call(-10, -R + 2), H.call(11, -R + 4), H.call(R - 2, -2), H.call(10, R - 4), H.call(-11, R - 5)]), main_c)
			if not ghost:
				pn.rect(head.x - 14, head.y - 9, 28, 5, pl.mainD)
				pn.circ(HF.call(7, -1), 1.4 if ko else 3.0, Color("#241f19"))
				pn.circ(HF.call(-4, -1), 1.4 if ko else 2.6, Color("#241f19"))
				pn.rect(head.x - 10, head.y + 8, 20, 3, pl.acc)
				if hurt1:
					crack.call([H.call(-10, -14), H.call(-3, -6), H.call(-9, 2)], CRACK, 2.5)
				if hurt2:
					crack.call([H.call(5, -15), H.call(1, -5), H.call(9, 3)], CRACK, 2.5)
		"spark":
			if not ghost:
				pn.poly(PackedVector2Array([HF.call(-2, -14), HF.call(-14, -32), HF.call(-4, -28), HF.call(-12, -46), HF.call(10, -24), HF.call(1, -22)]), pl.acc)
			pn.circ(head, 15, pl.skin)
			if not ghost:
				pn.rect(head.x - 15, head.y - 8, 30, 8, pl.mainD)
				var flick = hurt2 and randf() < .18
				var ec: Color = Color("#6b6250") if (ko or flick) else pl.acc
				pn.circ(HF.call(8, -4), 4.5, ec)
				pn.circ(HF.call(-5, -4), 3.6, ec)
				if not (ko or flick):
					glows.append([pn.M * HF.call(8, -4), pl.acc, 4.0])
				pn.rect(head.x - fc * 2 if fc > 0 else head.x - 8, head.y + 6, 10, 3, INKC)
				if hurt1:
					crack.call([H.call(-11, 2), H.call(-4, 7), H.call(-10, 11)], CRACK, 2)
				if hurt2:
					pn.rect(head.x - 15, head.y - 15, 30, 5, Color("#e8dcc8"))
		"lizard":
			# rounded head with a crest, a big turret eye that looks around, and a flicking tongue
			pn.poly(PackedVector2Array([H.call(-fc * 16, 10), H.call(-fc * 18, -8), H.call(-fc * 6, -26), H.call(fc * 4, -18), H.call(fc * 26, -2), H.call(fc * 24, 10), H.call(fc * 4, 14)]), main_c)
			if not ghost:
				pn.tri(H.call(-fc * 6, -26), H.call(-fc * 22, -30), H.call(-fc * 16, -10), pl.mainD)
				for i in 4:
					pn.circ(H.call(-fc * (10 - i * 6), -12 + i * 3), 2, pl.mainD)
				pn.line(HF.call(8, 7), HF.call(24, 4), pl.mainD, 2)
				var ec = HF.call(4, -6)
				pn.circ(ec, 10, pl.skin)
				pn.circ(ec, 7, pl.mainD)
				var look = Vector2(cos(f.anim * 1.7) * 3.0 + fc * 1.5, sin(f.anim * 2.3) * 2.5)
				pn.circ(ec + look, 3.2, INKC if not ko else Color("#553a3a"))
				pn.circ(ec + look + Vector2(-1, -1), 1, Color.WHITE)
				if fmod(f.anim, 2.6) < .25 and not ko:
					var tl = sin(fmod(f.anim, 2.6) / .25 * PI) * 30
					pn.line(HF.call(24, 6), HF.call(24 + tl, 8), Color("#ff6a8a"), 3)
					pn.circ(HF.call(24 + tl, 8), 4, Color("#ff6a8a"))
		"clown":
			# white face, rainbow hair tufts, a red nose, a painted grin and a striped party cone
			if not ghost:
				for d in [-1.0, 1.0]:
					for i in 3:
						var hc = [Color("#ff4a6a"), Color("#4ad8ff"), Color("#7aff6a")][i]
						pn.circ(H.call(d * (15 + i * 3), -4 + i * 6 - sin(f.anim * 4 + i) * 1.5), 7.0 - i, hc)
			pn.circ(head, 16, Color.WHITE if fl else pl.skin)
			if not ghost:
				var hat = [H.call(-11, -12), H.call(-fc * 4, -46), H.call(11, -12)]
				pn.tri(hat[0], hat[1], hat[2], pl.main)
				for i in 3:
					var u0 = .25 + i * .22
					var a0 = hat[0].lerp(hat[1], u0)
					var b0 = hat[2].lerp(hat[1], u0)
					pn.line(a0, b0, pl.acc, 3)
				pn.circ(hat[1], 5, Color("#fff27a"))
				var mad = f.st == "blast" or f.st == "wind" or f.rage()
				for d in [-1.0, 1.0]:
					var ep = HF.call(4 + d * 6, -5)
					pn.line(ep + Vector2(0, -6), ep + Vector2(0, 5), Color("#3a72d8"), 2)
					pn.line(ep + Vector2(-4, 0), ep + Vector2(4, 0), Color("#3a72d8"), 2)
					pn.circ(ep, 1.4 if ko else 2.6, INKC)
					if mad and not ko:
						pn.line(ep + Vector2(-4, -6 - d * fc * 2), ep + Vector2(4, -6 + d * fc * 2), INKC, 2)
				var grin = Pen.qcurve(HF.call(-4, 7), HF.call(6, 16), HF.call(15, 6), 8)
				pn.polyline(grin, Color("#d8323a"), 4)
				pn.circ(HF.call(15, 0), 5, Color("#ff2a3a"))
				pn.circ(HF.call(14, -2), 1.5, Color(1, 1, 1, .7))
				if hurt1:
					crack.call([H.call(-10, -8), H.call(-4, -2), H.call(-9, 4)], Color("#8a7f6f"), 2)
		"goggles":
			# a soldier's helmet with flip-up goggles and a chin strap
			pn.circ(head, 15, pl.skin if not fl else main_c)
			pn.poly(PackedVector2Array([H.call(-17, -2), H.call(-15, -13), H.call(-6, -20), H.call(8, -20), H.call(16, -12), H.call(18, -2)]), main_c)
			if not ghost:
				pn.rect(head.x - 18, head.y - 4, 36, 4, pl.mainD)
				for d6 in [-1.0, 1.0]:
					var gg = H.call(fc * (d6 * 7 + 2), -9)
					pn.circ(gg, 5.5, Color("#3a3226"))
					pn.circ(gg, 3.8, Color(.55, .85, 1.0, .85))
					pn.circ(gg + Vector2(-1.2, -1.2), 1.2, Color(1, 1, 1, .8))
				pn.ellipse(HF.call(8, 3), 3.5, 1.0 if ko else 2.2, INKC)
				pn.line(HF.call(-12, 0), HF.call(-6, 13), pl.mainD, 2)
				pn.line(HF.call(9, 10), HF.call(15, 9), Color("#8a4a3a"), 2)
				if hurt1: crack.call([HF.call(-6, -16), HF.call(-1, -10), HF.call(-5, -6)], CRACK, 2)
				if hurt2: pn.rect(head.x - 15, head.y + 3, 30, 4, Color("#e8dcc8"))
		"panda":
			for d7 in [-1.0, 1.0]:
				pn.circ(H.call(d7 * 13, -13), 7, Color("#1c1c20") if not fl else main_c)
			pn.circ(head, 17, main_c)
			if not ghost:
				for d8 in [-1.0, 1.0]:
					var pe = HF.call(4 + d8 * 7, -3)
					pn.ellipse(pe, 5.5, 7.0, Color("#1c1c20"), d8 * fc * .4)
					pn.circ(pe + Vector2(fc, -1), 1.2 if ko else 2.0, Color.WHITE)
				pn.ellipse(HF.call(14, 6), 4, 3, Color("#1c1c20"))
				pn.line(HF.call(9, 11), HF.call(15, 11), Color("#1c1c20"), 2)
				if f.regen_t > 3.0 and f.hp < f.hpmax * .75 and not ko:
					pn.circ(H.call(-fc * 20, -26), 4, Color(.5, 1, .5, .6 + .3 * sin(f.anim * 6.0)))
				if hurt1: crack.call([H.call(-10, -12), H.call(-4, -6), H.call(-9, 0)], Color("#8a7f6f"), 2)
				if hurt2: pn.rect(head.x - 16, head.y - 15, 32, 5, Color("#e8dcc8"))
		"deimas":
			var copper := Color.WHITE if fl else Color("#d94917")
			var shade := Color("#882b16")
			var flame := Color("#ff973c")
			var sway := sin(f.anim * 5.5) * 4.0
			pn.tri(HF.call(-12,-16), HF.call(-41,-9+sway), HF.call(-26,14+sway), shade)
			pn.tri(HF.call(-17,-17), HF.call(-35,-18+sway), HF.call(-32,1+sway), copper)
			pn.circ(HF.call(-19,-9), 5, pl.acc)
			pn.ellipse(head, 16, 18, Color.WHITE if fl else pl.skin)
			pn.line(HF.call(-10,2), HF.call(-10,-8), shade, 12)
			pn.ellipse(HF.call(-3,-12), 20, 13, copper)
			pn.tri(HF.call(-18,-14), HF.call(8,-32), HF.call(2,-14), flame)
			pn.tri(HF.call(-5,-21), HF.call(25,-15), HF.call(6,-5), copper)
			pn.tri(HF.call(-10,-16), HF.call(-8,6), HF.call(5,-14), copper)
			pn.line(HF.call(-15,-12), HF.call(-4,-17), flame, 3)
			pn.circ(HF.call(-12,4), 4, pl.skin)
			pn.circ(HF.call(-12,9), 2.8, pl.acc)
			if not ghost:
				for dx in [2, 12]:
					pn.line(HF.call(dx-3,-4), HF.call(dx+1,-3), shade, 2)
					pn.ellipse(HF.call(dx,1), 2.1, .7 if ko else 3.4, pl.legD)
				pn.line(HF.call(4,10), HF.call(10,9), shade, 1.6)
				pn.line(HF.call(-5,6), HF.call(-2,9), pl.mainD, 2.4)
		"aqua":
			# a head of water: a drop-shaped face with a curling wave crest that flows back, bubbles inside
			var wv: float = sin(f.anim * 3.0)
			var drop := PackedVector2Array()
			for i5 in 20:
				var a5: float = TAU * i5 / 20.0
				var rr5: float = 17.0 + (4.0 if sin(a5) < -.6 else 0.0)
				drop.append(head + Vector2(cos(a5) * 16.0, sin(a5) * rr5 - (6.0 * maxf(0.0, -sin(a5)) if not ko else 0.0)))
			pn.poly(drop, main_c)
			if not ghost:
				# the wave crest
				var cr0: Vector2 = H.call(fc * 4, -20)
				pn.tri(cr0, H.call(-fc * (24 + wv * 3), -16), H.call(-fc * 6, -8), Color.WHITE if fl else pl.acc)
				pn.tri(H.call(-fc * (24 + wv * 3), -16), H.call(-fc * (30 + wv * 4), -6), H.call(-fc * 18, -10), Color(pl.acc, .8))
				pn.circ(H.call(-fc * 4, 6), 2.5, Color(1, 1, 1, .5))
				pn.circ(H.call(-fc * 9, -2), 1.6, Color(1, 1, 1, .45))
				for d9 in [-1.0, 1.0]:
					pn.ellipse(HF.call(4 + d9 * 5, -2), 2.0, 1.0 if ko else 3.0, Color("#0d2a44"))
				pn.line(HF.call(2, 7), HF.call(9, 6), Color("#0d2a44"), 1.6)
				if hurt1: pn.circ(H.call(-fc * 14, -4), 3, Color(1, 1, 1, .6))
				if hurt2: crack.call([H.call(-6, -14), H.call(0, -6), H.call(-4, 2)], Color(1, 1, 1, .8), 2)
		"chrys":
			# a chrysanthemum: two rings of pink petals around a golden face, two leaves at the neck
			if not ghost:
				for lf in [-1.0, 1.0]:
					pn.ellipse(H.call(lf * 15, 15), 10, 4, Color("#3f9a3a"), lf * .5)
			var pc: Color = Color.WHITE if fl else pl.acc
			var sway: float = sin(f.anim * 2.5) * .08
			for ring_i in 2:
				var n_p: int = 12 if ring_i == 0 else 9
				var rr: float = 19.0 if ring_i == 0 else 13.0
				var col: Color = pc.darkened(.18) if ring_i == 0 else pc
				for i4 in n_p:
					var a4: float = TAU * float(i4) / n_p + sway + ring_i * .3
					if ko: a4 += .15 * sin(float(i4))
					pn.ellipse(head + Vector2(cos(a4), sin(a4)) * rr, 7.0 - ring_i, 3.6, col, a4)
			pn.circ(head, 10, Color("#ffd24a") if not fl else main_c)
			if not ghost:
				for d9 in [-1.0, 1.0]:
					pn.ellipse(HF.call(2 + d9 * 4, -2), 1.6, 1.0 if ko else 2.4, INKC)
				pn.line(HF.call(0, 5), HF.call(5, 5), Color("#8a4a2a"), 1.5)
				if hurt1: pn.ellipse(H.call(-fc * 16, -8), 6, 2.6, Color("#7a5a3a"), 1.0)
				if hurt2: pn.ellipse(H.call(fc * 14, 10), 6, 2.6, Color("#7a5a3a"), -.6)
		"raven":
			if not ghost:
				for i2 in 3:
					pn.tri(H.call(-fc * (2 + i2 * 4), -14), H.call(-fc * (10 + i2 * 7), -26 - i2 * 3 + sin(f.anim * 4 + i2) * 2), H.call(-fc * (8 + i2 * 4), -12), pl.mainD)
			pn.circ(head, 15, main_c)
			if not ghost:
				pn.poly(PackedVector2Array([HF.call(8, -6), HF.call(34, 2), HF.call(8, 6)]), Color("#3a3a44"))
				pn.line(HF.call(9, 0), HF.call(30, 2), Color("#18181c"), 1.5)
				var rc = Color("#553a3a") if ko else pl.acc
				pn.circ(HF.call(5, -5), 3.2, rc)
				if not ko: glows.append([pn.M * HF.call(5, -5), rc, 4.0])
				if hurt1: crack.call([H.call(-9, -10), H.call(-3, -4), H.call(-8, 2)], Color("#6a6a7a"), 2)
		"shark":
			# a long snout pointing forward, a white jaw full of teeth, a small black eye and gills
			pn.poly(PackedVector2Array([HF.call(-16, 10), HF.call(-16, -8), HF.call(-4, -18), HF.call(16, -12), HF.call(34, -2), HF.call(26, 8), HF.call(4, 14)]), main_c)
			if not ghost:
				var open: float = 6.0 if (f.atk != "" or f.st == "dive" or f.rage()) else 2.0
				pn.poly(PackedVector2Array([HF.call(-10, 8), HF.call(26, 6), HF.call(20, 12 + open), HF.call(0, 16 + open)]), pl.skin)
				var tth = PackedVector2Array()
				for i3 in 6:
					tth.append(HF.call(2 + i3 * 4, 8 + (i3 % 2) * 4))
				pn.polyline(tth, Color.WHITE, 2)
				pn.circ(HF.call(12, -5), 1.6 if ko else 3.0, INKC)
				for g2 in 3:
					pn.line(HF.call(-6 - g2 * 4, -4), HF.call(-8 - g2 * 4, 6), pl.mainD, 2)
				pn.tri(H.call(-fc * 2, -16), H.call(-fc * 12, -34), H.call(-fc * 14, -12), pl.mainD)
				if hurt1: crack.call([HF.call(-8, -10), HF.call(-2, -4), HF.call(-7, 2)], Color(1, 1, 1, .7), 2)
		"pirate":
			# a tricorn hat with gold trim, an eye patch and a black beard
			pn.circ(head, 16, pl.skin if not fl else main_c)
			if not ghost:
				pn.poly(PackedVector2Array([HF.call(-14, 4), HF.call(-6, 18), HF.call(6, 20), HF.call(16, 10), HF.call(16, 2), HF.call(4, 8)]), Color("#1c1410"))
				pn.line(HF.call(-16, -6), HF.call(16, -9), Color("#1c1410"), 2)
				pn.rect(head.x + fc * 2 - 5, head.y - 8, 10, 7, Color("#1c1410"))
				var pe2 = HF.call(-6, -4)
				pn.circ(pe2, 1.6 if ko else 3.0, INKC)
				var mad2 = f.st in ["anchor", "cannon"] or f.rage()
				if mad2 and not ko: pn.line(pe2 + Vector2(-4, -5), pe2 + Vector2(4, -3), INKC, 2)
			var hat0 = PackedVector2Array([H.call(-26, -10), H.call(-14, -30), H.call(0, -38), H.call(14, -30), H.call(26, -10), H.call(0, -18)])
			pn.poly(hat0, Color("#1a1828") if not fl else main_c)
			if not ghost:
				pn.polyline(PackedVector2Array([H.call(-26, -10), H.call(0, -18), H.call(26, -10)]), pl.acc, 3)
				pn.circ(H.call(0, -26), 4, Color("#f2f0e8"))
				pn.line(H.call(-2, -26), H.call(2, -26), INKC, 1)
		"golem":
			var gp = PackedVector2Array([H.call(-20, 14), H.call(-22, -8), H.call(-12, -20), H.call(12, -20), H.call(22, -8), H.call(20, 14)])
			pn.poly(gp, main_c)
			if not ghost:
				for i in 3:
					var cx = -12.0 + i * 12
					var hh2 = 18.0 + (i % 2) * 10
					pn.tri(H.call(cx - 6, -18), H.call(cx + 1, -18 - hh2), H.call(cx + 6, -18), Color("#e8fdff"))
					pn.tri(H.call(cx - 2, -18), H.call(cx + 1, -18 - hh2 * .7), H.call(cx + 3, -18), Color("#9fe9ff"))
				pn.rect(head.x - 20, head.y + 6, 40, 8, pl.mainD)
				var ge = Color("#553a3a") if ko else pl.acc
				for d in [-1.0, 1.0]:
					var ep = HF.call(d * 7 + 3, -3)
					pn.rect(ep.x - 4, ep.y - 2, 8, 4, ge)
					if not ko: glows.append([pn.M * ep, ge, 6.0])
				if hurt1: crack.call([H.call(-14, -12), H.call(-6, -4), H.call(-12, 6)], Color(1, 1, 1, .8), 2)
		"ninja":
			pn.circ(head, 16, pl.main)
			if not ghost:
				pn.rect(head.x - 16, head.y - 6, 32, 10, pl.skin)
				pn.rect(head.x - 16, head.y - 9, 32, 4, pl.acc)
				for i in 2:
					var kn = HF.call(-16, -7)
					pn.line(kn, kn + Vector2(-fc * (14 + i * 6), 6 + i * 5 + sin(f.anim * 12 + i) * 3), pl.acc, 3)
				var ne = Color("#553a3a") if ko else pl.acc
				for d in [0.0, 9.0]:
					var e2 = HF.call(d - 1, -1)
					pn.rect(e2.x - 3, e2.y - 1.5, 6, 3, ne)
					if not ko: glows.append([pn.M * e2, ne, 4.0])
		"mech":
			pn.circ(head, 19, pl.mainD)
			pn.circ(head, 16, Color(.55, .85, 1, .55) if not ghost else main_c)
			if not ghost:
				pn.circ(H.call(fc * 2, 4), 8, Color("#e0b48a"))
				pn.rect(head.x + fc * 2 - 7, head.y, 14, 4, Color("#3a2c1e"))
				pn.circ(H.call(fc * 2, -3), 8.5, Color("#6b3a1e"))
				pn.ellipse(H.call(-6, -8), 5, 3, Color(1, 1, 1, .6), -.5)
				pn.line(H.call(-fc * 10, -16), H.call(-fc * 16, -36), pl.legD, 3)
				var bl = (Color("#ff5a3a") if ko else pl.acc) if fmod(f.anim, .8) < .5 else Color("#333333")
				pn.circ(H.call(-fc * 16, -37), 4, bl)
				if not ko and fmod(f.anim, .8) < .5: glows.append([pn.M * H.call(-fc * 16, -37), bl, 6.0])
		"demon":
			var t2 = f.anim
			if not ghost:
				for i in 4:
					var fx2 = -15.0 + i * 10
					var hh = 22.0 + sin(t2 * (9 + i * 2) + i) * 7
					pn.tri(H.call(fx2 - 6, -12), H.call(fx2 + sin(t2 * 7 + i) * 4, -12 - hh), H.call(fx2 + 6, -12), Color(1, .45 + i * .08, .1, .9))
					pn.tri(H.call(fx2 - 3, -12), H.call(fx2 + sin(t2 * 7 + i) * 3, -12 - hh * .55), H.call(fx2 + 3, -12), Color(1, .9, .45, .9))
			for s2 in [-1.0, 1.0]:
				pn.poly(PackedVector2Array([H.call(s2 * 7, -12), H.call(s2 * 25, -20), H.call(s2 * 27, -40), H.call(s2 * 19, -22), H.call(s2 * 13, -10)]), Color("#d8c3a0"))
				pn.tri(H.call(s2 * 25, -32), H.call(s2 * 27, -40), H.call(s2 * 21.5, -30), Color("#3a1410"))
			pn.rrect(head.x - 17, head.y - 15, 34, 30, 9, main_c)
			if not ghost:
				pn.rect(head.x - 17, head.y + 5, 34, 9, pl.mainD)
				var ec = Color("#553a3a") if ko else (Color("#ffe14a") if f.st == "ult" else pl.acc)
				for s3 in [-1.0, 1.0]:
					var e0 = HF.call(s3 * 7 + 3, -4)
					pn.tri(e0 + Vector2(-5, -3 * s3 * fc), e0 + Vector2(5, 3 * s3 * fc - 2), e0 + Vector2(-3, 3), ec)
					if not ko:
						glows.append([pn.M * e0, ec, 5.0])
				var teeth = PackedVector2Array()
				for i in 7:
					teeth.append(H.call(-12 + i * 4, 7 + (i % 2) * 4))
				pn.polyline(teeth, Color("#f2e2c4"), 2)
				var lp = .6 + .4 * sin(t2 * 6)
				pn.polyline(PackedVector2Array([H.call(-9, -13), H.call(-4, -6), H.call(-8, 0)]), Color(1, .5, .12, lp), 2)
		_:
			var flick2 = hurt2 and randf() < .18
			var eye: Color = Color("#553a3a") if (ko or flick2) else (Color("#ff5a3a") if f.st == "ult" else pl.acc)
			var lit = not (ko or flick2)
			var visor = func(x: float, y: float, w2: float, h2: float) -> void:
				if ghost:
					return
				pn.rect(x, y, w2, h2, eye)
				if lit:
					glows.append([pn.M * Vector2(x + w2 / 2, y + h2 / 2), eye, max(w2, h2) * .45])
			match HD:
				"box":
					pn.rrect(head.x - 14, head.y - 14, 28, 26, 6, main_c)
					if not ghost:
						pn.rect(head.x - 14, head.y + 5, 28, 7, pl.mainD)
						visor.call(head.x + (-2.0 if fc > 0 else -14.0), head.y - 5, 16, 5)
						if hurt2:
							pn.line(HF.call(-4, -16), HF.call(-14, -20), pl.mainD, 3)
						else:
							pn.line(HF.call(-4, -16), HF.call(-10, -28), pl.mainD, 3)
				"heavy":
					pn.rrect(head.x - 20, head.y - 12, 40, 24, 5, main_c)
					if not ghost:
						pn.rect(head.x - 20, head.y + 4, 40, 8, pl.mainD)
						for d in [-1.0, 1.0]:
							pn.tri(H.call(d * 16, -12), H.call(d * 26, -26), H.call(d * 10, -14), pl.mainD)
						visor.call(head.x - 15, head.y - 6, 30, 6)
				"slim":
					pn.poly(PackedVector2Array([HF.call(-13, 12), HF.call(-10, -12), HF.call(4, -20), HF.call(14, -3), HF.call(11, 12)]), main_c)
					visor.call(head.x + (0.0 if fc > 0 else -13.0), head.y - 6, 13, 4)
					if not ghost:
						pn.rect(head.x - 12, head.y + 9, 24, 5, pl.mainD)
				"volt":
					pn.rrect(head.x - 15, head.y - 14, 30, 28, 8, main_c)
					if not ghost:
						pn.poly(PackedVector2Array([H.call(-2, -14), H.call(6, -30), H.call(1, -24), H.call(8, -38), H.call(-6, -20), H.call(0, -24)]), Color("#ffe14a"))
						visor.call(head.x - 12, head.y - 5, 24, 6)
						for d5 in [-1.0, 1.0]:
							var co = H.call(d5 * 16, -4)
							pn.line(co, co + Vector2(d5 * 8, -10), pl.mainD, 3)
							pn.circ(co + Vector2(d5 * 8, -12), 3.5, pl.acc)
						if not ko and fmod(f.anim, .5) < .25:
							var a1 = H.call(-24, -16)
							var a2 = H.call(24, -16)
							pn.polyline(PackedVector2Array([a1, a1.lerp(a2, .3) + Vector2(0, -6 + randf() * 8), a1.lerp(a2, .6) + Vector2(0, -12 + randf() * 8), a2]), Color(.7, .95, 1, .8), 2)
				"knight":
					pn.rrect(head.x - 15, head.y - 18, 30, 32, 10, main_c)
					if not ghost:
						pn.rect(head.x - 15, head.y + 6, 30, 8, pl.mainD)
						visor.call(head.x + (-1.0 if fc > 0 else -13.0), head.y - 6, 14, 3)
						pn.rect(head.x + fc * 4 - 1.5, head.y - 14, 3, 18, pl.mainD)
						var pp2 = PackedVector2Array([H.call(0, -18)])
						for i in 5:
							pp2.append(H.call(-fc * (6 + i * 6), -24 - sin(i * .7) * 6 + sin(f.anim * 6 + i) * 2))
						pn.polyline(pp2, pl.acc, 7)
				"sentry":
					# a boxy robot head with a spinning radar dish and one big targeting lens
					pn.rrect(head.x - 15, head.y - 13, 30, 26, 5, main_c)
					if not ghost:
						pn.rect(head.x - 15, head.y + 6, 30, 7, pl.mainD)
						var dsh = H.call(0, -20)
						pn.line(H.call(0, -13), dsh, pl.mainD, 3)
						var spin = sin(f.anim * 3.0)
						pn.ellipse(dsh + Vector2(0, -4), 12.0 * absf(spin) + 2.0, 5, pl.mainD.lightened(.2))
						var ln = HF.call(5, -3)
						pn.circ(ln, 7, Color("#1c2026"))
						pn.circ(ln, 4.5, eye)
						if lit: glows.append([pn.M * ln, eye, 7.0])
				"dome":
					pn.circ(head + Vector2(0, -1), 16, main_c)
					if not ghost:
						pn.rect(head.x - 16, head.y + 5, 32, 7, pl.mainD)
						for d in [-11.0, 0.0, 11.0]:
							pn.circ(H.call(d, -13), 2.6, pl.mainD)
						pn.polyline(PackedVector2Array([HF.call(-6, -17), HF.call(-6, -30), HF.call(-16, -30)]), pl.mainD, 3)
						visor.call(head.x - 12, head.y - 6, 24, 5)
						if not ko and randf() < .04:
							f.steam = true
				_:
					pn.poly(PackedVector2Array([H.call(-13, 12), H.call(-13, -7), HF.call(2, -17), H.call(15, -5), H.call(12, 12)]), main_c)
					if not ghost:
						pn.tri(HF.call(-2, -18), HF.call(-8, -38), HF.call(6, -20), pl.acc)
						pn.rect(head.x - 13, head.y + 6, 26, 6, pl.mainD)
						visor.call(head.x + (-1.0 if fc > 0 else -13.0), head.y - 6, 14, 4)
			if not ghost and hurt1:
				crack.call([H.call(-9, -12), H.call(-3, -5), H.call(-8, 1)], CRACK, 2)
			if not ghost and hurt2:
				crack.call([H.call(6, -13), H.call(1, -7), H.call(9, -2)], CRACK, 2)


## Held / flying throwables (boss fight only).
static func throwable(pn: Pen, type: String, pos: Vector2, rot: float) -> void:
	match type:
		"crossbow":
			pn.push(Transform2D(rot, pos))
			pn.rect(-16, -3, 34, 6, Color("#6b4a2a"))
			pn.rect(-16, -1, 10, 9, Color("#5a3c22"))
			pn.ring(Vector2(14, 0), 16, Color("#3a3a44"), 4, -1.3, 1.3)
			pn.line(Vector2(18.5, -15.5), Vector2(4, 0), Color(1, 1, 1, .7), 1, false)
			pn.line(Vector2(18.5, 15.5), Vector2(4, 0), Color(1, 1, 1, .7), 1, false)
			pn.line(Vector2(4, 0), Vector2(26, 0), Color("#c9d2de"), 2)
			pn.pop()
		"zap":
			pn.circ(pos, 16, Color(.5, .9, 1, .25))
			pn.circ(pos, 9, Color(.75, .97, 1))
			pn.circ(pos, 4, Color.WHITE)
			for k in 3:
				var an = randf() * TAU
				pn.line(pos, pos + Vector2(cos(an), sin(an)) * (14 + randf() * 8), Color(.8, .97, 1, .8), 2, false)
		"coconut":
			pn.circ(pos, 13, Color("#6a4424"))
			pn.circ(pos + Vector2(-4, -4), 4, Color("#8a5c34"))
			for k in 3:
				pn.circ(pos + Vector2(cos(rot + k * 2.1), sin(rot + k * 2.1)) * 6, 1.8, Color("#2a1a0c"))
		"rock":
			pn.push(Transform2D(rot, pos))
			pn.poly(PackedVector2Array([Vector2(-11, 4), Vector2(-9, -7), Vector2(2, -11), Vector2(11, -4), Vector2(10, 7), Vector2(-3, 10)]), Color("#7d756a"))
			pn.circ(Vector2(-3, -4), 3, Color("#a49a8c"))
			pn.pop()
		"snowball":
			pn.circ(pos, 9, Color("#f4f9ff"))
			pn.circ(pos + Vector2(-3, -3), 3, Color(1, 1, 1))
			pn.circ(pos + Vector2(3, 3), 3.5, Color("#d6e6f2"))
		"pot":
			pn.push(Transform2D(rot, pos))
			pn.ellipse(Vector2(0, 2), 12, 11, Color("#b5653a"))
			pn.rect(-7, -12, 14, 5, Color("#8c4a28"))
			pn.line(Vector2(-10, 0), Vector2(10, 0), Color("#e0a070"), 2, false)
			pn.pop()
		"barrel":
			pn.push(Transform2D(rot, pos))
			pn.rrect(-11, -14, 22, 28, 6, Color("#8a5a32"))
			pn.rect(-11, -9, 22, 3, Color("#3a3a40"))
			pn.rect(-11, 6, 22, 3, Color("#3a3a40"))
			pn.circ(Vector2(0, 0), 4, Color("#d83a2a"))
			pn.pop()
		"kunai":
			pn.push(Transform2D(rot, pos))
			pn.tri(Vector2(14, 0), Vector2(0, -4), Vector2(0, 4), Color("#c9d2de"))
			pn.rect(-10, -1.5, 10, 3, Color("#2a2430"))
			pn.ring(Vector2(-12, 0), 3, Color("#2a2430"), 1.5)
			pn.pop()
		"knives":
			weapon(pn, "dagger", pos - Vector2(cos(rot), sin(rot)) * 16, rot)
		"shuriken":
			pn.push(Transform2D(rot, pos))
			var pts = PackedVector2Array()
			for i in 8:
				var a = i * TAU / 8
				pts.append(Vector2(cos(a), sin(a)) * (13.0 if i % 2 == 0 else 4.5))
			pn.poly(pts, Color("#c9d2de"))
			pn.circ(Vector2.ZERO, 3, Color("#39404a"))
			pn.pop()
		_:
			pn.circ(pos, 11, Color("#1d1a22"))
			pn.circ(pos + Vector2(-4, -4), 3.5, Color(1, 1, 1, .35))
			pn.rect(pos.x - 3, pos.y - 15, 6, 5, Color("#4a4450"))
			pn.line(pos + Vector2(0, -15), pos + Vector2(5, -22), Color("#b08850"), 2, false)
			pn.circ(pos + Vector2(5, -23), 3.0 + randf() * 2.0, Color(1, .75, .2, .9))

static func projectile(pn: Pen, pr: Dictionary) -> void:
	if spec_projectile(pn, pr):
		return
	if pr.type == "bullet":
		var dv2 = Vector2(pr.vx, pr.vy).normalized()
		var q0 = Vector2(pr.x, pr.y)
		pn.line(q0 - dv2 * 34, q0, Color(1, .8, .3, .35), 5)
		pn.line(q0 - dv2 * 14, q0, Color(1, .95, .6), 3)
		return
	if pr.type == "anchor":
		anchor(pn, Vector2(pr.x, pr.y), pr.rot)
		return
	if pr.type == "laser":
		var dv = Vector2(pr.vx, pr.vy).normalized()
		var p0 = Vector2(pr.x, pr.y)
		var tail = p0 - dv * min(70.0, 20.0 + pr.t * 600.0)
		pn.line(tail, p0, Color(.3, 1, .8, .35), 12)
		pn.line(tail, p0, Color(.55, 1, .9), 5)
		pn.line(tail.lerp(p0, .3), p0, Color.WHITE, 2)
		pn.circ(p0, 6, Color(.7, 1, .95, .8))
		return
	if pr.type == "crossbow":
		pn.push(Transform2D(pr.rot, Vector2(pr.x, pr.y)))
		pn.line(Vector2(-22, 0), Vector2(10, 0), Color("#6b4a2a"), 3)
		pn.tri(Vector2(16, 0), Vector2(8, -4), Vector2(8, 4), Color("#c9d2de"))
		pn.tri(Vector2(-22, 0), Vector2(-28, -5), Vector2(-16, 0), Color("#d8323a"))
		pn.tri(Vector2(-22, 0), Vector2(-28, 5), Vector2(-16, 0), Color("#d8323a"))
		pn.line(Vector2(-60, 0), Vector2(-24, 0), Color(1, 1, 1, .2), 2, false)
		pn.pop()
		return
	throwable(pn, pr.type, Vector2(pr.x, pr.y), pr.rot)
	if pr.type == "shuriken":
		pn.ring(Vector2(pr.x, pr.y), 15, Color(1, 1, 1, .18), 2)

# =============================== fighters' Specials ===============================
## Aquarius as water: a living puddle (body 0) that, while gathering back (body 0..1), rises as a column.
static func puddle(pn: Pen, f, body: float, now: float) -> void:
	var base = Vector2(f.x, D.GY + 2)
	var w: float = 62.0 * (1.0 - body * .5)
	var pts := PackedVector2Array()
	var n := 18
	for i in n + 1:
		var u: float = float(i) / n
		var x: float = lerpf(-w, w, u)
		var hump: float = sin(u * PI) * (12.0 + 5.0 * sin(now * 6.0 + u * 9.0)) + sin(now * 9.0 + u * 14.0) * 2.0
		pts.append(base + Vector2(x - f.vx * .03 * sin(u * PI), -hump))
	for i in range(n, -1, -1):
		var u2: float = float(i) / n
		pts.append(base + Vector2(lerpf(-w, w, u2), 3))
	pn.poly(pts, Color(.25, .62, .92, .78))
	pn.polyline(pts.slice(0, n + 1), Color(.75, .95, 1, .9), 3)
	pn.ellipse(base + Vector2(-w * .3, -8), w * .2, 3, Color(1, 1, 1, .55))
	# eyes peeking out of the water, so you can tell it is him
	if body <= 0.0:
		var fc: float = signf(f.vx) if absf(f.vx) > 10 else f.face
		pn.circ(base + Vector2(fc * 10 - 6, -14), 3.2, Color.WHITE)
		pn.circ(base + Vector2(fc * 10 + 6, -14), 3.2, Color.WHITE)
		pn.circ(base + Vector2(fc * 11 - 6, -14), 1.6, Color("#0d2a44"))
		pn.circ(base + Vector2(fc * 11 + 6, -14), 1.6, Color("#0d2a44"))
	if body > 0.0:
		var h: float = 190.0 * body
		var cw: float = 30.0 * (1.0 - body * .4)
		var col := PackedVector2Array([base + Vector2(-cw, 0), base + Vector2(cw, 0), base + Vector2(cw * .6 + sin(now * 11) * 4, -h), base + Vector2(-cw * .6 + sin(now * 9) * 4, -h)])
		pn.poly(col, Color(.35, .72, .98, .5 * (1.0 - body * .6)))

## Ice around a fighter frozen by Aquarius.
static func ice_block(pn: Pen, f, now: float) -> void:
	if f.roots_t <= 0 or not f.ice or f.hidden:
		return
	var k: float = clampf(f.roots_t / .3, 0, 1)
	var sc: float = f.ch.get("scale", 1.0)
	var h: float = 180.0 * sc * k
	var w: float = 50.0 * sc
	var b = Vector2(f.x, D.GY + f.y)
	var pts := PackedVector2Array([b + Vector2(-w, 4), b + Vector2(w, 4), b + Vector2(w * .9, -h * .7), b + Vector2(w * .5, -h), b + Vector2(-w * .4, -h * .95), b + Vector2(-w * .95, -h * .6)])
	pn.poly(pts, Color(.75, .93, 1, .42))
	pn.polyline(pts + PackedVector2Array([pts[0]]), Color(.9, 1, 1, .8), 2.5)
	pn.line(b + Vector2(-w * .5, -h * .2), b + Vector2(-w * .2, -h * .8), Color(1, 1, 1, .6), 3)
	pn.line(b + Vector2(w * .3, -h * .3), b + Vector2(w * .5, -h * .6), Color(1, 1, 1, .4), 2)

## Status over a fighter: stars for Wolf's daze, a cyan shield for Guard's stance.
static func status(pn: Pen, f, now: float) -> void:
	if f.hidden:
		return
	var sc: float = f.ch.get("scale", 1.0)
	if f.dazed_t > 0:
		for i in 3:
			var a: float = now * 6.0 + i * TAU / 3.0
			var p = Vector2(f.x + cos(a) * 26, D.GY + f.y - 205 * sc + sin(a) * 7)
			star(pn, p, 7, Color("#ffe27a"))
	if f.st == "spec" and f.spk == "stance" and not f.spx.get("countered", false):
		var c = Vector2(f.x + f.face * 30, D.GY + f.y - 110)
		pn.ring(c, 70, Color(.37, .95, 1, .55 + .25 * sin(now * 20)), 5, -PI / 2 if f.face > 0 else PI / 2, PI / 2 if f.face > 0 else PI * 1.5)

static func star(pn: Pen, p: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a: float = -PI / 2 + i * PI / 5
		pts.append(p + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * .45))
	pn.poly(pts, col)

## Effects of the Specials that outlive the move.
static func spfx(pn: Pen, q: Dictionary, now: float) -> void:
	var a: float = clampf(1.0 - q.t / q.l, 0, 1)
	match q.k:
		"quake":
			for i in 4:
				var x: float = q.x - q.dir * i * 16
				var h: float = (34.0 - i * 7) * a
				pn.tri(Vector2(x - 12, D.GY + 2), Vector2(x + 12, D.GY + 2), Vector2(x + q.dir * 4, D.GY - h), Color("#8d8577", a))
			pn.line(Vector2(q.x - q.dir * 120, D.GY + 1), Vector2(q.x, D.GY + 1), Color(.2, .15, .1, .6 * a), 3)
		"steam":
			for i in 7:
				var ang: float = i * 1.1 + now * .6
				var r: float = q.r * (.4 + .3 * sin(now * 1.3 + i))
				pn.circ(Vector2(q.x + cos(ang) * r, D.GY - 60 - absf(sin(ang)) * 60), 40 + 10 * sin(now * 2 + i), Color(1, 1, 1, .16 * a))
		"howl":
			for i in 3:
				var rr: float = 40.0 + (q.t * 420.0) - i * 40
				if rr > 10:
					pn.ring(Vector2(q.x, q.y), rr, Color(q.c, .55 * a), 4, -PI / 3 if q.dir > 0 else PI * 2 / 3, PI / 3 if q.dir > 0 else PI * 4 / 3)
		"slash":
			if q.t >= .3:
				var k: float = clampf((q.t - .3) / .25, 0, 1)
				var c = Vector2(q.x, q.y)
				pn.line(c + Vector2(-70, 40), c + Vector2(70, -40), Color(1, 1, 1, 1.0 - k), 6 * (1.0 - k) + 1)
			else:
				pn.line(Vector2(q.x - 50, q.y + 30), Vector2(q.x + 50, q.y - 30), Color(1, 1, 1, .25), 1)

## Projectiles of the Specials.
static func spec_projectile(pn: Pen, pr: Dictionary) -> bool:
	var p = Vector2(pr.x, pr.y)
	match pr.type:
		"sparkball":
			pn.circ(p, 18, Color(.5, .9, 1, .3))
			pn.circ(p, 11, Color(.75, .97, 1))
			for i in 4:
				var a: float = pr.t * 30.0 + i * 1.7
				pn.line(p, p + Vector2(cos(a), sin(a)) * 22, Color(1, 1, .6, .8), 2)
			return true
		"boomer":
			pn.push(Transform2D(pr.rot, p))
			pn.line(Vector2(-26, 0), Vector2(14, 0), Color("#6b4a2a"), 7)
			pn.circ(Vector2(18, 0), 11, Color("#5a3a22"))
			pn.circ(Vector2(18, 0), 6, Color("#8a6a42"))
			pn.pop()
			pn.ring(p, 30, Color(1, 1, 1, .15), 2)
			return true
		"crow":
			var fl: float = sin(pr.t * 30.0)
			var dir: float = signf(pr.vx)
			pn.ellipse(p, 11, 6, Color("#1a1828"))
			pn.circ(p + Vector2(dir * 10, -3), 5, Color("#1a1828"))
			pn.tri(p + Vector2(dir * 14, -4), p + Vector2(dir * 21, -2), p + Vector2(dir * 14, 0), Color("#ffb02a"))
			pn.tri(p + Vector2(-4, -2), p + Vector2(4, -2), p + Vector2(-dir * 4, -16 * fl - 4), Color("#2c2a3e"))
			return true
		"rocket":
			pn.push(Transform2D(pr.rot, p))
			pn.rect(-16, -4, 24, 8, Color("#9aa4b2"))
			pn.tri(Vector2(8, -4), Vector2(16, 0), Vector2(8, 4), Color("#ff6a3a"))
			pn.tri(Vector2(-16, -4), Vector2(-22, -8), Vector2(-12, -4), Color("#5a6470"))
			pn.tri(Vector2(-16, 4), Vector2(-22, 8), Vector2(-12, 4), Color("#5a6470"))
			pn.circ(Vector2(-20, 0), 4 + randf() * 3, Color(1, .7, .2, .9))
			pn.pop()
			return true
	return false
