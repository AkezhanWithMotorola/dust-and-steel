extends RefCounted
## Dry brush strokes use their own random stream so loading never rerolls a match.
const D := preload("res://scripts/data.gd")
const Pen := preload("res://scripts/pen.gd")
const Art := preload("res://scripts/draw.gd")
const Fighter := preload("res://scripts/fighter.gd")
const SeaDraw := preload("res://scripts/sea_draw.gd")
const INK := Color("#1d1c1e")
const NEXT := Rect2(363, 402, 234, 54)

static var portrait = null

static func paper(g) -> void:
	var layer = g.load_paper
	var l = g.loading
	layer.visible = l != null
	if l == null:
		g.tip_offset = 0
		return
	layer.material.set_shader_parameter("reveal", smoothstep(.04, .95, l.t) if l.ph == "in" else 1.0)
	layer.material.set_shader_parameter("fade", 1.0 - smoothstep(.04, .58, l.t) if l.ph == "out" else 1.0)

static func tip(g) -> String:
	var l: Dictionary = g.loading
	if g.tip_offset == 0:
		if l.get("boss", false): return Lang.t("btip_" + D.char_of(g.boss_id).key)
		if g.sel[0] == 20 and not l.get("ship", false): return Lang.t("dm_hint")
	var tips := Lang.arr("ship_tips" if l.get("ship", false) else "tips")
	return tips[(int(l.get("n", 0)) + g.tip_offset) % tips.size()].format(g.names())

static func _bird(pn: Pen, pos: Vector2, scale: float, t: float) -> void:
	pn.push(Transform2D(-.24, Vector2(scale,scale), 0, pos))
	for side in [-1.0, 1.0]:
		var lift := sin(t) * 6
		var elbow := Vector2(side * 26, -16 + lift)
		pn.tri(Vector2(0,7), elbow, Vector2(side * 7,-6), INK)
		for j in 8:
			var start := elbow.lerp(Vector2(0,3), j / 9.0)
			var tip := Vector2(side * (65 - j*6), -26 + lift*2 + j*4 + sin(j)*2)
			pn.tri(start + Vector2(-side*5,4), start + Vector2(side*3,-4), tip, INK)
	pn.ellipse(Vector2.ZERO, 5, 12, INK, -.06)
	pn.tri(Vector2(0,4), Vector2(8,19), Vector2(-6,20), INK)
	pn.pop()

static func _plate(g, pn: Pen, t: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7981
	var center := Vector2(480,206)
	# An incomplete ink circle with individual split bristles.
	for j in 34:
		var points := PackedVector2Array()
		var radius := rng.randf_range(86,101)
		for k in 42:
			var a := -.48 + k * .127 + j * .007
			points.append(center + Vector2.from_angle(a) * (radius + sin(a*3)*4 + rng.randf_range(-1.2,1.2)))
		pn.polyline(points, Color(INK, .052), rng.randf_range(.6,2.7))
	for i in 52:
		var ang := rng.randf_range(0, TAU)
		var r := rng.randf_range(94, 139)
		pn.circ(center + Vector2.from_angle(ang)*r, rng.randf_range(.45,2.0), Color(INK,rng.randf_range(.12,.7)))
	for i in 22:
		var y := 283.0 + rng.randf_range(-4,10)
		var left := rng.randf_range(327,425)
		var right := rng.randf_range(529,645)
		pn.tri(Vector2(left,y+8), Vector2(462,y-7), Vector2(right,y-3), Color(INK,.25))
		pn.line(Vector2(left,y+10),Vector2(right,y), Color(INK,.22),rng.randf_range(.5,2.2),false)
	for j in 24:
		var x := rng.randf_range(350,586)
		var height := rng.randf_range(7,34)
		pn.polyline(Pen.qcurve(Vector2(x,286),Vector2(x+2,280-height*.6),Vector2(x+height*.48,286-height)), INK, 1.25)
	var ship: bool = g.loading.get("ship",false)
	var boss: bool = g.loading.get("boss",false)
	if ship:
		pn.tint = Color(INK,.78)
		SeaDraw.ship_side(pn, Vector2(475,268 + sin(t*2)*3), .43, t, sin(t*1.9)*.06, .5, true)
	else:
		var id: int = g.boss_id if boss else g.sel[0]
		if portrait == null or portrait.id != id: portrait = Fighter.new(0,id)
		var f = portrait
		f.x = 0.0
		f.anim = t * .72
		f.pose = f.target(false)
		f.pose.bSh = -.77
		f.pose.fTh = .71
		f.pose.fUa = .92
		f.pose.fFa = 2.28 + .06 * sin(t*2)
		var k: float = .85 / f.ch.get("scale", 1.0)
		pn.push(Transform2D(0,Vector2(k,k),0,Vector2(471,283-D.GY*k)))
		pn.tint = Color(Color("#09090b"),.89)
		Art.fighter(pn, f, false)
		pn.pop()
	pn.tint = Color.TRANSPARENT
	_bird(pn, Vector2(537 + sin(t)*5,127 - sin(t*.6)*6), .85, t*2.5)
	_bird(pn, Vector2(390 + sin(t*.7)*8,170 - cos(t)*6), .36, t*3.0 + 1.0)
	_bird(pn, Vector2(583 + sin(t*.5)*11,94 + sin(t)*4), .24, t*3.2)
	# Fading, windblown leaves to the right of the silhouette.
	for i in 9:
		var v := fposmod(i*.32+t*.32, 1.0)
		var p := Vector2(524 + v*116, 162 + 13*i + sin(t*2+i)*8)
		pn.ellipse(p, 5+sin(i)*2, 1.4, Color(INK,.64*sin(v*PI)), i*.8+t)

static func draw(g, pn: Pen, label: Callable) -> void:
	var l: Dictionary = g.loading
	var a := smoothstep(.6,.96,l.t) if l.ph == "in" else (1.0 - smoothstep(0,.37,l.t) if l.ph == "out" else 1.0)
	if a <= 0: return
	var t: float = g.now
	pn.alpha = a
	_plate(g,pn,t)
	var font := ThemeDB.fallback_font
	var lines: Array[String] = []
	var line := ""
	for word in tip(g).split(" "):
		var next: String = word if line.is_empty() else line + " " + word
		if font.get_string_size(next,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x > 720:
			lines.append(line)
			line = word
		else: line = next
	lines.append(line)
	for i in lines.size():
		label.call(pn.ci,Vector2(480,374 + 21*i - 10*(lines.size()-1)),lines[i],16,Color(INK,a),0,0,INK,font)
	pn.line(Vector2(333,400),Vector2(627,400),Color(INK,.14),1,false)
	pn.tri(Vector2(474,400),Vector2(486,400),Vector2(480,404),Color(INK,.25))
	var prompt := Lang.t("ink_next")
	var x: float = 468 - font.get_string_size(prompt,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x * .5
	pn.ring(Vector2(x,429),7,Color(INK,.7),1.15)
	pn.polyline(PackedVector2Array([Vector2(x-2,426),Vector2(x+2,429),Vector2(x-2,432)]),INK,1.2)
	label.call(pn.ci,Vector2(489,429),prompt,13,Color(INK,a*.84),0,0,INK,font)
	var start := t*4.2
	pn.ring(Vector2(480,477),10,Color(INK,.15),1.2)
	pn.ring(Vector2(480,477),10,INK,1.8,start,start+1.0+3.7*(.5+.5*sin(t*3)))
	if g.mp_playing and not g.mp_steps.is_empty():
		_mp_steps(g, pn, label, font, a, t)
	pn.alpha = 1.0

## Multiplayer loading, top left of the paper: assets (with a bar), player data, the map from the host,
## then the wait for the host's answer. A done step gets an ink tick; the current one a turning brush stroke.
static func _mp_steps(g, pn: Pen, label: Callable, font: Font, a: float, t: float) -> void:
	var st: Dictionary = g.mp_steps
	var host: bool = Net.is_host()
	var assets: float = clampf(float(st.get("assets", 0.0)), 0.0, 1.0)
	var rows := [
		[Lang.t("ld_assets") + "  %d%%" % int(assets * 100), assets >= 1.0],
		[Lang.t("ld_pdata"), bool(st.get("pdata", false))],
		[Lang.t("ld_map_host" if host else "ld_map"), bool(st.get("map", false))],
	]
	var all_in: bool = assets >= 1.0 and rows[1][1] and rows[2][1]
	var answered: bool = g.loading.ph == "out"
	rows.append([Lang.t("ld_go") if answered else Lang.t("ld_wait_host" if host else "ld_wait"), answered])
	var cur := -1
	for i in rows.size():
		if not rows[i][1] and (i < 3 or all_in):
			cur = i
			break
	for i in rows.size():
		var y := 34.0 + 24.0 * i
		var done: bool = rows[i][1]
		var p := Vector2(44, y)
		if done:
			pn.polyline(PackedVector2Array([p + Vector2(-6, 0), p + Vector2(-2, 5), p + Vector2(7, -6)]), Color(INK, .9), 2.2)
		elif i == cur:
			var s0 := t * 5.0
			pn.ring(p, 6, Color(INK, .8), 1.6, s0, s0 + 3.6)
		else:
			pn.ring(p, 5, Color(INK, .25), 1.0)
		var col := Color(INK, a * (.9 if done or i == cur else .4))
		label.call(pn.ci, Vector2(60, y), rows[i][0], 14, col, -1, 0, INK, font)
	# the asset bar under the first line
	pn.line(Vector2(60, 46), Vector2(220, 46), Color(INK, .12), 2, false)
	pn.line(Vector2(60, 46), Vector2(60 + 160 * assets, 46), Color(INK, .6), 2, false)
