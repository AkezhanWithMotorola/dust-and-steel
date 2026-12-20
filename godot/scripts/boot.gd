extends Node2D
## Start-up screen: the "Circle Jump" splash from godot-awesome-splash (duongvituan, MIT), redrawn here without
## its addon. While the game really loads, a white ball keeps bouncing; the Godot logo is never shown before
## everything is in memory. Loaded means: the main scene with all its scripts, shaders and data
## (ResourceLoader on a worker thread) and every synthesised sound (Sfx, a slice per frame).
## Then the ball makes one big jump, the letters G O D O T pop up, the ball bursts into the Godot logo,
## "Game engine" fades in, and the game takes over.
## A little dust from the first arena (the Dusty canyon) lives here too: a few motes drift over the ground like
## in the canyon, and every landing of the ball kicks up a puff, the same soft clouds a landing fighter raises.
##
## Updates (scripts/updater.gd): at start the game asks for the install permission (and all-files access),
## checks GitHub for a newer release and checks its own installed APK against the official one. If a newer
## version is out (Android), it is downloaded right here: a bar with the progress, the ball bouncing on and on
## until the file is in; then its integrity is checked (size, APK header, SHA-256 from GitHub) and only a file
## that passes goes to Android's installer. A tap lets the player in early; the download goes on in the background.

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
const DUST := Color(1, .97, .88, .4)   # the canyon's morning dust (D.THEMES.morning.dust)
const MOTES := 14            # drifting dust motes (the canyon has 26 over a whole arena)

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
var upd_mode := false        # a newer version is being fetched here
var upd_t := 0.0             # time since the update started
var upd_end := -1.0          # after the installer opened / a failure: time left before going on
var upd_msg := ""
var skipped := false
var int_msg := ""
var int_col := Color.WHITE
var motes := []              # {x, y, v, s, p}: slow dust drifting to the right
var puffs := []              # {x, y, vx, vy, t, l, r}: dust kicked up by a landing
var landed_big := false      # the puff of the final big jump was made

func _ready() -> void:
	logo_tex = load("res://splash/godot_logo.png")
	f_title = load("res://splash/LilitaOne-Regular.ttf")
	f_info = load("res://splash/RobotoCondensed-Light.ttf")
	RenderingServer.set_default_clear_color(Color.BLACK)
	for i in MOTES:
		motes.append({x=randf() * W, y=G - 40.0 + randf() * 190.0, v=8.0 + randf() * 18.0, s=1.0 + randf() * 2.0, p=randf() * TAU})
	if ResourceLoader.load_threaded_request(MAIN, "PackedScene", true) != OK:
		failed = true
	if Updater.enabled:
		# permissions once per version, so a refusal is not asked again on every start
		if Save.get_value("perm_ver", "") != Net.GAME_VER:
			Save.set_value("perm_ver", Net.GAME_VER)
			Updater.ask_permissions()
		Updater.check()
		Updater.check_integrity()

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
			_puff(6, 1.0)
		_update_step(dt)
		# the final jump starts from the ground, after at least one whole bounce
		if ready_to_go and _updates_done() and bounces >= 1 and u < was:
			outro = 0.0
	else:
		outro += dt
		if outro >= .9 and not landed_big:
			landed_big = true
			_puff(10, 1.5)   # the big jump comes down hard
		if outro >= OUT_T:
			_start_game()
			return
	_dust_step(dt)
	queue_redraw()

## Dust kicked up where the ball lands: soft clouds that fly out sideways, slow down, swell and fade.
func _puff(n: int, power: float) -> void:
	for k in n:
		var side := -1.0 if k % 2 == 0 else 1.0
		puffs.append({x=W / 2 + side * (8.0 + randf() * 22.0) * power, y=G - 3.0 - randf() * 4.0,
			vx=side * (40.0 + randf() * 90.0) * power, vy=-20.0 - randf() * 45.0 * power,
			t=0.0, l=.6 + randf() * .25, r=(5.0 + randf() * 7.0) * sqrt(power)})

func _dust_step(dt: float) -> void:
	for d in motes:
		d.x += d.v * dt
		if d.x > W + 5.0: d.x = -5.0
	var drag := exp(-3.0 * dt)
	for p in puffs:
		p.t += dt
		p.vx *= drag; p.vy *= drag
		p.x += p.vx * dt; p.y += p.vy * dt
	puffs = puffs.filter(func(p): return p.t < p.l)

func _draw_dust(a: float) -> void:
	if a <= 0.0:
		return
	for d in motes:
		draw_circle(Vector2(d.x, d.y + sin(t * 1.4 + d.p) * 6.0), d.s, Color(DUST, DUST.a * .6 * a))
	for p in puffs:
		var k: float = 1.0 - p.t / p.l
		draw_circle(Vector2(p.x, p.y), p.r * (1.0 + p.t * 2.0), Color(DUST, DUST.a * .7 * k * a))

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

## The update part of the start: start the download when a newer version is found, follow it, install.
func _update_step(dt: float) -> void:
	if not Updater.enabled:
		return
	# a new install after "signed with another key": bring the progress back from Documents/DustAndSteel
	if Save.fresh and Updater.restored < 0 and fmod(t, .5) < dt and Updater.try_restore() >= 0:
		int_msg = Lang.t("boot_restored", {n=Updater.restored}); int_col = Color("#9dffb0")
	if Updater.integrity_step() and int_msg == "":
		if Updater.integrity == "ok":
			int_msg = Lang.t("boot_int_ok"); int_col = Color("#9dffb0")
		elif Updater.integrity == "differs":
			int_msg = Lang.t("boot_int_diff", {v=Net.GAME_VER}); int_col = Color("#ffcf6b")
	var st: String = Updater.state
	if not upd_mode and st == "available" and Updater.can_download_here():
		upd_mode = true
		Updater.download()
	if not upd_mode or skipped:
		return
	upd_t += dt
	if upd_end > 0:
		upd_end = maxf(0.0, upd_end - dt)
	var v: String = Updater.info.get("version", "")
	match st:
		"downloading":
			var size: float = Updater.info.get("size", 0) / 1048576.0
			upd_msg = Lang.t("boot_upd", {v=v, p=int(Updater.progress() * 100.0)}) + "   " + \
				Lang.t("boot_upd_mb", {a="%.1f" % (size * Updater.progress()), b="%.1f" % size})
		"verifying":
			upd_msg = Lang.t("boot_verify")
		"ready":
			if upd_end < 0:
				upd_msg = Lang.t("boot_install")
				Updater.install()
				upd_end = 1.6
		"failed":
			if upd_end < 0:
				upd_msg = Lang.t("boot_upd_fail")
				upd_end = 2.0
		"conflict":
			if upd_end < 0:
				upd_msg = Lang.t("boot_conflict")
				upd_end = 2.5

## Whether the update side lets the game start: nothing to fetch, fetched and handed over, failed, or skipped.
func _updates_done() -> bool:
	if not Updater.enabled or skipped:
		return true
	if upd_mode:
		return upd_end == 0.0
	var checked: bool = Updater.checked_once or t > 6.0
	var whole: bool = Updater.integrity != "checking" or t > 10.0
	return checked and whole and not (Updater.state == "available" and Updater.can_download_here())

func _input(event: InputEvent) -> void:
	if upd_mode and not skipped and upd_t > 3.0 and Updater.state in ["downloading", "verifying"]:
		if (event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey) and event.is_pressed():
			skipped = true   # the download carries on in the background; the menu shows it

func _start_game() -> void:
	var game := main_scene.instantiate()
	var tree := get_tree()
	tree.root.add_child(game)
	tree.current_scene = game
	queue_free()

# ---------------------------------------------------------------- drawing
func _draw() -> void:
	draw_rect(Rect2(0, 0, W, H), Color.BLACK)
	var fade := 1.0 if outro < 0 else 1.0 - clampf((outro - 2.9) / .35, 0.0, 1.0)
	_draw_dust(clampf(t / .45, 0.0, 1.0) * fade)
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
	if upd_mode and not skipped:
		# the update: a proper bar with what it is doing
		var bw2 := 420.0
		var pr: float = Updater.progress()
		draw_rect(Rect2(W / 2 - bw2 / 2, 440, bw2, 8), Color(1, 1, 1, .14))
		draw_rect(Rect2(W / 2 - bw2 / 2, 440, bw2 * pr, 8), Color(1, 1, 1, .85))
		_text_c(upd_msg, 430, 19, Color(1, 1, 1, .9))
		if upd_t > 3.0 and Updater.state in ["downloading", "verifying"]:
			_text_c(Lang.t("boot_skip"), 478, 15, Color(1, 1, 1, .45 + .15 * sin(t * 3.0)))
	else:
		# a faint line at the bottom shows how much is loaded
		var bw := 180.0
		draw_rect(Rect2(W / 2 - bw / 2, 492, bw, 2), Color(1, 1, 1, .12))
		draw_rect(Rect2(W / 2 - bw / 2, 492, bw * progress, 2), Color(1, 1, 1, .45))
	if int_msg != "":
		_text_c(int_msg, 524, 14, Color(int_col, .7))

func _text_c(txt: String, y: float, size: int, col: Color) -> void:
	var w := f_info.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(f_info, Vector2(W / 2 - w / 2, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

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
