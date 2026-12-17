extends Node2D
## Start-up screen: the "Circle Jump" splash from godot-awesome-splash (duongvituan, MIT), redrawn here without
## its addon. While the game really loads, a white ball keeps bouncing; the Godot logo is never shown before
## everything is in memory. Loaded means: the main scene with all its scripts, shaders and data
## (ResourceLoader on a worker thread) and every synthesised sound (Sfx, a slice per frame).
## Then the ball makes one big jump, the letters G O D O T pop up, the ball bursts into the Godot logo,
## "Game engine" fades in, and the game takes over.

const MAIN := "res://scenes/main.tscn"
const W := 960.0
const H := 540.0
const R := 24.0              # ball radius
const G := 300.0             # where the ball touches the ground
const HOP := 150.0           # height of a loading bounce
const PERIOD := .86          # one loading bounce, s
const LOGO_Y := 182.0        # centre of the logo
const LOGO_S := 150.0        # logo size, px
const TITLE := "GODOT"
const TITLE_Y := 372.0       # baseline of the title
const INFO := "Game engine"
const INFO_Y := 418.0
const OUT_T := 3.25          # length of the final animation, s

var logo_tex: Texture2D
var f_title: Font
var f_info: Font
var t := 0.0                 # time on this screen
var u := 0.0                 # phase of the current bounce (0..1)
var bounces := 0
var ready_to_go := false     # everything is loaded
var outro := -1.0            # time into the final animation (-1 = still loading)
var main_scene: PackedScene
var progress := 0.0
var failed := false
## For tests: was the logo ever drawn while the game was still loading?
var logo_before_loaded := false

func _ready() -> void:
	logo_tex = load("res://splash/godot_logo.png")
	f_title = load("res://splash/LilitaOne-Regular.ttf")
	f_info = load("res://splash/RobotoCondensed-Light.ttf")
	RenderingServer.set_default_clear_color(Color.BLACK)
	if ResourceLoader.load_threaded_request(MAIN, "PackedScene", true) != OK:
		failed = true

func _process(delta: float) -> void:
	var dt: float = minf(delta, 1.0 / 20.0)
	t += dt
	if outro < 0:
		_load_step()
		var was := u
		u += dt / PERIOD
		if u >= 1.0:
			u -= 1.0
			bounces += 1
		# the final jump starts from the ground, after at least one whole bounce
		if ready_to_go and bounces >= 1 and u < was:
			outro = 0.0
	else:
		outro += dt
		if outro >= OUT_T:
			_start_game()
			return
	queue_redraw()

## Loads a slice: the scene in the background, sounds on this thread within a time budget.
func _load_step() -> void:
	if not Sfx.is_loaded():
		Sfx.load_step(6000)
	var p := [0.0]
	var st := ResourceLoader.THREAD_LOAD_FAILED if failed else ResourceLoader.load_threaded_get_status(MAIN, p)
	var scene_p: float = p[0]
	if st == ResourceLoader.THREAD_LOAD_LOADED:
		scene_p = 1.0
		if main_scene == null:
			main_scene = ResourceLoader.load_threaded_get(MAIN)
	elif st == ResourceLoader.THREAD_LOAD_FAILED and main_scene == null:
		main_scene = load(MAIN)   # fall back to a plain load on this thread
		scene_p = 1.0
	if main_scene != null: scene_p = 1.0
	progress = scene_p * .7 + Sfx.progress() * .3
	ready_to_go = main_scene != null and Sfx.is_loaded()

func _start_game() -> void:
	var game := main_scene.instantiate()
	var tree := get_tree()
	tree.root.add_child(game)
	tree.current_scene = game
	queue_free()

# ---------------------------------------------------------------- drawing
func _draw() -> void:
	draw_rect(Rect2(0, 0, W, H), Color.BLACK)
	if outro < 0:
		_draw_loading()
	else:
		_draw_outro(outro)

static func _ease_out(x: float) -> float:
	x = clampf(x, 0, 1)
	return 1.0 - (1.0 - x) * (1.0 - x) * (1.0 - x)

static func _back(x: float) -> float:   # overshoots a little, then settles
	x = clampf(x, 0, 1)
	var c := 1.9
	return 1.0 + (c + 1.0) * pow(x - 1.0, 3) + c * pow(x - 1.0, 2)

## The ball at `y` (its lowest point) with `v` its vertical speed; squashes when it touches the ground.
func _ball(y: float, v: float, a := 1.0, grow := 1.0) -> void:
	var st := 1.0 + clampf(absf(v) / 1700.0, 0.0, .38)
	var sx := 1.0 / st
	var sy := st
	var squash := clampf(1.0 - (G - y) / 10.0, 0.0, 1.0)
	sx = lerpf(sx, 1.32, squash)
	sy = lerpf(sy, .72, squash)
	var r := R * grow
	var c := Vector2(W / 2, y - r * sy)
	# the motion streak of the original ("ShapNode"): a soft capsule behind a fast ball
	var len := clampf(absf(v) * .045, 0.0, 70.0)
	if len > 4:
		var dir := -signf(v)
		var w := r * sx * 1.5
		for k in 4:
			var q := float(k + 1) / 4.0
			draw_circle(c + Vector2(0, dir * len * q), w * .5 * (1.0 - q * .45), Color(1, 1, 1, .12 * a * (1.0 - q * .6)))
	draw_set_transform(c, 0.0, Vector2(sx, sy))
	draw_circle(Vector2.ZERO, r, Color(1, 1, 1, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _shadow(y: float, a := 1.0) -> void:
	var k := clampf((G - y) / 320.0, 0.0, 1.0)
	draw_set_transform(Vector2(W / 2, G + 4), 0.0, Vector2(1.0, .22))
	draw_circle(Vector2.ZERO, R * (1.15 - k * .6), Color(1, 1, 1, (.16 - k * .1) * a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_loading() -> void:
	var grow: float = _back(t / .45)
	var y := G - HOP * 4.0 * u * (1.0 - u)
	var v := -HOP * 4.0 * (1.0 - 2.0 * u) / PERIOD
	_shadow(y, grow)
	_ball(y, v, 1.0, grow)
	# a faint line at the bottom shows how much is loaded
	var bw := 180.0
	draw_rect(Rect2(W / 2 - bw / 2, 492, bw, 2), Color(1, 1, 1, .12))
	draw_rect(Rect2(W / 2 - bw / 2, 492, bw * progress, 2), Color(1, 1, 1, .45))

func _draw_outro(o: float) -> void:
	var fade := 1.0 - clampf((o - 2.9) / .35, 0.0, 1.0)
	# 0.0–0.9 s: one big jump; 0.9–1.25 s: a smaller hop up to where the logo will be
	if o < 1.25:
		var y: float; var v: float
		if o < .9:
			var k := o / .9
			y = G - 290.0 * 4.0 * k * (1.0 - k)
			v = -290.0 * 4.0 * (1.0 - 2.0 * k) / .9
		else:
			var k := (o - .9) / .35
			var top := LOGO_Y + LOGO_S * .1
			y = lerpf(G, top, _ease_out(k))
			v = -(G - top) / .35 * (1.0 - k)
		_shadow(y)
		_ball(y, v)
	# the ball bursts into the logo: a ring flies out, the logo swells from the ball
	if o >= 1.2:
		var k := clampf((o - 1.2) / .45, 0.0, 1.0)
		if k < 1.0:
			draw_arc(Vector2(W / 2, LOGO_Y), R + k * 140.0, 0, TAU, 64, Color(1, 1, 1, (1.0 - k) * .5), 3.0 + (1.0 - k) * 6.0)
		var s: float = lerpf(.25, 1.0, _back((o - 1.2) / .4))
		var a := clampf((o - 1.2) / .15, 0.0, 1.0) * fade
		var dy := -sin(clampf((o - 1.55) / .3, 0.0, 1.0) * PI) * 10.0
		var sz := LOGO_S * s
		if ready_to_go:
			draw_texture_rect(logo_tex, Rect2(W / 2 - sz / 2, LOGO_Y - sz / 2 + dy, sz, sz), false, Color(1, 1, 1, a))
		else:
			logo_before_loaded = true
	# the letters pop up from the middle outwards during the big jump, then dip once when the logo lands
	var fs := 104
	var total := f_title.get_string_size(TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := W / 2 - total / 2
	var n := TITLE.length()
	for i in n:
		var ch := TITLE.substr(i, 1)
		var cw := f_title.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var order: float = absf(float(i) - (n - 1) / 2.0)   # middle first
		var k := (o - .4 - order * .09) / .35
		if k > 0:
			var s: float = _back(k)
			var a := clampf(k * 2.0, 0.0, 1.0) * fade
			var dip := sin(clampf((o - 1.55) / .3, 0.0, 1.0) * PI) * 12.0
			var cx := lerpf(W / 2, x + cw / 2, _ease_out(k))
			draw_set_transform(Vector2(cx, TITLE_Y + dip), 0.0, Vector2(s, s))
			draw_string(f_title, Vector2(-cw / 2, 0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		x += cw
	# "Game engine"
	var ia := clampf((o - 1.6) / .4, 0.0, 1.0) * fade
	if ia > 0:
		var iw := f_info.get_string_size(INFO, HORIZONTAL_ALIGNMENT_LEFT, -1, 38).x
		draw_string(f_info, Vector2(W / 2 - iw / 2, INFO_Y + (1.0 - ia) * 8.0), INFO, HORIZONTAL_ALIGNMENT_LEFT, -1, 38, Color(1, 1, 1, ia))
