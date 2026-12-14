extends RefCounted
## Tiny drawing helper on top of CanvasItem: a transform stack, global alpha,
## round-capped lines, ellipses and rounded rectangles.

var ci: CanvasItem
var M = Transform2D.IDENTITY
var alpha = 1.0
var tint := Color(0, 0, 0, 0)   # every colour is pulled towards tint.rgb by tint.a (rainbow-painted objects)
var _stack: Array[Transform2D] = []

func _init(item: CanvasItem) -> void:
	ci = item

func push(t: Transform2D) -> void:
	_stack.append(M)
	M = M * t

func pop() -> void:
	M = _stack.pop_back()

func reset() -> void:
	M = Transform2D.IDENTITY
	_stack.clear()
	alpha = 1.0
	tint = Color(0, 0, 0, 0)

func _c(col: Color) -> Color:
	if tint.a > 0:
		return Color(lerpf(col.r, tint.r, tint.a), lerpf(col.g, tint.g, tint.a), lerpf(col.b, tint.b, tint.a), col.a * alpha)
	return Color(col.r, col.g, col.b, col.a * alpha)

func _sc() -> float:
	return absf(M.get_scale().x)

func line(a: Vector2, b: Vector2, col: Color, w: float, caps := true) -> void:
	var pa = M * a
	var pb = M * b
	var ww = w * _sc()
	var cc = _c(col)
	ci.draw_line(pa, pb, cc, ww, true)
	if caps and ww > 2.0:
		ci.draw_circle(pa, ww * 0.5, cc)
		ci.draw_circle(pb, ww * 0.5, cc)

func polyline(pts: PackedVector2Array, col: Color, w: float) -> void:
	if pts.size() < 2:
		return
	ci.draw_polyline(M * pts, _c(col), w * _sc(), true)

func circ(p: Vector2, r: float, col: Color) -> void:
	ci.draw_circle(M * p, r * _sc(), _c(col))

func ring(p: Vector2, r: float, col: Color, w: float, a0 := 0.0, a1 := TAU) -> void:
	ci.draw_arc(M * p, r * _sc(), a0 + M.get_rotation(), a1 + M.get_rotation(), 48, _c(col), w * _sc(), true)

func poly(pts: PackedVector2Array, col: Color) -> void:
	if pts.size() < 3:
		return
	var tp = M * pts
	if Geometry2D.triangulate_polygon(tp).is_empty():
		return
	ci.draw_colored_polygon(tp, _c(col))

func outline(pts: PackedVector2Array, col: Color, w: float) -> void:
	var p = pts.duplicate()
	p.append(pts[0])
	polyline(p, col, w)

func tri(a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	poly(PackedVector2Array([a, b, c]), col)

func rect(x: float, y: float, w: float, h: float, col: Color) -> void:
	poly(PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)]), col)

func ellipse(c: Vector2, rx: float, ry: float, col: Color, rot := 0.0, a0 := 0.0, a1 := TAU) -> void:
	poly(ellipse_pts(c, rx, ry, rot, a0, a1), col)

func rrect(x: float, y: float, w: float, h: float, r: float, col: Color) -> void:
	poly(rrect_pts(x, y, w, h, r), col)

static func ellipse_pts(c: Vector2, rx: float, ry: float, rot := 0.0, a0 := 0.0, a1 := TAU, n := 28) -> PackedVector2Array:
	var pts = PackedVector2Array()
	var full = absf(a1 - a0) >= TAU - 0.001
	var cnt = n if full else n + 1
	for i in cnt:
		var a = a0 + (a1 - a0) * float(i) / float(n)
		var v = Vector2(cos(a) * rx, sin(a) * ry).rotated(rot)
		pts.append(c + v)
	return pts

static func rrect_pts(x: float, y: float, w: float, h: float, r: float) -> PackedVector2Array:
	r = min(r, min(w, h) * 0.5)
	var pts = PackedVector2Array()
	var cs = [Vector2(x + w - r, y + r), Vector2(x + w - r, y + h - r), Vector2(x + r, y + h - r), Vector2(x + r, y + r)]
	var starts = [-PI / 2, 0.0, PI / 2, PI]
	for i in 4:
		for j in 6:
			var a: float = starts[i] + (PI / 2) * j / 5.0
			pts.append(cs[i] + Vector2(cos(a), sin(a)) * r)
	return pts

static func qcurve(p0: Vector2, p1: Vector2, p2: Vector2, n := 10) -> PackedVector2Array:
	var pts = PackedVector2Array()
	for i in n + 1:
		var t = float(i) / n
		pts.append(p0.lerp(p1, t).lerp(p1.lerp(p2, t), t))
	return pts
