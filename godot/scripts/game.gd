extends Node2D
## Dust and Steel — main scene: game flow, combat, bot, camera and layers.

const Deimas := preload("res://scripts/deimas.gd")
const D := preload("res://scripts/data.gd")
const Fighter := preload("res://scripts/fighter.gd")
const Pen := preload("res://scripts/pen.gd")
const Art := preload("res://scripts/draw.gd")
const Render := preload("res://scripts/render.gd")
const Brain := preload("res://scripts/ai.gd")
const UI := preload("res://scripts/ui.gd")
const Sea := preload("res://scripts/sea.gd")
const Spacing := preload("res://scripts/spacing.gd")
const NetSync := preload("res://scripts/netsync.gd")
const Maps := preload("res://scripts/maps.gd")
const Specials := preload("res://scripts/specials.gd")

const W := D.W
const H := D.H
const GY := D.GY
const CHT := [.3, .68, 1.06, 1.44, 1.82]
const FIN := 2.25
const PW := .1
const DIFF := [
	{iv=.4, blk=.15, agg=.45, ub=.3, par=.1, lrn=.35, eps=.3, punish=.15},
	{iv=.24, blk=.4, agg=.6, ub=.55, par=.25, lrn=.75, eps=.12, punish=.45},
	{iv=.13, blk=.65, agg=.78, ub=.85, par=.45, lrn=1.0, eps=.04, punish=.8},
]

# ---- layers ----
var world: Node2D
var bg: Node2D
var sub: SubViewport
var fworld: Node2D
var psub: SubViewport      # lit layer for arena objects and drops
var pworld: Node2D
var psprite: Sprite2D
var prop_mat: ShaderMaterial
var under_n: Node2D        # fighters' ground shadows, above the objects layer
var load_paper: ColorRect
var tip_offset := 0
var fsprite: Sprite2D
var fx: Node2D
var blur_rect: ColorRect
var overlay: Node2D
var ui
var light_mat: ShaderMaterial
var blur_mat: ShaderMaterial
var sub_scale = 1.0

# ---- state ----
var F: Array = []
var brain
var diff = 1
var ph = "menu"           # menu, sel, intro, fight, end, over
var round_n = 1
var wins = [0, 0]
var timer = 60.0
var round_winner := -1
var interrupted := {}   # only populated for a surprise boss
var last_random_map := ""
var pT = 0.0
var msg = ""
var msg_t = 0.0
var msg_kind = ""
var paused = false
var cut = null
var grab = null
var fin = null            # running finisher {a, d, t, kind}
var fin_fx: Array = []    # finisher slashes, bolts, rings
var view_map := ""         # Hamilion's fight: the arena drawn (it follows the form; "" = map itself)
var view_from := ""        # the arena it is fading from
var view_k := 1.0          # 0..1 crossfade from view_from to view_map
var view_tour: Array = []  # arenas still to visit when Hamilion turns back into itself
var bg2: Node2D            # the arena being faded out, drawn over the new one
var lizard = null         # Hamilion running off after shedding its skin
var drops: Array = []
var drop_t = 5.0
var zoom = 1.0
var zx = W / 2
var zy = H / 2
var lb = 0.0
var ult_ko = false
var ult_used = false
var tod_mode = "cycle"
var day_p = 0.0
var puddles: Array = []
var b_blk = 0.0
var b_cont = 0.0
var no_block = false
var cam_x = W / 2
var clk = 0.0
var loading = null
var sel = [0, 5]
var rate = null
var first_hit = false
var parts: Array = []
var pops: Array = []
var calls: Array = []
var shake = 0.0
var shake_offset := Vector2.ZERO
var hitstop = 0.0
var slow = 0.0
var white = 0.0
var blur = {x=0.0, y=0.0, t=0.0, s=0.0}
var ai = {}
## Training runs (tools/train_nn.gd): skip purely visual effects (particles, pop-up numbers, callouts, sounds).
var sim_fast := false
var mp_steps := {}          # multiplayer loading: assets, player data, map from the host, the host's answer
var autopilot = null       # training / tests: a Callable(dt) -> input dict that plays fighter 1 instead of the keys
var sea                    # beach and ship life (sea.gd)
var mood = {}              # arena mood per map: wins push it up, losses down (saved)
var mood_v = {}            # smoothed mood for drawing
var map = "canyon"         # current arena: canyon, snow, bamboo, port, hell
var map_mode = "random"    # menu choice
var match_map = "canyon"
var props: Array = []      # arena objects (hazards and pickables)
var spikes: Array = []     # Frost's ice spikes
var strikes: Array = []    # Thunder's lightning
var pilot = null           # Thunder's ejected pilot
var boxes: Array = []      # Confetti's wind-up teeth boxes
var turrets: Array = []    # Gunner / Sentry turrets on the ground
var golems: Array = []     # Chrysanthemum's plant golems
var spfx: Array = []       # fighters' Specials that outlive the move: ground cracks, steam, howls, delayed slashes
var clash = null           # two strikes met: the tap duel {t, n, ia, ib, x, done, win}
var clash_cd := 6.0        # until the next clash may start
var clash_end_t := 0.0     # the result stays on screen a moment after the clash
var clash_taps := 0        # taps on this device's own half of the screen (touch), counted by the UI
var bot_live := {}         # multiplayer: how far the host's bot got in this match {w: moves watched, l: answers learned}
var waves: Array = []      # Riptide's waves rolling over the beach
var shells: Array = []     # Captain's cannon fire: marked spots, then a cannonball
var coop := false         # multiplayer: both players against one boss (F = [player 1, boss, player 2])
var boss_tgt := 0          # co-op: the player the boss is after
var boss_mode = false      # a chosen boss fight from the Bosses menu
var boss_id = 10
var flash_t = 0.0          # storm lightning flash
var boss_fight = false
var boss_plan = {}
var boss_seen = false
var proj: Array = []
var quake = {}             # boss summon cinematic: cracks, timings
var shock: Array = []      # boss landing shockwaves
var bunty = 0              # currency, saved
var owned: Array = []      # fighters bought with Bunty (ids), saved
var buy = ""               # weapon bought for the next match
var pending_wp = ""
var revives = 0            # revives used this match
var warm_node: Node2D      # draws every sprite once on the loading screen (real warm-up)
var warm_q: Array = []
var warm_total = 0
var stopper := -1
var stop_left := 0.0
var spell_pick := -1
var held = {}
var prev = {}
var block_was = false
var move_was = 0
var now = 0.0
var T = {}                # blended time-of-day palette
# multiplayer (net.gd): the host runs the match, the guest draws the host's snapshots
var hud: Node2D            # health bars, timer, balance
var cine = 0.0             # 0..1, smoothed: how much a cutscene has taken over the screen
var obj_a = 1.0            # 0..1, smoothed: arena objects fade out during an ultra, grab or finisher
var _fin_hap = 0.0         # last finisher impact felt (real seconds)
var pad_a = 1.0            # touch buttons: fade out for a grab, finisher or cinematic, but stay for an ultra (parry, breaker)
var dim = 0.0              # smoothed darkening behind the ultra combo
var last_fall = -1         # the last knockout fall style, so the next one differs
var last_corner = -1       # the last corner finisher, so the next one differs
var corner_force = -1      # tests: force one corner finisher
var mp_playing = false     # a multiplayer match is running
var sfx_out: Array = []    # host: sounds of this frame, for the guest
var hap_out: Array = []    # host: arena-wide vibrations of this frame, for the guest
var net_cnt = {}           # host: player 2's press counters already used
var avail = {}             # guest: the buttons the host says player 2 may use
var _cl = {}               # guest: last frame's numbers, to feel hits and enemy attacks
var _cl_cnt = {}           # guest: press counters sent to the host
var _cl_seq = 0
var _cl_sent = 0
var _cl_loaded = false
var day = {}              # sun/moon positions etc.

var foe_mode := "bot"      # "bot" (Easy / Medium) or "ai"

## The brain the chosen opponent plays with: each has its own network and memory.
func brain_level() -> String:
	return "ai" if foe_mode == "ai" else ("easy" if diff <= 0 else "medium")

## Menu: Bot or AI, and the Bot's level. The current brain keeps what it learned (saved) before the switch.
## Multiplayer: the host picks who plays the computer's side (the boss of a co-op fight): the Bot, easy or medium,
## or the AI. Kept apart from the menu's own setting, which comes back when the room closes.
const MP_LEVELS := ["easy", "medium", "ai"]
func mp_level() -> String:
	var l := str(Save.get_value("mp_level", ""))
	return l if l in MP_LEVELS else brain_level()

func set_mp_level(l: String) -> void:
	if not l in MP_LEVELS or not Net.is_host() or mp_playing: return
	Save.set_value("mp_level", l)
	use_level(l)
	Net.host_ai = host_ai()
	Net.send({t="ai", lvl=Net.host_ai.lvl, fights=Net.host_ai.fights})
	Net.changed.emit()

## Switches the computer's level without touching the saved setting.
func use_level(l: String) -> void:
	foe_mode = "ai" if l == "ai" else "bot"
	diff = MP_LEVELS.find(l)
	if brain == null or brain.level != l:
		if brain != null: brain.save()
		brain = Brain.new(true, l)

## The room is closed: the opponent chosen in the menu again.
func _menu_level() -> void:
	var mode := str(Save.get_value("foe", "bot"))
	use_level("ai" if mode == "ai" else ("easy" if int(Save.get_value("diff", 1)) <= 0 else "medium"))

func set_opponent(mode: String, d := -1) -> void:
	foe_mode = "ai" if mode == "ai" else "bot"
	if d >= 0: Save.set_value("diff", d)
	diff = 2 if foe_mode == "ai" else clampi(int(Save.get_value("diff", 1)), 0, 1)
	Save.set_value("foe", foe_mode)
	if brain == null or brain.level != brain_level():
		if brain != null: brain.save()
		brain = Brain.new(true, brain_level())

func _ready() -> void:
	randomize()
	_setup_input()
	diff = int(Save.get_value("diff", 1))
	# the opponent: the Bot (Easy / Medium) or the AI (no levels, the network trained the longest)
	foe_mode = str(Save.get_value("foe", "ai" if diff >= 2 else "bot"))
	if foe_mode != "ai": foe_mode = "bot"
	diff = 2 if foe_mode == "ai" else clampi(diff, 0, 1)
	brain = Brain.new(true, brain_level())
	sea = Sea.new(self)
	sea.new_match()
	var md = Save.get_value("mood", {})
	mood = md if md is Dictionary else {}
	tod_mode = str(Save.get_value("tod", "cycle"))
	no_block = bool(Save.get_value("noblock", false))
	_build_layers()
	Sfx.to_screen = func(p: Vector2) -> Vector2: return world.transform * p
	bunty = int(Save.get_value("bunty", D.BUNTY_START))
	owned = Save.get_value("owned", [])
	map_mode = str(Save.get_value("map", "random"))
	if map_mode not in Maps.ids(): map_mode = "random"
	warm_node = Node2D.new()
	fworld.add_child(warm_node)
	warm_node.draw.connect(_draw_warm)
	F = [Fighter.new(0, sel[0]), Fighter.new(1, sel[1])]
	Haptics.tap = func(n: String) -> void:
		if Net.is_host() and mp_playing and n in HAP_SHARED: hap_out.append(n)
	Net.message.connect(_on_net)
	Net.changed.connect(func():
		if Net.role == "" and brain != null and not mp_playing: _menu_level())
	ui = UI.new()
	ui.game = self
	add_child(ui)
	_upd_day()
	Poki.loading_finished()

func _setup_input() -> void:
	var map = {
		"left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT], "jump": [KEY_W, KEY_UP, KEY_SPACE],
		"punch": [KEY_J], "kick": [KEY_K], "block": [KEY_L, KEY_S, KEY_DOWN], "special": [KEY_I],
		"ultra": [KEY_U], "swap": [KEY_Q], "grab": [KEY_E, KEY_H], "pause": [KEY_ESCAPE, KEY_P], "maximum": [KEY_M],
		"board": [KEY_B],
	}
	for act in map:
		if not InputMap.has_action(act):
			InputMap.add_action(act)
		for k in map[act]:
			var ev = InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(act, ev)
	var pads = {"left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT, "jump": JOY_BUTTON_A, "punch": JOY_BUTTON_X,
		"kick": JOY_BUTTON_Y, "block": JOY_BUTTON_B, "special": JOY_BUTTON_RIGHT_SHOULDER, "ultra": JOY_BUTTON_LEFT_SHOULDER,
		"swap": JOY_BUTTON_BACK, "grab": JOY_BUTTON_LEFT_STICK, "pause": JOY_BUTTON_START}
	for act in pads:
		var jb = InputEventJoypadButton.new()
		jb.button_index = pads[act]
		InputMap.action_add_event(act, jb)

func _build_layers() -> void:
	world = Node2D.new()
	add_child(world)
	bg = Node2D.new()
	world.add_child(bg)
	bg.draw.connect(_draw_bg)
	bg2 = Node2D.new()
	world.add_child(bg2)
	bg2.visible = false
	bg2.draw.connect(_draw_bg2)
	# arena objects and dropped items: their own lit layer under the fighters (same light shader)
	psub = SubViewport.new()
	psub.transparent_bg = true
	psub.disable_3d = true
	psub.size = Vector2i(960, 540)
	psub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(psub)
	pworld = Node2D.new()
	psub.add_child(pworld)
	pworld.draw.connect(func(): Render.lit_props(self, Pen.new(pworld)))
	psprite = Sprite2D.new()
	psprite.centered = false
	psprite.texture = psub.get_texture()
	psprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	prop_mat = ShaderMaterial.new()
	prop_mat.shader = load("res://shaders/fighter_light.gdshader")
	psprite.material = prop_mat
	add_child(psprite)
	# fighters' ground shadows go on top of the objects' layer
	under_n = Node2D.new()
	add_child(under_n)
	under_n.draw.connect(func():
		var upn = Pen.new(under_n)
		for f in F: Art.under(upn, f))
	sub = SubViewport.new()
	sub.transparent_bg = true
	sub.disable_3d = true
	sub.size = Vector2i(960, 540)
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sub)
	fworld = Node2D.new()
	sub.add_child(fworld)
	fworld.draw.connect(_draw_fighters)
	fsprite = Sprite2D.new()
	fsprite.centered = false
	fsprite.texture = sub.get_texture()
	fsprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	light_mat = ShaderMaterial.new()
	light_mat.shader = load("res://shaders/fighter_light.gdshader")
	fsprite.material = light_mat
	add_child(fsprite)
	fx = Node2D.new()
	add_child(fx)
	fx.draw.connect(_draw_fx)
	blur_rect = ColorRect.new()
	blur_rect.size = Vector2(W, H)
	blur_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blur_mat = ShaderMaterial.new()
	blur_mat.shader = load("res://shaders/blur.gdshader")
	blur_rect.material = blur_mat
	blur_rect.visible = false
	add_child(blur_rect)
	overlay = Node2D.new()
	add_child(overlay)
	overlay.draw.connect(_draw_overlay)
	# bars and timer on their own node, so a cutscene fades them out instead of cutting them
	hud = Node2D.new()
	hud.show_behind_parent = true
	overlay.add_child(hud)
	hud.draw.connect(func(): Render.hud_bars(self, Pen.new(hud)))
	# Paper sits directly under the monochrome loading illustration.
	load_paper = ColorRect.new()
	load_paper.size = Vector2(W, H)
	load_paper.show_behind_parent = true
	load_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lm := ShaderMaterial.new()
	lm.shader = load("res://shaders/ink_load.gdshader")
	load_paper.material = lm
	load_paper.visible = false
	overlay.add_child(load_paper)

# ======================= helpers =======================
func sfx(k: String, src = null, db := 0.0) -> void:
	if sim_fast: return
	Sfx.play(k, src, db)
	# a finisher is felt blow by blow: every impact sound of its timeline gives a beat
	if fin != null and k in FIN_HAP and (human(fin.a) or human(fin.d)):
		var tnow = Time.get_ticks_msec() / 1000.0
		if tnow - _fin_hap > .07:
			_fin_hap = tnow
			Haptics.play(FIN_HAP[k])
	if mp_playing and Net.is_host():
		var at = src
		if src is Dictionary: at = {x=src.x, y=src.y}
		sfx_out.append([k, NetSync.enc(at, F), db])

const FIN_HAP := {"p": "fin_hit", "k": "fin_hit", "sword": "fin_hit", "clang": "fin_hit", "blk": "fin_hit", "snap": "fin_hit",
	"thud": "fin_heavy", "boom": "fin_heavy", "roar": "fin_heavy", "ult": "fin_heavy"}

## A fighter steered by a person: the player, and in multiplayer both fighters.
## The fighter f is fighting. Co-op: the players fight the boss, the boss fights whichever player it is after.
func foe(f):
	if coop:
		if f.i == 1:
			return F[boss_tgt] if boss_tgt < F.size() else F[0]
		return F[1]
	return F[1 - f.i]

## Everyone the side `i` can hurt (spikes, lightning, waves, turrets).
func foes_of(i: int) -> Array:
	if coop:
		return [F[0], F[2]] if i == 1 else [F[1]]
	return [F[1 - i]]

## The foe of side `i` nearest to x (co-op: the closer player still standing).
func near_foe(i: int, x: float):
	var best = null
	for v in foes_of(i):
		var up: bool = v.hp > 0 and not v.hidden
		if best == null or (up and not (best.hp > 0 and not best.hidden)) or (up == (best.hp > 0 and not best.hidden) and absf(v.x - x) < absf(best.x - x)):
			best = v
	return best

func human(f) -> bool:
	return f.i == 0 or (mp_playing and not (coop and f.i == 1))

## Which fighter this device controls: 0, or player 2 in multiplayer (index 1, or 2 in co-op where 1 is the boss).
func me() -> int:
	if not mp_playing:
		return 0
	if coop and Net.is_client():
		return 2
	return Net.me()

## Co-op, every frame of the fight: the boss picks whom to chase, a fallen player gets back up after a while
## if the partner is still standing.
const COOP_UP := 9.0
var coop_down := {}        # player index -> seconds on the floor
func _coop_step(dt: float) -> void:
	var up := coop_up()
	var t = F[boss_tgt] if boss_tgt < F.size() else F[0]
	if up.size() > 0:
		var near = up[0]
		for p in up:
			if absf(p.x - F[1].x) < absf(near.x - F[1].x): near = p
		if not (t in up) or absf(near.x - F[1].x) + 160 < absf(t.x - F[1].x):
			boss_tgt = near.i
	for p in [F[0], F[2]]:
		var k := str(p.i)
		if p.hp > 0 and p.st != "ko" and not p.hidden:
			coop_down.erase(k)
			continue
		if not coop_down.has(k):
			coop_down[k] = 0.0
			callout(p, Lang.t("coop_down", {n=pname(p), s=int(COOP_UP)}), Color("#ff9b8f"))
		coop_down[k] += dt
		var other = F[2] if p.i == 0 else F[0]
		if coop_down[k] >= COOP_UP and other.hp > 0 and other.st != "ko" and not (p.st in ["fin_d", "grabbed"]):
			coop_down.erase(k)
			_coop_rise(p)

func _coop_rise(p) -> void:
	if p.hidden or p.overboard:
		# fell into the sea: climbs back aboard
		p.hidden = false
		p.overboard = false
		sea.falling = sea.falling.filter(func(q): return q.f != p)
		p.x = 480.0 + (randf() - .5) * 200.0
		p.y = 0.0
		sea.splash(p.x, 1)
	set_st(p, "rise")
	p.hp = p.hpmax * .35
	p.lag = p.hp
	p.leak = 0.0
	p.vx = 0.0; p.vy = 0.0
	p.atk = ""
	p.shield_t = 2.6
	white = max(white, .25)
	sfx("rise", p)
	callout(p, Lang.t("coop_up", {n=pname(p)}), Color("#7dff8a"))
	if p.i == 0: Haptics.play("revive")

## MAXIMUM: in a boss fight the boss loses half of the HP it has left. Then the button recharges
## (D.MAXIMUM.cd seconds of fighting, cd_step longer after every use) and can be pressed again.
var max_uses := 0
var max_cd := 0.0
var want_max := false
var want_board := false
func can_maximum() -> bool:
	return max_target() and max_cd <= 0.0

## A boss fight where MAXIMUM makes sense (the button shows, charged or recharging).
func max_target() -> bool:
	return boss_fight and ph == "fight" and F.size() > 1 and F[1].boss and F[1].hp > 1 \
		and not (F[1].st in DEATH_STATES) and F[1].st != "flee" and loading == null and cut == null and fin == null

## 0..1: how far the MAXIMUM button has recharged.
func max_charge() -> float:
	if max_cd <= 0.0: return 1.0
	var full: float = D.MAXIMUM.cd + D.MAXIMUM.cd_step * maxi(0, max_uses - 1)
	return clampf(1.0 - max_cd / full, 0.0, 1.0)

func use_maximum(by) -> void:
	if not can_maximum():
		return
	max_uses += 1
	max_cd = D.MAXIMUM.cd + D.MAXIMUM.cd_step * (max_uses - 1)
	var b = F[1]
	var dm: float = b.hp * D.MAXIMUM.k
	b.hp -= dm
	b.flash = .3
	white = .55
	shake = 22
	slow = .35
	flash_t = .2
	sfx("ult", b); sfx("boom", b)
	pop(b.x, GY + b.y - 280, "-" + str(int(round(dm))), Color("#ff3a2a"))
	fin_fx.append({k="bolt", a=Vector2(b.x + 30, -40), b=Vector2(b.x, GY + b.y - 120), t=0.0, l=.5, c=Color("#ffd24a"), w=8.0})
	fin_fx.append({k="ring", a=Vector2(b.x, GY + b.y - 110), b=Vector2.ZERO, t=0.0, l=.7, c=Color("#ff6a3a"), w=10.0})
	sparks(b.x, GY + b.y - 120, Color("#ffd24a"), 40, 1.0, 6.3)
	callout(by, Lang.t("maximum") + "!", Color("#ffd24a"))
	Haptics.play("ult")

## Co-op: the players still on their feet.
func coop_up() -> Array:
	return [F[0], F[2]].filter(func(p): return p.hp > 0 and p.st != "ko" and not p.hidden)

func pname(f) -> String:
	return Lang.t("n_" + f.ch.key)

func say(key: String, args := {}, kind := "") -> void:
	msg = Lang.t(key, args)
	msg_t = 0.0
	msg_kind = kind

func pop(x: float, y: float, txt: String, c := Color("#fff3e4")) -> void:
	if sim_fast: return
	pops.append({x=x, y=y, txt=txt, c=c, t=0.0})

func callout(f, txt: String, col := Color("#ffcf6b")) -> void:
	if sim_fast: return
	calls = calls.filter(func(c): return c.side != f.i)
	calls.append({txt=txt, side=f.i, t=0.0, col=col})

func sparks(x: float, y: float, col: Color, n: int, dir: float, spread := 2.4) -> void:
	if sim_fast: return
	for k in n:
		var a = (randf() - .5) * spread + (0.0 if dir > 0 else PI)
		var v = 180.0 + randf() * 380.0
		parts.append({x=x, y=y, vx=cos(a) * v, vy=sin(a) * v - 60, l=.25 + randf() * .2, t=0.0, c=col, k="spark"})

func chunks(x: float, y: float, col: Color, n: int) -> void:
	if sim_fast: return
	for k in n:
		parts.append({x=x, y=y, vx=(randf() - .5) * 420, vy=-200 - randf() * 300, l=.9, t=0.0, c=col, r=randf() * 6, w=8 + randf() * 16, k="chunk"})

func puff(x: float, n: int) -> void:
	if sim_fast: return
	for k in n:
		parts.append({x=x + (randf() - .5) * 70, y=GY - 4, vx=(randf() - .5) * 160, vy=-30 - randf() * 60, l=.7, t=0.0, c=T.dust, cl=6 + randf() * 10, k="cloud"})

func do_blur(x: float, y: float, s: float) -> void:
	blur = {x=x, y=y, t=.2, s=s}

func fluid_c(f) -> Color:
	if f.rain:
		return Color.from_hsv(fmod(now * 250.0 / 360.0 + f.x * 3 / 360.0, 1.0), .7, 1.0)
	return f.ch.get("fl", Color("#5fd0ff"))

## Rainbow coolant splashed near arena objects and dropped items paints them; the paint wears off in a few seconds.
func _paint_rainbow(x: float) -> void:
	for q in props:
		if absf(q.x - x) < 80 and not q.get("broken", false):
			q["rb"] = min(1.6, q.get("rb", 0.0) + .5)
	for d in drops:
		if absf(d.x - x) < 60:
			d["rb"] = min(1.6, d.get("rb", 0.0) + .5)

func leak_splash(o, dir: float, n: int) -> void:
	if sim_fast: return
	for k in n:
		var c: Color = Color.from_hsv(randf(), .7, 1.0) if o.rain else fluid_c(o)
		parts.append({x=o.x + (randf() - .5) * 20, y=GY + o.y - 100 - randf() * 30, vx=dir * (60 + randf() * 200), vy=-120 - randf() * 200, l=2.0, t=0.0, c=c, k="liq", rain=o.rain})

func add_ul(f, v: float) -> void:
	var o = foe(f)
	if ult_used or o.ul >= 100:
		return
	f.ul = min(100.0, f.ul + v)

func iname(it) -> String:
	if it == null:
		return Lang.t("fists")
	return Lang.t(("w_" if D.WP.has(it.type) else "i_") + it.type)

func set_st(f, s: String) -> void:
	if s != f.st: f.spin_a = 0.0
	f.tumble = ""
	# a throwable tucked away for a grab / finisher / knockout pops back into the hand
	if f.thr != null and f.st in Art.STOW_ST and not (s in Art.STOW_ST): f.thr_pop = Art.THR_POP
	f.st = s
	f.t = 0.0

static func strike_variant(cnt: Dictionary) -> int:
	return (int(cnt.get("punch", 0)) + int(cnt.get("kick", 0)) * 2) % 3

func start_atk(f, k: String, c := 0) -> void:
	if c == 0:
		f.seq = []
	f.seq.append(k)
	f.atk = k
	f.A = D.WP[f.wp.type] if k == "w" else D.ATK[k]
	f.t = 0.0
	f.hit_done = false
	f.beat_done = false
	f.buf = ""
	f.combo = c
	# the enemy opens an attack: a soft nudge (combo follow-ups get a beat on impact instead)
	if f.i != 0 and c == 0: Haptics.play("foe_swing")
	f.st = "atk"
	if f.y >= 0 and k != "s":
		f.vx *= .2
	if k == "k" and f.combo == 2 and f.seq.all(func(q): return q == "k"):
		f.A = D.KICK3
	f.cmb = ""
	if k == "p" or k == "k":
		# multiplayer: player 2's device draws its own strike before the host answers, so both must pick the same one
		f.av = strike_variant(net_cnt) if mp_playing and f.i != 0 and _human_ctrl(f) else randi() % 3
	if c == 2 and (k == "p" or k == "k") and f.wp == null and f.seq.size() >= 3:
		var s3 = "".join(PackedStringArray(f.seq.slice(-3)))
		for nm in D.COMBOS:
			if D.COMBOS[nm].seq == s3:
				f.cmb = nm
				f.cmb_face = f.face
				f.A = D.COMBOS[nm]
				callout(f, Lang.t("cmb_" + nm), f.ch.acc)
				sfx("whoosh", f)
	if f.cmb == "" and (k == "p" or (k == "k" and c == 0)):
		var vv: Dictionary = (D.P_VAR if k == "p" else D.K_VAR)[f.av]
		if vv.dm != 1.0 or vv.r != 1.0:
			f.A = f.A.duplicate()
			f.A.dm *= vv.dm
			f.A.r *= vv.r
	var asp: float = f.ch.get("aspd", 1.0)
	if asp != 1.0:
		f.A = f.A.duplicate()
		f.A.d /= asp; f.A.a0 /= asp; f.A.a1 /= asp

# ======================= items =======================
func switch_item(f) -> void:
	if f.inv.is_empty():
		return
	f.cur = -1 if f.cur + 1 >= f.inv.size() else f.cur + 1
	f.equip()
	pop(f.x, GY + f.y - 195, "⇄ " + iname(f.inv[f.cur] if f.cur >= 0 else null), Color("#ffcf6b"))
	sfx("up", f)

func remove_cur(f) -> void:
	var i: int = f.cur
	f.inv.remove_at(i)
	f.cur = min(i, f.inv.size() - 1) if f.inv.size() > 0 else -1
	f.equip()
	if f.cur >= 0:
		pop(f.x, GY + f.y - 215, "→ " + iname(f.inv[f.cur]), Color("#ffcf6b"))

func break_check(f) -> void:
	if f.wp == null:
		return
	var d: Dictionary = D.WP[f.wp.type]
	f.wp.hits += 1
	if d.uses > 0 and f.wp.hits >= d.uses:
		var h: float = GY + f.y - 110
		chunks(f.x + f.face * 50, h, Color("#a8743f"), 7)
		sfx("snap", f)
		if f.i == 0: Haptics.feel(f.wp.type, "break")
		pop(f.x, h - 40, Lang.t("broke", {w=iname(f.wp)}), Color("#ffcf6b"))
		remove_cur(f)

# ======================= combat =======================
func do_parry(par, att, hx: float, hy: float) -> void:
	if par.i == 0 or att.i == 0: Haptics.play("parry")
	set_st(par, "parry")
	par.face = -att.face
	att.atk = ""
	set_st(att, "hurt")
	att.hurt_v = "high"
	att.stun = .55
	att.vx = -att.face * 220
	sparks(hx, hy, Color("#ffcf6b"), 20, -att.face, 5)
	sfx("parry", att)
	callout(par, Lang.t("c_parry"), Color("#ffcf6b"))

func break_cut(c: Dictionary) -> void:
	var a = c.a
	var d = c.d
	cut = null
	a.atk = ""
	set_st(a, "hurt")
	a.hurt_v = "high"
	a.stun = .9
	a.vx = -a.face * 420
	a.vy = -300
	set_st(d, "parry")
	d.face = -a.face
	d.vx = 0
	sparks((a.x + d.x) / 2, GY - 110, Color.WHITE, 34, -a.face, 6.3)
	sfx("parry", d); sfx("k", d)
	white = .3; shake = 12
	do_blur((a.x + d.x) / 2, GY - 110, 1.3)
	callout(d, Lang.t("c_breaker"), Color.WHITE)

## Two strikes meeting face to face (the victim is mid-swing too) can turn into a clash.
func _clash_ok(f, o) -> bool:
	if ph != "fight" or clash_cd > 0 or coop or cut != null or grab != null or fin != null or f.boss or o.boss:
		return false
	if not (f.atk in ["p", "k", "w"] and o.atk in ["p", "k", "w"]) or o.hit_done or o.face != -f.face:
		return false
	if f.y < -10 or o.y < -10 or o.t > o.A.a1:
		return false
	return randf() < .75

func do_hit(f, o) -> void:
	var A: Dictionary = f.A
	var dx: float = (o.x - f.x) * f.face
	if dx < -10 or dx > A.r * (1.25 if f.boss else 1.0) + 26 or absf(o.y - f.y) > 90 or o.st == "ko" or o.st == "flee":
		return
	f.hit_done = true
	if o.st == "ult" or o.shield_t > 0 or o.st == "rise" or o.hidden or o.st in DEATH_STATES or o.st == "fin" or o.st == "fin_d":
		return
	if stopper < 0 and _clash_ok(f, o):
		Specials.clash_start(self, f, o)
		return
	if stopper < 0 and Specials.guard_counter(self, o, f):
		return
	if o.st == "spec" and o.spk == "water":
		Specials.water_hit(self, o)
	if o.armor_t > 0 and signf(f.x - o.x) == o.face:
		_armor_block(o, f.x + (o.x - f.x) * .5, GY + o.y - 110)
		return
	var hx: float = f.x + f.face * A.r * .82
	var hy: float = GY + f.y - (72 if f.atk == "k" else 108)
	var blocking: bool = o.st == "block" and o.face == -f.face
	var sq: Array = f.seq
	var last3: Array = sq.slice(-3) if sq.size() >= 3 else []
	var all_p: bool = f.combo == 2 and last3.size() == 3 and last3.all(func(q): return q == "p")
	var mixed: bool = f.combo == 2 and last3.size() == 3 and last3[0] != last3[1] and last3[1] != last3[2] and last3.all(func(q): return q == "p" or q == "k")
	if blocking and all_p:
		blocking = false
		pop(o.x, GY + o.y - 200, Lang.t("block_broken"), Color("#ffcf6b"))
		sparks(hx, hy, Color("#ffb25c"), 22, -f.face, 4)
	# the player's timed bare-handed punch parries a bot strike
	if stopper < 0 and not blocking and f.i != o.i and human(o) and o.wp == null and o.atk == "" and o.st != "hurt" and o.st != "ko" and clk - o.last_p < .15 and f.atk != "s":
		do_parry(o, f, hx, hy)
		return
	# bot's rage parry; the player cancels it by pressing Block just before the hit
	var blocked_par: bool = human(f) and clk - f.last_b < .3
	if not blocking and o.rage() and (o.i == 1 or mp_playing) and blocked_par:
		callout(f, Lang.t("c_parry_blocked"), Color("#8ffff0"))
	if stopper < 0 and not blocking and o.rage() and not blocked_par and o.atk == "" and o.st != "hurt" and f.atk != "s" and randf() < .35:
		do_parry(o, f, hx, hy)
		return
	if blocking:
		if o.i == 0 or f.i == 0:
			if f.atk == "w" and f.wp != null: Haptics.feel(f.wp.type, "block", A.dm)
			else: Haptics.play("block")
		o.hp -= 2 if (f.atk == "s" or f.atk == "w") else 1
		o.vx = f.face * A.kb * .45
		o.en = min(100.0, o.en + 6)
		add_ul(o, 1)
		sparks(hx, hy, Color("#8ffff0"), 8, -f.face)
		sfx("blk", o)
		shake = 3
	else:
		var counter: bool = o.atk != "" and o.t <= o.A.a1 + .02
		var glove: bool = f.atk == "p" and f.gl != null
		var kc: bool = f.atk == "k" and f.combo == 2
		var tri: bool = f.atk == "p" and f.rage()
		var dm: float = A.dm * (1.6 if all_p else 1.0) * (1.55 if mixed else 1.0) * (2.0 if glove else 1.0) * (1.3 if counter else 1.0) * f.ch.dm * rage(f)
		if tri:
			dm *= .6
			f.extra = {n=2, t=.08, dm=dm, o=o}
		o.hp -= dm
		var held: String = f.wp.type if (f.atk == "w" and f.wp != null) else ("gloves" if glove else "")
		if held != "" and (o.i == 0 or f.i == 0): Haptics.feel(held, "hurt" if o.i == 0 else "hit", dm, .35)
		elif o.i == 0: Haptics.play("hurt_heavy" if dm >= 13 else "hurt")
		elif f.ch.get("zap", false): Haptics.play("zap")
		elif f.cmb != "": Haptics.play("combo")
		else: Haptics.play("hit_heavy" if dm >= 13 else "hit")
		if f.ch.get("zap", false):
			fin_fx.append({k="bolt", a=f.hand_pos if f.hand_pos != Vector2.ZERO else Vector2(f.x, GY + f.y - 120), b=Vector2(o.x, GY + o.y - 110), t=0.0, l=.12, c=Color(.7, .95, 1), w=4.0})
			sparks(o.x, GY + o.y - 110, Color("#bff4ff"), 8, f.face)
			o.stun = max(o.stun, .3)
		o.atk = ""
		set_st(o, "hurt")
		o.hurt_v = "low" if f.atk == "k" else "high"
		o.tumble = TUMBLE_BY.get(f.cmb, "") if not o.boss else ""
		var where := part_hit(f)
		o.sore[where] = float(o.sore.get(where, 0.0)) + dm
		if mixed: o.stun = .75
		elif f.atk == "p": o.stun = .7 if f.combo == 2 else .24
		elif f.atk == "w": o.stun = .36
		elif f.atk == "k": o.stun = .6 if kc else .4
		else: o.stun = .65
		o.vx = f.face * A.kb * (1.8 if (f.combo == 2 and f.atk == "p") else 1.0) * (1.4 if glove else 1.0)
		if o.boss:
			o.stun *= .6
			o.vx *= .6
		if f.atk == "k" or f.atk == "s" or mixed or f.combo == 2 or (f.atk == "w" and f.wp != null and f.wp.type == "club") or o.y < 0:
			o.vy = -420 if kc else -260
		match f.cmb:
			"launch":
				o.vy = -640; o.stun = .95; f.vy = min(f.vy, -380.0)
			"ram":
				o.vx = f.face * 720; o.stun = .8
			"whirl":
				o.vy = -330; o.vx = f.face * 520; o.stun = .85
			"hammer":
				o.vy = -170; o.stun = 1.05
		o.chain = (o.chain if o.chain_t < .9 else 0) + 1
		o.chain_t = 0.0
		if not o.ch.org:
			o.leak = 3.0
			leak_splash(o, f.face, 8)
			if o.rain and not o.rain_seen:
				o.rain_seen = true
				o.rain_t = 7.0
				callout(o, Lang.t("c_rainbow"), Color("#ffd27a"))
		o.flash = .1
		f.en = min(100.0, f.en + 12)
		o.en = min(100.0, o.en + 5)
		add_ul(f, 3); add_ul(o, 2)
		var pc: Color = D.BOOT if glove else (Color("#ff5a3a") if tri else (f.ch.acc if f.atk == "s" else Color("#fff3e4")))
		pop(o.x, GY + o.y - 170, "-" + str(int(round(dm))) + (" ×3" if tri else ""), pc)
		var sc: Color = D.BOOT if (glove or tri) else (f.ch.acc if f.atk == "s" else (Color("#e9eef5") if (f.atk == "w" and f.wp != null and f.wp.type == "sword") else Color("#fff2b0")))
		sparks(hx, hy, sc, 10 if f.atk == "p" else 18, -f.face)
		shake = 4.0 if f.atk == "p" else (14.0 if kc else 10.0)
		hitstop = .04 if f.atk == "p" else .08
		do_blur(hx, hy, .6 if (f.atk == "p" and not glove) else (1.4 if kc else 1.0))
		if f.cmb != "":
			shake = max(shake, 16.0)
			hitstop = .1
			puff(o.x, 14)
			sparks(hx, hy, f.ch.acc, 26, -f.face, 5)
		if f.atk == "w" and f.wp != null and f.wp.type == "sword": sfx("sword", o)
		elif f.atk == "w": sfx("k", o)
		else: sfx(f.atk, o)
		if not first_hit:
			first_hit = true
			callout(f, Lang.t("c_first"))
		elif counter: callout(f, Lang.t("c_counter"), Color("#8ffff0"))
		elif mixed: callout(f, Lang.t("c_mixed"), Color("#ffd27a"))
		elif kc: callout(f, Lang.t("c_kicks"), Color("#ff9b8f"))
	_wall_push(f, o, A)
	if stopper < 0 and not blocking and o.hp > 0:
		_corner_press(f, o)
	if f.atk == "w":
		break_check(f)
	if o.hp <= 0:
		knock_out(f, o)

## Against a wall the victim has nowhere to fly, so the attacker recoils instead: no endless pinning.
func _wall_push(f, o, A: Dictionary) -> void:
	var lo: float = Sea.DECK_L + 14 if map == "ship" else 50.0
	var hi: float = Sea.DECK_R - 14 if map == "ship" else 910.0
	var pinned: bool = (f.face < 0 and o.x <= lo + 8) or (f.face > 0 and o.x >= hi - 8)
	if pinned and f.y >= -10:
		f.vx = -f.face * A.kb * .55

## Hits landed on a fighter pinned in a corner add up; the fourth in a row starts the corner finisher.
func _corner_press(f, o) -> void:
	if o.ch.get("thorns", false) and o.brk_cd <= 0 and _pinned(o, f) and grab == null and fin == null and cut == null and ph == "fight":
		_thorn_breaker(o)
		return
	var wall: bool = (o.x <= 80.0 and f.x > o.x) or (o.x >= 880.0 and f.x < o.x)
	if not wall or f.boss or o.boss or map == "ship":
		o.cpress = 0
		return
	if clk - o.cpress_t > 1.6:
		o.cpress = 0
	o.cpress += 1
	o.cpress_t = clk
	if o.cpress >= 4 and fin == null and grab == null and cut == null and ph == "fight" and o.st != "ko" and not o.hidden:
		o.cpress = 0
		start_corner(f, o)

const CORNER_T := 2.55
const CORNER_KINDS := 5
const KO_TURN := {5: [.62, 1.0], 8: [.6, -2.0]}   # fall: [seconds, turns of the whole body before it goes down]
const KO_SPIN := .55   # the spinning knockout: one turn of the body before the fall

## Corner finisher: a flurry against the wall, then the attacker drags the victim out to the open middle and slams it.
## It knocks out only a victim that was already low; otherwise the fight goes on from the centre.
func start_corner(f, o) -> void:
	if human(f) or human(o): Haptics.play("finisher")
	f.atk = ""; o.atk = ""; f.extra = null; o.extra = null
	f.vx = 0.0; o.vx = 0.0; o.vy = 0.0; o.y = 0.0
	f.face = 1.0 if o.x > f.x else -1.0
	o.face = -f.face
	set_st(f, "fin"); set_st(o, "fin_d")
	f.pose_ovr = FP.guard
	o.pose_ovr = VP.daze
	# five different corner finishers, never the same one twice in a row
	var cv: int = corner_force if corner_force >= 0 else randi() % CORNER_KINDS
	if corner_force < 0 and cv == last_corner: cv = (cv + 1 + randi() % (CORNER_KINDS - 1)) % CORNER_KINDS
	last_corner = cv
	fin = {a=f, d=o, t=0.0, kind="corner", ev={}, x0=f.x, dx0=o.x, lethal=o.hp <= o.hpmax * D.FIN_HP, hp0=o.hp,
		cv=cv, fc=f.face, cx=clampf(480.0 - f.face * 40.0, 160, 800)}
	slow = .2
	white = .2
	sfx("ult", f)
	callout(f, Lang.t("fin_corner"), Color("#ff9b6b"))

## Captain pinned in a corner: instead of shuddering against the rail he lowers his head and charges out like a bull.
const BULL := {prep=.45, run=.9, v=640.0, dm=16.0, cd=5.0, need=.6}
func _captain_corner(f, o, dt: float) -> void:
	f.bull_cd = max(0.0, f.bull_cd - dt)
	if f.st in DEATH_STATES or f.st in ["bull", "enter", "ko", "flee", "leap", "float"] or f.hidden or grab != null or fin != null or cut != null or f.y < -5:
		f.corner_t = 0.0
		return
	var lo: float = Sea.DECK_L + 14 if map == "ship" else 50.0
	var hi: float = Sea.DECK_R - 14 if map == "ship" else 910.0
	var near := false
	for v in foes_of(f.i):
		if v.hp > 0 and not v.hidden and absf(v.x - f.x) < 280:
			if (f.x <= lo + 75 and v.x > f.x) or (f.x >= hi - 75 and v.x < f.x): near = true
	f.corner_t = f.corner_t + dt if near else max(0.0, f.corner_t - dt * 2.0)
	if f.corner_t >= BULL.need and f.bull_cd <= 0:
		f.corner_t = 0.0
		f.bull_cd = BULL.cd
		f.atk = ""; f.extra = null; f.stun = 0.0
		set_st(f, "bull")
		f.face = 1.0 if f.x < (lo + hi) / 2.0 else -1.0
		f.vx = 0.0
		f.sp = {dir=f.face, hit=[], x0=f.x}
		callout(f, Lang.t("sp_bull"), f.ch.acc)
		sfx("roar", f, -2.0)

func _bull_step(f, dt: float) -> void:
	var dir: float = f.sp.dir
	f.face = dir
	if f.t < BULL.prep:
		f.vx = 0.0
		if randf() < dt * 14:   # pawing the deck, snorting steam
			parts.append({x=f.x - dir * 30, y=GY - 4, vx=-dir * (40 + randf() * 60), vy=-60.0, l=.4, t=0.0, c=Color("#a07850"), r=randf() * 6, w=4.0, k="chunk"})
			parts.append({x=f.x + dir * 46, y=GY + f.y - 200, vx=dir * 50, vy=-30.0, l=.6, t=0.0, c=Color(1, 1, 1, .45), cl=6.0, k="cloud"})
		return
	if f.t < BULL.prep + BULL.run:
		f.vx = dir * BULL.v
		if randf() < dt * 20: puff(f.x - dir * 30, 1)
		for v in foes_of(f.i):
			if v in f.sp.hit or v.hidden or v.st in ["ko", "rise"] or v.hp <= 0: continue
			if absf(v.x - (f.x + dir * 40)) < 52 and v.y > -70:
				f.sp.hit.append(v)
				_deal(f, v, BULL.dm * f.ch.dm, dir, .7, 560, -340)
				v.slide_t = .6
				shake = max(shake, 14.0)
				sfx("thud", v); sfx("clang", v, -6.0)
				sparks(v.x, GY + v.y - 150, Color("#fff2b0"), 16, dir)
		var lo: float = Sea.DECK_L + 30 if map == "ship" else 60.0
		var hi: float = Sea.DECK_R - 30 if map == "ship" else 900.0
		if (dir > 0 and f.x >= hi) or (dir < 0 and f.x <= lo):
			f.x = clampf(f.x, lo, hi)
			f.t = BULL.prep + BULL.run
		return
	f.vx = f.vx * exp(-10.0 * dt)
	if f.t > BULL.prep + BULL.run + .35:
		set_st(f, "idle")

## Keeps the two bodies apart, each on the side it is on now. The middle point is kept off the walls, so when one
## fighter is pinned the other takes the whole push and can never squeeze past it.
func _separate(a, b) -> void:
	var dx: float = b.x - a.x
	var hw: float = 23.0 * (_size(a) + _size(b)) / 2.0   # half the gap: bosses are drawn bigger
	if absf(dx) >= hw * 2.0 or absf(a.y - b.y) >= 70:
		return
	if a.st == "ko" or b.st == "ko" or b.st == "flee" or b.st == "float" or fin != null or b.hidden or grab != null or a.overboard or b.overboard:
		return
	if Specials.water_body(a) < .5 or Specials.water_body(b) < .5:
		return   # water flows round (and under) a body
	var lo: float = Sea.DECK_L + 14 if map == "ship" else 50.0
	var hi: float = Sea.DECK_R - 14 if map == "ship" else 910.0
	var s: float = signf(dx) if absf(dx) > .01 else (1.0 if a.x < (lo + hi) / 2 else -1.0)
	var mid: float = clampf((a.x + b.x) / 2, lo + hw, hi - hw)
	a.x = mid - s * hw
	b.x = mid + s * hw

# ======================= coconuts falling from the palms =======================
const COCO_DROP := .4    # shakes loose in the crown
const COCO_LAND := .85   # hits the sand under the palm
const COCO_HOP := 1.15   # one bounce
const COCO_T := 1.95     # rolls over to its spot

func _coco_palm(p):
	var best = null
	for q in props:
		if q.type == "palm" and (best == null or absf(q.x - p.x) < absf(best.x - p.x)): best = q
	return best

func _coco_step(p, dt: float) -> void:
	var t0: float = p.ft
	p.ft += dt
	var palm = _coco_palm(p)
	if t0 < COCO_DROP and p.ft >= COCO_DROP:
		if palm != null: palm.wob = max(palm.wob, .8)
		sfx("whoosh", Vector2(p.x, GY - 160), -14.0)
	if t0 < COCO_LAND and p.ft >= COCO_LAND:
		var lp: Vector3 = coco_pos(p, now)
		puff(lp.x, 4)
		sfx("thud", Vector2(lp.x, GY), -6.0)
		shake = max(shake, 2.5)
	if t0 < COCO_HOP and p.ft >= COCO_HOP:
		puff(coco_pos(p, now).x, 2)

## Where a coconut is while it drops: (x, y, rotation). Hangs in the crown, falls, bounces once, rolls to its spot.
func coco_pos(p, tnow: float) -> Vector3:
	var palm = _coco_palm(p)
	var rest := Vector3(p.x, GY - 14, 0.0)
	var t: float = p.get("ft", COCO_T)
	if palm == null or t >= COCO_T:
		return rest
	var dir: float = 1.0 if palm.x < 480 else -1.0          # the way the trunk leans (as drawn)
	var side: float = 1.0 if p.x >= palm.x else -1.0
	var sw: float = sin(tnow * .9 + palm.x) * .05
	var crown := Vector2(sin(2.8) * 14.0 * dir + side * 9.0, -162.0).rotated(sw)
	var s := Vector2(palm.x, GY) + crown
	var land := Vector2(palm.x + side * 42.0, GY - 14.0)
	var hop_x: float = land.x + side * 34.0
	if t < COCO_DROP:
		var shk: float = maxf(0.0, t) / COCO_DROP
		return Vector3(s.x + sin(tnow * 40.0) * 2.0 * shk, s.y, sin(tnow * 30.0) * .3 * shk)
	if t < COCO_LAND:
		var k: float = (t - COCO_DROP) / (COCO_LAND - COCO_DROP)
		return Vector3(lerpf(s.x, land.x, k), lerpf(s.y, land.y, k * k), k * 4.0 * side)
	if t < COCO_HOP:
		var k2: float = (t - COCO_LAND) / (COCO_HOP - COCO_LAND)
		return Vector3(lerpf(land.x, hop_x, k2), land.y - sin(k2 * PI) * 28.0, 4.0 * side + k2 * 2.0 * side)
	var k3: float = (t - COCO_HOP) / (COCO_T - COCO_HOP)
	k3 = 1.0 - pow(1.0 - k3, 2.0)
	var rx: float = lerpf(hop_x, p.x, k3)
	return Vector3(rx, GY - 14, 6.0 * side + (rx - hop_x) / 13.0)

## A thrown coconut cracks on the head: two shell halves fly off, milk runs down the head, the hit snaps the head
## back and throws the hips forward.
func _coco_hit(v, pr: Dictionary) -> void:
	var dir: float = 1.0 if pr.vx >= 0 else -1.0
	for k in 2:
		var s: float = -1.0 if k == 0 else 1.0
		parts.append({x=pr.x, y=pr.y, vx=-dir * 60.0 + s * 150.0, vy=-320.0 - randf() * 120.0, l=1.6, t=0.0, c=Color("#6a4424"), r=randf() * 6.0, sp=s * (8.0 + randf() * 4.0), half=k, k="coco"})
	for k in 10:
		parts.append({x=pr.x + (randf() - .5) * 12, y=pr.y, vx=(randf() - .5) * 220, vy=-160 - randf() * 160, l=.6, t=0.0, c=Color(1, 1, .96, .9), k="spark"})
	sfx("snap", v)
	v.milk_t = MILK_T
	if v.st == "hurt" and not v.boss:
		v.hurt_v = "coco"
		v.vx = dir * 300.0
		v.vy = -170.0
		v.stun = max(v.stun, .5)

const MILK_T := 3.5

## The blow decides the fall: each named combo has its own, and so do an uppercut, a high kick, a sweep, a club
## and three kicks in a row. -1: any other blow, then the fall is picked at random.
const FALL_BY := {"launch": 5, "ram": 7, "whirl": 8, "hammer": 9}
const TUMBLE_BY := {"launch": "flip", "ram": "skid", "whirl": "twirl", "hammer": "slam"}
func fall_by_blow(f) -> int:
	if f.boss or f.atk == "": return -1
	if FALL_BY.has(f.cmb): return FALL_BY[f.cmb]
	if f.atk == "k":
		if f.combo == 2: return 7                 # three kicks: sent sliding
		if f.combo == 0 and f.av == 1: return 6   # low sweep: the legs go first
		if f.combo == 0 and f.av == 2: return 8   # high kick: spun round
	if f.atk == "p" and f.av == 2 and f.gl == null: return 5   # uppercut: over backwards
	if f.atk == "w" and f.wp != null and f.wp.type == "club": return 9
	return -1

## Which part a blow lands on: the lower it is aimed, the lower it hurts.
static func part_hit(f) -> String:
	if f.atk == "k": return ["body", "leg", "head"][f.av % 3] if f.cmb == "" else "body"
	if f.atk == "p": return ["head", "arm", "body"][f.av % 3] if f.cmb == "" else "head"
	return "arm" if f.atk == "w" else "body"

## A different fall each time: on the back, face down, spinning, knees first or bouncing.
## Knees first needs the ground under the feet, so a fighter thrown through the air never gets it.
func _pick_fall(o, thrown: bool, by := -1) -> void:
	var styles = [0, 1, 2, 4] if (thrown or o.y < -5) else [0, 1, 2, 3, 4, 10]
	var s: int = by if by >= 0 else styles[randi() % styles.size()]
	if by < 0 and s == last_fall:   # never the same fall twice in a row
		s = styles[(styles.find(s) + 1 + randi() % (styles.size() - 1)) % styles.size()]
	last_fall = s
	o.ko_style = s
	o.spin_t = 0.0
	o.spin_a = 0.0
	if s == 4: o.koV = 3.4   # hits the ground hard enough to bounce twice

func knock_out(f, o) -> void:
	if Deimas.guard(self, o):
		return   # Deimas's form broke: he is back in his own body, not knocked out
	if o.st == "ko" or o.st == "flee":
		return
	if o.i == 0 or f.i == 0: Haptics.play("ko")
	if o.st in DEATH_STATES:
		return
	if o.boss:
		start_boss_death(o, f)
		return
	o.hp = 0.0
	o.atk = ""
	o.leak = 0.0
	f.extra = null
	set_st(o, "ko")
	o.koA = 0.0; o.koV = 2.5; o.ko_land = false
	var by: int = fall_by_blow(f) if f.y > -60 else -1
	_pick_fall(o, f.i == 0, by)
	slow = .9; shake = 14
	sfx("ko", o)
	do_blur(o.x, GY - 100, 1.4)
	if by >= 0:
		# the blow has its own fall: no throw
		o.face = -f.face
		match by:
			5: o.vx = f.face * 190; o.vy = -690
			6: o.vx = f.face * 60; o.vy = -230; o.koV = 5.5
			7: o.vx = f.face * 640; o.vy = -190; o.koV = 7.0; o.slide_t = 1.1
			8: o.vx = f.face * 360; o.vy = -560
			9:
				o.vx = f.face * 40; o.vy = 0.0; o.koV = 6.0
				shake = 18; puff(o.x, 16)
	elif f.i == 0:
		# finisher: the player's fighter throws the enemy over itself
		var tx: float = clampf(f.x - f.face * 150, 215, 745)
		var ft = 2.0 * 760.0 / 1900.0
		var away: float = sign(tx - f.x) if tx != f.x else -f.face
		o.vy = -760
		o.vx = (tx - o.x) / ft
		o.throw_t = ft
		o.face = -away
		o.koV = 3.5
		pop(f.x, GY - 230, Lang.t("throw"), Color("#ffcf6b"))
	else:
		o.vx = f.face * 340
		o.vy = -420
		o.face = -f.face
		if f.boss: o.slide_t = 1.0   # a boss's knockout sends the body skidding
		if o.ko_style == 3 or o.ko_style == 10:   # knees buckle, or it sits down: the blow does not lift it, it sinks where it stands
			o.vx = f.face * 70
			o.vy = 0.0

func upd(f, o, I: Dictionary, dt: float) -> void:
	if f.overboard:
		return   # sea.gd moves a fighter that fell over the side
	Deimas.guard(self, f)   # a form at zero breaks before anything counts it as a knockout
	# safety net: whatever took the last hit point, a fighter at zero is down and takes no more input
	if f.hp <= 0 and ph == "fight" and cut == null and grab == null and fin == null and not (f.st in ["ko", "flee", "rise"]) and not (f.st in DEATH_STATES):
		knock_out(o, f)
	if f.st == "ko" or f.st in DEATH_STATES:
		I = _empty_input()
	if f.roots_t > 0:
		_rooted(f, I, dt)
		I = _empty_input()
	if f.brk_cd > 0: f.brk_cd -= dt
	Specials.status_step(self, f, dt)
	f.t += dt; f.anim += dt; f.flash -= dt
	if ph == "fight": f.boots = max(0.0, f.boots - dt)
	if f.land_t > 0: f.land_t -= dt
	if f.shield_t > 0: f.shield_t -= dt
	if f.leap_cd > 0: f.leap_cd -= dt
	if f.slow_t > 0: f.slow_t -= dt
	if f.yolk_t > 0: f.yolk_t -= dt
	if f.armor_t > 0: f.armor_t -= dt
	f.sp_cd -= dt
	if f.ch.get("berserk", false) and not f.rage_said and f.hp < f.hpmax * .5 and f.hp > 0:
		f.rage_said = true
		callout(f, Lang.t("berserk"), Color("#ff5a3a"))
		sfx("roar", f, -4.0)
		sparks(f.x, GY + f.y - 120, Color("#ff5a3a"), 24, 1.0, 6.3)
	if f.ch.get("zap", false) and f.y < -30 and randf() < dt * 30:
		parts.append({x=f.x + (randf() - .5) * 30, y=GY + f.y - 40, vx=(randf() - .5) * 80, vy=60.0, l=.3, t=0.0, c=Color("#bff4ff"), k="spark"})
	if f.boss:
		f.sp2_cd -= dt
		if f.bkey == "chameleon":
			f.form_t -= dt
			_chameleon_look(f, dt)
	if f.gl != null and f.st != "ko" and ph == "fight":
		f.gl.t -= dt
		if f.gl.t <= 0:
			pop(f.x, GY + f.y - 195, Lang.t("gloves_over"), Color("#ff8fa3"))
			remove_cur(f)
	if f.rain and f.rain_seen:
		f.rain_t -= dt
		if f.rain_t <= 0:
			# the rainbow coolant has run dry: the leak stops and the fluid is normal again
			f.rain = false
			f.leak = 0.0
			callout(f, Lang.t("c_rainbow_end"), Color("#c9e8ff"))
	if f.leak > 0 and f.st != "ko":
		f.leak -= dt
		f.hp = max(1.0, f.hp - .8 * dt)
		if randf() < dt * 16:
			parts.append({x=f.x + (randf() - .5) * 24, y=GY + f.y - 95 - randf() * 20, vx=(randf() - .5) * 30, vy=-20.0, l=2.0, t=0.0, c=(Color.from_hsv(randf(), .7, 1.0) if f.rain else fluid_c(f)), k="liq", rain=f.rain})
	if I.get("q", false) and _can_swap(f):
		if not try_pickup(f):
			switch_item(f)
	f.chain_t += dt
	if f.throw_t > 0: f.throw_t -= dt
	if f.thr_pop > 0: f.thr_pop -= dt
	if f.milk_t > 0: f.milk_t -= dt
	if f.tur_cd > 0: f.tur_cd -= dt
	if f.heal > 0:
		# medicine: the HP bar climbs smoothly instead of jumping
		var hd: float = min(f.heal, D.MEDKIT.hp / D.MEDKIT.t * dt)
		f.heal -= hd
		if f.hp > 0 and f.st != "ko":
			f.hp = min(f.hpmax, f.hp + hd)
			f.lag = max(f.lag, f.hp)
			if randf() < dt * 12:
				parts.append({x=f.x + (randf() - .5) * 46, y=GY + f.y - 30 - randf() * 150, vx=0.0, vy=-70.0, l=.7, t=0.0, c=Color(.45, 1, .55, .85), k="plus"})
		else:
			f.heal = 0.0
	if f.ch.get("regen", false):
		# Panda: left alone for three seconds, it gets its breath back (up to three quarters of its HP)
		if f.hp < f.regen_hp - .01 or f.st == "hurt" or f.st == "ko":
			f.regen_t = 0.0
		else:
			f.regen_t += dt
		if f.regen_t > 3.0 and f.hp > 0 and f.hp < f.hpmax * .75 and ph == "fight":
			f.hp = min(f.hpmax * .75, f.hp + 2.5 * dt)
			if randf() < dt * 5:
				parts.append({x=f.x + (randf() - .5) * 40, y=GY + f.y - 60 - randf() * 120, vx=0.0, vy=-50.0, l=.8, t=0.0, c=Color(.5, 1, .5, .8), k="spark"})
		f.regen_hp = f.hp
	if ph == "fight" and f.grab_cd > 0: f.grab_cd -= dt
	if f.bkey == "captain" and ph == "fight": _captain_corner(f, o, dt)
	if f.st == "grab" or f.st == "grabbed": f.vx = 0.0
	if f.extra != null:
		var e: Dictionary = f.extra
		e.t -= dt
		if e.t <= 0:
			var eo = e.o
			if eo.st == "hurt":
				eo.hp -= e.dm
				eo.flash = .08
				eo.stun = max(eo.stun, .3)
				pop(eo.x + (randf() - .5) * 30, GY + eo.y - 185, "-" + str(int(round(e.dm))), Color("#ff5a3a"))
				sparks(eo.x - f.face * 20, GY + eo.y - 105, D.BOOT, 8, -f.face)
				sfx("p", f); shake = 4
				if not eo.ch.org: leak_splash(eo, f.face, 4)
				if eo.hp <= 0: knock_out(f, eo)
			e.n -= 1
			e.t = .08
			if e.n <= 0 or eo.st != "hurt":
				f.extra = null
	if not f.ch.org and f.hp < f.hpmax * .35 and f.st != "ko" and randf() < dt * 2.5:
		sparks(f.x - f.face * 8, GY + f.y - 128, Color("#ffe27a"), 4, 1.0 if randf() < .5 else -1.0, 3)
	if f.steam:
		f.steam = false
		parts.append({x=f.hand_pos.x, y=GY + f.y - 210, vx=-f.face * 20, vy=-40.0, l=.8, t=0.0, c=Color(1, 1, 1, .33), cl=5.0, k="cloud"})
	# breaker: escape a combo with Block, costs half the special bar
	if f.st == "hurt" and I.get("bs", false) and f.chain >= 2 and f.en >= 50 and o.st != "ko":
		f.en -= 50; f.chain = 0
		f.face = 1.0 if o.x > f.x else -1.0
		set_st(f, "parry")
		o.atk = ""; o.extra = null
		set_st(o, "hurt")
		o.hurt_v = "high"; o.stun = .5; o.vx = f.face * 380; o.vy = -200
		sparks((f.x + o.x) / 2, GY - 110, Color.WHITE, 30, f.face, 6.3)
		sfx("parry", f); white = .3
		callout(f, Lang.t("c_breaker"), Color.WHITE)
	var gr: bool = f.y >= 0
	var spd: float = (1.6 if f.boots > 0 else 1.0) * f.ch.spd * (.45 if f.slow_t > 0 else 1.0)
	if f.st == "ko":
		var buckle: bool = (f.ko_style == 3 or f.ko_style == 10) and not f.ko_land and f.t < (.45 if f.ko_style == 3 else .95) and f.y >= 0
		if buckle:
			# knees first: stays upright a moment while the legs give way
			f.koV = 0.0
			f.vx *= exp(-10 * dt)
		else:
			if (f.ko_style == 3 or f.ko_style == 10) and f.koV == 0.0 and not f.ko_land: f.koV = 1.2
			f.koV += (3.0 if f.y < 0 else (9.0 if f.ko_style == 3 else 16.0)) * dt
		if f.ko_style == 2 and not f.ko_land:
			# a real cartwheel: one full turn of the whole body, then it goes down (no more mirror flicker)
			if f.t < KO_SPIN:
				f.koV = 0.0
				var k: float = f.t / KO_SPIN
				f.spin_a = TAU * (1.0 - pow(1.0 - k, 2.0))
			else:
				f.spin_a = 0.0
		if KO_TURN.has(f.ko_style) and not f.ko_land:
			# turns in the air (5: one backflip, 8: two turns of a corkscrew), then comes down on the back
			var kt: Array = KO_TURN[f.ko_style]
			var tk: float = clampf(f.t / float(kt[0]), 0.0, 1.0)
			f.spin_a = float(kt[1]) * TAU * (1.0 - pow(1.0 - tk, 1.6))
			if tk < 1.0: f.koV = 0.0
			else: f.spin_a = 0.0
		f.koA += f.koV * dt
		if f.koA >= 1.5:
			f.koA = 1.5
			if f.koV > 1.2:
				f.koV = -f.koV * (.6 if f.ko_style == 4 else .32)
				if not f.ko_land:
					f.ko_land = true
					f.t = 0.0
				puff(f.x - f.face * 60, 10)
				sfx("thud", f)
				shake = max(shake, 8.0)
			else:
				f.koV = 0.0
	elif f.st == "leap":
		_leap_step(f, o, dt)
	elif f.st in BOSS_STATES or f.st in DEATH_STATES:
		_boss_state(f, o, dt)
	elif f.st == "leave":
		f.face = f.flee_dir
		match f.leave_v:
			0:   # slow swagger, waving over the shoulder
				f.vx = f.flee_dir * 150.0 if f.t > .5 else 0.0
				if f.t < .5: f.face = -f.flee_dir
			1:   # runs off and leaps out of the arena
				f.vx = f.flee_dir * (300.0 + min(1.0, f.t) * 260.0)
				if f.t > .55 and not f.flee_jump and f.y >= 0:
					f.flee_jump = true
					f.vy = -760.0
					sfx("whoosh", f)
					puff(f.x, 6)
			2:   # strolls away, hands behind the head
				f.vx = f.flee_dir * 190.0
			3:   # ship: sprints to the side, leaps over the rail and parachutes away over the sea
				var edge: float = (Sea.DECK_R - 40.0) if f.flee_dir > 0 else (Sea.DECK_L + 40.0)
				if not f.flee_jump:
					f.vx = f.flee_dir * (240.0 + min(1.0, f.t) * 120.0)
					if (f.x - edge) * f.flee_dir >= 0 and f.y >= 0:
						f.flee_jump = true
						f.vy = -720.0
						sfx("whoosh", f)
						puff(f.x, 8)
				else:
					f.vx = f.flee_dir * 135.0 + sin(f.t * 2.4) * 30.0
					if f.vy > 40.0 or f.chute > 0:
						if f.chute == 0.0:
							sfx("whoosh", f, 3.0)
							callout(f, Lang.t("chute"), f.ch.acc)
						f.chute = min(1.0, f.chute + dt * 2.5)
						f.vy = lerpf(f.vy, -25.0 if f.chute >= 1.0 else 40.0, 1.0 - exp(-4.0 * dt))   # the sea wind lifts it away
		if f.y >= 0 and absf(f.vx) > 0 and randf() < dt * 6:
			puff(f.x - f.flee_dir * 20, 1)
		if f.x < -140 or f.x > W + 140:
			f.flee_done = true
	elif f.st == "fin" or f.st == "fin_d":
		if f.y >= 0: f.vx *= exp(-5 * dt)
	elif f.st == "pick":
		f.vx = 0.0
		if f.t > .22: set_st(f, "idle")
	elif f.st == "spec":
		if I.get("sp", false): Specials.water_again(f)
		Specials.step(self, f, o, dt)
	elif f.st == "clash":
		f.vx = 0.0
	elif f.st == "rise":
		# revive: the body turns upright in a pillar of light
		f.vx = 0.0
		f.koA = lerpf(f.koA, 0.0, 1.0 - exp(-6.0 * dt))
		if randf() < dt * 50:
			parts.append({x=f.x + (randf() - .5) * 70, y=GY - randf() * 40, vx=(randf() - .5) * 20, vy=-160 - randf() * 160, l=1.0, t=0.0, c=Color(1, .9, .45), k="spark"})
		if f.t >= 1.1:
			f.koA = 0.0
			set_st(f, "idle")
	elif f.st == "float":
		# lifted by the quake: rises, sways and drifts out of the arena
		var k = min(1.0, f.t / 1.2)
		f.vx = f.flee_dir * (20.0 + f.t * f.t * 55.0)
		f.vy = -80.0 * k + sin(f.t * 3.0) * 45.0
		if randf() < dt * 40:
			parts.append({x=f.x + (randf() - .5) * 60, y=GY + f.y - 40 - randf() * 150, vx=(randf() - .5) * 40, vy=-40 - randf() * 40, l=.8, t=0.0, c=Color(1, .35 + randf() * .3, .1), k="spark"})
	elif f.st == "flee":
		if f.t < .8:
			f.vx = 0.0
			if randf() < dt * 30:
				parts.append({x=f.x + (randf() - .5) * 40, y=GY + f.y - 170 - randf() * 60, vx=(randf() - .5) * 40, vy=-60.0, l=.9, t=0.0, c=Color(.2, .15, .15, .6), cl=8.0, k="cloud"})
		else:
			f.face = f.flee_dir
			f.vx = f.flee_dir * 780.0
			if not f.flee_jump:
				f.flee_jump = true
				f.vy = -520.0
				sfx("laugh", f)
			if randf() < dt * 40:
				parts.append({x=f.x - f.flee_dir * 30, y=GY - 8, vx=-f.flee_dir * 60, vy=-30.0, l=.7, t=0.0, c=Color(1, .5, .12, .7), cl=6.0, k="cloud"})
		if f.x < -180 or f.x > W + 180:
			f.flee_done = true
	elif f.st == "hurt":
		if f.t > f.stun and gr: set_st(f, "idle")
	elif f.st == "grab":
		f.vx = 0.0; f.vy = 0.0; f.y = 0.0
	elif f.st == "grabbed":
		f.vx = 0.0; f.vy = 0.0   # the height is set by grab_step (a big grabber lifts the victim)
	elif f.st == "ult":
		f.vx = 0.0
	elif f.st == "win":
		if f.y >= 0: f.vx = 0.0
		# never stand on a fallen body: step back first, facing it, then celebrate
		# a body on the ground stretches from the feet to the head: measure to the nearest point of it
		var head_x: float = o.x - o.face * o.ko_dir() * 150.0 * clampf(o.koA / 1.4, 0, 1)
		var bmin: float = min(o.x, head_x)
		var bmax: float = max(o.x, head_x)
		var gap: float = 0.0 if (f.x > bmin and f.x < bmax) else min(absf(f.x - bmin), absf(f.x - bmax))
		if o.st == "ko" and gap < 140 and f.y >= 0 and not f.sp.get("backed", false):
			var away = -1.0 if (bmin + bmax) / 2 > f.x else 1.0
			var room = (f.x > 70.0) if away < 0 else (f.x < 890.0)
			if room:
				f.vx = away * 230.0
				f.face = -away
				f.t = 0.0
				if randf() < dt * 6: puff(f.x, 1)
			else:
				# stuck between the wall and the body: hop over it to the open side
				f.vy = -720.0
				f.vx = -away * 330.0
				f.t = 0.0
				sfx("whoosh", f, -8.0)
		elif o.st == "ko" and gap >= 140 and o.koA > 1.2:
			f.sp["backed"] = true
		if (f.win_v == 1 or f.win_v == 4) and f.y >= 0 and f.t > .3:
			f.hop_t -= dt
			if f.hop_t <= 0:
				f.hop_t = .55 if f.win_v == 1 else .9
				f.vy = -300.0 if f.win_v == 1 else -170.0
		if f.t > .3 and o.x != f.x: f.face = 1.0 if o.x > f.x else -1.0
	elif f.st == "parry":
		f.vx = 0.0
		if f.t > .35: set_st(f, "idle")
	elif f.atk != "" and I.get("fin", false) and gr and f.combo == 0 and f.atk in ["p", "k", "w"] and can_finish(f, o):
		# Punch pressed a hair before Block (the usual way on a touch screen): the jab turns into the finisher
		start_finish(f, o)
	elif f.atk != "":
		var A: Dictionary = f.A
		if f.cmb == "whirl":
			f.face = -f.cmb_face if (f.t > A.a0 * .25 and f.t < A.a0 * .85) else f.cmb_face
		if f.atk == "s" and f.t > A.a0 and f.t < A.a1:
			f.vx = f.face * 560
		elif f.cmb == "ram" and f.t > A.a0 * .5 and f.t < A.a1:
			f.vx = f.face * 620
			if randf() < dt * 40: puff(f.x - f.face * 30, 3)
		elif gr:
			f.vx *= exp(-14 * dt)
		# enemy combo: one pulse per strike, on the frame the blow lands, so the rhythm matches the screen
		if f.i != 0 and f.combo >= 1 and not f.beat_done and f.t >= A.a0:
			f.beat_done = true
			Haptics.play("foe_beat_named" if f.cmb != "" else ("foe_beat2" if f.combo >= 2 else "foe_beat1"))
		if not f.hit_done and f.t >= A.a0 and f.t <= A.a1:
			do_hit(f, o)
		if f.atk == "t" and not f.released and f.t >= A.a0:
			release_throw(f, o)
		if f.atk == "d" and not f.released and f.t >= A.a0:
			f.released = true
			if f.ch.get("golems", false): _summon_golems(f)
			else: _deploy_turret(f)
		if (f.atk == "p" or f.atk == "k") and f.t > A.a0:
			if I.get("pp", false): f.buf = "p"
			if I.get("kp", false): f.buf = "k"
		if f.t >= A.d:
			if f.buf != "" and f.combo < 2 and f.hit_done and not (f.buf == "p" and f.wp != null):
				start_atk(f, f.buf, f.combo + 1)
			else:
				f.atk = ""
				set_st(f, "idle")
	else:
		var want = 1.0 if o.x > f.x else -1.0
		# Frost turns slowly while its ice armour is up: that is the moment to get behind it
		if f.armor_t > 0 and want != f.face:
			f.slow_turn += dt
			if f.slow_turn > .7:
				f.face = want
				f.slow_turn = 0.0
		else:
			f.slow_turn = 0.0
			f.face = want
		if I.get("fin", false) and gr and can_finish(f, o):
			start_finish(f, o)
		elif I.get("gb", false) and gr and f.grab_cd <= 0 and grab == null and cut == null and fin == null and ph == "fight" and o.y >= 0 and not (o.st in ["ko", "ult", "grabbed", "fin_d"]) and not o.hidden and absf(o.x - f.x) < 92:
			if f.ch.get("vine", false): _vine_root(f, o)
			elif f.ch.get("aqua", false): Specials.aqua_bind(self, f, o)
			else: start_grab(f, o)
		elif I.get("ul", false) and f.ul >= 100 and gr and ph == "fight" and cut == null and not ult_used and o.st != "ko":
			start_ult(f, o)
		elif I.get("b", false) and gr:
			if f.st != "block": set_st(f, "block")
			f.vx = 0.0
		else:
			var mv: float = (1.0 if I.get("r", false) else 0.0) - (1.0 if I.get("l", false) else 0.0)
			if gr:
				var target_v: float = mv * (240.0 if mv == f.face else 190.0) * spd
				var braking: bool = mv == 0 or f.vx * target_v < 0
				f.vx = move_toward(f.vx, target_v, (5800.0 if braking else 3900.0) * dt * spd)
				var ns = "walk" if mv != 0 or absf(f.vx) > 10 else "idle"
				if f.st != ns: set_st(f, ns)
				if I.get("up", false):
					f.vx = target_v # directional jump even when tapped from rest
					f.vy = -660 * (1.12 if f.boots > 0 else 1.0) * f.ch.jmp
				f.air_j = false
			elif I.get("up", false) and f.ch.get("djump", false) and not f.air_j and f.y < -20:
				# Raven: a second flap in the air
				f.air_j = true
				f.vy = -600 * f.ch.jmp
				if mv != 0: f.vx = mv * 230.0 * spd
				sfx("whoosh", f, -6.0)
				for k2 in 6:
					parts.append({x=f.x + (randf() - .5) * 40, y=GY + f.y - 60, vx=(randf() - .5) * 160, vy=80 + randf() * 80, l=.6, t=0.0, c=f.ch.mainD, r=randf() * 6, w=6.0, k="chunk"})
			if I.get("sp", false) and f.ch.get("turret", false) and f.tur_cd <= 0 and not has_turret(f) and gr:
				start_deploy(f)
			elif I.get("sp", false) and f.ch.get("golems", false) and f.en >= D.GOLEM.cost and not has_golems(f) and gr:
				f.en = 0.0
				start_deploy(f)
			elif I.get("sp", false) and f.en >= 100 and gr and Specials.start(self, f, o):
				pass   # the fighter's own Special
			elif I.get("sp", false) and f.en >= 100:
				f.en = 0.0
				start_atk(f, "s")
			elif I.get("kp", false):
				start_atk(f, "k")
			elif I.get("pp", false):
				if f.thr != null: start_throw(f)
				elif f.wp != null: start_atk(f, "w")
				else: start_atk(f, "p", 0)
	if f.st != "float" and not (f.st == "vanish" and f.hidden) and f.chute <= 0 and not (f.st == "spec" and f.spk == "dive" and f.spx.get("down", false)):
		f.vy += 1900 * dt
	f.y += f.vy * dt
	if f.y >= 0 and not (f.st == "plunge" and f.sp.get("over", false)):
		if f.vy > 350 and f.st != "ko":
			f.land_t = .16
		if f.boss and f.vy > 1000:
			shake = 16
			puff(f.x, 14)
			sfx("thud", f)
			sfx("roar", f)
		f.y = 0.0; f.vy = 0.0
	f.x += f.vx * dt
	if f.slide_t > 0:
		f.slide_t -= dt
	if (f.st == "hurt" or f.st == "ko") and not (f.throw_t > 0):
		if f.slide_t > 0 and f.y >= 0:
			# skidding after a boss throw: the body slides on and slows down smoothly, kicking up a trail of dust
			f.vx *= exp(-1.8 * dt)
			if absf(f.vx) > 60 and randf() < dt * 30:
				parts.append({x=f.x - signf(f.vx) * 20, y=GY - 4, vx=-f.vx * .15, vy=-30.0 - randf() * 30, l=.5, t=0.0, c=Color(.9, .85, .75, .4), cl=5.0, k="cloud"})
		else:
			f.vx *= exp(-(1.0 if f.y < 0 else 7.0) * dt)
	if f.st != "flee" and f.st != "float" and f.st != "eject" and f.st != "leave" and f.st != "plunge" and f.st != "sink" and f.st != "enter" and not (f.st == "fin_d" and f.y < -40):
		if map == "ship" and not (f.st in ["hurt", "ko"]):
			f.x = clampf(f.x, Sea.DECK_L + 14, Sea.DECK_R - 14)   # only a hit or a slip can send you over the side
		else:
			f.x = clampf(f.x, 50, 910)
	_hazard_check(f, o)
	if f.st == "ko":
		# Make room progressively as the body tips over. A fixed bound used
		# to snap the feet 165 pixels away from the wall in a single frame.
		var inset := 50.0 + 165.0 * sin(clampf(f.koA, 0, PI / 2))
		f.x = maxf(f.x, inset) if f.face * f.ko_dir() > 0 else minf(f.x, W - inset)
	if f.advance_stride(dt) and f.st == "walk":
		sfx("step_boss" if f.boss else "step", f, -4.0)
	var tg: Dictionary = f.target(grab != null and grab.ph == "crush")
	var rate_pose := 65.0 if f.atk != "" else (16.0 if f.st == "ko" else 31.0)
	var k := 1.0 - exp(-dt * rate_pose)
	for key in D.POSE_KEYS:
		f.pose[key] += (tg[key] - f.pose[key]) * k
	f.lag = lerpf(f.lag, maxf(0.0, f.hp), 1.0 - exp(-dt * (4.5 if f.flash <= 0 else .6)))
	var moving: bool = f.atk != "" or (f.st == "ko" and not f.ko_land) or (f.boots > 0 and f.st == "walk") or f.st == "flee" or f.st == "float" or f.st == "leap" or f.st == "rise" or (f.boss and f.st == "walk")
	if moving:
		f.trail.append({x=f.x, y=f.y, face=f.face, koA=f.koA, pose=f.pose.duplicate()})
		if f.trail.size() > 4: f.trail.pop_front()
	elif f.trail.size() > 0:
		f.trail.pop_front()

# ======================= grab =======================
func start_grab(f, o) -> void:
	Haptics.play("grab")
	f.grab_cd = 14.0
	f.atk = ""
	set_st(f, "grab")
	f.vx = 0.0
	o.atk = ""; o.extra = null
	set_st(o, "grabbed")
	o.vx = 0.0; o.vy = 0.0
	f.face = 1.0 if o.x > f.x else -1.0
	o.face = -f.face
	# the grabber steps in over the first moment instead of jumping to the victim
	grab = {a=f, d=o, t=0.0, ph="seize", hit=false, ax0=f.x}
	f.grab_k = 0.0; o.grab_k = 0.0
	sfx("blk", o)
	callout(f, Lang.t("c_grab"), Color("#ff9b8f"))
	if _human_ctrl(o):
		pop(o.x, GY + o.y - 250, Lang.t("grab_push"), Color("#9fe8ff"))

## Bots may shove their way out of a grab (tests that script a grab switch it off).
var bot_grab_escape := true

func grab_step(dt: float, push := false) -> void:
	var g: Dictionary = grab
	var a = g.a
	var d = g.d
	g.t += dt
	g.tt = g.get("tt", 0.0) + dt
	if _grab_escapable(g):
		if not _human_ctrl(d) and not g.has("bot_push") and bot_grab_escape and not ai.get("passive", false):
			# a bot victim decides once, after its reaction time, whether it pushes free
			if g.tt >= DIFF[diff].iv * .8 + .12:
				g.bot_push = randf() < DIFF[diff].blk * .6
				push = g.bot_push
		if push:
			grab_escape(g)
			return
	a.face = 1.0 if d.x > a.x else -1.0
	d.face = -a.face
	var gx: float = clampf(d.x - a.face * _grab_gap(a, d), 50, 910)
	a.x = lerpf(g.ax0, gx, smoothstep(0.0, .18, g.t)) if g.ph == "seize" else gx
	# the free fist: winds up through the squeeze, lands at the big hit, then eases back
	if g.ph == "crush":
		var gk: float = 0.0
		if g.t < .4: gk = -smoothstep(.05, .4, g.t)
		elif g.t < .5: gk = lerpf(-1.0, 1.0, (g.t - .4) / .1)
		else: gk = maxf(0.0, 1.0 - (g.t - .5) / .3)
		a.grab_k = gk
		d.grab_k = maxf(0.0, gk) if g.hit else 0.0
	# a bigger grabber lifts the victim off its feet by the collar; a smaller one reaches up
	var sa: float = _size(a)
	var sd: float = _size(d)
	a.grab_up = clampf((sd - sa) * 3.0, 0, 1)
	var lift: float = -maxf(0.0, sa - sd) * 140.0 * clampf(g.t / .3 if g.ph == "seize" else 1.0, 0, 1)
	d.y = lift; d.vy = 0.0
	var hx: float = d.x
	var hy = GY + d.y - 118 * sd
	if g.ph == "seize":
		if g.t >= .35:
			g.ph = "crush"; g.t = 0.0
	elif g.ph == "crush":
		shake = max(shake, 4 + sin(g.t * 50) * 3)
		if randf() < dt * 40:
			sparks(hx + (randf() - .5) * 26, hy + (randf() - .5) * 20, Color("#ffd9a0") if d.ch.org else fluid_c(d), 3, 1.0 if randf() < .5 else -1.0, 4)
		if not g.hit and g.t >= .45:
			g.hit = true
			d.skull = true
			var dm: int = max(1, int(round(d.hp * (.2 if d.boss else .5))))
			d.hp = max(1.0, d.hp - dm)
			pop(d.x, GY - 200, "-" + str(dm), Color("#ff5a3a"))
			white = .3; hitstop = .1; shake = 16
			do_blur(hx, hy, 1.4)
			sfx("ko", d); sfx("snap", d)
			chunks(hx, hy, Color("#e8dcc8") if d.ch.org else d.ch.mainD, 8)
			if not d.ch.org:
				d.leak = 4.0
				leak_splash(d, a.face, 16)
			a.en = min(100.0, a.en + 18)
			add_ul(a, 6)
		if g.t >= .95:
			set_st(d, "hurt")
			var aim = _grab_aim(a)
			d.hurt_v = "low"; d.stun = 1.0; d.vx = a.face * 420; d.vy = -260
			a.grab_up = 0.0
			# always thrown forward, never over the shoulder: the two never swap sides (no mirrored turn-around);
			# a hazard ahead gets a harder throw into it
			if aim == a.face:
				d.vx = aim * 620; d.vy = -300
			if a.boss: d.slide_t = 1.0   # thrown by a boss: lands and skids along the ground
			set_st(a, "idle")
			a.grab_k = 0.0; d.grab_k = 0.0
			sfx("thud", d); shake = 10
			puff(d.x, 8)
			grab = null

## The squeeze can be escaped until the big hit lands.
func _grab_escapable(g: Dictionary) -> bool:
	return g.ph == "seize" or (g.ph == "crush" and not g.hit and g.t < .4)

## Who steers this fighter from a device (player 1, or player 2 over the network); everyone else is the bot.
func _human_ctrl(f) -> bool:
	if f == F[0]: return autopilot == null
	if mp_playing: return f == (F[2] if coop else F[1])
	return false

## Block during a grab: the victim shoves the grabber away; the grabber skids back smoothly, nobody is hurt.
func grab_escape(g: Dictionary) -> void:
	var a = g.a
	var d = g.d
	grab = null
	var dir: float = -a.face   # away from the victim
	d.y = 0.0; d.vy = 0.0
	a.grab_k = 0.0; d.grab_k = 0.0; a.grab_up = 0.0
	set_st(d, "parry")
	d.face = -dir
	set_st(a, "hurt")
	a.hurt_v = "high"; a.stun = .5
	a.vx = dir * 520.0; a.vy = 0.0
	a.slide_t = .7
	a.grab_cd = maxf(a.grab_cd, 4.0)
	sparks((a.x + d.x) / 2, GY - 120, Color.WHITE, 18, dir, 4)
	puff(a.x, 5)
	sfx("parry", d); sfx("whoosh", a, -4.0)
	callout(d, Lang.t("c_escape"), Color("#9fe8ff"))
	if d == F[0]: Haptics.play("parry")

# ======================= ultra =======================
func start_ult(f, o) -> void:
	Haptics.play("ult")
	f.ul = 0.0; o.ul = 0.0
	ult_used = true
	f.atk = ""
	set_st(f, "ult")
	f.vx = 0.0
	cut = {a=f, d=o, t=0.0, stage="wind", n=0, t2=0.0, fin=false, ai_dec=-1, ai_par=-1, lock=-1}
	sfx("ult", f)
	if o.i == 0: say("ult_warn", {}, "warn")
	else: say("ult_shout", {}, "ult")

func parry_succeed(c: Dictionary) -> void:
	var a = c.a
	var d = c.d
	set_st(d, "parry")
	d.stun = 0.0
	d.face = -a.face
	sparks((a.x + d.x) / 2, GY - 110, Color("#ffcf6b"), 36, -a.face, 6.3)
	sfx("parry", d)
	white = .25; shake = 12
	do_blur((a.x + d.x) / 2, GY - 110, 1.2)
	a.atk = ""
	set_st(a, "hurt")
	a.stun = 1.1; a.vx = -a.face * 460; a.vy = -300
	say("ult_deflected")
	cut = null

func cut_step(dt: float, pp: bool, bs: bool) -> void:
	var c: Dictionary = cut
	var a = c.a
	var d = c.d
	c.t += dt
	if c.stage == "wind":
		if randf() < .5:
			parts.append({x=a.x + (randf() - .5) * 60, y=GY - randf() * 150, vx=0.0, vy=-120.0, l=.4, t=0.0, c=Color("#ff5a3a"), k="spark"})
		if c.t >= .8:
			a.face = 1.0 if d.x > a.x else -1.0
			a.x = clampf(d.x - a.face * 62, 50, 910)
			if d.st == "block" and d.y >= 0:
				d.face = -a.face
				sparks((a.x + d.x) / 2, GY - 110, Color("#8ffff0"), 34, -a.face, 6.3)
				sfx("blk", d); sfx("k", d)
				shake = 12; white = .2
				set_st(a, "hurt")
				a.stun = 1.0; a.vx = -a.face * 420; a.vy = -320
				d.vx = a.face * 220
				d.hp -= 3
				say("ult_blocked")
				cut = null
				if d.hp <= 0: knock_out(a, d)
			else:
				c.stage = "combo"
				d.atk = ""
				set_st(d, "hurt")
				d.stun = 9.0
				if d.wp == null and human(d): say("ult_parry", {}, "warn")
				else: say("ult_shout", {}, "ult")
				if d.wp != null and human(d):
					pop(d.x, GY - 210, Lang.t("cant_parry"), Color("#ffb09c"))
		return
	c.t2 += dt
	if bs and human(d) and c.n < CHT.size() and absf(c.t2 - CHT[c.n]) < PW:
		break_cut(c)
		return
	if d.wp == null and c.n < CHT.size():
		var hit: float = CHT[c.n]
		var in_win = absf(c.t2 - hit) < PW
		if human(d) and pp and c.lock != c.n:
			if in_win:
				parry_succeed(c)
				return
			c.lock = c.n
			pop(d.x, GY - 200, Lang.t("too_early"), Color("#ffb09c"))
		if not human(d):
			if c.ai_par == -1:
				c.ai_par = randi() % CHT.size() if randf() < DIFF[diff].par else -2
			if c.ai_par == c.n and c.t2 >= hit - .04:
				parry_succeed(c)
				return
	while c.n < CHT.size() and c.t2 >= CHT[c.n] + (0.0 if d.wp != null else PW * .6):
		var kind: String = "k" if c.n % 2 == 1 else ("w" if a.wp != null else "p")
		a.face = 1.0 if d.x > a.x else -1.0
		a.x = clampf(d.x - a.face * 62, 50, 910)
		start_atk(a, kind, 1 if c.n % 4 != 0 else 0)
		a.hit_done = true
		var dm: int = max(1, int(round(d.hp * .3)))
		d.hp = max(1.0, d.hp - dm)
		d.flash = .1; d.vx = a.face * 120; d.t = 0.0
		if not d.ch.org:
			d.leak = 3.0
			leak_splash(d, a.face, 10)
		pop(d.x, GY - 180, "-" + str(dm), Color("#ff8f7a"))
		sparks(d.x - a.face * 20, GY - 100 - randf() * 30, Color("#ffcf6b") if c.n % 2 == 1 else Color("#fff2b0"), 16, -a.face)
		shake = 8; white = .12; hitstop = .05
		do_blur(d.x, GY - 110, 1)
		sfx("k" if kind == "k" else "p", d)
		c.n += 1
	if c.n == CHT.size() and c.t2 >= FIN and not c.fin:
		c.fin = true
		a.face = 1.0 if d.x > a.x else -1.0
		start_atk(a, "s")
		a.hit_done = true
		pop(d.x, GY - 190, "-" + str(int(round(d.hp))), Color("#ff5a3a"))
		sparks(d.x, GY - 110, Color("#ff5a3a"), 40, -a.face, 6.3)
		white = .35
		ult_ko = true
		knock_out(a, d)
		shake = 18
	if c.fin and c.t2 > FIN + .5:
		cut = null

# ======================= bot =======================
func _empty_input() -> Dictionary:
	return {l=false, r=false, up=false, b=false, bs=false, pp=false, kp=false, sp=false, ul=false, q=false, gb=false}

func ai_input(f, o, dt: float) -> Dictionary:
	var Dd: Dictionary = DIFF[min(2, diff + 1)] if f.boss else DIFF[diff]
	brain.tick(dt)
	if brain.use_net:
		# the current tactic tunes the reflexes: pressing attacks more, countering blocks and punishes more
		var tm: Dictionary = Brain.TAC_MOD[brain.tactic()]
		Dd = Dd.duplicate()
		for k in tm: Dd[k] = Dd[k] * tm[k]
		Dd.blk = minf(Dd.blk, .9)
	var I = _empty_input()
	var d: float = absf(o.x - f.x)
	var tw = "r" if o.x > f.x else "l"
	var aw = "l" if tw == "r" else "r"
	if f.st == "flee" or f.st == "ko" or f.st == "leap" or f.st == "rise" or f.st in BOSS_STATES or f.st in DEATH_STATES or f.st == "pick" or f.st == "leave" or f.st == "fin" or f.st == "fin_d" or f.hidden or f.st == "spec" or f.st == "clash":
		return I
	if f.hp <= 0 or o.hp <= 0 or o.overboard or f.overboard: return I
	# Cutscenes own both fighters. No pickups, boss specials or learning mid-ultra.
	if cut != null:
		if cut.d == f and cut.stage == "wind":
			if cut.ai_dec == -1:
				cut.ai_dec = 1 if (not no_block and randf() < Dd.ub) else 0
			I.b = cut.ai_dec == 1 and cut.t > .3
		return I
	_watch_distance(f, o, dt)
	ai.cd -= dt
	ai.counter -= dt
	ai.mode_t -= dt
	_ai_pending(f, o, dt)
	if ai.mode_t <= 0: ai.mode = ""
	if f.st == "hurt":
		ai.mode = ""; ai.mode_t = 0.0; ai.blk = 0.0; ai.mv = "none"
		if f.chain >= 2 and f.en >= 50 and randf() < dt * Dd.agg * 4: I.bs = true
		return I
	if f.st == "parry": return I
	# Choose one follow-up per confirmed contact. Never overwrite it with a fresh plan.
	if f.atk != "":
		# a finisher can start from the first strike of a string, the same way the player starts one
		if f.combo == 0 and f.atk in ["p", "k", "w"] and can_finish(f, o) and randf() < dt * (3.0 if f.bkey == "chameleon" else 1.2):
			I.fin = true
			return I
		if f.combo == 0 and not ai.get("attacking", false):
			ai.repeat = ai.get("repeat", 0) + 1 if ai.get("last", "") == f.atk else 1
			ai.last = f.atk
		ai.attacking = true
		if f.atk in ["p", "k"] and f.buf == "" and f.hit_done and f.t > f.A.a0 and f.combo < 2 and f.wp == null and d < 115:
			if randf() < 1.0 - exp(-dt * (3.0 + Dd.agg * 10.0)):
				if o.st == "block" and f.atk == "p": I.pp = true
				elif o.st == "hurt":
					# A double jab can lead to Fire Whirl. Two kicks can lead to Ram.
					I.kp = f.atk == "p" if f.combo == 1 else (d > 88 or randf() < .58)
					I.pp = not I.kp
		return I
	if ai.get("attacking", false):
		ai.attacking = false
		ai.mode_t = 0.0; ai.mode = ""; ai.mv = "none"
		# A completed string leaves an opening. Repeated kicks give the player time to close.
		var pause_scale := 1.3 if ai.get("repeat", 0) >= 2 else randf_range(.35, .85)
		ai.cd = maxf(ai.cd, Dd.iv * pause_scale)
	if o.shield_t > 0 and not f.boss:
		ai.mv = "none"; ai.mode_t = 0.0; ai.blk = 0.0
		if d > 165: I[tw] = true
		return I
	# React once to each visible incoming projectile. Slow arcs can be jumped.
	if f.y >= 0 and not f.boss and ai.blk <= 0:
		for pr in proj:
			if pr.owner == f.i or pr.get("seen", false) or absf(pr.vx) < 1.0: continue
			var eta: float = (f.x - pr.x) / pr.vx
			if eta <= 0 or eta > .32 or pr.t < Dd.iv * .45: continue
			pr.seen = true
			var height: float = GY - (pr.y + pr.vy * eta + .5 * pr.g * eta * eta)
			if height < 0 or height > 185 or randf() > Dd.agg: continue
			if eta > .19 and height < 88:
				I.up = true; I[tw] = true
				return I
			if not no_block and ai.counter <= 0:
				ai.blk = eta + .05
				I.b = true
				return I
	# arena objects: grab a rock/pot/barrel nearby, throw it from range
	if not f.boss and f.atk == "" and f.y >= 0 and (f.st == "idle" or f.st == "walk"):
		if f.thr != null and d > 150 and randf() < dt * 2.5:
			I.pp = true
			return I
		if f.thr == null and d > 190 and f.inv.size() < 4 and _near_pickable(f) != null and randf() < dt * 1.5:
			I.q = true
			return I
	if can_finish(f, o) and randf() < dt * (3.0 if f.bkey == "chameleon" else 1.2):
		I.fin = true
		return I
	# turret gunner: set the turret up from range, then fetch magazines when the ammo runs low
	if f.ch.get("turret", false) and f.atk == "" and f.y >= 0 and (f.st == "idle" or f.st == "walk"):
		if f.tur_cd <= 0 and not has_turret(f) and f.ammo > 0 and d > 110 and randf() < dt * (2.0 + diff):
			I.sp = true
			return I
		if f.ammo <= D.TURRET.mag:
			var mg = null
			for q in drops:
				if q.type == "mag" and q.landed and (mg == null or absf(q.x - f.x) < absf(mg.x - f.x)): mg = q
			if mg != null and absf(mg.x - f.x) > 16 and (d > 140 or f.ammo == 0):
				if mg.x > f.x: I.r = true
				else: I.l = true
				return I
		if has_turret(f) and f.ammo > 0 and d < 130 and f.hp < f.hpmax * .6 and randf() < dt * 1.2:
			ai.mv = aw
			ai.cd = .4
	if f.ch.get("zap", false) and f.thr == null and f.sp_cd <= 0 and d > 150 and d < 520 and f.atk == "" and (f.st == "idle" or f.st == "walk"):
		f.sp_cd = 2.2 + randf() * 1.6
		f.face = 1.0 if o.x > f.x else -1.0
		start_throw(f)
		callout(f, Lang.t("i_zap"), f.ch.acc)
		return I
	# Hamilion copying Inferno still has to change back: its own turn comes first whatever form it wears
	if f.boss and (_kind(f) != "boss" or f.bkey == "chameleon") and _boss_special(f, o, d):
		return I
	# Inferno leaps straight at the player; the landing spot is marked, the player has to move away
	if _kind(f) == "boss" and f.leap_cd <= 0 and f.y >= 0 and f.atk == "" and (f.st == "idle" or f.st == "walk") and d > 110 and o.st != "ko" and o.st != "rise":
		f.leap = {ph="prep", t=0.0, tx=o.x}
		set_st(f, "leap")
		sfx("roar", f, -4.0)
		pop(o.x, GY + o.y - 235, Lang.t("leap_warn"), Color("#ff7a5a"))
		return I
	if o.shield_t > 0: return I
	# Use the visible motion at startup to estimate whether contact is possible.
	var toward := signf(o.x - f.x)
	var edge: float = (Sea.DECK_L + 14 if map == "ship" else 50.0)
	var room: float = f.x - edge if toward > 0 else W - edge - f.x
	var armed: bool = f.wp != null
	var reach: float = (D.WP[f.wp.type].r if armed else 68.0) * (1.25 if f.boss else 1.0) + 24.0
	var kick_reach: float = 93.0 * (1.25 if f.boss else 1.0) + 24.0
	var startup: float = D.WP[f.wp.type].a0 if armed else D.ATK.p.a0
	var jab := _ai_contact(f, o, startup, reach) and f.thr == null
	var kick := _ai_contact(f, o, D.ATK.k.a0, kick_reach)
	var change_range: bool = ai.get("last", "") == "k" and ai.get("repeat", 0) >= 2 and o.y >= 0
	if change_range and f.thr == null and o.st != "hurt":
		kick = false
	var grounded: bool = f.y >= 0 and o.y >= 0
	var guard: bool = o.st == "block" and o.t > .55
	var can_grab: bool = grounded and f.grab_cd <= 0 and o.st != "hurt" and not o.hidden
	var no_blk: bool = no_block or ai.counter > 0 or b_cont >= 1.25 or f.y < 0
	if not no_blk and ai.blk > 0:
		ai.blk -= dt
		I.b = true
		return I
	ai.blk = 0.0
	# One reaction roll per visible attack, after the difficulty's reaction delay.
	if o.atk == "" or o.t < ai.get("wind_t", -1.0):
		ai.reacted = false
	ai.wind_t = o.t if o.atk != "" else -1.0
	var reaction: float = Dd.iv * .42
	if o.atk != "" and o.t >= reaction and o.t <= o.A.a1 and not ai.get("reacted", false):
		ai.reacted = true
		if not no_blk and d <= o.A.r + 36 and randf() < Dd.blk:
			ai.blk = maxf(.12, o.A.a1 - o.t + .06)
			ai.cd = ai.blk
			ai.mode_t = 0.0
			I.b = true
			return I
	var whiff: bool = o.atk != "" and not o.hit_done and o.t > o.A.a1
	var opening: bool = o.st == "hurt" or whiff or o.y < -30
	if f.ul >= 100 and not ult_used and f.y >= 0 and d < 300 and opening and randf() < dt * Dd.agg * 8:
		I.ul = true
		return I
	if whiff and (jab or kick) and randf() < Dd.punish * dt * 12:
		I.pp = jab; I.kp = not jab
		ai.mode_t = 0.0; ai.mv = "none"
		return I
	if o.y < -40 and o.vy > -260 and kick and randf() < Dd.agg * dt * 7:
		I.kp = true
		return I
	if guard and can_grab and d < 88 and randf() < dt * Dd.agg * 4:
		I.gb = true
		return I
	# Commit to a short plan until it connects, expires or becomes unsafe.
	if ai.mode_t > 0:
		match ai.mode:
			"rush":
				if jab or kick:
					I.pp = jab; I.kp = not jab
				elif not _walks_into(f): I[tw] = true
			"grab":
				if not can_grab: ai.mode_t = 0.0
				elif d < 86: I.gb = true
				else: I[tw] = true
			"antiair":
				if o.y < -15 and o.vy > -260 and kick: I.kp = true
			"bait":
				if room > 42 and ai.mode_t > .23: I[aw] = true
				elif whiff and (jab or kick):
					I.pp = jab; I.kp = not jab
		if I.pp or I.kp or I.gb:
			ai.mode_t = 0.0
			ai.cd = Dd.iv
		ai.mv = "none"
		return I
	if ai.cd <= 0 and brain.use_net:
		# ---- the neural network decides: input layer -> hidden layers -> the value of each answer
		ai.cd = Dd.iv * randf_range(.75, 1.25)
		ai.mv = "none"
		# a finisher on offer comes before anything the network would rather do
		if can_finish(f, o) and randf() < (.6 if f.bkey == "chameleon" else .3):
			I.fin = true
			return I
		var pr2: Dictionary = brain.predict(Brain.dist_bucket(d)) if d < 275 else {}
		var oroom: float = (W - edge - o.x) if toward > 0 else (o.x - edge)
		var x: PackedFloat32Array = brain.features(f, o, {d=d, room_me=room, room_opp=oroom, timer=timer, whiff=whiff, pred=pr2})
		_ai_tactic(f, o, x)
		var spec_ok: bool = f.en >= 100 and o.y > -55 and (Specials.range_ok(f, d) if Specials.kind(f) != "" else d < 215)
		var allowed := [
			not no_blk and d < 190,                                              # block
			room > 60 and d < 300,                                               # back
			jab,                                                                 # punch
			kick,                                                                # kick
			d < 200 and (o.y < -15 or (not pr2.is_empty() and pr2.best == "j")), # antiair
			spec_ok,                                                             # special
			can_grab and d < 150,                                                # grab
			room > 82 and d < 260,                                               # bait
			true,                                                                # rush
		]
		var ai_a: int = brain.decide(x, allowed, Dd.eps)
		var response2: String = Brain.RESP[ai_a]
		ai.read = pr2.get("best", "")
		_ai_close_pending(f, o)
		ai.pend = {x=x, a=ai_a, t=(1.4 if response2 == "rush" and d > 200 else .9), hf=f.hp, ho=o.hp}
		if response2 == "rush" and d > 235 and not f.boss:
			if f.y >= 0 and d < 335 and randf() < .12: I.up = true
			var closest2 := 180.0
			for q in drops:
				if not q.landed or (q.type != "boots" and f.inv.size() >= 4): continue
				var dx2: float = q.x - f.x
				if absf(dx2) < closest2 and (dx2 * toward > 0 or room > absf(dx2) + 68) and randf() < .4:
					closest2 = absf(dx2)
					response2 = "walk_" + ("r" if dx2 > 0 else "l")
		match response2:
			"block":
				ai.blk = .25
				I.b = true
			"back": ai.mv = aw
			"punch": I.pp = true
			"kick": I.kp = true
			"special": I.sp = true
			"walk_r": ai.mv = "r"
			"walk_l": ai.mv = "l"
			"grab", "rush", "bait", "antiair":
				ai.mode = response2
				ai.mode_t = .48 if response2 in ["bait", "antiair"] else .7
				ai.mv = aw if response2 == "bait" else ("none" if response2 == "antiair" else tw)
		# zoning keeps the distance, pressing keeps closing in
		if brain.tactic() == "zone" and ai.mv == "none" and ai.mode == "" and d < 170 and room > 90 and not (I.pp or I.kp or I.sp or I.b): ai.mv = aw
		if brain.tactic() == "pressure" and ai.mv == "none" and ai.mode == "" and d > 120 and not (I.pp or I.kp or I.sp or I.b): ai.mv = tw
	elif ai.cd <= 0:
		# ---- the classic hand-written bot (kept for comparisons and as a sparring partner in training)
		ai.cd = Dd.iv * randf_range(.75, 1.25)
		ai.mv = "none"
		var roll := randf()
		var pr: Dictionary = brain.predict(Brain.dist_bucket(d)) if d < 275 else {}
		var response := ""
		# Make room for a retreat, never walk backwards into a wall or off the ship.
		var behind: bool = timer < 10 and f.hp / f.hpmax < o.hp / o.hpmax
		var retreat: bool = room > 82 and d < 158 and not guard and not behind
		var special: bool = f.en >= 100 and o.y > -55 and (Specials.range_ok(f, d) if Specials.kind(f) != "" else d < 215)
		if guard and can_grab and d < 165 and roll < Dd.agg:
			response = "grab"
		elif guard and jab and not armed:
			response = "punch"
		elif behind and d > 130:
			response = "special" if special else "rush"
		elif not pr.is_empty() and randf() < Dd.lrn * clampf(pr.conf * 1.5, 0, 1):
			var allowed = func(r: String) -> bool:
				match r:
					"block": return not no_blk and not guard and d < 155
					"back", "bait": return retreat
					"special": return special
					"grab": return can_grab and d < 150 and (guard or pr.best == "b")
					"punch": return jab
					"kick": return kick
					"antiair": return d < 180 and (o.y < -15 or pr.best == "j")
				return true
			response = brain.choose(pr, Dd.eps, allowed)
			ai.read = pr.best
			_ai_close_pending(f, o)
			ai.pend = {p=pr.p, resp=response, t=.9, hf=f.hp, ho=o.hp}
		elif special and roll < .6:
			response = "special"
		elif not jab and not kick:
			ai.mv = tw
			if f.y >= 0 and not f.boss and d > 175 and d < 335 and roll > .90:
				I.up = true
			if d > 235 and not f.boss and roll < .38:
				var closest := 180.0
				for q in drops:
					if not q.landed or (q.type != "boots" and f.inv.size() >= 4): continue
					var dx: float = q.x - f.x
					if absf(dx) < closest and (dx * toward > 0 or room > absf(dx) + 68):
						closest = absf(dx)
						ai.mv = "r" if dx > 0 else "l"
		elif can_grab and d < 86 and roll < .08:
			response = "grab"
		elif roll < Dd.agg or opening or (no_blk and not retreat):
			response = "punch" if jab and (not kick or randf() < .56) else "kick"
		elif retreat and (no_blk or roll < Dd.agg + .16):
			response = "back"
		else: response = "block"
		match response:
			"block":
				ai.blk = .25
				I.b = true
			"back": ai.mv = aw
			"punch": I.pp = true
			"kick": I.kp = true
			"special": I.sp = true
			"grab", "rush", "bait", "antiair":
				ai.mode = response
				ai.mode_t = .48 if response in ["bait", "antiair"] else .7
				ai.mv = aw if response == "bait" else ("none" if response == "antiair" else tw)
	if ai.mv == aw and room < 40: ai.mv = "none"
	if _keep_distance(f, no_blk, jab or kick, room, tw, aw):
		I.b = true
		return I
	if ai.mv == tw and (jab or kick) and ai.mode == "":
		ai.mv = "none"
		ai.cd = minf(ai.cd, Dd.iv * .45)
	if ai.mv != "none": I[ai.mv] = true
	return I

## The spacing model (spacing.gd) watches every frame the bot is free to walk.
const CAUTION := [.95, .85, .75]      # how likely a hit must be before Bot easy / Bot medium / the AI minds it
const HUNGER := [.8, .55, .4]         # how sure of an opening before it answers at once
func _watch_distance(f, o, dt: float) -> void:
	if f.boss or not brain.use_net or not Spacing.enabled or not Spacing.ready(): return
	if not ai.has("space"): ai.space = Spacing.new()
	var fly := []
	for q in proj:
		if q.owner != f.i: fly.append(q.x)
	var lo: float = Sea.DECK_L + 14 if map == "ship" else 50.0
	ai.space.tick(f, o, lo, W - lo if map != "ship" else W - 50.0, fly, dt, sim_fast)

func _spaced() -> bool:
	return ai.has("space") and ai.space.age < .25

## True when the next step forward ends in a strike and there is nothing to win there.
func _walks_into(_f) -> bool:
	if not _spaced(): return false
	var there: Vector2 = ai.space.at(32.0)
	return there.x - there.y * .5 > CAUTION[diff]

## Corrects the bot's step by the model's picture. Returns true when the hit cannot be walked away from: block.
func _keep_distance(_f, no_blk: bool, reaches: bool, room: float, tw: String, aw: String) -> bool:
	if not _spaced(): return false
	var here: Vector2 = ai.space.at(0.0)
	var back: Vector2 = ai.space.at(-42.0)
	var front: Vector2 = ai.space.at(32.0)
	var bad: float = CAUTION[diff]
	if reaches and here.y > HUNGER[diff] and here.y > here.x: ai.cd = minf(ai.cd, .02)   # it is open: answer now
	if here.x - here.y * .5 > bad:
		if room > 60 and back.x < here.x * .75:
			ai.mv = aw
			return false
		return not no_blk
	if ai.mv == tw and front.x - front.y * .5 > bad:
		ai.mv = "none"            # let the strike pass, then go in
	elif ai.mv == aw and here.x < bad * .4 and here.y > .5:
		ai.mv = "none"            # no reason to run from an opponent who is open
	elif ai.mv == "none" and not reaches and front.y > .5 and front.x < bad * .6:
		ai.mv = tw
	return false

# Predict a short time ahead using current velocity only, including gravity and landing.
func _ai_contact(f, o, delay: float, reach: float) -> bool:
	var lead: float = delay
	if o.st == "walk" and not f.boss:
		lead *= [.15, .48, .9][diff]
	var rel: float = o.x + o.vx * lead - f.x
	var y: float = minf(0, o.y + o.vy * delay + 950 * delay * delay)
	var fy: float = minf(0, f.y + f.vy * delay + 950 * delay * delay)
	if f.y < 0: rel -= f.vx * delay
	return absf(rel) <= reach and rel * (o.x - f.x) >= 0 and absf(y - fy) <= 88

func _ai_pending(f, o, dt: float) -> void:
	if ai.pend == null:
		return
	ai.pend.t -= dt
	if ai.pend.t <= 0:
		_ai_close_pending(f, o)

func _ai_close_pending(f, o) -> void:
	var p = ai.pend
	if p == null:
		return
	var r = clampf(((p.ho - o.hp) - (p.hf - f.hp)) / 10.0, -2.0, 2.0)
	if p.has("x"): brain.learn_resp(p.x, p.a, r)
	else: brain.reward(p.p, p.resp, r, .12)
	ai.pend = null

## Tactics: picked by the network's tactic outputs, held for a few seconds (shorter when it goes badly),
## then judged by the health swing it brought.
func _ai_tactic(f, o, x: PackedFloat32Array) -> void:
	var T = brain.stm.tac
	var now_t: float = brain.stm.now
	if T != null:
		var swing: float = (T.ho - o.hp) - (T.hf - f.hp)
		if now_t - T.t0 < T.len and swing > -18.0:
			return
		brain.learn_tactic(T.x, T.k, clampf(swing / 25.0, -1.5, 1.5))
	var old: int = brain.stm.k
	var k: int = brain.pick_tactic(x, DIFF[diff].eps)
	x[33 + old] = 0.0
	x[33 + k] = 1.0
	brain.stm.tac = {k=k, x=x.duplicate(), t0=now_t, len=4.0 + randf() * 2.5, hf=f.hp, ho=o.hp}

## End of a round: the tactic in use gets the result on top (+1 won, -1 lost).
func _ai_round_end(f, o, w: int) -> void:
	if not brain.use_net:
		return
	brain.nn_rounds += 1
	var T = brain.stm.tac
	if T != null:
		var swing: float = (T.ho - o.hp) - (T.hf - f.hp)
		var res: float = 1.0 if w == f.i else (-1.0 if w >= 0 else 0.0)
		brain.learn_tactic(T.x, T.k, clampf(swing / 25.0 + res, -2.0, 2.0))
		brain.stm.tac = null
# ======================= flow =======================
func fixed_day() -> void:
	if tod_mode != "cycle":
		day_p = float(D.TORD.find(tod_mode))

func reset_fighters() -> void:
	map = match_map if ph != "menu" and ph != "sel" else "canyon"
	boss_fight = false
	F = [Fighter.new(0, sel[0]), Fighter.new(1, sel[1])]
	if coop:
		# co-op: [player 1, the boss, player 2]; the boss itself arrives in boss_enter
		F = [Fighter.new(0, sel[0]), Fighter.new(1, boss_id), Fighter.new(2, sel[1])]
		F[2].x = 170.0
	Fighter.dress(F)   # a mirror match: player 2 wears the second costume
	if mp_playing:
		F[0].nick = Net.nicks[0]
		F[F.size() - 1 if coop else 1].nick = Net.nicks[1]

func cast_echo(f, o) -> void:
	Deimas.cast(self, f, o)

func _clear_attacks() -> void:
	stopper = -1
	stop_left = 0.0
	spell_pick = -1
	for f in F:
		if f.id == Deimas.ID:
			f.sigil.echo = {}
			f.sigil.menu = 0.0
			f.sigil.queue = 0.0
			Deimas.restore(f)
	for pr in proj: Sfx.stop(pr.snd)
	proj = []
	spikes = []; strikes = []; pilot = null; boxes = []; lizard = null; turrets = []; golems = []; waves = []; shells = []
	spfx = []; clash = null; clash_cd = 6.0; clash_end_t = 0.0
	for f in F:
		f.extra = null
		f.atk = ""
		f.buf = ""
		if f.st == "atk" or f.st in BOSS_STATES or f.st == "leap":
			f.hidden = false
			set_st(f, "idle")

func start_round() -> void:
	_clear_attacks()
	view_map = ""; view_from = ""; view_k = 1.0
	round_winner = -1
	hitstop = 0.0; slow = 0.0; shake = 0.0; white = 0.0; blur.t = 0.0
	quake = {}; shock = []; flash_t = 0.0
	block_was = false; move_was = 0
	var keep = [F[0].ul, F[1].ul] if round_n > 1 else [0.0, 0.0]
	reset_fighters()
	F[0].ul = keep[0]; F[1].ul = keep[1]
	if pending_wp != "":
		F[0].inv.append({type=pending_wp, hits=0, n=D.THROW[pending_wp].n} if D.THROW.has(pending_wp) else {type=pending_wp, hits=0})
		F[0].cur = F[0].inv.size() - 1
		F[0].equip()
		pending_wp = ""
	fixed_day()
	timer = 60.0
	ph = "intro"; pT = 0.0; msg_kind = ""
	cut = null; grab = null; fin = null; fin_fx = []; lizard = null
	spfx = []; clash = null; clash_cd = 6.0; clash_end_t = 0.0
	map = match_map; boss_fight = false
	props = _make_props(map)
	sea.reset()
	if not boss_seen and not boss_plan.is_empty() and round_n > boss_plan.round:
		boss_plan.round = round_n
	drops = []; drop_t = 3 + randf() * 3
	ult_ko = false; ult_used = false; first_hit = false; rate = null
	for f in F:
		if not f.ch.org: f.rain = randf() < .05
	calls = []; b_blk = 0.0; b_cont = 0.0; puddles = []
	ai = {cd=.6, mv="none", blk=0.0, read="", counter=0.0, mode="", mode_t=0.0, pend=null}
	parts = []; pops = []
	msg = ""

## A surprise boss came into a regular match and the bout had a winner: the match is counted with that result
## (two round wins for the winner), the match reward on top of the boss reward, and the result screen.
func _boss_match_over(won: bool) -> void:
	var b = F[1]
	wins = [2, mini(wins[1], 1)] if won else [mini(wins[0], 1), 2]
	ph = "over"
	Poki.gameplay_stop()
	interrupted = {}
	Haptics.play("win_match" if won else "lose_match")
	if won: add_bunty(D.REWARD.match)
	var args = names()
	args["b"] = Lang.t("n_" + b.bkey)
	args["s"] = "%d:%d" % [wins[0], wins[1]]
	args["g"] = D.CHARS[sel[0]].g
	ui.show_result(Lang.t("win_title" if won else "lose_title"), Lang.t("bmatch_win" if won else "bmatch_lose", args))
	reset_fighters()

# A bonus fight has its own health and inventory. Resume at neutral spacing
# with the resources both fighters had, without carrying over a cutscene pose.
func _save_duel() -> void:
	interrupted = {timer=timer, day=day_p, props=props.duplicate(true), drops=drops.duplicate(true),
		drop_t=drop_t, used=ult_used, first=first_hit, fighters=[]}
	for f in F:
		interrupted.fighters.append({hp=f.hp, en=f.en, ul=f.ul, inv=f.inv.duplicate(true),
			cur=f.cur, boots=f.boots, grab_cd=f.grab_cd, sp_cd=f.sp_cd, rain=f.rain,
			rain_seen=f.rain_seen, rain_t=f.rain_t, rage_said=f.rage_said})

func _resume_duel() -> void:
	start_round()
	if interrupted.is_empty(): return
	timer = interrupted.timer
	day_p = interrupted.day
	props = interrupted.props
	drops = interrupted.drops
	drop_t = interrupted.drop_t
	ult_used = interrupted.used
	first_hit = interrupted.first
	for f in F:
		var saved: Dictionary = interrupted.fighters[f.i]
		for key in saved: f.set(key, saved[key])
		f.lag = f.hp
		f.equip()
	interrupted = {}

func _choose_map() -> String:
	if map_mode != "random": return map_mode
	var options = Maps.ids()
	if options.size() > 1: options.erase(last_random_map)
	last_random_map = options.pick_random()
	return last_random_map

func start_match() -> void:
	Ads.between(func():
		wins = [0, 0]
		round_n = 1
		revives = 0
		pending_wp = ""
		if buy != "" and bunty >= D.WP_PRICE[buy]:
			bunty -= D.WP_PRICE[buy]
			Save.set_value("bunty", bunty)
			pending_wp = buy
		_queue_warm()
		day_p = 0.0
		boss_mode = false
		match_map = _choose_map()
		sea.new_match()
		start_round()
		brain.new_match()
		boss_seen = false
		boss_plan = {round=1 + randi() % 2, at=10.0 + randf() * 30.0, id=D.BOSS_RANDOM[randi() % D.BOSS_RANDOM.size()]} if randf() < .7 else {}
		if match_map == "beach": boss_plan = {}   # the beach has its own surprise: the ship
		loading = {t=0.0, ph="in", n=randi() % 20, done=0.0}
		ui.hide_all())

## Bosses menu: a straight fight against the chosen boss in its own arena (90 s, full boss HP, a reward on a win).
func start_boss(id: int) -> void:
	Ads.between(func():
		wins = [0, 0]
		round_n = 1
		revives = 0
		pending_wp = ""
		_queue_warm()
		day_p = 0.0
		boss_mode = true
		boss_id = id
		boss_seen = true
		boss_plan = {}
		match_map = D.char_of(id).arena
		start_round()
		brain.new_match()
		loading = {t=0.0, ph="in", n=0, done=0.0, boss=true}
		ui.hide_all())

func end_round(w: int, why: String) -> void:
	if ph == "end" or ph == "over": return
	round_winner = w
	ph = "end"; pT = 0.0
	_clear_attacks()
	if w == 0: Haptics.play("win_round")
	elif w == 1: Haptics.play("lose_round")
	if not mp_playing and not ai.is_empty():
		_ai_close_pending(F[1], F[0])
		_ai_round_end(F[1], F[0], w)
	_arena_mood(w)
	for f in F: f.leak = 0.0
	if coop:
		wins = [1, 0] if w == 0 else [0, 1]
		if w == 0 and F[2].hp > 0:
			set_st(F[2], "win")
			F[2].sp = {}
			F[2].win_v = randi() % 6
			F[2].atk = ""
	if w >= 0:
		if not boss_fight:
			wins[w] += 1
		set_st(F[w], "win")
		F[w].sp = {} if not F[w].boss else F[w].sp
		F[w].win_v = randi() % 6
		F[w].hop_t = .35
		F[w].atk = ""
	if w == 0:
		add_bunty(D.REWARD.boss if boss_fight else D.REWARD.round, F[0])
	var p: float = F[0].hp / F[0].hpmax
	rate = null
	if w == 0:
		if p >= .7: rate = [Lang.t("rate_3"), Color("#ffd27a")]
		elif p >= .4: rate = [Lang.t("rate_2"), Color("#8ffff0")]
		else: rate = [Lang.t("rate_1"), Color("#fff3c4")]
	msg = why; msg_t = 0.0; msg_kind = ""
	brain.save()

func toggle_pause() -> void:
	if ph == "menu" or ph == "over" or ph == "sel" or loading != null:
		return
	if mp_playing:
		# the other player keeps playing: the pause card only offers to leave
		if ui.pause.visible: ui.hide_all()
		else: ui.show_pause()
		return
	paused = not paused
	if paused:
		Poki.gameplay_stop()
		ui.show_pause()
	else:
		Poki.gameplay_start()
		ui.hide_all()

func quit_to_menu() -> void:
	if mp_playing or Net.role != "":
		mp_playing = false
		Net.leave()
	coop = false
	boss_mode = false
	paused = false
	Poki.gameplay_stop()
	_clear_attacks()
	ph = "menu"; cut = null; grab = null; fin = null; fin_fx = []; drops = []
	interrupted = {}; quake = {}; shock = []; props = []; parts = []; pops = []; calls = []
	loading = null; boss_mode = false; slow = 0.0; hitstop = 0.0
	sea.reset()
	reset_fighters()
	ui.show_menu()

func names() -> Dictionary:
	var a = Lang.name_args(D.CHARS[sel[0]], "p")
	a.merge(Lang.name_args(D.CHARS[sel[1]], "e"))
	return a

# ======================= main loop =======================
func _read_input() -> Dictionary:
	var acts = ["left", "right", "jump", "block", "punch", "kick", "special", "ultra", "swap", "grab", "maximum", "board"]
	for a in acts:
		held[a] = Input.is_action_pressed(a)
	if want_max:   # the on-screen MAXIMUM button
		held["maximum"] = true
		want_max = false
	if want_board:   # the on-screen "Board!" button
		held["board"] = true
		want_board = false
	var e = func(a: String) -> bool: return held[a] and not prev.get(a, false)
	var I = {l=held.left, r=held.right, up=e.call("jump"), b=held.block, bs=e.call("block"), pp=e.call("punch"),
		kp=e.call("kick"), sp=e.call("special"), ul=e.call("ultra"), q=e.call("swap"), gb=e.call("grab"),
		fin=(held.block and e.call("punch")) or (held.punch and e.call("block")), mx=e.call("maximum"), bd=e.call("board")}
	I.spell = spell_pick
	spell_pick = -1
	prev = held.duplicate()
	return I

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		toggle_pause()

func _hold_min(_loading: Dictionary) -> float:
	return 2.65

func ready_time() -> float:
	return .85 if round_n > 1 and not boss_fight else 1.2

func step(dt: float) -> void:
	if loading != null:
		var L: Dictionary = loading
		L.t += dt
		if L.ph == "in" or L.ph == "hold":
			_load_assets()
			L.done = load_progress()
			if mp_playing: _mp_load_step()
		if L.ph == "in":
			if L.t >= .95:
				L.ph = "hold"; L.t = 0.0
				if L.get("boss", false): boss_enter()
				elif L.get("back", false): _resume_duel()
				elif L.get("ship", false): sea.board()
		elif L.ph == "hold":
			# leaves only when every sound is synthesised and every sprite drawn once;
			# the "ready" chime is the audible proof that loading has finished
			if L.t >= _hold_min(L) and load_progress() >= 1.0 and (not mp_playing or Net.guest_loaded):
				L.ph = "out"; L.t = 0.0; L.done = 1.0
				Sfx.play("ready")
		elif L.t >= .6:
			loading = null
			mp_steps = {}
			pT = 0.0
			Poki.gameplay_start()
		# The ship already sets ph to fight. Wait for the curtain before taking input,
		# running the clock or letting the AI attack. Start the intro only once.
		if loading != null: return
		_read_input() # discard presses made while the arena was covered
	var fight = ph == "fight"
	var none = _empty_input()
	var raw = _read_input() if autopilot == null else autopilot.call(dt)
	var raw2 = NetSync.host_input(Net.guest_in, net_cnt) if mp_playing else none
	if mp_playing and Net.guest_in is Dictionary and Net.guest_in.get("seq") is int: Net.used_in = Net.guest_in.seq
	if fight and stopper < 0:
		Deimas.controls(self, F[0], raw, dt)
		if mp_playing: Deimas.controls(self, F[2 if coop else 1], raw2, dt)
	if fight and stopper >= 0:
		Deimas.frozen_step(self, raw, raw2, dt)
		return
	pT += dt; msg_t += dt
	if tod_mode == "cycle" and ph != "menu" and ph != "over" and ph != "sel":
		day_p += dt / 40.0
	if coop and fight:
		_coop_step(dt)
	if fight and cut == null and not mp_playing:
		if F[1].st == "block":
			b_blk += dt; b_cont += dt
		else:
			b_cont = 0.0
		if b_blk >= 15 and ai.counter <= 0:
			ai.counter = 8.0; b_blk = 0.0; ai.blk = 0.0
			pop(F[1].x, GY - 200, Lang.t("block_strike"), Color("#ff8f7a"))
	if raw.get("mx", false) or raw2.get("mx", false):
		use_maximum(F[0] if raw.get("mx", false) else F[2 if coop else 1])
	if fight and max_cd > 0.0 and loading == null:
		max_cd = maxf(0.0, max_cd - dt)
	if raw.get("bd", false): sea.press_board(0)
	elif raw2.get("bd", false): sea.press_board(1)
	var cut_combo: bool = cut != null and cut.stage == "combo"
	var pi = raw
	if not fight or cut_combo or (cut != null and cut.a == F[0]):
		pi = none
	# learning: log the player's choices
	var a = F[0]
	var b = F[1]
	var c = F[2] if coop else null   # co-op: player 2, steered from the other device
	var p2 = c if coop else b
	if fight and cut == null and fin == null and grab == null and a.st not in ["hurt", "ko"] and not mp_playing:
		var dist = Brain.dist_bucket(absf(a.x - b.x))
		var ev = ""
		if pi.gb and a.grab_cd <= 0: ev = "g"
		elif pi.pp: ev = "p"
		elif pi.kp: ev = "k"
		elif pi.sp and a.en >= 100: ev = "s"
		elif pi.up and a.y >= 0: ev = "j"
		elif pi.b and not block_was: ev = "b"
		else:
			var mv = (1 if pi.r else 0) - (1 if pi.l else 0)
			if mv != 0 and mv != move_was and a.atk == "":
				ev = "a" if (mv > 0) == (b.x > a.x) else "r"
			move_was = mv
		if ev != "" and (a.atk == "" or (ev in ["p", "k"] and a.atk in ["p", "k"] and a.t > a.A.a0 and a.buf == "")):
			brain.learn(ev, dist)
	block_was = pi.b
	if raw.pp: a.last_p = clk
	if raw.bs: a.last_b = clk
	if mp_playing and not coop: _watch(dt)
	if raw2.pp: p2.last_p = clk
	if raw2.bs: p2.last_b = clk
	clk += dt
	var ii = none
	var i2 = none
	if mp_playing:
		if fight and not cut_combo and fin == null and grab == null and not (cut != null and cut.a == p2): i2 = raw2
	if (not mp_playing or coop) and fight and not cut_combo and fin == null and grab == null and not ai.get("passive", false):
		ii = ai_input(b, foe(b), dt)
	if not coop:
		ii = i2 if mp_playing else ii
	if ph == "clash" and clash != null:
		# the tap duel: every press of an attack or Block (or a tap on your half of the screen) counts
		var taps := [0, 0]
		var t1 := clash_taps + (1 if raw.pp else 0) + (1 if raw.kp else 0) + (1 if raw.bs else 0)
		clash_taps = 0
		var t2: int = raw2.get("tap", 0) + (1 if raw2.pp else 0) + (1 if raw2.kp else 0) + (1 if raw2.bs else 0)
		for k in 2:
			var fi: int = clash.ia if k == 0 else clash.ib
			if fi == 0 and autopilot == null: taps[k] = t1
			elif fi != 0 and mp_playing: taps[k] = t2
			else: taps[k] = Specials.clash_bot_taps(self, dt, k)
		Specials.clash_step(self, dt, taps[0], taps[1])
	if fight:
		clash_cd -= dt
	if clash_end_t > 0:
		clash_end_t -= dt
		if clash_end_t <= 0: clash = null
	if grab != null:
		pi = none
		# the victim can push the grabber off with Block before the big squeeze lands
		var push := false
		if grab.d == a: push = raw.get("bs", false)
		elif mp_playing and grab.d == p2: push = raw2.get("bs", false)
		grab_step(dt, push)
	if fin != null:
		pi = none
		_fin_step(dt)
	if cut != null:
		var cr = raw2 if (mp_playing and cut.d == p2) else raw
		cut_step(dt, cr.pp, cr.bs)
	upd(a, b, pi, dt)
	upd(b, foe(b), ii, dt)
	if coop:
		upd(c, b, i2, dt)
		_separate(c, b)
	_separate(a, b)
	if fight:
		for fighter in F:
			if fighter.id == Deimas.ID: Deimas.echo_step(self, fighter, dt)
	if fight and cut == null and grab == null and fin == null:
		drop_t -= dt
		if drop_t <= 0 and drops.filter(func(q): return q.type != "mag").size() < (3 if boss_fight else 2):
			drop_t = (3.0 + randf() * 2.0) if boss_fight else (6 + randf() * 5)
			var t: String = D.BOSS_DROPS[randi() % D.BOSS_DROPS.size()] if boss_fight else D.DROPS[randi() % D.DROPS.size()]
			if t == "dagger":
				var has = drops.any(func(q): return q.type == "dagger")
				for f in F:
					if f.inv.any(func(it): return it.type == "dagger"): has = true
				if has: t = "stick"
			drops.append({type=t, x=140 + randf() * 680, y=-60.0, vy=0.0, rot=randf() * 6, landed=false, life=14.0})
	if fight and cut == null and grab == null:
		_mag_step(dt)
	for d in drops:
		if d.get("rb", 0.0) > 0: d.rb = max(0.0, d.rb - dt * .3)
		if not d.landed and d.type == "mag":
			# floats down on a little parachute, swinging
			d.vy = min(d.vy + 700 * dt, 150.0); d.y += d.vy * dt; d.rot = sin(d.y * .03) * .25
			if d.y >= GY - 8:
				d.y = GY - 8; d.landed = true; d.rot = 0.0
				puff(d.x, 3); sfx("blk", d, -8.0)
		elif not d.landed:
			d.vy += 700 * dt; d.y += d.vy * dt; d.rot += dt * 6
			if d.y >= GY - 8:
				d.y = GY - 8; d.landed = true; d.rot = 0.0
				puff(d.x, 6); sfx("blk", d)
		else:
			d.life -= dt
			if d.type == "mag":
				for f in F:
					if f.i == d.get("who", f.i) and f.ch.get("turret", false) and f.hp > 0 and not (f.st in ["ko", "fin_d", "grabbed"]) and f.y > -40 and absf(f.x - d.x) < 40:
						f.ammo = min(D.TURRET.ammo, f.ammo + D.TURRET.mag)
						pop(f.x, GY - 190, Lang.t("tur_mag") + " · " + str(f.ammo), Color("#ffd24a"))
						sfx("crank", f, -2.0)
						sfx("up", f)
						if f.i == 0: Haptics.feel("mag", "pick")
						d.life = -1.0
						break
				continue
			var bag: bool = d.type != "boots" and d.type != "medkit"
			for f in F:
				if fight and cut == null and grab == null and fin == null and not f.boss and (not bag or f.inv.size() < 4) and not (f.st in ["ko", "hurt", "ult", "flee", "fin", "fin_d", "grab", "grabbed", "win", "leave"]) and f.atk == "" and f.y > -20 and absf(f.x - d.x) < 38:
					if bag:
						var item = {type="gloves", t=D.ITEM_DUR} if d.type == "gloves" else {type=d.type, hits=0}
						if D.THROW.has(d.type): item["n"] = D.THROW[d.type].n
						f.inv.append(item)
						if f.cur < 0 or D.THROW.has(d.type):
							f.cur = f.inv.size() - 1
							f.equip()
						pop(f.x, GY - 190, Lang.t("pick_gloves") if d.type == "gloves" else Lang.t("pick_item", {w=iname({type=d.type})}), Color("#ffcf6b"))
						if D.THROW.has(d.type) and f.i == 0:
							pop(f.x, GY - 215, Lang.t("boss_hint"), Color("#ff9b8f"))
					elif d.type == "medkit":
						f.heal += D.MEDKIT.hp
						pop(f.x, GY - 190, Lang.t("pick_medkit"), Color("#7dff8a"))
						sfx("rise", f, -6.0)
					else:
						f.boots += D.ITEM_DUR
						pop(f.x, GY - 190, Lang.t("pick_boots"), Color("#ff8fa3"))
					d.life = -1.0
					sfx("up", f)
					if f.i == 0:
						var it: String = d.type if d.type in ["medkit", "gloves", "boots"] or D.THROW.has(d.type) else "weapon"
						Haptics.feel(it if HapticAI.ITEMS.has(it) else "weapon", "pick")
					break
	drops = drops.filter(func(d): return d.life > 0)
	if ph == "intro":
		if msg == "":
			if boss_fight: say("boss_intro", {}, "ult") if F[1].bkey == "boss" else say("n_" + F[1].bkey, {}, "ult")
			else:
				var place = Lang.t(day.name) if map == "canyon" else Lang.t("map_" + map)
				say("round", {n=round_n, tod=place})
		if pT > ready_time() and msg_kind != "go" and F[1].st != "enter":
			say("go", {}, "go")
		if pT > ready_time() + .55 and F[1].st != "enter":
			ph = "fight"; msg = ""
	elif fight:
		if cut == null and grab == null and fin == null:
			timer = maxf(0.0, timer - dt)
			var why = Lang.t("ult_ko") if ult_ko else Lang.t("ko")
			if a.finished or b.finished: why = Lang.t("fin_done")
			if coop:
				if b.boss and b.flee_done: end_round(0, Lang.t("bdeath_" + b.bkey))
				elif a.hp <= 0 and c.hp <= 0 and a.st != "rise" and c.st != "rise": end_round(1, Lang.t("bwin_" + b.bkey if b.bkey != "boss" else "boss_won"))
				elif timer <= 0:
					end_round(1, Lang.t("time_up"))
			elif a.hp <= 0 and b.hp <= 0:
				end_round(-1, Lang.t("draw"))
			elif a.hp <= 0:
				if can_revive() and not a.finished: offer_revive()
				else: end_round(1, Lang.t("bwin_" + b.bkey if b.bkey != "boss" else "boss_won") if boss_fight else why)
			elif b.boss and b.flee_done: end_round(0, Lang.t("bdeath_" + b.bkey))
			elif b.hp <= 0 and not b.boss: end_round(0, why)
			elif b.boss and b.hp <= 0:
				pass # let the boss exit animation finish
			elif timer <= 0:
				var pa: float = a.hp / a.hpmax
				var pb: float = b.hp / b.hpmax
				end_round(0 if pa > pb else (1 if pb > pa else -1), Lang.t("draw") if pa == pb else Lang.t("time_up"))
			elif not boss_seen and not boss_plan.is_empty() and round_n == boss_plan.round and 60.0 - timer >= boss_plan.at:
				boss_summon()
	elif ph == "boss_in":
		_quake_step(dt)
	elif ph == "voyage":
		sea.voyage(dt)
	elif ph == "revive":
		if Ads.showing != "":
			pT = minf(pT, D.REVIVE_WAIT - .1)
		elif pT > .5 and raw.pp:
			if can_pay_revive(): accept_revive()
			else: revive_by_video()
		elif (pT > .5 and raw.bs) or pT >= D.REVIVE_WAIT:
			decline_revive()
	elif ph == "rise":
		if F[0].st != "rise":
			ph = "fight"
	elif ph == "end" and pT > 3 and coop:
		mp_over(wins)
	elif ph == "end" and pT > 3 and boss_fight and boss_mode:
		ph = "over"
		Poki.gameplay_stop()
		var bw: bool = round_winner == 0
		var ba = names()
		ba["b"] = Lang.t("n_" + F[1].bkey)
		ba["r"] = Lang.bunty(D.REWARD.boss)
		ba["g"] = D.CHARS[sel[0]].g
		if round_winner < 0:
			ui.show_result(Lang.t("draw"), Lang.t("boss_draw", ba))
		else:
			ui.show_result(Lang.t("bwin_title" if bw else "blose_title"), Lang.t("bwin_text" if bw else "blose_text", ba))
		boss_mode = false
		boss_fight = false
		match_map = "canyon"
		reset_fighters()
	elif ph == "end" and pT > 3 and boss_fight and round_winner >= 0:
		# a surprise boss decides the match: beat it and the match is yours, lose to it and the match is lost
		_boss_match_over(round_winner == 0)
	elif ph == "end" and pT > 3 and boss_fight:
		# a draw with the surprise boss: the interrupted duel resumes
		if loading == null:
			Poki.gameplay_stop()
			loading = {t=0.0, ph="in", n=randi() % 20, done=0.0, back=true}
	elif ph == "end" and wins[1] >= 2 and not boss_fight and F[1].st == "win" and pT > 1.7:
		start_leave(F[1], F[0])
	elif ph == "end" and F[1].st == "leave" and not F[1].flee_done and pT < 7.0:
		pass
	elif ph == "end" and not boss_fight and pT > (3.0 if wins.max() >= 2 else 2.15):
		if (wins[0] >= 2 or wins[1] >= 2) and mp_playing:
			mp_over(wins)
		elif wins[0] >= 2 or wins[1] >= 2:
			ph = "over"
			Poki.gameplay_stop()
			var won: bool = wins[0] >= 2
			Haptics.play("win_match" if won else "lose_match")
			if won: add_bunty(D.REWARD.match)
			var args = names()
			args["s"] = "%d:%d" % [wins[0], wins[1]]
			args["g"] = D.CHARS[sel[0 if won else 1]].g
			ui.show_result(Lang.t("win_title" if won else "lose_title"), Lang.t("win_text" if won else "lose_text", args))
			reset_fighters()
		else:
			round_n += 1
			start_round()
	_parts_step(dt, false)
	for cl in calls: cl.t += dt
	calls = calls.filter(func(c): return c.t < 1.4)
	_pops_step(dt)
	if ph == "fight" and cut == null and grab == null and fin == null:
		_update_proj(dt)
	_update_arena(dt)
	for sw in shock: sw.t += dt
	shock = shock.filter(func(q): return q.t < .6)

func _pops_step(dt: float) -> void:
	for p in pops:
		p.t += dt; p.y -= 40 * dt
	pops = pops.filter(func(p): return p.t < 1.2)

## Sparks, dust, chunks and drops of liquid. guest: player 2's device moves them itself; the puddles they leave
## come from the host.
func _parts_step(dt: float, guest: bool) -> void:
	for p in parts:
		p.t += dt
		p.x += p.vx * dt
		p.y += p.vy * dt
		if p.k == "liq" and p.y >= GY:
			p.t = p.l
			if guest: continue
			var found = null
			for q in puddles:
				if absf(q.x - p.x) < 30: found = q; break
			if found != null:
				found.w = min(60.0, found.w + 1.5); found.life = 8.0
			elif puddles.size() < 12:
				puddles.append({x=p.x, w=6.0, life=8.0, c=p.c, rain=p.get("rain", false)})
			if p.get("rain", false):
				_paint_rainbow(p.x)
			continue
		if p.k == "cloud":
			p.vx *= .95; p.vy *= .95
		elif p.k == "crow":
			p.vy = lerpf(p.vy, -140.0, dt * 2.0)
		elif p.k == "plus":
			p.vy = -70.0
		elif p.k == "bubble":
			p.vy = -90.0
			p.x += sin(p.t * 9.0) * 12.0 * dt
			if p.y < GY + Sea.WATER_Y: p.t = p.l   # pops at the surface
		elif p.k == "conf":
			p.vx *= exp(-2.5 * dt)
			p.vy = lerpf(p.vy, 90.0, min(1.0, dt * 2.5))
			p.x += sin(p.t * 6.0 + p.ph) * 40.0 * dt
			p.r += dt * 9.0
		else:
			p.vy += (1200.0 if p.k == "chunk" else 900.0) * dt
		if (p.k == "chunk" or p.k == "coco") and p.y > GY - (8.0 if p.k == "coco" else 0.0):
			p.y = GY - (8.0 if p.k == "coco" else 0.0); p.vy *= -.3; p.vx *= .6
	parts = parts.filter(func(p): return p.t < p.l)
	if guest: return
	for q in puddles: q.life -= dt
	puddles = puddles.filter(func(q): return q.life > 0)

func _process(delta: float) -> void:
	var dt: float = min(.033, delta)
	var rdt = dt
	if not paused:
		if stopper < 0: now += delta
		if slow > 0 and stopper < 0:
			slow -= dt; dt *= .3
		if mp_playing and Net.is_client(): guest_step(rdt)
		elif hitstop > 0: hitstop -= dt
		else: step(dt)
		if mp_playing and Net.is_host(): _send_snap()
		shake *= exp(-rdt * 12)
		white = max(0.0, white - rdt)
		blur.t = max(0.0, blur.t - rdt)
		var c = cut if cut != null else (grab if grab != null else fin)
		var zt = 1.0
		if ph == "voyage": zt = 1.0 + .3 * smoothstep(0.0, 1.6, sea.voyage_t)
		if cut != null: zt = 1.45 if cut.stage == "combo" else 1.18
		elif grab != null: zt = 1.5
		elif fin != null: zt = 1.4
		zoom += (zt - zoom) * (1.0 - exp(-rdt * 6))
		lb += ((50.0 if c != null else 0.0) - lb) * (1.0 - exp(-rdt * 8))
		var in_cine: bool = c != null or ph in ["boss_in", "voyage"]
		cine += ((1.0 if in_cine else 0.0) - cine) * (1.0 - exp(-rdt * 7))
		obj_a += ((0.0 if c != null else 1.0) - obj_a) * (1.0 - exp(-rdt * 5))
		var hide_pad: bool = pad_hidden()
		pad_a += ((0.0 if hide_pad else 1.0) - pad_a) * (1.0 - exp(-rdt * 7))
		dim += ((.53 if (cut != null and cut.stage == "combo") else 0.0) - dim) * (1.0 - exp(-rdt * 7))
		var mx: float = grab.d.x if grab != null else (fin.d.x if fin != null else _mid_x())
		var hw = W / (2 * zoom)
		var hh = H / (2 * zoom)
		var vg: bool = ph == "voyage"
		if vg: mx = Sea.PLANK_X - 60
		zx += (clampf(mx if (c != null or vg) else W / 2, hw, W - hw) - zx) * (1.0 - exp(-rdt * (2.5 if vg else 8.0)))
		zy += (clampf(GY - 120 if c != null else (H / 2 - 30 if vg else H / 2), hh, H - hh) - zy) * (1.0 - exp(-rdt * (2.5 if vg else 8.0)))
		cam_x += (clampf(_mid_x(), 0, W) - cam_x) * (1.0 - exp(-rdt * 3))
	Fighter.dress(F)
	_bars_step(delta)
	_upd_day()
	_apply_camera()
	_apply_light()
	_ambient()
	bg.queue_redraw()
	# Hamilion's arena crossfade: the old arena on top, fading out over 1.8 s
	if view_k < 1.0:
		view_k = minf(1.0, view_k + delta / 1.8)
	bg2.visible = view_k < 1.0 and view_from != ""
	if bg2.visible:
		bg2.modulate.a = 1.0 - smoothstep(0.0, 1.0, view_k)
		bg2.queue_redraw()
	fworld.queue_redraw()
	pworld.queue_redraw()
	under_n.queue_redraw()
	fx.queue_redraw()
	overlay.queue_redraw()
	Render.Ink.paper(self)
	hud.modulate.a = (1.0 - cine) * (smoothstep(0, .2, pT) if ph == "intro" else 1.0)
	hud.queue_redraw()
	if ui: ui.tick()

## Health bars: the shown health glides to the real one, a hit turns the bar dark red and the colour recovers.
## Worked out on each device from the fighters' health, so it is as smooth for player 2.
var bars := {}
func bar_of(f) -> Dictionary:
	if not bars.has(f.i): bars[f.i] = {hp=float(f.hp), was=float(f.hp), hit=0.0, red=0.0, low=0.0, max=float(f.hpmax)}
	return bars[f.i]

func _bars_step(dt: float) -> void:
	for f in F:
		var b := bar_of(f)
		var hp: float = maxf(0.0, f.hp)
		if b.max != float(f.hpmax):   # another body (a Deimas form, a boss): no slide between two scales
			b.max = float(f.hpmax); b.hp = hp; b.was = hp
		var lost: float = b.was - hp
		if lost > .25: b.hit = minf(1.0, b.hit + .35 + lost / 25.0)
		b.was = hp
		b.hit = maxf(0.0, b.hit - dt * 1.15)
		b.red += (smoothstep(0.0, .8, b.hit) - b.red) * (1.0 - exp(-dt * 13.0))
		b.low += (1.0 - smoothstep(.18, .5, hp / maxf(1.0, f.hpmax)) - b.low) * (1.0 - exp(-dt * 5.0))
		b.hp += (hp - b.hp) * (1.0 - exp(-dt * 11.0))
		if absf(hp - b.hp) < .05: b.hp = hp
		# 20 HP and less (a boss: a fifth of its health): the sorest part of the body turns red
		var weak: bool = hp <= (maxf(20.0, f.hpmax * .2) if f.boss else 20.0) and f.st != "leave" and ph in ["fight", "end", "clash"]
		f.sore_k += ((1.0 if weak else 0.0) - f.sore_k) * (1.0 - exp(-dt * 4.0))

## Where the fight is: between the two fighters (co-op: the boss and the players still standing).
func _mid_x() -> float:
	if coop and F.size() > 2:
		var xs = [F[1].x]
		for p in [F[0], F[2]]:
			if p.hp > 0 and not p.hidden: xs.append(p.x)
		var sx := 0.0
		for x in xs: sx += x
		return sx / xs.size()
	return (F[0].x + F[1].x) / 2

func _apply_camera() -> void:
	var hw = W / (2 * zoom)
	var hh = H / (2 * zoom)
	var cpos = Vector2(clampf(zx, hw, W - hw), clampf(zy, hh, H - hh))
	var cam = Transform2D(0, Vector2(zoom, zoom), 0, Vector2(W / 2, H / 2)) * Transform2D(0, -cpos)
	if map == "ship":
		# the whole world rocks around the middle of the deck
		var piv = Vector2(W / 2, GY)
		cam = Transform2D(sea.tilt, piv + Vector2(0, sea.heave)) * Transform2D(0, -piv) * cam
	world.transform = cam
	if not paused:
		shake_offset = Vector2((randf() - .5) * shake, (randf() - .5) * shake) if shake > .3 else Vector2.ZERO
	var cam_s = Transform2D(0, shake_offset) * cam
	fx.transform = cam_s
	# fighter layer: rendered at the real screen resolution for crisp edges
	var sc: float = clampf(get_viewport().get_final_transform().get_scale().x, 1.0, 2.0)
	if absf(sc - sub_scale) > .01 or sub.size.x != int(ceil(W * sc)):
		sub_scale = sc
		sub.size = Vector2i(int(ceil(W * sc)), int(ceil(H * sc)))
		fsprite.scale = Vector2(1.0 / sc, 1.0 / sc)
	fworld.transform = Transform2D(0, Vector2(sub_scale, sub_scale), 0, Vector2.ZERO) * cam_s
	if psub.size != sub.size:
		psub.size = sub.size
		psprite.scale = fsprite.scale
	pworld.transform = Transform2D(0, Vector2(sub_scale, sub_scale), 0, Vector2.ZERO) * cam
	under_n.transform = cam
	blur_rect.visible = blur.t > 0
	if blur.t > 0:
		var sp: Vector2 = cam * Vector2(blur.x, blur.y)
		blur_mat.set_shader_parameter("center", sp / Vector2(W, H))
		blur_mat.set_shader_parameter("strength", .13 * blur.s * blur.t / .2)

func _upd_day() -> void:
	if map != "canyon":
		T = (D.HELL if map == "hell" else D.MAPS[map]).duplicate(true)
		T["night"] = 0.0
		day = {name=map, p=day_p, sun=null, moon=null}
		return
	var p = fposmod(day_p, 3.0)
	var i = int(floor(p))
	var fr = p - i
	var x = clampf((fr - .55) / .45, 0, 1)
	var k = x * x * (3 - 2 * x)
	var A: Dictionary = D.TODS[D.TORD[i]]
	var B: Dictionary = D.TODS[D.TORD[(i + 1) % 3]]
	T = {}
	for key in A:
		var va = A[key]
		var vb = B[key]
		if va is Color:
			T[key] = va.lerp(vb, k)
		elif va is Array:
			var arr = []
			for j in va.size(): arr.append(va[j].lerp(vb[j], k))
			T[key] = arr
		else:
			T[key] = va + (vb - va) * k
	var night: float = (1.0 - k if D.TORD[i] == "night" else 0.0) + (k if D.TORD[(i + 1) % 3] == "night" else 0.0)
	T["night"] = night
	day = {name=D.TORD[i] if k < .5 else D.TORD[(i + 1) % 3], p=p}
	if night > .5: day.name = "night"
	# sun and moon positions (same paths as the HTML version)
	var s = fmod(p + .4, 3.0) / 2.0
	day["sun"] = Vector2(120 + s * 760, 480 - sin(s * PI) * 260) if s <= 1.0 else null
	var m = fmod(p - 1.4 + 3.0, 3.0) / 1.8
	day["moon"] = Vector2(120 + m * 760, 480 - sin(m * PI) * 380) if m <= 1.0 else null
	if ph == "boss_in" or (loading != null and loading.get("boss", false)):
		_tint_boss(1.0 if loading != null else smoothstep(.0, 1.0, (pT - .3) / 2.8))

## Smoothly repaints the arena towards the coming boss's colour (burgundy for Inferno, ice blue for Frost…).
func _tint_boss(k: float) -> void:
	var c: Color = D.char_of(boss_id).tint
	var to = {gr=[c, c.darkened(.3), c.darkened(.6)],
		sky=[c.darkened(.85), c.darkened(.7), c.darkened(.45), c.darkened(.15)],
		far=c.darkened(.5), mid=c.darkened(.65), strata=c.darkened(.2), rock=c.darkened(.7),
		cac=c.darkened(.7), cacL=c.darkened(.55), cloud=Color(c.darkened(.6), .7), dust=Color(c.lightened(.2), .35),
		amb=Color(1, 1, 1).lerp(c.lightened(.5), .4), rim=c.lightened(.4), shade=c.darkened(.7)}
	for key in to:
		if not T.has(key): continue
		if to[key] is Array:
			var arr = []
			for j in to[key].size(): arr.append(T[key][j].lerp(to[key][j], k))
			T[key] = arr
		else:
			T[key] = T[key].lerp(to[key], k)
	T["star"] = T.star * (1.0 - k)
	T["bird"] = T.bird * (1.0 - k)
	T["rim_k"] = lerpf(T.rim_k, 1.0, k)

func _apply_light() -> void:
	_apply_light_main()
	# the objects layer is lit exactly like the fighters, plus its own fade, dim and sheen
	for k in ["ambient", "rim_color", "rim_strength", "light_dir", "shade_color", "edge_px", "fire_uv", "fire_color", "fire_strength", "aspect"]:
		prop_mat.set_shader_parameter(k, light_mat.get_shader_parameter(k))
	prop_mat.set_shader_parameter("layer_alpha", obj_a)
	prop_mat.set_shader_parameter("layer_dim", clampf(dim, 0, 1))
	prop_mat.set_shader_parameter("sheen", .55 * (1.0 - T.get("night", 0.0) * .6))
	prop_mat.set_shader_parameter("sheen_t", now)

func _apply_light_main() -> void:
	light_mat.set_shader_parameter("fire_color", Vector3(1.0, .62, .28))
	if map != "canyon":
		var fl = .85 + .15 * sin(now * 5.0) * sin(now * 2.3)
		var gc: Color = T.glow_c
		light_mat.set_shader_parameter("fire_color", Vector3(gc.r, gc.g, gc.b))
		light_mat.set_shader_parameter("ambient", Vector3(T.amb.r, T.amb.g, T.amb.b))
		light_mat.set_shader_parameter("rim_color", Vector3(T.rim.r, T.rim.g, T.rim.b))
		light_mat.set_shader_parameter("rim_strength", T.rim_k * fl)
		light_mat.set_shader_parameter("shade_color", Vector3(T.shade.r, T.shade.g, T.shade.b))
		light_mat.set_shader_parameter("light_dir", T.ldir.normalized())
		light_mat.set_shader_parameter("edge_px", 2.5 * sub_scale * zoom)
		light_mat.set_shader_parameter("fire_uv", (world.transform * T.glow) / Vector2(W, H))
		light_mat.set_shader_parameter("fire_strength", T.glow_k * fl)
		if flash_t > 0:
			light_mat.set_shader_parameter("ambient", Vector3(1.4, 1.45, 1.6))
		return
	var mid = Vector2((F[0].x + F[1].x) / 2, GY - 110)
	var dir = Vector2(-.35, -1.0)
	var night: float = T.night
	var sun_d = Vector2(-.35, -1.0)
	var moon_d = Vector2(.4, -1.0)
	if day.sun != null: sun_d = (day.sun - mid).normalized()
	if day.moon != null: moon_d = (day.moon - mid).normalized()
	dir = sun_d.lerp(moon_d, night)
	if dir.length() < .1: dir = Vector2(0, -1)
	light_mat.set_shader_parameter("ambient", Vector3(T.amb.r, T.amb.g, T.amb.b))
	light_mat.set_shader_parameter("rim_color", Vector3(T.rim.r, T.rim.g, T.rim.b))
	light_mat.set_shader_parameter("rim_strength", T.rim_k)
	light_mat.set_shader_parameter("shade_color", Vector3(T.shade.r, T.shade.g, T.shade.b))
	light_mat.set_shader_parameter("light_dir", dir.normalized())
	light_mat.set_shader_parameter("edge_px", 2.5 * sub_scale * zoom)
	var fire_screen: Vector2 = world.transform * D.FIRE_POS
	light_mat.set_shader_parameter("fire_uv", fire_screen / Vector2(W, H))
	var flick = .85 + .15 * sin(now * 17.0) * sin(now * 7.3)
	light_mat.set_shader_parameter("fire_strength", T.fire * flick)

# ======================= draw callbacks =======================
func _draw_bg() -> void:
	_draw_arena_as(bg, view_map)

## Over the new arena, the old one fading out (Hamilion's fight).
func _draw_bg2() -> void:
	_draw_arena_as(bg2, view_from)

## Draws an arena's background on a node. Only the picture changes: the fight keeps its own map
## (its hazards, the ship, the sea) whatever is drawn.
func _draw_arena_as(node: Node2D, m: String) -> void:
	var real: String = map
	if m != "" and (m in Maps.ids()):
		map = m
	Render.background(self, Pen.new(node))
	map = real

## Hamilion changed its skin: the arena glides to the copied boss's arena, or, when it turns back into
## itself, to the next arena of the tour, so a long fight passes through all of them.
func _shift_view(form: String) -> void:
	var cur: String = view_map if view_map != "" else map
	var to: String
	if form != "":
		to = D.char_of(D.MIMIC_ID[form]).arena
	else:
		if view_tour.is_empty():
			view_tour = Maps.ids()
			view_tour.shuffle()
		to = view_tour.pop_front()
		if to == cur and not view_tour.is_empty(): to = view_tour.pop_front()
	if to == cur:
		return
	view_from = cur
	view_map = to
	view_k = 0.0

## Hamilion is beaten: the arena glides back home.
func _view_home() -> void:
	if view_map != "" and view_map != map:
		view_from = view_map
		view_map = map
		view_k = 0.0

func _draw_fighters() -> void:
	var pn = Pen.new(fworld)
	Deimas.echoes(self, pn)
	var order = [F[0], F[1]] if (F[1].atk != "" or F[1].st == "ult") else [F[1], F[0]]
	if F.size() > 2:
		order.insert(1, F[2])
	for f in order:
		_draw_fighter(pn, f)

func _draw_fighter(pn, f) -> void:
	if f.trail.size() > 0:
		var save = {x=f.x, y=f.y, face=f.face, koA=f.koA, pose=f.pose, flash=f.flash}
		for i in f.trail.size():
			var g: Dictionary = f.trail[i]
			f.x = g.x; f.y = g.y; f.face = g.face; f.koA = g.koA; f.pose = g.pose; f.flash = 0.0
			pn.alpha = .1 + i * .06
			Art.fighter(pn, f, true)
		f.x = save.x; f.y = save.y; f.face = save.face; f.koA = save.koA; f.pose = save.pose; f.flash = save.flash
	var wb: float = Specials.water_body(f)
	if wb < 1.0:
		# Aquarius as water: a puddle, then a column that gathers back into the body from the feet up
		Art.puddle(pn, f, wb, now)
		if wb > 0.0:
			var foot = Vector2(f.x, GY + f.y)
			pn.push(Transform2D(0, Vector2(1.0 - (1.0 - wb) * .35, wb), 0, foot) * Transform2D(0, -foot))
			pn.alpha = .35 + .65 * wb
			Art.fighter(pn, f, false)
			pn.pop()
			pn.alpha = 1.0
		return
	pn.alpha = clampf(f.sp.get("cloak", 1.0), 0, 1) if f.st == "enter" else 1.0
	Art.fighter(pn, f, false)
	pn.alpha = 1.0

func _draw_fx() -> void:
	Render.effects(self, Pen.new(fx))

func _draw_overlay() -> void:
	Render.overlay(self, Pen.new(overlay))
	Deimas.hud(self, Pen.new(overlay), Render.text)


# ======================= boss: Inferno =======================
## Summon cinematic (about 3.6 s): the ground cracks open, the rival is lifted and floats away,
## the canyon slowly turns burgundy, then the hell loading screen wipes in.
func boss_summon() -> void:
	_save_duel()
	_clear_attacks()
	Haptics.play("quake")
	boss_id = boss_plan.get("id", D.BOSS_ID)
	ph = "boss_in"
	pT = 0.0
	boss_seen = true
	drops = []
	# only Inferno comes up through the ground; the sea bosses boil up out of the sea, the rest tear the sky open
	var bk: String = D.char_of(boss_id).key
	var kind: String = "lava" if bk == "boss" else ("sea" if bk in ["shark", "captain"] else "sky")
	say("warn_" + kind, {}, "warn")
	sfx("roar")
	sfx("thud", null, 4.0)
	shake = 12
	var a = F[0]
	var b = F[1]
	var cx = (a.x + b.x) / 2.0
	var cracks = []
	for i in (9 if kind == "lava" else 0):
		var dir = -1.0 if i % 2 == 0 else 1.0
		var pts = PackedVector2Array([Vector2(cx + dir * randf() * 20, GY - 2)])
		var ang = (randf() - .5) * .5
		var n = 6 + randi() % 5
		for j in n:
			ang += (randf() - .5) * .9
			var last = pts[pts.size() - 1]
			var nx = last.x + dir * (26 + randf() * 34)
			var ny = clampf(last.y + sin(ang) * 22 + (i - 4) * 1.6, GY - 26, GY + 60)
			pts.append(Vector2(nx, ny))
		cracks.append({pts=pts, d=i * .09 + randf() * .15, w=3.0 + randf() * 3.0})
	quake = {cracks=cracks, cx=cx, phase=0, geyser=0.0, kind=kind, tint=D.char_of(boss_id).tint, acc=D.char_of(boss_id).acc}
	for f in F:
		f.atk = ""
		f.extra = null
		f.vx = 0.0
		if f.st != "ko":
			set_st(f, "idle")
	if kind == "lava":
		chunks(cx, GY - 6, Color("#6b3a24"), 10)
		puff(cx, 18)
	else:
		flash_t = .15

func _quake_step(dt: float) -> void:
	var a = F[0]
	var b = F[1]
	shake = max(shake, 3.0 + 4.0 * min(1.0, pT / 1.5))
	# phase 1: the player is thrown back, the rival is lifted off the ground
	if quake.phase == 0 and pT > .35:
		quake.phase = 1
		var away = -1.0 if a.x < b.x else 1.0
		set_st(a, "hurt")
		a.hurt_v = "low"
		a.stun = .7
		a.vx = away * 340.0
		a.vy = -260.0
		b.flee_dir = -away
		set_st(b, "float")
		b.vy = 0.0
		sfx("ult", b)
		callout(b, Lang.t("boss_gone"), Color("#ff9b6b"))
	# sky / sea: the portal pulls dust and spray up into it
	if quake.get("kind", "lava") != "lava":
		var pc := Vector2(quake.cx, 130.0)
		if randf() < dt * 40:
			var sx: float = randf() * W
			var col: Color = Color(.8, .93, 1, .8) if quake.kind == "sea" else Color(quake.acc, .8)
			parts.append({x=sx, y=GY - 6, vx=(pc.x - sx) * .5, vy=-420 - randf() * 200, l=1.2, t=0.0, c=col, k="spark"})
		if randf() < dt * 3:
			flash_t = .08
			sfx("boom", pc, -16.0)
	# geysers of lava burst from the crack ends
	if pT > .6 and quake.get("kind", "lava") == "lava":
		quake.geyser -= dt
		if quake.geyser <= 0:
			quake.geyser = .12 + randf() * .15
			var c = quake.cracks[randi() % quake.cracks.size()]
			var e: Vector2 = c.pts[c.pts.size() - 1]
			sparks(e.x, e.y, Color(1, .55, .12), 10, 1.0 if randf() < .5 else -1.0, 1.2)
			for i in 4:
				parts.append({x=e.x, y=e.y, vx=(randf() - .5) * 90, vy=-260 - randf() * 260, l=1.0, t=0.0, c=Color(1, .4 + randf() * .3, .1), r=randf() * 6, w=4 + randf() * 5, k="chunk"})
			if randf() < .3:
				sfx("boom", e, -10.0)
	if randf() < dt * 6:
		chunks(randf() * W, GY, Color("#5a2a1c"), 1)
	# phase 2: the hell loading screen wipes in, the map switches behind it
	if pT > 3.3 and loading == null and quake.phase == 1:
		quake.phase = 2
		Poki.gameplay_stop()
		loading = {t=0.0, ph="in", n=0, done=0.0, boss=true}

func boss_enter() -> void:
	var ch: Dictionary = D.char_of(boss_id)
	map = ch.arena
	boss_fight = true
	white = .9
	shake = 18
	var boss = Fighter.new(1, boss_id)
	boss.x = 740.0 if ch.arena != "ship" else 700.0
	if not boss_mode:
		boss.hpmax = F[1].hpmax * 2.0      # twice the enemy it replaces
	if coop:
		boss.hpmax *= 2.0                   # two players: twice the health
	boss.hp = boss.hpmax
	boss.lag = boss.hpmax
	boss.boots = 99999.0 if boss.bkey == "boss" else 0.0
	boss.sp_cd = 3.0
	boss.sp2_cd = 6.0
	F[1] = boss
	var p = F[0]
	p.hp = p.hpmax
	p.lag = p.hpmax
	p.leak = 0.0
	p.x = 240.0
	p.vx = 0.0
	p.atk = ""
	set_st(p, "idle")
	if coop:
		var q = F[2]
		q.hp = q.hpmax; q.lag = q.hpmax; q.leak = 0.0
		q.x = 140.0; q.vx = 0.0; q.atk = ""
		set_st(q, "idle")
		p.x = 270.0
		boss_tgt = 0
		coop_down = {}
	drops = []
	quake = {}
	view_map = ""; view_from = ""; view_k = 1.0; view_tour = []
	max_uses = 0
	max_cd = 0.0
	props = _make_props(map)
	spikes = []; strikes = []; pilot = null; boxes = []; turrets = []; golems = []; waves = []; shells = []
	spfx = []; clash = null
	for pr in proj: Sfx.stop(pr.snd)
	proj = []
	parts = []; puddles = []
	cut = null; grab = null; fin = null; fin_fx = []; lizard = null
	ult_used = false; ult_ko = false
	timer = 90.0 if boss_mode else 60.0
	ph = "intro"; pT = 0.0; msg = ""
	drop_t = 1.5
	b_blk = 0.0; b_cont = 0.0
	ai = {cd=.8, mv="none", blk=0.0, read="", counter=0.0, mode="", mode_t=0.0, pend=null}
	_start_enter(boss)

# ======================= boss entrances =======================
## Every boss arrives its own way while the round intro plays: none of them just climbs out of the ground.
const ENTER_T := {"boss": 1.5, "frost": 1.6, "shade": 1.5, "thunder": 1.6, "chameleon": 1.5, "confetti": 1.5, "shark": 1.7, "captain": 1.6}

func _start_enter(b) -> void:
	var tx: float = b.x
	b.sp = {tx=tx, ent=b.bkey}
	set_st(b, "enter")
	b.face = -1.0
	b.vx = 0.0; b.vy = 0.0
	match b.bkey:
		"boss":       # a burning meteor
			b.x = tx + 360.0; b.y = -760.0
		"frost":      # a blizzard whirls and freezes into a block of ice that shatters
			b.hidden = true
		"shade":      # a flock of crows gathers into the ninja
			b.hidden = true
		"thunder":    # comes down on its rocket jets
			b.y = -620.0
		"chameleon":  # was there all along: uncloaks
			b.sp["cloak"] = 0.0
		"confetti":   # fired out of a circus cannon
			b.x = W + 60.0; b.y = -120.0
		"shark":      # a fin cuts in from the sea, then the shark leaps out
			b.hidden = true
			b.x = W + 60.0
		"captain":    # swings in on a rope from the rigging
			b.x = W + 40.0; b.y = -300.0
			b.sp["anchor"] = Vector2(tx + 60.0, -560.0)
	white = .0
	shake = 4

func _enter_step(f, o, dt: float) -> void:
	var tx: float = f.sp.tx
	var t: float = f.t
	var dur: float = ENTER_T.get(f.bkey, 1.5)
	f.vx = 0.0
	match f.bkey:
		"boss":
			var k: float = clampf(t / .7, 0, 1)
			if k < 1.0:
				f.x = lerpf(tx + 360.0, tx, k)
				f.y = lerpf(-760.0, 0.0, k * k)
				f.vy = 0.0
				f.koA = 0.0
				for i in 3:
					parts.append({x=f.x + (randf() - .5) * 60, y=GY + f.y - 100 + (randf() - .5) * 80, vx=200.0 + randf() * 120, vy=-260.0 - randf() * 100, l=.5, t=0.0, c=Color(1, .4 + randf() * .4, .1), k="spark"})
				if randf() < dt * 30:
					parts.append({x=f.x + 40, y=GY + f.y - 120, vx=120.0, vy=-200.0, l=.8, t=0.0, c=Color(.2, .12, .1, .6), cl=10.0, k="cloud"})
			elif not f.sp.get("hit", false):
				f.sp["hit"] = true
				f.y = 0.0
				shake = 22; white = .6
				sfx("boom", f); sfx("roar", f)
				chunks(f.x, GY - 6, Color("#6b3a24"), 14)
				sparks(f.x, GY - 20, Color(1, .55, .12), 40, 1.0, 6.3)
				puff(f.x, 18)
				shock.append({x=f.x, t=0.0})
		"frost":
			if t < 1.0 and randf() < dt * 60:
				var ang = randf() * TAU
				var rr = 140.0 * (1.0 - t)
				parts.append({x=tx + cos(ang) * rr, y=GY - 110 + sin(ang) * rr * .6, vx=-sin(ang) * 260, vy=cos(ang) * 160, l=.5, t=0.0, c=Color(.9, .97, 1, .9), k="spark"})
			if t >= 1.0 and f.hidden:
				f.hidden = false
				white = .4; shake = 14
				sfx("snap", f); sfx("boom", f, -6.0)
				for k2 in 3:
					chunks(f.x, GY - 40 - k2 * 60, Color("#bff4ff"), 6)
				sparks(f.x, GY - 120, Color.WHITE, 30, 1.0, 6.3)
		"shade":
			if t < 1.0 and randf() < dt * 40:
				var side: float = 1.0 if randf() < .5 else -1.0
				parts.append({x=tx + side * (420 + randf() * 200), y=GY - 120 - randf() * 220, vx=-side * (520 + randf() * 200), vy=(randf() - .5) * 120, l=.8, t=0.0, c=Color("#1a1420"), k="crow", ph=randf() * 6.0})
			if t >= 1.0 and f.hidden:
				f.hidden = false
				_smoke(f.x, GY - 90, 18)
				sfx("whoosh", f); sfx("laugh", f, -6.0)
		"thunder":
			var k3: float = clampf(t / 1.2, 0, 1)
			if k3 < 1.0:
				f.y = lerpf(-620.0, 0.0, 1.0 - pow(1.0 - k3, 2.2))
				f.vy = 0.0
				for d2 in [-1.0, 1.0]:
					parts.append({x=f.x + d2 * 22 + 10, y=GY + f.y - 170, vx=d2 * 30.0, vy=420.0 + randf() * 120, l=.25, t=0.0, c=Color(1, .7 + randf() * .3, .3), k="spark"})
				if randf() < dt * 20:
					parts.append({x=f.x, y=GY + f.y - 120, vx=(randf() - .5) * 60, vy=120.0, l=.6, t=0.0, c=Color(.8, .8, .85, .5), cl=8.0, k="cloud"})
				if int(t * 8) != int((t - dt) * 8): sfx("whoosh", f, -12.0)
			elif not f.sp.get("hit", false):
				f.sp["hit"] = true
				f.y = 0.0
				shake = 16; sfx("thud", f); sfx("roar", f)
				puff(f.x, 16)
		"chameleon":
			f.sp["cloak"] = smoothstep(.1, 1.1, t)
			if t < 1.1 and randf() < dt * 30:
				sparks(f.x + (randf() - .5) * 70, GY - 30 - randf() * 200, f.ch.acc, 1, 1.0, 6.3)
			if t >= 1.1 and not f.sp.get("hit", false):
				f.sp["hit"] = true
				sfx("laugh", f)
		"confetti":
			if t < .25:
				f.y = -120.0; f.vy = 0.0
			elif not f.sp.get("shot", false):
				f.sp["shot"] = true
				sfx("boom", Vector2(W - 20, GY - 120))
				_confetti(W - 30, GY - 140, 40, 420.0)
				shake = 10
			if t >= .25 and not f.sp.get("hit", false):
				var k4: float = clampf((t - .25) / .7, 0, 1)
				f.x = lerpf(W + 60.0, tx, k4)
				f.y = min(0.0, -120.0 - sin(k4 * PI) * 220.0 + k4 * 120.0)
				f.vy = 0.0
				f.spin_a = 0.0
				if k4 >= 1.0 and not f.sp.get("hit", false):
					f.sp["hit"] = true
					f.y = 0.0
					shake = 12; sfx("thud", f); sfx("laugh", f)
					_confetti(f.x, GY - 120, 60, 460.0)
					puff(f.x, 10)
		"shark":
			if t < .9:
				f.x = lerpf(W + 60.0, tx + 40.0, t / .9)
				if randf() < dt * 30:
					parts.append({x=f.x + 20, y=GY - 4, vx=80.0, vy=-80.0 - randf() * 60, l=.4, t=0.0, c=Color(.8, .93, 1, .9), k="spark"})
			elif f.hidden:
				f.hidden = false
				f.vy = -860.0
				f.sp["leap"] = true
				sfx("splash", f); sfx("chomp", f)
				for i in 24:
					parts.append({x=f.x + (randf() - .5) * 60, y=GY - 6, vx=(randf() - .5) * 300, vy=-300 - randf() * 400, l=.9, t=0.0, c=Color(.8, .93, 1, .9), k="spark"})
				chunks(f.x, GY - 6, Color("#e2c98a"), 8)
			if f.sp.get("leap", false):
				f.x = lerpf(f.x, tx, min(1.0, dt * 4.0))
		"captain":
			# a pendulum on a rope tied high in the rigging
			var a0: Vector2 = f.sp.anchor
			var k5: float = clampf(t / 1.05, 0, 1)
			var ang0: float = (Vector2(W + 40.0, -300.0) - a0).angle()
			var ang1: float = PI / 2 + .35
			var ang: float = lerpf(ang0, ang1, 1.0 - pow(1.0 - k5, 2.0))
			var L: float = (Vector2(W + 40.0, -300.0) - a0).length()
			var p: Vector2 = a0 + Vector2(cos(ang), sin(ang)) * L
			if k5 < 1.0:
				f.x = p.x; f.y = min(0.0, p.y); f.vy = 0.0
				if int(t * 6) != int((t - dt) * 6): sfx("whoosh", f, -10.0)
			elif not f.sp.get("hit", false):
				f.sp["hit"] = true
				f.sp["let_go"] = true
				f.vy = -200.0
				sfx("laugh", f)
			if f.sp.get("let_go", false):
				f.x = lerpf(f.x, tx, min(1.0, dt * 5.0))
				if f.y >= 0 and not f.sp.get("land", false):
					f.sp["land"] = true
					shake = 12; sfx("thud", f); puff(f.x, 10)
	if t >= dur and not f.hidden and f.y >= 0:
		f.sp = {}
		f.spin_a = 0.0
		set_st(f, "idle")
		f.face = 1.0 if o.x > f.x else -1.0

## The boss does not fall: it staggers, laughs and runs out of the arena.
func start_flee(o, f) -> void:
	o.hp = 0.0
	o.atk = ""
	o.leak = 0.0
	o.extra = null
	f.extra = null
	set_st(o, "flee")
	o.flee_dir = 1.0 if o.x >= f.x else -1.0
	o.vx = 0.0
	slow = .7; shake = 14; white = .25
	do_blur(o.x, GY - 120, 1.4)
	sfx("roar", o)
	sparks(o.x, GY - 150, Color(1, .5, .1), 30, -f.face, 6.3)
	callout(o, Lang.t("boss_cry"), Color("#ff7a1a"))

func start_throw(f) -> void:
	f.atk = "t"
	f.A = D.THROW_A
	f.t = 0.0
	f.hit_done = true
	f.released = false
	f.combo = 0
	f.buf = ""
	f.st = "atk"
	if f.y >= 0:
		f.vx *= .2

func release_throw(f, o) -> void:
	f.released = true
	var it = f.thr
	if it == null:
		if f.ch.get("zap", false):
			_launch(f, o, "zap")
			sfx("boom", f, -12.0)
		return
	_launch(f, o, it.type)
	it.n -= 1
	if it.n <= 0:
		remove_cur(f)

## Spawns a projectile from f's hand towards o. Arcing types (bomb, barrel) are aimed to land at o.
func _launch(f, o, typ: String, spread := 0.0) -> void:
	var spec: Dictionary = D.THROW[typ]
	var p0 = Vector2(f.x + f.face * 30, GY + f.y - 125)
	if f.sh_pos != Vector2.ZERO and not f.hidden:
		p0 = f.sh_pos + Vector2(f.face * 26, -6)
	var pr = {type=typ, x=p0.x, y=p0.y, vx=0.0, vy=0.0, g=spec.g, rot=0.0, spin=0.0, dm=spec.dm, t=0.0, dead=false, snd=null, owner=f.i}
	if spec.has("r"):
		var tf = .75
		pr.vx = clampf((o.x - p0.x) / tf, -700, 700)
		pr.vy = (GY - 30 - p0.y - .5 * spec.g * tf * tf) / tf
		pr.spin = 6.0 * f.face
	else:
		var dir = (Vector2(o.x, GY + o.y - 110) - p0).normalized().rotated(spread)
		if dir.x * f.face <= 0.2:
			dir = Vector2(f.face, -.05)
		pr.vx = dir.x * spec.v
		pr.vy = dir.y * spec.v - spec.g * .18
		pr.rot = atan2(pr.vy, pr.vx)
		pr.spin = 22.0 * f.face if typ in ["shuriken", "rock", "pot", "snowball"] else 0.0
	proj.append(pr)
	sfx("throw", f)
	if typ == "shuriken":
		pr.snd = Sfx.play("whirr", pr, -4.0)

func _update_proj(dt: float) -> void:
	for pr in proj:
		var v = near_foe(pr.owner, pr.x)
		pr.t += dt
		pr.vy += pr.g * dt
		pr.x += pr.vx * dt
		pr.y += pr.vy * dt
		if pr.type == "knives" or pr.type == "kunai" or pr.type == "rocket" or pr.type == "crow":
			pr.rot = atan2(pr.vy, pr.vx)
		else:
			pr.rot += pr.spin * dt
		match pr.type:
			"boomer":   # Hammer's club: flies out, slows, comes back to his hand
				pr.vx -= pr.dir * 1500.0 * dt
				pr.hit_cd -= dt
				var own = F[pr.owner]
				pr.y = lerpf(pr.y, GY + own.y - 100, 1.0 - exp(-4 * dt))
				if pr.vx * pr.dir < 0 and absf(pr.x - own.x) < 40:
					pr.dead = true
					sfx("blk", own, -6.0)
			"crow":
				pr.vy = sin(pr.t * 13.0 + pr.ph) * 90.0
			"rocket":
				if randf() < dt * 60:
					parts.append({x=pr.x - pr.vx * .02, y=pr.y, vx=(randf() - .5) * 30, vy=-20.0, l=.5, t=0.0, c=Color(.85, .85, .85, .5), cl=5.0, k="cloud"})
			"sparkball":
				if randf() < dt * 50:
					parts.append({x=pr.x + (randf() - .5) * 20, y=pr.y + (randf() - .5) * 20, vx=(randf() - .5) * 120, vy=(randf() - .5) * 120, l=.25, t=0.0, c=Color("#bff4ff"), k="spark"})
		if pr.dead:
			Sfx.stop(pr.snd)
			continue
		var spec: Dictionary = D.THROW[pr.type]
		if spec.has("r") and randf() < dt * 30:
			parts.append({x=pr.x, y=pr.y - 18, vx=(randf() - .5) * 30, vy=-40.0, l=.4, t=0.0, c=Color(.3, .3, .3, .5), cl=4.0, k="cloud"})
		var sc: float = v.ch.get("scale", 1.0)
		var hit: bool = not v.hidden and not (v.st in ["flee", "ko", "rise"]) and not (v.st in DEATH_STATES) and v.shield_t <= 0 and absf(pr.x - v.x) < 34 * sc and pr.y > GY + v.y - 185 * sc and pr.y < GY + v.y + 5
		if hit and v.st == "spec" and v.spk == "water" and pr.y < GY - 50:
			hit = false   # flies over the puddle
		if pr.type == "boomer" and pr.hit_cd > 0:
			hit = false
		if hit and v.st == "spec" and v.spk == "stance" and v.t < Specials.STANCE_T:
			# Guard's stance swats it away
			sparks(pr.x, pr.y, Color("#5ff3ff"), 12, -signf(pr.vx))
			sfx("blk", v)
			pr.dead = true
			Sfx.stop(pr.snd)
			continue
		if spec.has("r"):
			if hit or pr.y >= GY - 6:
				_explode(pr, v)
		elif hit:
			if v.st == "spec" and v.spk == "water":
				Specials.water_hit(self, v)
			if v.st == "block" and v.face == -signf(pr.vx) and not v.boss:
				sparks(pr.x, pr.y, Color("#8ffff0"), 8, -signf(pr.vx))
				sfx("blk", v)
				if v.i == 0: Haptics.feel(pr.type, "block", pr.dm)
			else:
				_proj_hit(v, pr.dm, pr, spec.get("stun", .22))
				if spec.has("slow"): v.slow_t = spec.slow
				sfx("clang" if pr.type != "snowball" else "p", v)
				if pr.type == "pot":
					chunks(pr.x, pr.y, Color("#b5653a"), 5)
				if pr.type == "snowball":
					puff(pr.x, 5)
				if pr.type == "coconut":
					_coco_hit(v, pr)
				if pr.type == "sparkball":
					sparks(pr.x, pr.y, Color("#bff4ff"), 20, 1.0, 6.3)
					fin_fx.append({k="bolt", a=Vector2(pr.x, pr.y), b=Vector2(v.x, GY + v.y - 40), t=0.0, l=.12, c=Color(.7, .95, 1), w=4.0})
				if pr.type == "rocket":
					sparks(pr.x, pr.y, Color(1, .6, .15), 22, 1.0, 6.3)
					puff(pr.x, 4)
					sfx("boom", v, -10.0)
				if pr.type == "anchor" and v.st == "hurt" and not v.boss:
					# hooked: dragged back towards the Captain
					v.vx = -signf(pr.vx) * 420.0
					v.vy = -160.0
					v.stun = max(v.stun, .6)
			if pr.type == "boomer":
				pr.hit_cd = .4   # passes through: it can hit again on the way back
			else:
				pr.dead = true
		elif pr.y > GY + 10 or pr.x < -80 or pr.x > W + 80 or pr.t > (4.0 if pr.type == "boomer" else 3.0):
			if pr.type == "pot" and pr.y > GY: chunks(pr.x, GY - 6, Color("#b5653a"), 4)
			pr.dead = true
		if pr.dead:
			Sfx.stop(pr.snd)
	proj = proj.filter(func(q): return not q.dead)

func _proj_hit(b, dm: float, pr: Dictionary, stun: float) -> void:
	if cut != null or b.st == "ult" or b.st in DEATH_STATES:
		return
	var src = F[pr.get("owner", 0)]
	var dir = 1.0 if pr.vx >= 0 else -1.0
	var spd: float = clampf(Vector2(pr.vx, pr.vy).length() / 1350.0, 0.0, 1.0)
	if b.i == 0: Haptics.feel(pr.type, "hurt", dm, spd, 0.0, "hurt")
	elif src.i == 0: Haptics.feel(pr.type, "hit", dm, spd, 0.0, "hit")
	b.hp -= dm
	b.flash = .1
	b.atk = ""
	if not (b.boss and b.st in BOSS_STATES):
		set_st(b, "hurt")
		b.hurt_v = "high"
		b.stun = stun
		b.vx = dir * 160
	if not b.ch.org:
		b.leak = 2.0
	pop(b.x, GY + b.y - 250, "-" + str(int(round(dm))), Color("#ffcf6b"))
	sparks(pr.x, pr.y, Color("#fff2b0"), 12, -dir)
	leak_splash(b, dir, 6)
	src.en = min(100.0, src.en + 6)
	add_ul(src, 2)
	shake = max(shake, 5.0)
	hitstop = .03
	if b.hp <= 0:
		knock_out(src, b)

func _explode(pr: Dictionary, b) -> void:
	pr.dead = true
	sfx("boom", Vector2(pr.x, pr.y))
	sparks(pr.x, pr.y, Color(1, .6, .15), 40, 1.0, 6.3)
	chunks(pr.x, pr.y, Color("#3a1410") if pr.type == "bomb" else Color("#8a5a32"), 6)
	puff(pr.x, 12)
	for i in 10:
		parts.append({x=pr.x, y=pr.y, vx=(randf() - .5) * 200, vy=-80 - randf() * 120, l=1.0, t=0.0, c=Color(.25, .2, .2, .7), cl=10.0, k="cloud"})
	white = max(white, .15)
	shake = max(shake, 12.0)
	do_blur(pr.x, pr.y, 1.2)
	var hit_b: bool = not b.hidden and not (b.st in ["flee", "ko"]) and not (b.st in DEATH_STATES) and b.shield_t <= 0 and absf(b.x - pr.x) < D.THROW[pr.type].r
	if hit_b:
		_proj_hit(b, pr.dm, pr, .5)
		b.vy = -280
	var me = F[0]
	if (not hit_b or b != me) and absf(me.x - pr.x) < D.THROW[pr.type].r * 4.0:
		Haptics.feel(pr.type, "near", pr.dm, 0.0, clampf(absf(me.x - pr.x) / (D.THROW[pr.type].r * 4.0), 0.0, 1.0))

## Positional ambience: campfire crackle at night, lava rumble on both sides in hell.
func _ambient() -> void:
	var k = .25 if paused else 1.0
	var fire_lvl = 0.0 if map == "hell" else T.fire * .6
	Sfx.room(map)
	Sfx.set_ambient("fire", "fire", D.FIRE_POS, fire_lvl * k)
	var lava = (.6 if map == "hell" else 0.0) * k
	Sfx.set_ambient("lava_l", "lava", Vector2(30, 520), lava)
	Sfx.set_ambient("lava_r", "lava", Vector2(930, 520), lava)


# ======================= Bunty, revive =======================
func add_bunty(n: int, f = null) -> void:
	if mp_playing:
		return
	bunty += n
	Save.set_value("bunty", bunty)
	if f != null:
		pop(f.x, GY + f.y - 245, "+" + Lang.bunty(n), Color("#ffd24a"))
	sfx("coin", f)

## Fighters with a price are locked until bought.
func owns(id: int) -> bool:
	return D.price(id) <= 0 or owned.has(id)

func buy_char(id: int) -> bool:
	var pr: int = D.price(id)
	if owns(id) or bunty < pr:
		return false
	bunty -= pr
	owned.append(id)
	Save.set_value("bunty", bunty)
	Save.set_value("owned", owned)
	return true

func can_revive() -> bool:
	return not mp_playing and (can_pay_revive() or Ads.has_video()) and revives < D.REVIVE_MAX and cut == null

func can_pay_revive() -> bool:
	return bunty >= D.REVIVE_PRICE

func offer_revive() -> void:
	_clear_attacks()
	ph = "revive"
	pT = 0.0
	msg = ""
	# while the player decides, the enemy backs off the body and taunts
	var b = F[1]
	if b.st in ["idle", "walk", "atk", "hurt", "block", "parry"] and not b.hidden:
		b.atk = ""
		b.extra = null
		set_st(b, "win")
		b.sp = {}
		b.win_v = [5, 3, 0, 4][randi() % 4]
		b.hop_t = .35

func decline_revive() -> void:
	if ph != "revive" or Ads.showing != "":
		return
	end_round(1, Lang.t("bwin_" + F[1].bkey if F[1].bkey != "boss" else "boss_won") if boss_fight else Lang.t("ko"))

## Touch / mouse buttons on the revive panel.
func revive_button(yes: bool) -> void:
	if ph != "revive" or pT < .3:
		return
	if yes: accept_revive()
	else: decline_revive()

## The other way up: a video ad instead of Bunty. The countdown stands still while it plays.
func revive_by_video() -> void:
	if ph != "revive" or pT < .3 or not Ads.has_video(): return
	Ads.watch(func(seen: bool):
		if ph != "revive": return
		if seen: accept_revive(true)
		else: pT = minf(pT, D.REVIVE_WAIT - 3.0))   # closed early: a moment to choose again

## After the player loses the match, the winner shows off and walks out of the arena.
func start_leave(f, o) -> void:
	f.atk = ""
	f.leave_v = 3 if map == "ship" else randi() % 3   # on a ship there is nowhere to walk to: over the side
	f.flee_dir = 1.0 if f.x >= o.x else -1.0
	f.flee_jump = false
	f.flee_done = false
	set_st(f, "leave")
	callout(f, Lang.t("leave_taunt"), f.ch.acc)

func accept_revive(by_video := false) -> void:
	if ph != "revive" or Ads.showing != "" or not (by_video or can_pay_revive()):
		return
	Haptics.play("revive")
	if not by_video:
		bunty -= D.REVIVE_PRICE
		Save.set_value("bunty", bunty)
	revives += 1
	var a = F[0]
	var b = F[1]
	if a.overboard or a.hidden:
		# went into the sea: pulled back aboard
		a.hidden = false
		a.overboard = false
		sea.falling = sea.falling.filter(func(q): return q.f != a)
		a.x = 480.0 + (randf() - .5) * 200.0
		a.y = 0.0
		sea.splash(a.x, 1)
	set_st(a, "rise")
	a.hp = a.hpmax * .5
	a.lag = a.hp
	a.leak = 0.0
	a.vx = 0.0
	a.shield_t = 2.6
	if b.st != "leap" and b.st != "flee":
		b.atk = ""
		set_st(b, "idle")
		b.vx = (1.0 if b.x > a.x else -1.0) * 360.0
	ph = "rise"
	pT = 0.0
	white = .35
	shake = 6
	sfx("rise", a)
	sfx("coin", a)
	callout(a, Lang.t("revived"), Color("#ffe14a"))

# ======================= boss leap =======================
func _leap_step(f, o, dt: float) -> void:
	var L: Dictionary = f.leap
	L.t += dt
	if L.ph == "prep":
		f.vx = 0.0
		L.tx = clampf(o.x, 60, 900)
		if randf() < dt * 30:
			sparks(f.x + (randf() - .5) * 60, GY - 4, Color(1, .5, .1), 2, 1.0 if randf() < .5 else -1.0, 2)
		if L.t >= D.LEAP.prep:
			# the target is locked at take-off: moving away now is the dodge
			L.ph = "air"
			L.t = 0.0
			var T = D.LEAP.air
			f.vx = (L.tx - f.x) / T
			f.vy = -1900.0 * T / 2.0
			f.face = 1.0 if L.tx > f.x else -1.0
			sfx("whoosh", f)
			puff(f.x, 10)
	elif L.t > .15 and f.y >= 0:
		_leap_land(f, o)

func _leap_land(f, o) -> void:
	f.leap = {}
	set_st(f, "idle")
	f.vx = 0.0
	f.leap_cd = randf_range(D.LEAP.cd_min, D.LEAP.cd_max)
	shake = 18
	puff(f.x, 20)
	chunks(f.x, GY - 4, Color("#3a1410"), 8)
	sparks(f.x, GY - 10, Color(1, .55, .15), 30, 1.0, 6.3)
	sfx("boom", f)
	sfx("thud", f)
	shock.append({x=f.x, t=0.0})
	do_blur(f.x, GY - 60, 1.2)
	var d = absf(o.x - f.x)
	if d < D.LEAP.r and o.y > -60 and o.st != "ko" and o.st != "rise" and o.shield_t <= 0:
		o.hp -= D.LEAP.dm
		o.atk = ""
		set_st(o, "hurt")
		o.hurt_v = "low"
		o.stun = .8
		o.vx = (1.0 if o.x >= f.x else -1.0) * 420.0
		o.vy = -380.0
		o.flash = .12
		pop(o.x, GY + o.y - 190, "-" + str(int(D.LEAP.dm)), Color("#ff5a3a"))
		callout(o, Lang.t("leap_hit"), Color("#ff7a1a"))
		hitstop = .08
		if o.hp <= 0:
			knock_out(f, o)
	elif d < 320 and o.st != "ko":
		callout(o, Lang.t("dodged"), Color("#8ffff0"))
		add_bunty(D.REWARD.dodge, o)

# ======================= real loading =======================
func _queue_warm() -> void:
	warm_q = [{k="f", id=sel[0]}, {k="f", id=sel[1]}]
	for bid in D.BOSS_IDS: warm_q.append({k="f", id=bid})
	for t in ["stick", "sword", "club", "dagger", "gloves", "boots", "knives", "shuriken", "bomb", "rock", "snowball", "pot", "barrel", "kunai"]:
		warm_q.append({k="d", t=t})
	warm_total = warm_q.size()

func _load_assets() -> void:
	Sfx.load_step(7000)
	if not warm_q.is_empty():
		warm_node.queue_redraw()

func load_progress() -> float:
	var n_s: int = Sfx.jobs_total()
	var done_s: float = Sfx.progress() * n_s
	return (done_s + (warm_total - warm_q.size())) / float(max(1, n_s + warm_total))

## Draws the next queued sprite once, off-screen (triangulation, materials, glyph caches).
func _draw_warm() -> void:
	if warm_q.is_empty():
		return
	var it: Dictionary = warm_q.pop_front()
	var pn = Pen.new(warm_node)
	if it.k == "f":
		var f = Fighter.new(1, it.id)
		f.x = -3000.0
		Art.fighter(pn, f, false)
	else:
		Art.drop(pn, {type=it.t, x=-3000.0, y=100.0, vy=0.0, rot=0.0, landed=true, life=10.0}, 0.0)

# ======================= arenas: objects, hazards =======================
const BOSS_STATES := ["cast", "vanish", "kunai", "rush", "stun", "call", "morph", "wind", "blast", "dive", "wavecall", "cannon", "anchor", "enter", "bull"]
const DEATH_STATES := ["shatter", "crows", "eject", "molt", "deflate", "sink", "plunge"]

func _make_props(m: String) -> Array:
	var out = []
	for p in D.PROPS.get(m, []):
		var q: Dictionary = p.duplicate()
		q["hz"] = D.HAZARD.has(q.type)
		q["broken"] = false
		q["taken"] = false
		q["rt"] = 0.0
		q["cd"] = 0.0
		q["wob"] = 0.0
		if q.type == "coconut":
			q["ft"] = -(.3 + randf() * .9)   # each round they drop from the palms, one after the other
		out.append(q)
	return out

func _near_pickable(f):
	if f.y < 0:
		return null
	var best = null
	var bd = 64.0
	for p in props:
		if p.hz or p.taken or p.get("ft", COCO_T) < COCO_T:   # a coconut still falling or rolling can't be picked
			continue
		var dd = absf(p.x - f.x)
		if dd < bd:
			bd = dd
			best = p
	return best

func _can_swap(f) -> bool:
	return ph == "fight" and not f.boss and f.hp > 0 and f.atk == "" and f.st in ["idle", "walk", "block"] and cut == null and grab == null and fin == null

## Q next to a rock / snowball / pot / barrel lifts it; Punch throws it.
func try_pickup(f) -> bool:
	if not _can_swap(f):
		return false
	var p = _near_pickable(f)
	if p == null:
		return false
	p.taken = true
	p.rt = D.PROP_RESPAWN
	var item = {type=p.type, hits=0, n=D.THROW[p.type].n}
	f.inv.append(item)
	f.cur = f.inv.size() - 1
	f.equip()
	set_st(f, "pick")
	f.atk = ""
	pop(f.x, GY + f.y - 195, "+ " + iname(item), Color("#ffcf6b"))
	sfx("up", f)
	if f.i == 0: Haptics.feel(p.type, "pick")
	puff(p.x, 4)
	return true

## Fighters knocked flying (grab throws, rams, big hits) crash into hazards: cactus, snowman, lantern, crates.
func _hazard_check(f, o) -> void:
	if ph != "fight" or f.st != "hurt" or absf(f.vx) < 240 or f.y < -150 or f.hp <= 0:
		return
	for p in props:
		if not p.hz or p.broken or p.cd > 0:
			continue
		if absf(f.x - p.x) > 36:
			continue
		var hz: Dictionary = D.HAZARD[p.type]
		var dir = signf(f.vx)
		var dm: float = hz.dm * (.6 if f.boss else 1.0)
		if f.i == 0 or o.i == 0: Haptics.feel(p.type, "hurt" if f.i == 0 else "hit", dm, .2, 0.0, "hurt_heavy" if f.i == 0 else "boom")
		f.hp -= dm
		f.flash = .12
		f.vx = -dir * 260
		f.vy = -360
		f.stun = max(f.stun, .8)
		f.t = 0.0
		if hz.has("slow"): f.slow_t = hz.slow
		p.cd = .8
		p.wob = 1.0
		pop(f.x, GY + f.y - 230, "-" + str(int(round(dm))), Color("#ff5a3a"))
		callout(o, Lang.t("hz_" + p.type), hz.c)
		sparks(p.x, GY - 60, hz.c, 22, -dir, 6.3)
		shake = max(shake, 12.0); hitstop = .08; white = max(white, .12)
		sfx("thud", f); sfx("snap", f)
		if p.type == "cactus":
			for k in 14:
				parts.append({x=p.x + (randf() - .5) * 40, y=GY - 30 - randf() * 90, vx=(randf() - .5) * 500, vy=-100 - randf() * 300, l=.6, t=0.0, c=Color("#e8f0c0"), k="spark"})
		if hz.breaks:
			p.broken = true
			p.rt = D.PROP_RESPAWN * 1.5
			chunks(p.x, GY - 50, hz.c, 9)
			puff(p.x, 10)
			if p.type == "lantern":
				sparks(p.x, GY - 90, Color(1, .7, .3), 30, 1.0, 6.3)
		if o.i == 0: add_bunty(3, o)
		if f.hp <= 0:
			knock_out(o, f)
		return

## Grab throws aim at the nearest hazard within reach, so the grab is a way to use the arena.
## How big a fighter is drawn: bosses are scaled up.
func _size(f) -> float:
	return float(f.ch.get("scale", 1.3)) if f.boss else 1.0

## Distance between the grabber's feet and the victim's: an arm's length plus both bodies, so nobody's head
## ends up in the other one's chest.
func _grab_gap(a, d) -> float:
	return 40.0 * _size(a) + 32.0 * _size(d)

func _grab_aim(a) -> float:
	var best = 0.0
	var bd = 340.0
	for p in props:
		if not p.hz or p.broken:
			continue
		var dd = absf(p.x - a.x)
		if dd < bd and dd > 30 and signf(p.x - a.x) == a.face:   # only what lies ahead: throws go forward
			bd = dd
			best = signf(p.x - a.x)
	return best

func _update_arena(dt: float) -> void:
	sea.step(dt)
	mood_v[map] = lerpf(float(mood_v.get(map, mood_of(map))), float(mood_of(map)), min(1.0, dt * 1.5))
	if flash_t > 0: flash_t -= dt
	for q in fin_fx: q.t += dt
	fin_fx = fin_fx.filter(func(q): return q.t < q.l)
	for p in props:
		if p.get("rb", 0.0) > 0: p.rb = max(0.0, p.rb - dt * .3)
		if p.type == "coconut" and p.get("ft", COCO_T) < COCO_T:
			_coco_step(p, dt)
		if p.cd > 0: p.cd -= dt
		if p.wob > 0: p.wob = max(0.0, p.wob - dt * 1.6)
		if (p.broken or p.taken) and p.rt > 0:
			p.rt -= dt
			if p.rt <= 0:
				p.broken = false
				p.taken = false
				if p.type == "coconut": p.ft = 0.0   # a new one drops from the palm instead of growing out of the sand
				else: puff(p.x, 5)
	# Thunder's port: random distant lightning flashes
	if map == "port" and randf() < dt * .08:
		flash_t = .1
		sfx("boom", Vector2(randf() * W, -200), -18.0)
	if ph != "fight" or cut != null or grab != null or fin != null: return
	# Frost's ice spikes
	for s in spikes:
		s.t += dt
		var v = near_foe(s.owner, s.x)
		if s.t >= SPIKE_W and not s.snd:
			s.snd = true
			if s.i % 2 == 0: sfx("snap", Vector2(s.x, GY), -6.0)
			puff(s.x, 2)
		if s.t >= SPIKE_W and s.t < SPIKE_W + .18 and not s.hit and absf(v.x - s.x) < 30 and v.y > -45:
			s.hit = true
			for q in spikes:
				if q.owner == s.owner: q.hit = true
			_deal(F[s.owner], v, D.SPIKE.dm, signf(v.x - s.x + .01) , .6, 160, -420)
			v.slow_t = D.SPIKE.slow
	spikes = spikes.filter(func(q): return q.t < SPIKE_W + D.SPIKE.up and q.x > 0 and q.x < W)
	# Thunder's lightning strikes
	for s in strikes:
		s.t += dt
		if s.t >= D.STRIKE.warn and not s.fired:
			s.fired = true
			flash_t = .12
			shake = max(shake, 8.0)
			sfx("boom", Vector2(s.x, GY - 200), -4.0)
			sparks(s.x, GY - 6, Color("#bff4ff"), 18, 1.0, 6.3)
			puff(s.x, 6)
			for v in foes_of(s.owner):
				if absf(v.x - s.x) < D.STRIKE.r and not v.hidden:
					_deal(F[s.owner], v, D.STRIKE.dm, signf(v.x - s.x + .01), .7, 200, -300)
	strikes = strikes.filter(func(q): return q.t < D.STRIKE.warn + D.STRIKE.bolt + .3)
	_box_step(dt)
	_turret_step(dt)
	_golem_step(dt)
	Specials.fx_step(self, dt)
	# Riptide's waves: roll across the beach, knock down whoever is on the ground in their way
	for wv in waves:
		wv.t += dt
		wv.x += wv.dir * D.WAVE.v * dt
		if randf() < dt * 30:
			parts.append({x=wv.x + (randf() - .5) * 30, y=GY - 60 - randf() * 30, vx=wv.dir * 120 + (randf() - .5) * 80, vy=-100 - randf() * 100, l=.5, t=0.0, c=Color(.85, .96, 1, .9), k="spark"})
		for v in foes_of(wv.owner):
			if not wv.hit.has(v.i) and absf(v.x - wv.x) < 40 and v.y > -D.WAVE.h * .8 and not v.hidden:
				wv.hit.append(v.i)
				_deal(F[wv.owner], v, D.WAVE.dm, wv.dir, .7, 420, -300)
	waves = waves.filter(func(q): return q.x > -100 and q.x < W + 100)
	# Captain's cannon fire: a whistle, a falling ball, a blast
	for sh in shells:
		sh.t += dt
		if sh.t >= D.CANNON.warn - .5 and not sh.get("whistle", false):
			sh["whistle"] = true
			sfx("whoosh", Vector2(sh.x, GY - 300), -8.0)
		if sh.t >= D.CANNON.warn and not sh.fired:
			sh.fired = true
			sfx("boom", Vector2(sh.x, GY - 40))
			sparks(sh.x, GY - 10, Color(1, .6, .2), 22, 1.0, 6.3)
			chunks(sh.x, GY - 6, Color("#8a6440"), 5)
			puff(sh.x, 10)
			shake = max(shake, 10.0)
			for k in 6:
				parts.append({x=sh.x, y=GY - 20, vx=(randf() - .5) * 160, vy=-80 - randf() * 100, l=.9, t=0.0, c=Color(.25, .2, .2, .7), cl=9.0, k="cloud"})
			for v in foes_of(sh.owner):
				if absf(v.x - sh.x) < D.CANNON.r and not v.hidden and v.y > -120:
					_deal(F[sh.owner], v, D.CANNON.dm, signf(v.x - sh.x + .01), .7, 260, -420)
	shells = shells.filter(func(q): return q.t < D.CANNON.warn + .4)
	if lizard != null:
		lizard.t += dt
		lizard.x += lizard.dir * 520 * dt
		if lizard.x < -80 or lizard.x > W + 80:
			lizard = null
	# Thunder's pilot running away after ejecting
	if pilot != null:
		pilot.t += dt
		pilot.vy += 1500 * dt
		pilot.x += pilot.vx * dt
		pilot.y = min(0.0, pilot.y + pilot.vy * dt)
		if pilot.y >= 0 and pilot.vy > 0:
			pilot.vy = 0.0
			pilot.vx = pilot.dir * 420
		if pilot.x < -100 or pilot.x > W + 100:
			pilot = null

const SPIKE_W := .35

## Direct damage from boss specials and arena hazards. Blocking halves it; a shield or a revive ignores it.
func _deal(f, o, dm: float, dir: float, stun: float, kbx: float, kby: float) -> void:
	if ph != "fight" or o.shield_t > 0 or o.st == "rise" or o.st == "ult" or o.hidden or o.st == "ko" or cut != null or grab != null or fin != null:
		return
	if o.st in DEATH_STATES or o.st == "flee":
		return
	var blocked = o.st == "block"
	var real: float = dm * (.4 if blocked else 1.0)
	o.hp -= real
	o.flash = .1
	pop(o.x, GY + o.y - 200, "-" + str(int(round(real))), Color("#ff5a3a"))
	if not blocked:
		o.atk = ""
		set_st(o, "hurt")
		o.hurt_v = "high"
		o.stun = stun
		o.vx = dir * kbx
		o.vy = kby
	sparks(o.x, GY + o.y - 100, Color("#ffffff"), 12, dir)
	shake = max(shake, 7.0)
	hitstop = .05
	sfx("blk" if blocked else "thud", o)
	if o.hp <= 0:
		knock_out(f, o)

func _armor_block(o, x: float, y: float) -> void:
	sparks(x, y, Color("#bff4ff"), 14, -o.face, 3.0)
	sfx("clang", o)
	if o.sp.get("armor_pop", 0.0) <= now:
		o.sp["armor_pop"] = now + .8
		pop(o.x, GY + o.y - 260, Lang.t("sp_blocked"), Color("#bff4ff"))

# ======================= bosses: specials =======================
## AI hook: starts a boss's own attacks. Returns true when it took over this frame.
func _boss_special(f, o, d: float) -> bool:
	if f.atk != "" or f.y < 0 or not (f.st == "idle" or f.st == "walk"):
		return false
	if f.bkey == "chameleon" and _chameleon(f, o, d):
		return true
	match _kind(f):
		"frost":
			if f.sp2_cd <= 0:
				f.sp2_cd = 9.0 + randf() * 3
				f.armor_t = 3.5
				callout(f, Lang.t("sp_armor"), Color("#bff4ff"))
				sfx("blk", f)
				sparks(f.x, GY - 150, Color("#e8fdff"), 24, 1.0, 6.3)
			if f.sp_cd <= 0 and d > 140:
				f.sp_cd = 4.5 + randf() * 2.5
				f.sp = {}
				set_st(f, "cast")
				f.face = 1.0 if o.x > f.x else -1.0
				f.vx = 0.0
				callout(f, Lang.t("sp_spikes"), Color("#bff4ff"))
				return true
		"shade":
			if f.sp_cd <= 0:
				f.sp_cd = 4.0 + randf() * 2.5
				f.sp = {}
				set_st(f, "vanish")
				f.vx = 0.0
				return true
			if f.sp2_cd <= 0 and d > 160:
				f.sp2_cd = 5.5 + randf() * 2.0
				f.sp = {}
				set_st(f, "kunai")
				f.face = 1.0 if o.x > f.x else -1.0
				f.vy = -820.0
				f.vx = -f.face * 160
				sfx("whoosh", f)
				callout(f, Lang.t("sp_kunai"), f.ch.acc)
				return true
		"thunder":
			if f.sp_cd <= 0 and d > 220:
				f.sp_cd = 6.0 + randf() * 2.5
				f.sp = {dir=f.face, hit=false}
				set_st(f, "rush")
				f.face = 1.0 if o.x > f.x else -1.0
				f.vx = 0.0
				callout(f, Lang.t("sp_rush"), f.ch.acc)
				sfx("roar", f)
				return true
			if f.sp2_cd <= 0:
				f.sp2_cd = 8.0 + randf() * 3
				f.sp = {}
				set_st(f, "call")
				f.face = 1.0 if o.x > f.x else -1.0
				f.vx = 0.0
				callout(f, Lang.t("sp_call"), f.ch.acc)
				var xs = [o.x, o.x - 150 - randf() * 60, o.x + 150 + randf() * 60]
				for i in xs.size():
					strikes.append({x=clampf(xs[i], 60, 900), t=-i * .25, fired=false, owner=f.i})
				return true
		"shark":
			if f.sp_cd <= 0 and d > 150:
				f.sp_cd = 5.0 + randf() * 2.5
				f.sp = {}
				set_st(f, "dive")
				f.vx = 0.0
				callout(f, Lang.t("sp_dive"), f.ch.acc)
				return true
			if f.sp2_cd <= 0:
				f.sp2_cd = 6.5 + randf() * 2.5
				f.sp = {}
				set_st(f, "wavecall")
				f.face = 1.0 if o.x > f.x else -1.0
				f.vx = 0.0
				callout(f, Lang.t("sp_wave"), f.ch.acc)
				return true
		"captain":
			if f.sp2_cd <= 0:
				f.sp2_cd = 7.0 + randf() * 2.5
				f.sp = {}
				set_st(f, "cannon")
				f.face = 1.0 if o.x > f.x else -1.0
				f.vx = 0.0
				callout(f, Lang.t("sp_cannon"), f.ch.acc)
				sfx("roar", f, -4.0)
				var lo: float = Sea.DECK_L + 30 if map == "ship" else 60.0
				var hi: float = Sea.DECK_R - 30 if map == "ship" else 900.0
				var xs: Array = []
				for v in foes_of(f.i):
					xs.append(v.x)
				xs.append(o.x - 130 - randf() * 50)
				xs.append(o.x + 130 + randf() * 50)
				for i in xs.size():
					shells.append({x=clampf(xs[i], lo, hi), t=-i * .22, fired=false, owner=f.i})
				return true
			if f.sp_cd <= 0 and d > 150 and d < 520:
				f.sp_cd = 4.5 + randf() * 2.0
				f.sp = {}
				set_st(f, "anchor")
				f.face = 1.0 if o.x > f.x else -1.0
				f.vx = 0.0
				callout(f, Lang.t("sp_anchor"), f.ch.acc)
				return true
		"confetti":
			if f.sp_cd <= 0 and d > 130 and boxes.filter(func(b): return b.owner == f.i).size() < 2:
				f.sp_cd = 5.0 + randf() * 2.5
				f.sp = {}
				set_st(f, "wind")
				f.face = 1.0 if o.x > f.x else -1.0
				f.vx = 0.0
				callout(f, Lang.t("sp_box"), f.ch.acc)
				return true
			if f.sp2_cd <= 0 and d > 170:
				f.sp2_cd = 4.0 + randf() * 2.5
				f.sp = {n=0}
				set_st(f, "blast")
				f.face = 1.0 if o.x > f.x else -1.0
				f.vx = 0.0
				callout(f, Lang.t("sp_blast"), Color("#7affd8"))
				return true
	return false

func _boss_state(f, o, dt: float) -> void:
	match f.st:
		"cast":
			f.vx = 0.0
			if f.t >= .5 and not f.sp.get("done", false):
				f.sp["done"] = true
				shake = 12
				sfx("thud", f)
				chunks(f.x + f.face * 50, GY - 8, Color("#d8f4ff"), 6)
				for i in 13:
					spikes.append({x=f.x + f.face * (75 + i * D.SPIKE.gap), t=-i * D.SPIKE.step, hit=false, snd=false, owner=f.i, i=i})
			if f.t > 1.0:
				set_st(f, "idle")
		"vanish":
			f.vx = 0.0
			if f.t >= .3 and not f.hidden and not f.sp.get("back", false):
				f.hidden = true
				f.vy = 0.0
				sfx("whoosh", f)
				_smoke(f.x, GY + f.y - 90, 14)
				callout(f, Lang.t("sp_vanish"), f.ch.acc)
				# reappear behind the player
				var tx = o.x - o.face * 95
				if tx < 60 or tx > 900: tx = o.x + o.face * 95
				f.sp["tx"] = clampf(tx, 60, 900)
			if f.hidden and f.t >= .75 and not f.sp.get("tell", false):
				f.sp["tell"] = true
				_smoke(f.sp.tx, GY - 80, 8)
			if f.hidden and f.t >= 1.05:
				f.hidden = false
				f.sp["back"] = true
				f.x = f.sp.tx
				f.y = 0.0
				f.face = 1.0 if o.x > f.x else -1.0
				_smoke(f.x, GY - 90, 10)
				start_atk(f, "k")
		"kunai":
			if f.t >= .33 and not f.sp.get("done", false):
				f.sp["done"] = true
				f.face = 1.0 if o.x > f.x else -1.0
				for sp in [-.22, 0.0, .22]:
					_launch(f, o, "kunai", sp)
			if f.t > .5 and f.y >= 0:
				set_st(f, "idle")
		"rush":
			if f.t < .7:
				f.vx = 0.0
				f.face = 1.0 if o.x > f.x else -1.0
				f.sp.dir = f.face
				if randf() < dt * 30:
					parts.append({x=f.x - f.face * 30, y=GY - 160 - randf() * 30, vx=(randf() - .5) * 40, vy=-80.0, l=.7, t=0.0, c=Color(.85, .85, .9, .6), cl=7.0, k="cloud"})
			else:
				f.vx = f.sp.dir * D.RUSH.v
				if randf() < dt * 40:
					puff(f.x - f.sp.dir * 40, 2)
					sparks(f.x + f.sp.dir * 30, GY - 100, Color("#bff4ff"), 2, f.sp.dir)
				if not f.sp.hit and absf(o.x - f.x) < 70 and o.y > -70:
					f.sp.hit = true
					_deal(f, o, D.RUSH.dm, f.sp.dir, 1.0, 620, -380)
				if (f.x <= 62 and f.sp.dir < 0) or (f.x >= 898 and f.sp.dir > 0) or f.t > 2.6:
					f.vx = -f.sp.dir * 200
					f.vy = -260
					set_st(f, "stun")
					shake = 18
					white = max(white, .12)
					sfx("boom", f, -6.0)
					chunks(f.x + f.sp.dir * 40, GY - 60, Color("#7a5a1c"), 8)
					callout(o, Lang.t("sp_crash"), Color("#ffcf6b"))
		"stun":
			if f.y >= 0: f.vx *= exp(-8 * dt)
			if randf() < dt * 8:
				parts.append({x=f.x + (randf() - .5) * 50, y=GY + f.y - 240, vx=(randf() - .5) * 60, vy=-30.0, l=.6, t=0.0, c=Color(1, .95, .4), k="spark"})
			if f.t > 1.7:
				set_st(f, "idle")
		"call":
			f.vx = 0.0
			if randf() < dt * 20:
				sparks(f.x - f.face * 16, GY - 300, Color("#bff4ff"), 2, 1.0, 6.3)
			if f.t > 1.2:
				set_st(f, "idle")
		"shatter":
			f.vx = 0.0
			if f.t < 1.1 and randf() < dt * 20:
				sparks(f.x + (randf() - .5) * 60, GY - randf() * 200, Color("#e8fdff"), 2, 1.0, 6.3)
			if f.t >= 1.1 and not f.hidden:
				f.hidden = true
				shake = 18; white = .3
				sfx("boom", f); sfx("snap", f)
				for k in 4:
					chunks(f.x, GY - 40 - k * 50, Color("#bff4ff") if k % 2 == 0 else Color("#8ec9e2"), 6)
				sparks(f.x, GY - 120, Color("#ffffff"), 40, 1.0, 6.3)
				callout(f, Lang.t("cry_frost"), Color("#bff4ff"))
			if f.t > 2.6:
				f.flee_done = true
		"crows":
			f.vx = 0.0
			if f.t >= .8 and not f.hidden:
				f.hidden = true
				sfx("whoosh", f); sfx("laugh", f, -6.0)
				_smoke(f.x, GY - 90, 16)
				callout(f, Lang.t("cry_shade"), f.ch.acc)
				for k in 16:
					parts.append({x=f.x + (randf() - .5) * 50, y=GY - 40 - randf() * 140, vx=(randf() - .5) * 420, vy=-160 - randf() * 260, l=1.6, t=0.0, c=Color("#1a1420"), k="crow", ph=randf() * 6.0})
			if f.t > 2.6:
				f.flee_done = true
		"molt":
			_molt_step(f, o, dt)
		"wind":
			# cranks the key on a teeth box, then lobs it at the player
			f.vx = 0.0
			if f.t < .8 and int(f.t * 10) != int((f.t - dt) * 10) and int(f.t * 10) % 2 == 0:
				sfx("crank", f, -4.0)
			if f.t >= .8 and not f.sp.get("done", false):
				f.sp["done"] = true
				f.face = 1.0 if o.x > f.x else -1.0
				var tf = .8
				var bx = f.x + f.face * 40
				boxes.append({x=bx, y=-150.0, vx=clampf((o.x - bx) * .6 / tf, -420, 420), vy=-420.0, t=0.0, ph="fly", dir=f.face, owner=f.i, life=D.TEETH.life, cd=0.0, bite=0.0})
				sfx("throw", f)
				sfx("laugh", f, -8.0)
			if f.t > 1.05:
				set_st(f, "idle")
		"blast":
			# toy blaster: three laser shots, the last one aimed low
			f.vx = 0.0
			f.face = 1.0 if o.x > f.x else -1.0
			for k in 3:
				if f.t >= .35 + k * .2 and f.sp.n == k:
					f.sp.n = k + 1
					_launch(f, o, "laser", [-.05, .05, .14][k])
					sfx("laser", f, -2.0)
					sparks(f.hand_pos.x + f.face * 30, f.hand_pos.y, Color("#7affd8"), 5, f.face)
			if f.t > 1.05:
				set_st(f, "idle")
		"deflate":
			# goes off like a balloon: wheezes, zips around the arena, then pops in a cloud of confetti
			if f.t < .7:
				f.vx = 0.0
				if randf() < dt * 20:
					_confetti(f.x, GY + f.y - 120, 1, 120.0)
			elif not f.hidden:
				var u = f.t - .7
				f.vx = cos(u * 7.0) * 520.0
				f.vy = 0.0
				f.y = lerpf(f.y, -260.0 - sin(u * 5.0) * 60.0, min(1.0, dt * 3.0))
				f.x = clampf(f.x, 80, 880)
				f.face = signf(f.vx + .01)
				if not f.sp.get("zip", false):
					f.sp["zip"] = true
					sfx("whoosh", f); sfx("laugh", f)
					callout(f, Lang.t("cry_confetti"), f.ch.acc)
				if randf() < dt * 40:
					parts.append({x=f.x - f.face * 30, y=GY + f.y - 90, vx=-f.vx * .2, vy=40.0, l=.5, t=0.0, c=Color(1, 1, 1, .45), cl=6.0, k="cloud"})
				if u > 1.6:
					f.hidden = true
					f.vx = 0.0
					shake = 16; white = .3
					sfx("boom", f); sfx("snap", f)
					_confetti(f.x, GY + f.y - 110, 90, 520.0)
					sparks(f.x, GY + f.y - 110, Color("#fff27a"), 30, 1.0, 6.3)
			if f.t > 3.4:
				f.flee_done = true
		"dive":
			# Riptide: digs into the sand, swims at the target as a fin, bursts up under it
			if not f.hidden:
				f.vx = 0.0
				if randf() < dt * 30:
					parts.append({x=f.x + (randf() - .5) * 60, y=GY - 6, vx=(randf() - .5) * 200, vy=-120 - randf() * 160, l=.6, t=0.0, c=Color("#e2c98a"), r=randf() * 6, w=6.0, k="chunk"})
				if f.t >= .45 and not f.sp.get("under", false):
					f.sp["under"] = true
					f.hidden = true
					f.vy = 0.0
					sfx("splash", f, -4.0)
					chunks(f.x, GY - 6, Color("#e2c98a"), 8)
					puff(f.x, 8)
			if f.hidden:
				var dx: float = o.x - f.x
				f.vx = signf(dx) * D.FIN.v if absf(dx) > 12 else 0.0
				f.face = signf(dx + .01)
				if randf() < dt * 25:
					parts.append({x=f.x - f.face * 20, y=GY - 4, vx=-f.face * 80, vy=-60.0 - randf() * 60, l=.4, t=0.0, c=Color("#e2c98a"), r=randf() * 6, w=4.0, k="chunk"})
				if absf(dx) < 26 or f.t > D.FIN.life:
					f.hidden = false
					f.vx = 0.0
					f.vy = -980.0
					shake = 14
					sfx("chomp", f); sfx("thud", f)
					chunks(f.x, GY - 10, Color("#e2c98a"), 10)
					puff(f.x, 12)
					for v in foes_of(f.i):
						if absf(v.x - f.x) < 75 and v.y > -60:
							_deal(f, v, D.FIN.dm, signf(v.x - f.x + .01), .8, 260, -620)
					set_st(f, "idle")
		"wavecall":
			# both arms up, the sea answers: a wave rolls out across the beach
			f.vx = 0.0
			if randf() < dt * 20:
				parts.append({x=f.x + (randf() - .5) * 80, y=GY - 220 - randf() * 40, vx=(randf() - .5) * 40, vy=60.0, l=.5, t=0.0, c=Color(.7, .9, 1, .8), k="spark"})
			if f.t >= .6 and not f.sp.get("done", false):
				f.sp["done"] = true
				waves.append({x=f.x + f.face * 40, dir=f.face, t=0.0, hit=[], owner=f.i})
				sfx("splash", f); sfx("whoosh", f)
				shake = 8
			if f.t > .9:
				set_st(f, "idle")
		"cannon":
			# points the cutlass at the sky and the ship's guns answer
			f.vx = 0.0
			if f.t > 1.0:
				set_st(f, "idle")
		"bull":
			_bull_step(f, dt)
		"anchor":
			f.vx = 0.0
			if f.t >= .5 and not f.sp.get("done", false):
				f.sp["done"] = true
				f.face = 1.0 if o.x > f.x else -1.0
				_launch(f, o, "anchor")
				sfx("whoosh", f); sfx("clang", f, -6.0)
			if f.t > 1.15:
				set_st(f, "idle")
		"enter":
			_enter_step(f, o, dt)
		"sink":
			# Riptide sinks into the sand and swims off as a fin
			if not f.hidden:
				f.vx = 0.0
				if randf() < dt * 20:
					parts.append({x=f.x + (randf() - .5) * 60, y=GY - randf() * 160, vx=(randf() - .5) * 60, vy=-40.0, l=.6, t=0.0, c=Color(.75, .92, 1, .8), k="spark"})
				if f.t >= .9:
					f.hidden = true
					f.sp["dir"] = 1.0 if f.x < 480 else -1.0
					sfx("splash", f); sfx("laugh", f, -6.0)
					chunks(f.x, GY - 6, Color("#e2c98a"), 10)
					puff(f.x, 12)
					callout(f, Lang.t("cry_shark"), f.ch.acc)
			else:
				f.face = f.sp.dir
				f.vx = f.sp.dir * 380.0
				if randf() < dt * 20:
					parts.append({x=f.x - f.face * 20, y=GY - 4, vx=-f.face * 80, vy=-80.0, l=.4, t=0.0, c=Color("#e2c98a"), r=randf() * 6, w=4.0, k="chunk"})
			if f.t > 3.2 or f.x < -120 or f.x > W + 120:
				f.flee_done = true
		"plunge":
			# the Captain staggers to the rail and goes over it into the sea
			var edge: float = (Sea.DECK_L - 60.0) if f.x < 480 else (Sea.DECK_R + 60.0)
			var dir2: float = signf(edge - f.x)
			if f.t < .8:
				f.vx = 0.0
				f.face = -dir2
				if randf() < dt * 20:
					parts.append({x=f.x + (randf() - .5) * 50, y=GY + f.y - 240, vx=(randf() - .5) * 60, vy=-30.0, l=.6, t=0.0, c=Color(1, .95, .4), k="spark"})
			elif not f.sp.get("over", false):
				f.face = dir2
				f.vx = dir2 * 300.0
				if (map != "ship" and (f.x < 120 or f.x > 840)) or (map == "ship" and ((dir2 < 0 and f.x < Sea.DECK_L + 10) or (dir2 > 0 and f.x > Sea.DECK_R - 10))):
					f.sp["over"] = true
					f.vy = -700.0
					sfx("whoosh", f); sfx("laugh", f)
					callout(f, Lang.t("cry_captain"), f.ch.acc)
			elif not f.hidden:
				f.vx = dir2 * 240.0
				if f.y > 60:
					f.hidden = true
					f.vx = 0.0
					if map == "ship": sea.splash(f.x, 3)
					else: puff(f.x, 12)
					shake = 14
			if f.t > 3.4:
				f.flee_done = true
		"morph":
			f.vx = 0.0
			if randf() < dt * 20:
				sparks(f.x + (randf() - .5) * 50, GY - 60 - randf() * 160, f.ch.acc, 1, 1.0, 6.3)
			if f.t > .55:
				set_st(f, "idle")
		"eject":
			# the mech sinks, smokes and the pilot flies out
			f.vx = 0.0
			if randf() < dt * 25:
				parts.append({x=f.x + (randf() - .5) * 40, y=GY + f.y - 200, vx=(randf() - .5) * 50, vy=-90.0, l=1.0, t=0.0, c=Color(.2, .2, .22, .6), cl=10.0, k="cloud"})
			if f.t >= .9 and not f.sp.get("out", false):
				f.sp["out"] = true
				pilot = {x=f.x, y=-260.0, vx=-f.face * 90, vy=-700.0, t=0.0, dir=-1.0 if f.x > o.x else 1.0}
				pilot.dir = 1.0 if f.x > o.x else -1.0
				sfx("boom", f); sfx("laugh", f)
				shake = 14
				sparks(f.x, GY - 260, Color(1, .7, .3), 30, 1.0, 6.3)
				callout(f, Lang.t("cry_thunder"), f.ch.acc)
			if f.t > 3.2:
				f.flee_done = true

const CONFETTI_C := [Color("#ff4a6a"), Color("#ffd23a"), Color("#4ad8ff"), Color("#7aff6a"), Color("#c46aff"), Color("#ffffff")]

func _confetti(x: float, y: float, n: int, v: float) -> void:
	for k in n:
		var a = randf() * TAU
		var sp = v * (.3 + randf() * .7)
		parts.append({x=x, y=y, vx=cos(a) * sp, vy=sin(a) * sp - v * .4, l=1.4 + randf() * 1.2, t=0.0, c=CONFETTI_C[randi() % CONFETTI_C.size()], k="conf", r=randf() * TAU, ph=randf() * 6.0})

## Confetti's teeth boxes: fly, land, hop towards the target and bite once. A strike, or time, pops them.
func _box_step(dt: float) -> void:
	for b in boxes:
		b.t += dt
		var v = near_foe(b.owner, b.x)
		match b.ph:
			"fly":
				b.vy += 1500.0 * dt
				b.x += b.vx * dt
				b.y += b.vy * dt
				if b.y >= 0 and b.vy > 0:
					b.y = 0.0; b.vy = 0.0
					b.ph = "walk"; b.t = 0.0
					puff(b.x, 3)
					sfx("thud", Vector2(b.x, GY), -12.0)
			"walk":
				b.life -= dt
				b.cd = max(0.0, b.cd - dt)
				b.bite = max(0.0, b.bite - dt)
				if absf(v.x - b.x) > 8:
					b.dir = signf(v.x - b.x)
				b.x = clampf(b.x + b.dir * D.TEETH.v * dt, 30, W - 30)
				if int(b.t * 12) != int((b.t - dt) * 12) and int(b.t * 12) % 3 == 0:
					sfx("chomp", Vector2(b.x, GY), -16.0)
				var can_hit = not v.hidden and v.st != "ko" and v.st != "rise" and v.st != "grabbed" and not (v.st in DEATH_STATES) and grab == null and fin == null and cut == null
				if can_hit and b.cd <= 0 and absf(v.x - b.x) < D.TEETH.r and v.y > -50:
					b.cd = 1.0
					b.bite = .25
					sfx("chomp", Vector2(b.x, GY))
					_deal(F[b.owner], v, D.TEETH.dm, b.dir, .45, 240, -220)
					b.life = min(b.life, .5)
				# any strike that reaches the box smashes it
				if v.atk != "" and not v.A.is_empty() and v.t >= v.A.a0 and v.t <= v.A.a1 + .05 and absf(v.x + v.face * 60 - b.x) < 55 and v.y > -80:
					b.life = 0.0
					v.en = min(100.0, v.en + 8)
					pop(b.x, GY - 60, Lang.t("sp_box_smash"), Color("#fff27a"))
				if b.life <= 0:
					_box_pop(b)
	boxes = boxes.filter(func(b): return b.ph != "dead")

func _box_pop(b: Dictionary) -> void:
	if b.ph == "dead": return
	b.ph = "dead"
	sfx("pop", Vector2(b.x, GY))
	_confetti(b.x, GY + b.y - 20, 26, 320.0)
	chunks(b.x, GY + b.y - 10, Color("#ff6aa8"), 3)

# ======================= Gunner / Sentry turret =======================
const DEPLOY_A := {d=.5, a0=.26, a1=.28, r=0.0, dm=0.0, kb=0.0}

func has_turret(f) -> bool:
	return turrets.any(func(q): return q.owner == f.i and q.ph != "dead")

func start_deploy(f) -> void:
	f.atk = "d"
	f.A = DEPLOY_A
	f.t = 0.0
	f.hit_done = true
	f.released = false
	f.combo = 0
	f.buf = ""
	f.vx = 0.0
	f.st = "atk"

## Plants the turret an arm's length in front. It unfolds, then fires bursts at the enemy while there is ammo.
func _deploy_turret(f) -> void:
	var lo: float = Sea.DECK_L + 30 if map == "ship" else 60.0
	var hi: float = Sea.DECK_R - 30 if map == "ship" else 900.0
	var x: float = clampf(f.x + f.face * 58.0, lo, hi)
	turrets.append({x=x, owner=f.i, face=f.face, hp=D.TURRET.hp, ph="set", t=0.0, cd=.6, n=0, gap=0.0, hit_cd=0.0, recoil=0.0, aim=0.0, empty=false})
	sfx("clang", Vector2(x, GY), -4.0)
	sfx("crank", Vector2(x, GY), -8.0)
	puff(x, 4)
	callout(f, Lang.t("sp_turret"), f.ch.acc)

## Muzzle of a turret, in world space (the barrel turns towards the target a little).
func turret_muzzle(q: Dictionary) -> Vector2:
	return Vector2(q.x + q.face * 34.0, GY - 46.0 + q.aim * 12.0)

func _turret_step(dt: float) -> void:
	for q in turrets:
		q.t += dt
		q.recoil = max(0.0, q.recoil - dt * 8.0)
		q.hit_cd = max(0.0, q.hit_cd - dt)
		var own = F[q.owner] if q.owner < F.size() else null
		if own == null:
			q.ph = "dead"
			continue
		var v = foe(own)
		if q.ph == "boom":
			if q.t > .05:
				q.ph = "dead"
			continue
		# strikes that reach it smash it (three hits)
		for e in foes_of(q.owner):
			if e.atk != "" and not e.A.is_empty() and e.t >= e.A.a0 and e.t <= e.A.a1 + .05 and absf(e.x + e.face * 60 - q.x) < 58 and e.y > -90 and q.hit_cd <= 0:
				q.hit_cd = .3
				q.hp -= 1
				sparks(q.x, GY - 40, Color("#ffe27a"), 10, e.face)
				sfx("clang", Vector2(q.x, GY), -2.0)
				if q.hp <= 0:
					_turret_break(q, own)
					break
		if q.ph != "set":
			continue
		if q.t < .45:
			continue   # still unfolding
		var want: float = 1.0 if v.x > q.x else -1.0
		if want != q.face and q.n == 0:
			q.face = want
		q.aim = lerpf(q.aim, clampf((v.y) / 160.0, -1.0, .2), min(1.0, dt * 6.0))
		var can: bool = ph == "fight" and cut == null and grab == null and fin == null and not v.hidden and v.st != "ko" and not (v.st in DEATH_STATES) and v.st != "flee" and absf(v.x - q.x) < D.TURRET.range and (v.x - q.x) * q.face > 20
		if own.ammo <= 0:
			if not q.empty:
				q.empty = true
				pop(q.x, GY - 90, Lang.t("tur_empty"), Color("#ff9b6b"))
				sfx("blk", Vector2(q.x, GY), -8.0)
			continue
		q.empty = false
		q.cd -= dt
		if q.n > 0:
			q.gap -= dt
			if q.gap <= 0:
				q.n -= 1
				q.gap = D.TURRET.gap
				_turret_fire(q, own, v)
		elif q.cd <= 0 and can:
			q.cd = D.TURRET.cd * (1.5 if own.ch.key == "sentry" else 1.0)
			q.n = 1 if own.ch.key == "sentry" else D.TURRET.burst   # Sentry's turret fires one rocket, Gunner's a burst
			q.gap = 0.0

func _turret_fire(q: Dictionary, own, v) -> void:
	if own.ammo <= 0:
		q.n = 0
		return
	own.ammo -= 1
	var m: Vector2 = turret_muzzle(q)
	var tgt = Vector2(v.x, GY + v.y - 105.0 * v.ch.get("scale", 1.0))
	var dir: Vector2 = (tgt - m).normalized().rotated((randf() - .5) * .06)
	if dir.x * q.face < .3:
		dir = Vector2(q.face, 0)
	var typ: String = "rocket" if own.ch.key == "sentry" else "bullet"
	if typ == "rocket": own.ammo = max(0, own.ammo - 1)   # a rocket costs two rounds
	var spec: Dictionary = D.THROW[typ]
	proj.append({type=typ, x=m.x, y=m.y, vx=dir.x * spec.v, vy=dir.y * spec.v, g=0.0, rot=dir.angle(), spin=0.0, dm=spec.dm * own.ch.dm, t=0.0, dead=false, snd=null, owner=q.owner})
	q.recoil = 1.0
	sfx("laser" if own.ch.key == "sentry" else "p", Vector2(m.x, m.y), -10.0)
	parts.append({x=m.x + q.face * 6, y=m.y, vx=q.face * 60.0, vy=-20.0, l=.12, t=0.0, c=Color(1, .85, .4), k="spark"})
	# a spent shell pops out of the side
	parts.append({x=q.x, y=GY - 50, vx=-q.face * (60 + randf() * 60), vy=-160 - randf() * 80, l=.6, t=0.0, c=Color("#e8b84a"), r=randf() * 6, w=4.0, k="chunk"})

func _turret_break(q: Dictionary, own) -> void:
	q.ph = "boom"
	q.t = 0.0
	own.tur_cd = D.TURRET.redo
	sfx("boom", Vector2(q.x, GY), -6.0)
	sparks(q.x, GY - 40, Color(1, .7, .3), 26, 1.0, 6.3)
	chunks(q.x, GY - 30, Color("#5a6470"), 6)
	puff(q.x, 6)
	shake = max(shake, 6.0)
	pop(q.x, GY - 100, Lang.t("tur_smash"), Color("#ffe27a"))

## While a gunner is low on ammo, magazines float down on little parachutes; only gunners can pick them up.
func _mag_step(dt: float) -> void:
	for f in F:
		if not f.ch.get("turret", false) or f.ammo > D.TURRET.ammo - D.TURRET.mag:
			continue
		if drops.any(func(q): return q.type == "mag" and q.get("who", -1) == f.i):
			continue
		f.mag_t -= dt
		if f.mag_t <= 0:
			f.mag_t = D.TURRET.mag_every * (1.0 if f.ammo > 0 else .5)
			var lo: float = Sea.DECK_L + 40 if map == "ship" else 120.0
			var hi: float = Sea.DECK_R - 40 if map == "ship" else 840.0
			var x: float = clampf(f.x + (randf() - .5) * 420.0, lo, hi)
			drops.append({type="mag", x=x, y=-60.0, vy=0.0, rot=0.0, landed=false, life=12.0, who=f.i})

func _smoke(x: float, y: float, n: int) -> void:
	for k in n:
		parts.append({x=x + (randf() - .5) * 60, y=y + (randf() - .5) * 120, vx=(randf() - .5) * 120, vy=-20 - randf() * 60, l=.8 + randf() * .4, t=0.0, c=Color(.22, .18, .28, .75), cl=10 + randf() * 12, k="cloud"})

## Each boss leaves the fight its own way: Inferno flees, Frost shatters, Shade becomes crows, Thunder's pilot ejects.
func start_boss_death(o, f) -> void:
	if o.bkey == "boss":
		start_flee(o, f)
		return
	o.hp = 0.0
	o.atk = ""
	o.leak = 0.0
	o.extra = null
	o.armor_t = 0.0
	o.hidden = false
	f.extra = null
	o.sp = {}
	o.vx = 0.0
	if o.bkey == "chameleon": _view_home()
	set_st(o, {"frost": "shatter", "shade": "crows", "thunder": "eject", "chameleon": "molt", "confetti": "deflate", "shark": "sink", "captain": "plunge"}[o.bkey])
	slow = .7; shake = 14; white = .25
	do_blur(o.x, GY - 120, 1.4)
	sfx("ko", o)
	spikes = []; strikes = []; waves = []; shells = []
	for b in boxes: _box_pop(b)
	boxes = []


# ======================= finishers =======================
const FP := {
	"guard": {lean=.12, bUa=.55, bFa=2.45, fUa=.85, fFa=2.3, bTh=-.2, bSh=-.5, fTh=.45, fSh=.1},
	"up": {lean=-.25, fUa=2.9, fFa=3.2, bUa=2.8, bFa=3.1, bTh=-.2, bSh=-.4, fTh=.4, fSh=.1},
	"punch": {lean=.35, fUa=1.55, fFa=1.55, bUa=.2, bFa=2.2, bTh=-.45, bSh=-.7, fTh=.7, fSh=.2},
	"punch2": {lean=.35, bUa=1.55, bFa=1.55, fUa=.4, fFa=2.4, bTh=-.45, bSh=-.7, fTh=.7, fSh=.2},
	"kick": {lean=-.2, fUa=.4, fFa=1.8, bUa=1.0, bFa=1.9, fTh=1.9, fSh=1.8, bTh=-.1, bSh=-.3},
	"slam": {lean=.75, fUa=1.0, fFa=.5, bUa=.9, bFa=.4, bTh=-.5, bSh=-.9, fTh=.9, fSh=-.1},
	"crouch": {lean=.45, fUa=1.2, fFa=2.6, bUa=1.0, bFa=2.4, bTh=.7, bSh=-.6, fTh=1.1, fSh=-.4},
	"howl": {lean=-.6, fUa=-.6, fFa=-.3, bUa=-.9, bFa=-.5, bTh=-.2, bSh=-.4, fTh=.4, fSh=.1},
	"dash": {lean=.8, fUa=-.9, fFa=-.3, bUa=-1.1, bFa=-.5, bTh=-.6, bSh=-.9, fTh=.9, fSh=.3},
	"slash": {lean=.5, fUa=1.7, fFa=1.9, bUa=-.6, bFa=-.2, bTh=-.5, bSh=-.8, fTh=.8, fSh=.2},
	"wing": {lean=-.1, fUa=2.2, fFa=2.6, bUa=2.4, bFa=2.8, bTh=.6, bSh=-.4, fTh=1.0, fSh=.2},
	"dive": {lean=.9, fUa=-.9, fFa=-.6, bUa=-1.0, bFa=-.7, bTh=-.1, bSh=-.2, fTh=1.6, fSh=1.6},
	"cast": {lean=.15, fUa=1.5, fFa=1.5, bUa=1.4, bFa=1.4, bTh=-.3, bSh=-.55, fTh=.5, fSh=.15},
	"whirl": {lean=-.55, bTh=2.05, bSh=2.3, fTh=-.1, fSh=-.2, fUa=-.8, fFa=.2, bUa=1.0, bFa=1.6},
}
const VP := {
	"daze": {lean=-.25, fUa=.2, fFa=.5, bUa=-.2, bFa=.3, bTh=-.05, bSh=-.35, fTh=.35, fSh=-.1},
	"hit": {lean=-.55, fUa=-.5, fFa=-.9, bUa=-1.3, bFa=-.5, bTh=-.15, bSh=-.3, fTh=.35, fSh=.15},
	"limp": {lean=-.7, fUa=2.7, fFa=3.1, bUa=2.2, bFa=2.6, bTh=.6, bSh=.1, fTh=1.0, fSh=.5},
	"kneel": {lean=.55, fUa=.6, fFa=1.4, bUa=.3, bFa=1.0, bTh=1.3, bSh=-1.2, fTh=.2, fSh=-1.4},
	"jolt": {lean=-.4, fUa=2.4, fFa=2.0, bUa=-2.0, bFa=-1.6, bTh=-.4, bSh=-.2, fTh=.7, fSh=.6},
}

func can_finish(f, o) -> bool:
	if ph != "fight" or fin != null or grab != null or cut != null or loading != null:
		return false
	var cham: bool = f.bkey == "chameleon"
	if Deimas.in_form(o):
		return false   # a form breaks, it is never finished off
	if (f.boss and not cham) or o.boss:
		return false
	if round_n < D.FIN_ROUND and not cham:
		return false
	if o.hp <= 0 or o.hp > o.hpmax * D.FIN_HP or o.shield_t > 0 or o.hidden or f.hidden:
		return false
	if o.st in ["ko", "ult", "grabbed", "rise", "fin_d", "flee"] or f.st in ["ko", "hurt", "ult", "grab", "fin", "rise"]:
		return false
	return absf(o.x - f.x) < 150 and o.y > -10 and f.y > -10

func start_finish(f, o) -> void:
	Haptics.play("finisher")
	var kind: String = "deimas" if f.id == Deimas.ID else f.ch.key
	if f.bkey == "chameleon":
		kind = D.FIN_KEYS[randi() % D.FIN_KEYS.size()]
		pop(f.x, GY + f.y - 280, Lang.t("mimic_fin", {f=Lang.t("fin_" + kind).trim_suffix("!")}), Color("#c6ff6a"))
	f.atk = ""; o.atk = ""; f.extra = null; o.extra = null
	f.vx = 0.0; o.vx = 0.0
	f.face = 1.0 if o.x > f.x else -1.0
	o.face = -f.face
	set_st(f, "fin"); set_st(o, "fin_d")
	f.pose_ovr = FP.guard
	o.pose_ovr = VP.daze
	fin = {a=f, d=o, t=0.0, kind=kind, ev={}, x0=f.x, dx0=o.x}
	slow = .2
	white = .2
	sfx("ult", f)
	callout(f, Lang.t("fin_" + kind), f.ch.acc)

func _fx(k: String, a: Vector2, b: Vector2, l: float, c := Color.WHITE, w := 6.0) -> void:
	fin_fx.append({k=k, a=a, b=b, t=0.0, l=l, c=c, w=w})

## Runs the finisher's timeline. Each fighter has its own; the victim is knocked out at the end, with no revive.
func _fin_step(dt: float) -> void:
	var F2: Dictionary = fin
	var a = F2.a
	var d = F2.d
	F2.t += dt
	var t: float = F2.t
	var fc: float = a.face
	var E = func(name: String, at: float) -> bool:
		if t >= at and not F2.ev.has(name):
			F2.ev[name] = true
			return true
		return false
	var dpos = Vector2(d.x, GY + d.y - 110)
	if t < .35:
		a.pose_ovr = FP.guard
	match F2.kind:
		"corner":
			_corner_step(F2, a, d, t, dt, E)
		"fox":
			if t >= .35 and t < 1.15:
				a.pose_ovr = FP.whirl
				a.spin_a = TAU * 2.0 * smoothstep(.35, 1.15, t)   # a wheel of fire: two full turns
				if randf() < dt * 40:
					var ang = randf() * TAU
					parts.append({x=d.x + cos(ang) * 60, y=GY - 100 + sin(ang) * 60, vx=-sin(ang) * 200, vy=cos(ang) * 200 - 80, l=.5, t=0.0, c=Color(1, .5 + randf() * .3, .1), k="spark"})
				if E.call("w", .4): sfx("whoosh", a)
			if E.call("burst", 1.15):
				a.face = fc
				a.spin_a = 0.0
				a.pose_ovr = FP.punch
				sparks(d.x, GY - 110, Color(1, .55, .1), 70, fc, 6.3)
				_fx("ring", dpos, Vector2.ZERO, .5, Color(1, .6, .2), 10)
				d.pose_ovr = VP.limp; d.vy = -760; d.vx = fc * 220
				shake = 16; white = .3; sfx("boom", d)
		"wolf":
			if t >= .35 and t < .95:
				a.pose_ovr = FP.howl
				if E.call("howl", .4):
					sfx("roar", a)
					_fx("ring", Vector2(a.x, GY - 230), Vector2.ZERO, .7, Color(.8, .9, 1), 6)
			if E.call("lunge", .95):
				a.pose_ovr = FP.dash
				F2["lx"] = d.x + fc * 110
				sfx("whoosh", a)
			if t >= .95 and t < 1.2:
				a.x = lerpf(a.x, F2.lx, min(1.0, dt * 18))
			for i in 3:
				if E.call("claw" + str(i), 1.05 + i * .08):
					_fx("slash", dpos + Vector2(-30 + i * 18, -50), dpos + Vector2(10 + i * 18, 50), .5, Color("#dfe8ff"), 5)
					sparks(d.x, GY - 110, Color(1, 1, 1), 10, -fc); sfx("sword", d)
					d.pose_ovr = VP.hit
			if t >= 1.2:
				a.pose_ovr = FP.slash
				a.face = -fc if F2.ev.has("lunge") else fc
		"crane":
			if E.call("jump", .35):
				a.vy = -1150; sfx("whoosh", a)
				a.pose_ovr = FP.wing
			if t >= .35 and t < .9:
				a.pose_ovr = FP.wing
				a.x = lerpf(a.x, d.x - fc * 30, min(1.0, dt * 3))
			if E.call("dive", .9):
				a.vy = 1500; a.pose_ovr = FP.dive
			if t >= .9 and a.y >= -2 and not F2.ev.has("land"):
				F2.ev["land"] = true
				shake = 18; white = .25; sfx("boom", d); puff(d.x, 14)
				_fx("ring", Vector2(d.x, GY), Vector2.ZERO, .6, Color(1, 1, 1), 8)
				d.pose_ovr = VP.kneel
				a.pose_ovr = FP.crouch
		"boulder":
			if t >= .35 and t < .85: a.pose_ovr = FP.up
			if E.call("slam", .85):
				a.pose_ovr = FP.slam; shake = 14; sfx("thud", a); puff(a.x + fc * 40, 10)
			for i in 6:
				if E.call("rock" + str(i), .95 + i * .1):
					parts.append({x=d.x + (randf() - .5) * 60, y=-40.0, vx=(randf() - .5) * 60, vy=500.0, l=1.4, t=0.0, c=Color("#8d8577"), r=randf() * 6, w=18 + randf() * 16, k="chunk"})
			if t > 1.15 and t < 1.6 and randf() < dt * 10:
				shake = max(shake, 8.0); sfx("thud", d, -6.0); d.pose_ovr = VP.hit if randf() < .5 else VP.kneel
		"spark":
			if t >= .35 and t < 1.0:
				a.pose_ovr = FP.cast
				if randf() < dt * 30:
					sparks(a.hand_pos.x if a.hand_pos != Vector2.ZERO else a.x + fc * 40, GY - 120, Color(1, .95, .3), 2, -fc, 6.3)
			if t >= 1.0 and t < 1.5:
				a.pose_ovr = FP.cast
				if randf() < dt * 25:
					_fx("bolt", Vector2(a.x + fc * 50, GY + a.y - 120), dpos, .08, Color(1, .95, .5), 4)
					d.pose_ovr = VP.jolt if randf() < .5 else VP.hit
					flash_t = .06
				if E.call("zap", 1.0): sfx("boom", d, -4.0)
			if E.call("pop", 1.5):
				sparks(d.x, GY - 110, Color(1, .95, .4), 60, 1.0, 6.3); shake = 12; white = .3
				d.pose_ovr = VP.limp; d.vy = -420; d.vx = fc * 160
		"guard":
			if E.call("bash", .35):
				a.pose_ovr = FP.dash; d.pose_ovr = VP.hit; d.vx = fc * 200; sfx("blk", d); shake = 8
			for i in 3:
				if E.call("baton" + str(i), .7 + i * .25):
					a.pose_ovr = FP.punch if i % 2 == 0 else FP.punch2
					a.x = d.x - fc * 70
					d.pose_ovr = VP.hit if i % 2 == 0 else VP.daze
					sparks(d.x, GY - 130, Color("#fff3b0"), 10, -fc); sfx("p", d); shake = 6
			if E.call("final", 1.45):
				a.pose_ovr = FP.slam; d.pose_ovr = VP.kneel; sfx("k", d); shake = 14
		"hammer":
			if t >= .35 and t < 1.05:
				a.pose_ovr = Fighter.mix(FP.guard, FP.up, clampf((t - .35) / .5, 0, 1))
				if randf() < dt * 10: puff(a.x, 1)
			if E.call("smash", 1.05):
				a.pose_ovr = FP.slam; shake = 24; white = .35; sfx("boom", d); sfx("thud", d)
				chunks(d.x, GY - 10, Color("#6b3a24"), 10); puff(d.x, 16)
				_fx("ring", Vector2(d.x, GY), Vector2.ZERO, .7, Color(1, .8, .4), 12)
				d.pose_ovr = VP.kneel
		"phantom":
			if E.call("fade", .35):
				a.hidden = true; _smoke(a.x, GY - 90, 12); sfx("whoosh", a)
			for i in 5:
				if E.call("cut" + str(i), .5 + i * .15):
					var ang = randf() * PI
					var off = Vector2(cos(ang), sin(ang)) * 70
					_fx("slash", dpos - off, dpos + off, .4, Color("#c08cff"), 5)
					d.pose_ovr = VP.hit if i % 2 == 0 else VP.jolt
					sfx("sword", d); sparks(d.x, GY - 110, Color("#c08cff"), 8, 1.0, 6.3)
			if E.call("back", 1.3):
				a.hidden = false; a.x = clampf(d.x + fc * 80, 60, 900); a.face = -fc
				a.pose_ovr = FP.slash; _smoke(a.x, GY - 90, 8)
				d.pose_ovr = VP.kneel
		"boiler":
			if t >= .35 and t < 1.0:
				a.pose_ovr = FP.crouch
				if randf() < dt * 30:
					parts.append({x=a.x + (randf() - .5) * 40, y=GY + a.y - 150, vx=(randf() - .5) * 60, vy=-60.0, l=.8, t=0.0, c=Color(1, 1, 1, .5), cl=8.0, k="cloud"})
			if E.call("blast", 1.0):
				a.pose_ovr = FP.cast; sfx("boom", a); shake = 16; white = .2
				for i in 30:
					parts.append({x=a.x + fc * 40, y=GY - 120 + (randf() - .5) * 40, vx=fc * (500 + randf() * 600), vy=(randf() - .5) * 160, l=.9, t=0.0, c=Color(1, 1, 1, .7), cl=14.0, k="cloud"})
				d.pose_ovr = VP.limp; d.vx = fc * 950; d.vy = -360
		"tiger":
			# a flurry of claws that speeds up, then a pounce straight through
			for i in 8:
				if E.call("cl" + str(i), .35 + i * .13 - i * i * .004):
					a.pose_ovr = FP.punch if i % 2 == 0 else FP.punch2
					a.x = d.x - fc * 66
					var yy = -40.0 + (i % 3) * 30
					_fx("slash", dpos + Vector2(-30, yy - 20), dpos + Vector2(26, yy + 22), .35, Color("#ffb25c"), 4)
					d.pose_ovr = VP.hit if i % 2 == 0 else VP.jolt
					sparks(d.x, GY - 110, Color("#ff8a2a"), 6, -fc); sfx("p", d)
			if E.call("pounce", 1.45):
				a.pose_ovr = FP.dash; F2["lx"] = clampf(d.x + fc * 120, 60, 900)
				sfx("roar", a); shake = 14; white = .2
				d.pose_ovr = VP.limp; d.vy = -420; d.vx = -fc * 120
			if t >= 1.45:
				a.x = lerpf(a.x, F2.lx, min(1.0, dt * 14))
		"mantis":
			# six blinding passes back and forth, each leaving a green cut
			for i in 6:
				if E.call("pass" + str(i), .35 + i * .17):
					var side2 = fc if i % 2 == 0 else -fc
					a.x = clampf(d.x + side2 * 90, 60, 900)
					a.face = -side2
					a.pose_ovr = FP.slash
					_fx("slash", Vector2(d.x - side2 * 100, GY - 90 - i * 8), Vector2(d.x + side2 * 100, GY - 130 + i * 8), .45, Color("#c8f08a"), 4)
					d.pose_ovr = VP.jolt if i % 2 == 0 else VP.hit
					sfx("whoosh", a); sparks(d.x, GY - 110, Color("#c8f08a"), 6, side2)
			if E.call("end", 1.45):
				a.pose_ovr = FP.guard; white = .25; d.pose_ovr = VP.kneel; sfx("sword", d)
		"volt":
			if E.call("up", .35):
				a.vy = -1050; a.pose_ovr = FP.up; sfx("whoosh", a)
			if t >= .35 and t < 1.5:
				a.pose_ovr = FP.up
				if randf() < dt * 30:
					sparks(a.x, GY + a.y - 180, Color("#bff4ff"), 2, 1.0, 6.3)
			for i in 3:
				if E.call("bolt" + str(i), .75 + i * .2):
					_fx("bolt", Vector2(d.x + (randf() - .5) * 60, -30), dpos, .18, Color(.7, .95, 1), 6)
					flash_t = .1; shake = 10; sfx("boom", d, -4.0)
					d.pose_ovr = VP.jolt if i % 2 == 0 else VP.limp
					sparks(d.x, GY - 10, Color("#bff4ff"), 16, 1.0, 6.3)
			if E.call("over", 1.5):
				white = .4; sparks(d.x, GY - 110, Color(1, 1, 1), 50, 1.0, 6.3); d.pose_ovr = VP.kneel
		"knight":
			if t >= .35 and t < .65:
				a.pose_ovr = FP.dash
				a.x = clampf(a.x - fc * 260 * dt, 60, 900)
			for i in 5:
				if E.call("shot" + str(i), .7 + i * .13):
					a.pose_ovr = FP.cast
					var from = Vector2(a.x + fc * 50, GY + a.y - 118)
					_fx("slash", from, dpos + Vector2(0, -20 + i * 10), .12, Color("#d8323a"), 3)
					d.pose_ovr = VP.hit if i % 2 == 0 else VP.jolt
					sparks(d.x, GY - 100 + i * 6, Color("#c9d2de"), 6, -fc); sfx("clang", d, -4.0)
			if E.call("bash", 1.45):
				a.x = d.x - fc * 64; a.pose_ovr = FP.dash
				sfx("blk", d); shake = 14
				d.pose_ovr = VP.kneel; d.vx = fc * 180
		"gunner", "sentry":
			# kneels, a turret clanks up on each side and both open up with tracers, then one heavy round
			if t >= .35: a.pose_ovr = FP.crouch
			if E.call("set", .4):
				sfx("clang", a); sfx("crank", a)
				puff(a.x - fc * 40, 4); puff(a.x + fc * 40, 4)
			for i in 12:
				if E.call("b" + str(i), .6 + i * .07):
					var from2 = Vector2(a.x + fc * (40 + (i % 2) * 30), GY - 60 - (i % 2) * 30)
					_fx("bolt", from2, dpos + Vector2((randf() - .5) * 30, -40 + randf() * 80), .1, Color(1, .85, .4), 3)
					sparks(d.x, GY - 100 + (randf() - .5) * 60, Color(1, .9, .5), 4, -fc)
					d.pose_ovr = VP.hit if i % 2 == 0 else VP.jolt
					sfx("laser" if a.ch.key == "sentry" else "p", d, -6.0)
					d.x = clampf(d.x + fc * 6.0, 60, 900)
			if E.call("big", 1.5):
				a.pose_ovr = FP.cast
				_fx("ring", dpos, Vector2.ZERO, .5, a.ch.acc, 10)
				sparks(d.x, GY - 110, a.ch.acc, 40, fc, 6.3)
				d.pose_ovr = VP.limp; d.vy = -520; d.vx = fc * 260
				shake = 16; white = .3; sfx("boom", d)
		"panda":
			# rolls in like a ball, bounces up and lands on the foe with its whole weight
			if t >= .35 and t < .8:
				a.pose_ovr = FP.crouch
				a.spin_a = TAU * 2.0 * smoothstep(.35, .8, t)
				a.x = lerpf(a.x, d.x - fc * 60, min(1.0, dt * 8))
				if randf() < dt * 30: puff(a.x, 1)
			if E.call("bump", .8):
				a.spin_a = 0.0
				sfx("thud", d); d.pose_ovr = VP.hit; d.vx = fc * 120
				a.vy = -1000; a.pose_ovr = FP.up
			if t >= .8 and t < 1.4:
				a.x = lerpf(a.x, d.x, min(1.0, dt * 5))
			if t >= 1.1 and a.y >= -2 and not F2.ev.has("crush"):
				F2.ev["crush"] = true
				a.pose_ovr = FP.slam
				shake = 20; white = .3; sfx("boom", d); puff(d.x, 16)
				_fx("ring", Vector2(d.x, GY), Vector2.ZERO, .6, Color(.6, 1, .6), 10)
				d.pose_ovr = VP.kneel
				for k in 8:
					parts.append({x=d.x + (randf() - .5) * 120, y=GY - 10, vx=(randf() - .5) * 400, vy=-300 - randf() * 300, l=1.0, t=0.0, c=Color("#7fd04a"), r=randf() * 6, w=14.0, k="chunk"})
		"chrys":
			# vines wrap the foe, lift it off the ground, then a giant bloom snaps shut on it and spits it back down
			if E.call("roots", .25):
				a.pose_ovr = FP.cast
				d.roots_t = 1.6
				sfx("crank", d, -2.0)
				for k in 12:
					parts.append({x=d.x + (randf() - .5) * 60, y=GY - 2, vx=(randf() - .5) * 160, vy=-160 - randf() * 160, l=.8, t=0.0, c=Color("#4f9a3a"), r=randf() * 6, w=6.0, k="chunk"})
			if t >= .25 and t < 1.0:
				d.y = lerpf(d.y, -90.0, min(1.0, dt * 4)); d.vy = 0.0
				d.pose_ovr = VP.limp
				d.roots_t = max(d.roots_t, .5)
			for i in 3:
				if E.call("thorn" + str(i), .55 + i * .15):
					_fx("slash", dpos + Vector2(-40, 30 - i * 30), dpos + Vector2(40, -10 - i * 30), .3, a.ch.acc, 3)
					d.pose_ovr = VP.jolt if i % 2 == 0 else VP.hit
					sfx("k", d, -6.0)
			if E.call("bloom", 1.05):
				a.pose_ovr = FP.up
				white = .25; shake = 14
				_fx("ring", Vector2(d.x, GY + d.y - 100), Vector2.ZERO, .5, a.ch.acc, 12)
				for k in 24:
					var an: float = TAU * k / 24.0
					parts.append({x=d.x + cos(an) * 20, y=GY + d.y - 100 + sin(an) * 20, vx=cos(an) * 360, vy=sin(an) * 300, l=.8, t=0.0, c=a.ch.acc, r=an, w=8.0, k="chunk"})
				sfx("boom", d)
			if t >= 1.05 and t < 1.3:
				d.y = lerpf(d.y, 0.0, min(1.0, dt * 14))
			if E.call("slam", 1.3):
				d.y = 0.0; d.roots_t = 0.0
				a.pose_ovr = FP.slam
				shake = 20; puff(d.x, 14); sfx("thud", d)
				d.pose_ovr = VP.kneel
		"deimas":
			if E.call("seal", .2):
				a.pose_ovr = FP.cast
				sfx("crank", a)
			for i in 3:
				if E.call("tick%d" % i, .42 + i * .28):
					_fx("ring", Vector2(d.x, GY - 92), Vector2.ZERO, .48, Deimas.JADE, 7)
					sfx("clang", d, -6.0)
					d.pose_ovr = VP.limp
					d.vy = -170.0
			if E.call("release", 1.38):
				a.pose_ovr = FP.punch
				d.pose_ovr = VP.kneel
				sparks(d.x, GY - 90, Deimas.GOLD, 42, fc, 6.3)
				white = .35; shake = 15.0
				sfx("boom", d)
		"aqua":
			# a column of water lifts the foe, freezes into a pillar of ice, and Aquarius shatters it
			if E.call("wrap", .3):
				a.pose_ovr = FP.cast
				d.roots_t = 1.4; d.ice = true
				sfx("splash", d)
			if t >= .3 and t < 1.0:
				d.y = lerpf(d.y, -80.0, min(1.0, dt * 4)); d.vy = 0.0
				d.pose_ovr = VP.limp
				d.roots_t = max(d.roots_t, .5)
				if randf() < dt * 60:
					parts.append({x=d.x + (randf() - .5) * 70, y=GY - randf() * 30, vx=(randf() - .5) * 40, vy=-260 - randf() * 200, l=.6, t=0.0, c=Color(.55, .85, 1, .85), k="spark"})
			if E.call("freeze", 1.0):
				white = .3; shake = 10
				sfx("crank", d); sfx("clang", d, -4.0)
				_fx("ring", Vector2(d.x, GY + d.y - 100), Vector2.ZERO, .5, Color("#d8f4ff"), 10)
			if E.call("dash", 1.15):
				a.pose_ovr = FP.dash
				a.x = clampf(d.x - fc * 60, 60, 900)
				sfx("whoosh", a)
			if E.call("shatter", 1.35):
				a.pose_ovr = FP.punch
				d.roots_t = 0.0; d.ice = false; d.y = 0.0
				chunks(d.x, GY - 100, Color("#d8f4ff"), 16)
				sparks(d.x, GY - 110, Color("#7ff3ff"), 50, fc, 6.3)
				shake = 20; white = .3; sfx("boom", d)
				d.pose_ovr = VP.kneel
		"raven":
			# vanishes into a flock that tears through the foe again and again, then drops out of the sky
			if E.call("flock", .35):
				a.hidden = true
				_smoke(a.x, GY - 100, 10)
				sfx("whoosh", a); sfx("laugh", a, -8.0)
			if t >= .35 and t < 1.35 and randf() < dt * 50:
				var ang2 = randf() * TAU
				parts.append({x=d.x + cos(ang2) * 120, y=GY - 110 + sin(ang2) * 70, vx=-cos(ang2) * 420, vy=-sin(ang2) * 260, l=.5, t=0.0, c=Color("#1a1828"), k="crow", ph=randf() * 6.0})
			for i in 5:
				if E.call("peck" + str(i), .5 + i * .16):
					_fx("slash", dpos + Vector2(-50, -40 + i * 18), dpos + Vector2(50, 40 - i * 18), .25, a.ch.acc, 3)
					d.pose_ovr = VP.jolt if i % 2 == 0 else VP.hit
					sfx("sword", d, -6.0)
			if E.call("drop", 1.35):
				a.hidden = false
				a.x = clampf(d.x - fc * 70, 60, 900); a.y = -260; a.vy = 900
				a.pose_ovr = FP.dive
			if t >= 1.35 and a.y >= -2 and not F2.ev.has("land"):
				F2.ev["land"] = true
				a.pose_ovr = FP.crouch
				shake = 16; white = .25; sfx("boom", d); puff(d.x, 12)
				d.pose_ovr = VP.kneel
		"blade":
			if E.call("dash", .35):
				a.pose_ovr = FP.dash; F2["lx"] = clampf(d.x + fc * 120, 60, 900); sfx("whoosh", a)
			if t >= .35 and t < .6:
				a.x = lerpf(a.x, F2.lx, min(1.0, dt * 20))
				_fx("slash", Vector2(a.x - fc * 60, GY - 110), Vector2(a.x, GY - 110), .15, Color("#ff6a7d"), 3)
			if t >= .6:
				a.pose_ovr = FP.slash; a.face = -fc if F2.has("lx") else fc
			for i in 4:
				if E.call("x" + str(i), .7 + i * .16):
					var dy = -50.0 + i * 30
					_fx("slash", dpos + Vector2(-45, dy - 25), dpos + Vector2(45, dy + 25), .9 - i * .1, Color("#ffd0d6"), 4)
					_fx("slash", dpos + Vector2(45, dy - 25), dpos + Vector2(-45, dy + 25), .9 - i * .1, Color("#ffd0d6"), 4)
					sfx("sword", d); d.pose_ovr = VP.jolt if i % 2 == 0 else VP.hit
			if E.call("flash", 1.5):
				white = .35; sparks(d.x, GY - 110, Color("#ff6a7d"), 40, 1.0, 6.3); d.pose_ovr = VP.kneel
	# nobody is knocked out of the arena by a finisher (the fox's burst launches the victim sideways)
	var lo: float = Sea.DECK_L + 14 if map == "ship" else 45.0
	var hi: float = Sea.DECK_R - 14 if map == "ship" else 915.0
	for q in [a, d]:
		if q.x < lo or q.x > hi:
			q.x = clampf(q.x, lo, hi)
			if q == d: d.vx = 0.0
	if F2.kind == "corner":
		if t >= CORNER_T:
			if F2.lethal: _fin_kill(a, d)
			else: _corner_end(a, d, F2.hp0)
	elif t >= D.FIN_T:
		_fin_kill(a, d)

func _corner_step(F2: Dictionary, a, d, t: float, dt: float, E: Callable) -> void:
	# the cutscene places both bodies itself: no drifting, no falling between the keyframes
	a.vx = 0.0; d.vx = 0.0; a.vy = 0.0; d.vy = 0.0
	match int(F2.cv):
		1: _cv_bounce(F2, a, d, t, dt, E)
		2: _cv_suplex(F2, a, d, t, dt, E)
		3: _cv_swing(F2, a, d, t, dt, E)
		4: _cv_wallrun(F2, a, d, t, dt, E)
		_: _cv_drag(F2, a, d, t, dt, E)

## One blow of a corner finisher: poses, sparks, sound; it only hurts when the victim will survive the finisher.
func _cz_hit(F2: Dictionary, a, d, dm: float, pa, pd, snd: String, at: Vector2) -> void:
	if pa != null: a.pose_ovr = pa
	if pd != null: d.pose_ovr = pd
	sparks(at.x, at.y, Color("#fff2b0"), 12, -float(F2.fc))
	_fx("ring", at, Vector2.ZERO, .25, Color(1, .9, .6), 4)
	sfx(snd, d)
	shake = max(shake, 7.0)
	if not F2.lethal:
		d.hp = max(1.0, d.hp - dm * a.ch.dm)

## The victim crashes down in the open: dust, a ring, a heavy thud.
func _cz_land(F2: Dictionary, a, d, dm: float) -> void:
	d.y = 0.0; d.koA = 0.0
	d.pose_ovr = VP.kneel
	d.face = 1.0 if a.x > d.x else -1.0
	shake = 16.0; white = max(white, .2)
	sfx("boom", d); puff(d.x, 14)
	_fx("ring", Vector2(d.x, GY), Vector2.ZERO, .6, Color(1, .8, .5), 8)
	if not F2.lethal:
		d.hp = max(1.0, d.hp - dm * a.ch.dm)

const KNEE := {lean=.15, fUa=1.3, fFa=1.9, bUa=1.1, bFa=1.8, bTh=-.3, bSh=-.6, fTh=1.9, fSh=.4}

## 1. Wall bounce: a kick into the wall, the victim bounces off it into an uppercut that sends it spinning over the
## attacker's head into the open; a ground pound finishes it.
func _cv_bounce(F2: Dictionary, a, d, t: float, dt: float, E: Callable) -> void:
	var fc: float = F2.fc
	var wx: float = F2.dx0
	var cx: float = F2.cx
	if t < .85:
		a.x = lerpf(a.x, wx - fc * (72.0 if t < .4 else 100.0), min(1.0, dt * 10))
	if E.call("kick", .35):
		_cz_hit(F2, a, d, 3.0, FP.kick, VP.hit, "k", Vector2(wx - fc * 10, GY - 90))
		chunks(wx + fc * 26, GY - 100, Color(.55, .5, .45), 4)
		shake = 10.0
		callout(a, Lang.t("fin_cv1"), Color("#ff9b6b"))
	if t >= .35 and t < .85:
		d.x = lerpf(wx + fc * 4, wx - fc * 28, smoothstep(.45, .7, t))
	if E.call("bounce", .5):
		d.pose_ovr = VP.jolt
		sfx("thud", d)
	if E.call("crouch", .7):
		a.pose_ovr = FP.crouch
	if E.call("up", .85):
		_cz_hit(F2, a, d, 4.0, FP.up, VP.limp, "p", Vector2(d.x, GY - 150))
		F2["lx"] = d.x
		sfx("whoosh", a)
	if t >= .85 and t < 1.75:
		var k: float = (t - .85) / .9
		d.x = lerpf(F2.lx, cx, k)
		d.y = -sin(k * PI) * 270.0
		d.koA = k * TAU
		if k > .5:
			a.face = -fc
	if E.call("land", 1.75):
		_cz_land(F2, a, d, 5.0)
	if E.call("taunt", 1.95):
		a.pose_ovr = FP.howl
		sfx("whoosh", a)
	if E.call("pound", 2.15):
		a.pose_ovr = FP.slam
		shake = 14.0
		sfx("boom", a); puff(a.x, 10)
		_fx("ring", Vector2(a.x, GY), Vector2.ZERO, .5, Color(1, .8, .5), 8)
	if E.call("shock", 2.3):
		_cz_hit(F2, a, d, 6.0, null, VP.jolt, "thud", Vector2(d.x, GY - 50))
		chunks(d.x, GY - 10, Color(.55, .5, .45), 5)

## 2. Suplex: a clinch, two knees, then a backwards throw over the attacker's head into the open and an elbow drop.
func _cv_suplex(F2: Dictionary, a, d, t: float, dt: float, E: Callable) -> void:
	var fc: float = F2.fc
	var wx: float = F2.dx0
	if t < .95:
		a.x = lerpf(a.x, wx - fc * 56, min(1.0, dt * 10))
	if E.call("clinch", .35):
		a.pose_ovr = FP.cast
		d.pose_ovr = VP.daze
		sfx("blk", d)
		callout(a, Lang.t("fin_cv2"), Color("#ff9b6b"))
	for i in 2:
		if E.call("knee" + str(i), .55 + i * .2):
			_cz_hit(F2, a, d, 2.5, KNEE, VP.hit, "k", Vector2(d.x - fc * 14, GY - 75))
		if E.call("hold" + str(i), .65 + i * .2):
			a.pose_ovr = FP.cast
	if E.call("heave", .95):
		F2["ax0"] = a.x
		d.pose_ovr = VP.limp
		sfx("whoosh", a)
	if t >= .95 and t < 1.55:
		var k: float = smoothstep(.95, 1.55, t)
		a.x = lerpf(F2.ax0, F2.ax0 - fc * 150, k)   # steps back into the open while heaving
		var th: float = k * PI
		d.x = a.x + fc * 56 * cos(th)
		d.y = -sin(th) * 150.0
		d.koA = k * PI
		a.pose_ovr = FP.up if k < .5 else FP.howl
	if E.call("slam", 1.55):
		d.x = a.x - fc * 56
		_cz_land(F2, a, d, 6.0)
	if E.call("hop", 1.8):
		F2["ax1"] = a.x
		a.face = -fc
		a.pose_ovr = FP.wing
		sfx("whoosh", a)
	if t >= 1.8 and t < 2.25:
		var k2: float = (t - 1.8) / .45
		a.x = lerpf(F2.ax1, d.x + fc * 26, k2)
		a.y = -sin(k2 * PI) * 170.0
		if k2 > .5: a.pose_ovr = FP.dive
	if E.call("drop", 2.25):
		a.y = 0.0
		a.x = d.x + fc * 30
		_cz_hit(F2, a, d, 5.0, FP.crouch, VP.jolt, "boom", Vector2(d.x, GY - 30))
		shake = 16.0
		puff(d.x, 10)

## 3. Carousel: grabs an arm, smacks the victim into the wall, swings it round faster and faster while walking out
## of the corner, then lets go and it flies into the middle.
func _cv_swing(F2: Dictionary, a, d, t: float, dt: float, E: Callable) -> void:
	var fc: float = F2.fc
	var wx: float = F2.dx0
	var cx: float = F2.cx
	if t < .5:
		a.x = lerpf(a.x, wx - fc * 70, min(1.0, dt * 10))
	if E.call("grab", .35):
		_cz_hit(F2, a, d, 2.0, FP.punch, VP.jolt, "blk", Vector2(d.x - fc * 20, GY - 110))
		callout(a, Lang.t("fin_cv3"), Color("#ff9b6b"))
		F2["px"] = a.x
	if t >= .5 and t < 1.7:
		var k: float = (t - .5) / 1.2
		var ph: float = k * k * 2.5 * TAU   # speeds up
		a.x = lerpf(F2.px, cx + fc * 60, k * .6)
		d.x = clampf(a.x + fc * 72 * cos(ph), 55, 905)
		d.y = -30.0 - 35.0 * absf(sin(ph)) * k
		if absf(d.x - a.x) > 2: a.face = 1.0 if d.x > a.x else -1.0
		d.face = -a.face
		a.pose_ovr = FP.cast
		d.pose_ovr = VP.limp
		if E.call("w" + str(int(ph / PI)), 0.0): sfx("whoosh", a)
		if randf() < dt * 10: puff(a.x, 1)
	if E.call("smack", .62):
		_cz_hit(F2, a, d, 3.0, null, VP.hit, "thud", Vector2(d.x + fc * 20, GY - 110))
		chunks(d.x + fc * 26, GY - 100, Color(.55, .5, .45), 4)
	if E.call("release", 1.7):
		F2["rx"] = d.x; F2["ry"] = d.y
		a.face = -fc
		F2["tx"] = clampf(a.x - fc * 200, 80, 880)
		a.pose_ovr = FP.punch
		sfx("whoosh", a)
	if t >= 1.7 and t < 2.1:
		var k2: float = (t - 1.7) / .4
		d.x = lerpf(F2.rx, F2.tx, k2)
		d.y = lerpf(F2.ry, 0.0, k2) - sin(k2 * PI) * 80.0
		d.koA = k2 * TAU
	if E.call("land", 2.1):
		_cz_land(F2, a, d, 7.0)
	if E.call("taunt", 2.25):
		a.pose_ovr = FP.howl

## 4. Wall run: two jabs, then the attacker runs up the wall over the victim, flips off it and drop-kicks the victim
## out into the open; a dash and a last slash finish it.
func _cv_wallrun(F2: Dictionary, a, d, t: float, dt: float, E: Callable) -> void:
	var fc: float = F2.fc
	var wx: float = F2.dx0
	var cx: float = F2.cx
	if t < .65:
		a.x = lerpf(a.x, wx - fc * 68, min(1.0, dt * 10))
	for i in 2:
		if E.call("jab" + str(i), .35 + i * .15):
			_cz_hit(F2, a, d, 2.5, [FP.punch, FP.punch2][i], VP.hit if i == 0 else VP.jolt, "p", Vector2(d.x - fc * 10, GY - 120))
	if E.call("run", .65):
		F2["ax0"] = a.x
		callout(a, Lang.t("fin_cv4"), Color("#ff9b6b"))
		sfx("whoosh", a)
	if t >= .65 and t < .95:
		var k: float = (t - .65) / .3
		a.x = lerpf(F2.ax0, wx + fc * 4, sin(k * PI / 2))
		a.y = -230.0 * pow(k, .8)
		var rp: float = t * 30.0
		a.pose_ovr = {lean=.6, fUa=-.9, fFa=-.3, bUa=-1.1, bFa=-.5, bTh=sin(rp) * .7, bSh=sin(rp) * .6 - .5, fTh=-sin(rp) * .7 + .3, fSh=-sin(rp) * .6 - .4}
	if t >= .95 and t < 1.25:
		var k2: float = (t - .95) / .3
		a.face = -fc   # turned round on the wall: kicks off it
		a.koA = k2 * TAU
		a.x = lerpf(wx + fc * 4, wx - fc * 30, k2)
		a.y = lerpf(-230.0, -70.0, k2)
		a.pose_ovr = FP.crouch
		if E.call("flip", .95): sfx("whoosh", a)
	if E.call("kick", 1.25):
		a.koA = 0.0
		_cz_hit(F2, a, d, 5.0, FP.kick, VP.limp, "k", Vector2(d.x, GY - 130))
		shake = 14.0; white = max(white, .15)
		F2["lx"] = d.x
	if t >= 1.25 and t < 1.85:
		var k3: float = (t - 1.25) / .6
		d.x = lerpf(F2.lx, cx, k3)
		d.y = -sin(k3 * PI) * 120.0
		d.koA = k3 * TAU
		d.face = fc
		a.y = minf(0.0, lerpf(-70.0, 0.0, k3 * 2.5))
		a.x = wx - fc * (30.0 + k3 * 60.0)
	if E.call("land", 1.85):
		_cz_land(F2, a, d, 4.0)
	if E.call("dash", 1.95):
		F2["ax2"] = a.x
		a.pose_ovr = FP.dash
		sfx("whoosh", a)
	if t >= 1.95 and t < 2.25:
		a.x = lerpf(F2.ax2, d.x + fc * 60, smoothstep(1.95, 2.25, t))
		a.y = 0.0
		if randf() < dt * 20: puff(a.x, 1)
	if E.call("slash", 2.3):
		_cz_hit(F2, a, d, 5.0, FP.slash, VP.jolt, "p", Vector2(d.x, GY - 110))
		_fx("slash", Vector2(d.x - 45, GY - 160), Vector2(d.x + 45, GY - 70), .3, Color("#fff2b0"), 4)
		white = max(white, .2)

## 0. Drag: a flurry against the wall, then the victim is dragged out of the corner and slammed down over the shoulder.
func _cv_drag(F2: Dictionary, a, d, t: float, dt: float, E: Callable) -> void:
	var fc: float = F2.fc
	var dpos = Vector2(d.x, GY + d.y - 110)
	# 1. a flurry while the victim is stuck against the wall
	if t >= .3 and t < 1.25:
		a.x = lerpf(a.x, d.x - fc * 70, min(1.0, dt * 10))
	for i in 5:
		if E.call("f" + str(i), .35 + i * .17):
			a.pose_ovr = [FP.punch, FP.punch2, FP.kick, FP.punch, FP.slash][i]
			d.pose_ovr = VP.hit if i % 2 == 0 else VP.jolt
			var hit = dpos + Vector2(-fc * 10, (-30.0 if i != 2 else 30.0) + randf() * 20)
			sparks(hit.x, hit.y, Color("#fff2b0"), 12, -fc)
			_fx("ring", hit, Vector2.ZERO, .25, Color(1, .9, .6), 4)
			sfx("k" if i == 2 else "p", d)
			shake = max(shake, 7.0)
			d.x += fc * 4.0   # pressed into the wall
			chunks(d.x + fc * 26, GY - 80 - randf() * 80, Color(.55, .5, .45), 1)
			if not F2.lethal:
				d.hp = max(1.0, d.hp - 2.4 * a.ch.dm)
	# 2. grabs it and drags it out of the corner, walking backwards
	if E.call("grab", 1.25):
		a.pose_ovr = FP.punch
		d.pose_ovr = VP.limp
		sfx("blk", d)
		callout(a, Lang.t("fin_corner_drag"), Color("#ff9b6b"))
		F2["ax0"] = a.x
		F2["ax1"] = clampf(480.0 - fc * 60.0, 140, 820)
	if t >= 1.25 and t < 2.0:
		var k = smoothstep(1.25, 2.0, t)
		a.x = lerpf(F2.ax0, F2.ax1, k)
		d.x = a.x + fc * 62.0
		d.y = -12.0 - sin(k * PI) * 10.0
		var ph2 = t * 16.0
		a.pose_ovr = {lean=-.3, fUa=1.45, fFa=1.5, bUa=1.3, bFa=1.6, bTh=-.1 + sin(ph2) * .45, bSh=-.5 - max(0.0, cos(ph2)) * .3, fTh=.3 - sin(ph2) * .45, fSh=-.2 - max(0.0, -cos(ph2)) * .3}
		d.pose_ovr = VP.limp
		if randf() < dt * 14: puff(d.x - fc * 10, 1)
	# 3. swings it round over the shoulder and slams it down in the open
	if E.call("lift", 2.0):
		a.pose_ovr = FP.up
		d.x = a.x
		sfx("whoosh", a)
	if t >= 2.0 and t < 2.2:
		d.y = -150.0 + smoothstep(2.0, 2.2, t) * 40.0
	if E.call("slam", 2.2):
		a.pose_ovr = FP.slam
		d.y = 0.0
		d.x = clampf(a.x - fc * 75.0, 70, 890)
		d.pose_ovr = VP.kneel
		shake = 18; white = .25
		sfx("boom", d); puff(d.x, 16)
		_fx("ring", Vector2(d.x, GY), Vector2.ZERO, .6, Color(1, .8, .5), 8)
		if not F2.lethal:
			d.hp = max(1.0, d.hp - 6.0 * a.ch.dm)

## The non-lethal corner finisher ends with the victim knocked onto its back in the middle; the round goes on.
func _corner_end(a, d, hp0: float) -> void:
	a.pose_ovr = null
	d.pose_ovr = null
	a.koA = 0.0; d.koA = 0.0; a.spin_a = 0.0
	fin = null
	d.atk = ""
	set_st(d, "hurt")
	d.hurt_v = "high"
	d.stun = .9
	d.vy = -260
	d.face = 1.0 if a.x > d.x else -1.0
	d.vx = -d.face * 120
	set_st(a, "idle")
	a.x = clampf(a.x, 50, 910)
	d.x = clampf(d.x, 50, 910)
	pop(d.x, GY - 230, "-" + str(int(round(max(0.0, hp0 - d.hp)))), Color("#ff9b6b"))
	if human(a) or human(d): Haptics.play("fin_heavy")

func _fin_kill(a, d) -> void:
	if human(a) or human(d): Haptics.play("fin_kill")
	a.hidden = false
	a.koA = 0.0; a.spin_a = 0.0
	a.pose_ovr = null
	d.pose_ovr = null
	fin = null
	d.hp = 0.0
	d.finished = true
	d.atk = ""
	d.leak = 0.0
	set_st(d, "ko")
	d.koA = 0.0; d.koV = 2.5; d.ko_land = false
	_pick_fall(d, false)
	set_st(a, "idle")
	a.x = clampf(a.x, 50, 910)
	slow = .9; shake = max(shake, 12.0)
	sfx("ko", d)
	do_blur(d.x, GY - 100, 1.4)
	if a.i == 0:
		add_bunty(10, a)

# ======================= Hamilion =======================
func _kind(f) -> String:
	if f.bkey == "chameleon":
		return f.form if f.form != "" else "chameleon"
	return f.bkey

## Hamilion's own turn: change form, or steal a fighter's combo. Returns true when it acted.
func _chameleon(f, o, d: float) -> bool:
	if f.form_t <= 0:
		if f.form == "":
			_morph(f, D.MIMIC_FORMS[randi() % D.MIMIC_FORMS.size()])
		else:
			_morph(f, "")
		return true
	if f.form == "" and f.sp_cd <= 0 and d < 115:
		f.sp_cd = 2.2 + randf() * 1.5
		var names = D.COMBOS.keys()
		var nm: String = names[randi() % names.size()]
		var sq: String = D.COMBOS[nm].seq
		f.face = 1.0 if o.x > f.x else -1.0
		f.seq = [sq[0], sq[1]]
		start_atk(f, sq[2], 2)
		pop(f.x, GY + f.y - 280, Lang.t("mimic_combo"), Color("#c6ff6a"))
		return true
	return false

func _morph(f, form: String) -> void:
	_shift_view(form)
	f.form = form
	f.form_t = 7.0 if form != "" else 3.5
	f.armor_t = 0.0
	f.sp_cd = .6
	f.sp2_cd = 2.0
	f.leap_cd = .8
	set_st(f, "morph")
	f.vx = 0.0
	sfx("whirr", f, -6.0)
	var c: Color = (D.char_of(D.MIMIC_ID[form]).acc if form != "" else f.ch0.acc)
	sparks(f.x, GY - 150, c, 26, 1.0, 6.3)
	if form != "":
		callout(f, Lang.t("mimic", {b=Lang.t("n_" + form)}), c)
	else:
		callout(f, Lang.t("mimic_self"), f.ch0.main)

## Colours drift towards the copied boss; the head and tail swap halfway through the morph.
func _chameleon_look(f, dt: float) -> void:
	var src: Dictionary = D.char_of(D.MIMIC_ID[f.form]) if f.form != "" else f.ch0
	var k = min(1.0, dt * 3.0)
	for key in ["main", "mainD", "leg", "legD", "skin", "acc", "fl"]:
		if src.has(key):
			f.ch[key] = f.ch[key].lerp(src[key], k)
	if f.st != "morph" or f.t > .25:
		f.ch.head = src.head
		f.ch.tail = src.tail
	# the skin keeps a faint chameleon shimmer
	f.ch.main = f.ch.main.lerp(Color.from_hsv(fmod(f.anim * .1, 1.0), .6, .75), .012)

func _molt_step(f, o, dt: float) -> void:
	f.vx = 0.0
	if f.t < .8:
		var g = Color(.62, .64, .58)
		for key in ["main", "mainD", "leg", "legD", "skin"]:
			f.ch[key] = f.ch[key].lerp(g.darkened(.2 if key.ends_with("D") else 0.0), min(1.0, dt * 3))
		if randf() < dt * 20:
			sparks(f.x + (randf() - .5) * 60, GY - randf() * 200, Color("#c6ff6a"), 2, 1.0, 6.3)
	if f.t >= .8 and lizard == null and not f.sp.get("out", false):
		f.sp["out"] = true
		f.ch.acc = Color(.4, .4, .38)
		f.ch.head = "lizard"
		lizard = {x=f.x, t=0.0, dir=1.0 if f.x > o.x else -1.0}
		sfx("laugh", f); sfx("whoosh", f)
		_smoke(f.x, GY - 40, 8)
		callout(f, Lang.t("cry_chameleon"), Color("#c6ff6a"))
	if f.t > 3.0:
		f.flee_done = true


## Tiger's berserk: up to ×2.2 damage as his HP runs out.
func rage(f) -> float:
	if not f.ch.get("berserk", false):
		return 1.0
	return 1.0 + (1.0 - clampf(f.hp / f.hpmax, 0, 1)) * 1.2


# ======================= arena mood =======================
func mood_of(m: String) -> int:
	return int(mood.get(m, 0))

## Wins and losses leave a mark on the arena: the lighthouse goes dark after a loss and lights up again after a win,
## cacti bloom or vultures gather, the northern lights or a blizzard, lanterns lit or out, your flag or the black one.
func _arena_mood(w: int) -> void:
	if w < 0 or boss_fight or map == "hell":
		return
	var before = mood_of(map)
	var after = clampi(before + (1 if w == 0 else -1), -3, 3)
	mood[map] = after
	Save.set_value("mood", mood)
	var key = ""
	if before < 0 and after >= 0: key = "mood_up_"
	elif before >= 0 and after < 0: key = "mood_down_"
	elif after != before and absi(after) >= 2 and (after > before) == (after > 0): key = "mood_up_" if after > 0 else "mood_down_"
	if key != "" and Lang.t(key + map) != key + map:
		callout(F[0], Lang.t(key + map), Color("#ffe27a") if key == "mood_up_" else Color("#9fb4d8"))

# ======================= multiplayer =======================
## Vibrations that belong to the whole arena, so player 2 feels them too (the rest it works out from its own hits).
const HapticAI := preload("res://scripts/haptic_ai.gd")
const HAP_SHARED := ["wave", "sway", "quake", "ko", "ult", "finisher", "boom", "fin_hit", "fin_heavy", "fin_kill"]

func _on_net(m: Dictionary) -> void:
	match m.get("t", ""):
		"host_start":
			start_mp(str(m.map), int(m.get("boss", -1)))
		"start":
			if Net.is_client(): guest_start(str(m.xml))
		"pdata":
			if Net.is_client() and mp_playing: _guest_pdata(m)
		"over":
			if Net.is_client() and mp_playing: mp_over(m.wins)
		"peer_ready":
			_bot_handshake()
		"bot_up":
			if Net.is_host(): _bot_up(m.get("m"))
		"bot_ack":
			if Net.is_client():
				Net.bot_note = Lang.t("bot_ack_ok", {c=int(m.get("cells", 0)), n=int(m.get("ctx", 0))}) if m.get("ok", false) else Lang.t("bot_ack_bad")
				Net.changed.emit()
		"bot_model":
			if Net.is_client(): _bot_model(m.get("m"))
		"lost":
			if mp_playing:
				mp_playing = false
				quit_to_menu()
			ui.show_mp_lost()

## Host: both players chose their fighters and voted. Sets the match up and sends the arena as XML.
func start_mp(map_id: String, boss := -1) -> void:
	mp_playing = true
	paused = false
	wins = [0, 0]
	round_n = 1
	revives = 0
	pending_wp = ""
	sel = Net.picks.duplicate()
	bot_live = {}
	_queue_warm()
	day_p = 0.0
	coop = boss >= 100
	boss_mode = coop
	boss_id = boss if coop else boss_id
	match_map = D.char_of(boss).arena if coop else map_id
	sea.new_match()
	start_round()
	boss_seen = true
	boss_plan = {}
	net_cnt = {}
	sfx_out = []; hap_out = []
	loading = {t=0.0, ph="in", n=randi() % 20, done=0.0, boss=coop}
	ui.hide_all()
	# host: its own assets; player 2 confirms the map and the player data; then the host waits for player 2
	mp_steps = {assets=0.0, map=false, pdata=false, wait=false}
	Net.mp_load = {}
	Net.new_match()
	Net.send({t="start", xml=NetSync.map_xml(self)})
	Net.send({t="pdata", nicks=Net.nicks, sel=sel, ai=host_ai()})

## Guest: the host's arena arrived. Prepares the same match and loads it; from here the host's snapshots drive it.
func guest_start(xml: String) -> void:
	var m = NetSync.parse_map(xml)
	if m.is_empty(): return
	mp_playing = true
	paused = false
	wins = [0, 0]
	round_n = m.round
	pending_wp = ""
	sel = m.sel
	tod_mode = m.tod
	day_p = m.day
	coop = m.boss >= 100
	boss_mode = coop
	boss_id = m.boss if coop else boss_id
	match_map = m.id
	_queue_warm()
	sea.new_match()
	start_round()
	props = m.props
	boss_seen = true
	boss_plan = {}
	_cl = {}; _cl_cnt = {}; _cl_seq = 0; _cl_loaded = false
	held = {}; prev = {}
	loading = {t=0.0, ph="in", n=randi() % 20, done=0.0}
	ui.hide_all()
	# player 2: the map is here; the player data follows on the same channel; then its own assets,
	# then it waits for the host's answer (the host lifts the curtain for both)
	Net.new_match()
	mp_steps = {assets=0.0, map=true, pdata=false, wait=false}
	if not Net.peer_has_steps(): mp_steps.pdata = true   # a host older than 1.25 sends no player data
	Net.send({t="ld", map=true})

## The AI of a multiplayer match is always the host's: its level and how many fights trained it.
func host_ai() -> Dictionary:
	return {lvl=brain_level(), fights=int(brain.train_meta.get("rounds", Brain.LEVELS[brain_level()].fights)) if brain != null else 0}

## Player 2: the player data from the host (nicknames, fighters, the AI of the match).
func _guest_pdata(m: Dictionary) -> void:
	var nk = m.get("nicks", [])
	if nk is Array and nk.size() == 2:
		for i in 2:
			if str(nk[i]) != "": Net.nicks[i] = str(nk[i]).strip_edges().left(16)
	var ai = m.get("ai", {})
	if ai is Dictionary:
		Net.host_ai = {lvl=str(ai.get("lvl", "")), fights=int(ai.get("fights", 0))}
	mp_steps["pdata"] = true
	Net.send({t="ld", pdata=true})

## Multiplayer loading steps, every frame while the curtain is down.
func _mp_load_step() -> void:
	if mp_steps.is_empty():
		return
	mp_steps.assets = load_progress()
	if Net.is_host():
		mp_steps.map = bool(Net.mp_load.get("map", false))
		mp_steps.pdata = bool(Net.mp_load.get("pdata", false))
		mp_steps.wait = mp_steps.assets >= 1.0 and not Net.guest_loaded
	else:
		mp_steps.wait = _cl_loaded

## Guest frame: bring the picture to this moment (netplay.gd), send my movement and buttons, move my own fighter
## at once, feel what happened.
func guest_step(rdt: float) -> void:
	var np = Net.play
	# the host's clock stands still in a hit stop and runs slowly after a knockout: so do my sparks and my steps
	var dt: float = 0.0 if hitstop > 0 else (rdt * .3 if slow > 0 else rdt)
	_parts_step(dt, true)
	_pops_step(dt)
	var ev = np.play(self, rdt)
	Net.snap = null
	if ev != null:
		if loading == null: mp_steps = {}
		elif not parts.is_empty(): parts = []; pops = []
		for e in ev.sfx:
			if e[0] == "step" and np.steering and e[1] is Dictionary and e[1].get("@f") == me(): continue   # my steps sound at once
			Sfx.play(e[0], NetSync.dec(e[1], F), e[2])
		for n in ev.hap:
			Haptics.play(n)
		if parts.size() < 400:
			for p in ev.parts:
				if NetSync.good_part(p): parts.append(p)
		for p in ev.pops:
			if NetSync.good_pop(p): pops.append(p)
		_guest_feel()   # the bot trains on the host; its model comes back at the end of the match
	if loading != null:
		_load_assets()
		_mp_load_step()
		if not _cl_loaded and load_progress() >= 1.0 and mp_steps.get("map", false) and mp_steps.get("pdata", false):
			_cl_loaded = true
			Net.send({t="loaded"})
	var was = prev.duplicate()
	var choice := spell_pick
	_read_input()
	if choice >= 0:
		_cl_cnt["spell"] = int(_cl_cnt.get("spell", 0)) + 1
		_cl_cnt["choice"] = choice
	for a in NetSync.BUTTONS:
		if held.get(a, false) and not was.get(a, false):
			_cl_cnt[a] = int(_cl_cnt.get(a, 0)) + 1
	if clash_taps > 0:   # taps on my half of the screen in a clash
		_cl_cnt["tap"] = int(_cl_cnt.get("tap", 0)) + clash_taps
		clash_taps = 0
	_cl_seq += 1
	# an input leaves at once when a button changed, otherwise 60 times a second (a 120 Hz screen needs no more)
	var at := Time.get_ticks_msec()
	if held != was or choice >= 0 or at - _cl_sent >= 15:
		_cl_sent = at
		var gi := NetSync.guest_input(self, held, _cl_cnt, _cl_seq)
		gi["ack"] = Net.dec.last   # the newest snapshot rebuilt here: the host's next delta starts from it
		Net.send(gi, false)
		Net.flush()
	np.input(_cl_seq, dt, held, was, strike_variant(_cl_cnt))
	np.steer(self, rdt)

## Guest haptics: my hits and the hits I take, the enemy's wind-up and each beat of its combo.
func _guest_feel() -> void:
	var mine = F[me()]
	var fo = foe(mine)
	if not _cl.is_empty() and ph in ["fight", "end", "rise"]:
		var took: float = _cl.hp - mine.hp
		var dealt: float = _cl.fhp - fo.hp
		if took > .5: Haptics.play("hurt_heavy" if took >= 13 else "hurt")
		elif dealt > .5: Haptics.play("hit_heavy" if dealt >= 13 else "hit")
		elif mine.st == "block" and mine.hp < _cl.hp: Haptics.play("block")
		if fo.atk != "" and _cl.fatk == "" and fo.combo == 0: Haptics.play("foe_swing")
		if fo.beat_done and not _cl.fbeat and fo.combo >= 1:
			Haptics.play("foe_beat_named" if fo.cmb != "" else ("foe_beat2" if fo.combo >= 2 else "foe_beat1"))
	_cl = {hp=mine.hp, fhp=fo.hp, fatk=fo.atk, fbeat=fo.beat_done}

func _send_snap() -> void:
	if not Net.active():
		return
	# adaptive link on a slow network: half the frames are skipped, their sounds go with the next packet
	if not Net.snap_due(self):
		return
	var t0 := Time.get_ticks_usec()
	var light: bool = Net.peer_from("1.26.0")
	var s := NetSync.snapshot(self, light)
	if light:
		s["sp"] = NetSync.spawned(parts, 48)
		s["pp"] = NetSync.spawned(pops, 16)
	if Net.send_snap(s):
		sfx_out = []
		hap_out = []
	Net.cost = lerpf(Net.cost, (Time.get_ticks_usec() - t0) / 1000.0, .1)

## Cutscenes take the touch buttons away (they fade out, and fade back in when the cutscene ends): a grab
## (unless I can push out of it), a finisher, a boss entrance or summon, the voyage, the end of a round, a
## revival, and an ultra that I am throwing or watching. The fighter an ultra is thrown at keeps them: the parry
## ring and the breaker need them.
func pad_hidden() -> bool:
	if grab != null and not my_avail().get("push", false): return true
	if fin != null or not quake.is_empty(): return true
	if ph in ["boss_in", "voyage", "end", "rise"]: return true
	if cut != null and not is_same(cut.get("d"), F[me()]): return true
	return false

## The buttons a fighter can use right now (the host tells player 2).
func avail_of(f, o) -> Dictionary:
	var free: bool = ph == "fight" and not (f.st in ["ko", "hurt", "ult", "flee"]) and grab == null and fin == null
	if stopper >= 0:
		var active: bool = free and stopper == f.i
		return {left=active, right=active, jump=active and f.y >= 0, punch=active, kick=active,
			block=active, push=false, special=false, ultra=false, grab=false, swap=false, finish=false, parry=false}
	var ring: bool = cut != null and cut.stage == "combo" and cut.d == f
	var push: bool = grab != null and grab.d == f and _grab_escapable(grab)
	return {
		left=free, right=free, jump=free and f.y >= 0, punch=free or (ring and f.wp == null), kick=free,
		block=free or ring or push, push=push, special=free and (f.en >= 100 or (f.ch.get("turret", false) and f.tur_cd <= 0 and not has_turret(f))), ultra=free and f.ul >= 100 and not ult_used,
		grab=free and f.grab_cd <= 0, swap=_can_swap(f) and (not f.inv.is_empty() or _near_pickable(f) != null),
		finish=can_finish(f, o), parry=ring and f.wp == null, board=sea.can_board(),
	}

## Buttons of the fighter on this device.
func my_avail() -> Dictionary:
	if mp_playing and Net.is_client():
		return avail
	return avail_of(F[me()], foe(F[me()]))

## Multiplayer: the bot watches both people from the fighters' state (same on the host and on player 2's
## device), so it learns their habits and which answers work, without either of them noticing.
var _wst = [{}, {}]
func _watch(dt: float) -> void:
	var on: bool = ph == "fight" and cut == null and grab == null and fin == null
	var hp = {"0": F[0].hp, "1": F[1].hp}
	brain.watch_tick(dt, hp, {"0": "1", "1": "0"})
	bot_live = {w=brain.watched - int(bot_live.get("w0", brain.watched)), l=brain.lessons - int(bot_live.get("l0", brain.lessons)),
		w0=int(bot_live.get("w0", brain.watched)), l0=int(bot_live.get("l0", brain.lessons))}
	for i in 2:
		var f = F[i]
		var o = F[1 - i]
		var p: Dictionary = _wst[i]
		var mv: int = int(signf(f.vx)) if f.st == "walk" else 0
		var ev = ""
		if on and not p.is_empty() and not (f.st in ["hurt", "ko"]):
			if f.atk != "" and p.atk == "":
				ev = {"k": "k", "s": "s"}.get(f.atk, "p")
			elif f.st == "grab" and p.st != "grab": ev = "g"
			elif f.st == "block" and p.st != "block": ev = "b"
			elif f.y < -5 and p.gr and f.vy < 0: ev = "j"
			elif mv != 0 and mv != p.mv:
				ev = "a" if (mv > 0) == (o.x > f.x) else "r"
		if ev != "":
			brain.watch(str(i), str(1 - i), ev, Brain.dist_bucket(absf(o.x - f.x)), f.hp, o.hp)
		_wst[i] = {atk=f.atk, st=f.st, gr=f.y >= 0, mv=mv}

## End of a multiplayer match: the result from this player's side, then back to the lobby for a rematch.
func mp_over(w: Array) -> void:
	if Net.is_host():
		Net._next_snap = 0.0
		_send_snap()
		# the bot trained on this match: its model goes to player 2's device (before "over": same ordered channel)
		Net.send({t="bot_model", m=brain.export_model()})
		Net.bot_note = Lang.t("bot_model_sent", {l=int(bot_live.get("l", 0)), w=int(bot_live.get("w", 0))})
		Net.send({t="over", wins=w})
	mp_playing = false
	ph = "over"
	wins = w
	var i := Net.me()
	var won: bool = w[i] >= 2
	var res = Lang.t("mp_won" if won else "mp_lost", {s="%d:%d" % [w[i], w[1 - i]]})
	if coop:
		won = w[0] > w[1]
		res = Lang.t("coop_win" if won else "coop_lose", {b=Lang.t("n_" + D.char_of(boss_id).key)})
	Haptics.play("win_match" if won else "lose_match")
	brain.save()
	bot_live = {}
	coop = false
	boss_mode = false
	boss_fight = false
	reset_fighters()
	Net.new_lobby(res)
	ui.show_mp()


# ======================= Chrysanthemum =======================
## Her grab: vines burst out of the ground and root the enemy in place. Mashing buttons tears them a little sooner.
func _vine_root(f, o) -> void:
	if o.boss and o.st in BOSS_STATES:
		return
	f.grab_cd = D.VINE.cd
	f.atk = ""
	f.face = 1.0 if o.x > f.x else -1.0
	var root: float = D.VINE.root_boss if o.boss else D.VINE.root
	o.atk = ""; o.extra = null
	o.roots_t = root
	o.vx = 0.0
	if o.y >= 0: o.vy = 0.0
	set_st(o, "hurt")
	o.hurt_v = "low"
	o.stun = root
	o.hp -= D.VINE.dm
	o.flash = .1
	f.en = min(100.0, f.en + 25.0)   # the advantage: a rooted enemy feeds her energy for the golems
	pop(o.x, GY + o.y - 200, "-" + str(int(D.VINE.dm)), Color("#9aff7a"))
	callout(f, Lang.t("sp_vine"), f.ch.acc)
	Haptics.play("grab")
	sfx("crank", o, -4.0)
	for k in 14:
		parts.append({x=o.x + (randf() - .5) * 60, y=GY - 2, vx=(randf() - .5) * 120, vy=-120 - randf() * 160, l=.7, t=0.0, c=Color("#4f9a3a") if k % 2 == 0 else Color("#8fd06a"), r=randf() * 6, w=5.0, k="chunk"})
	if o.hp <= 0:
		knock_out(f, o)

## A rooted fighter stands where it is; its own buttons only shake the vines loose.
func _rooted(f, I: Dictionary, dt: float) -> void:
	f.roots_t -= dt
	if I.get("pp", false) or I.get("kp", false) or I.get("up", false) or I.get("gb", false):
		f.roots_t -= .12
		f.stun = max(0.0, f.stun - .12)
		parts.append({x=f.x + (randf() - .5) * 40, y=GY + f.y - 20 - randf() * 60, vx=(randf() - .5) * 100, vy=-80.0, l=.5, t=0.0, c=Color("#d8f4ff") if f.ice else Color("#6ac04a"), r=randf() * 6, w=4.0, k="chunk"})
	f.vx = 0.0
	if f.y >= 0: f.vy = 0.0
	if f.hp <= 0 or f.st == "ko" or f.hidden:
		f.roots_t = 0.0
	if f.roots_t <= 0:
		f.roots_t = 0.0
		if f.st == "hurt": f.stun = min(f.stun, f.t)
		for k in 10:
			parts.append({x=f.x + (randf() - .5) * 50, y=GY + f.y - randf() * 90, vx=(randf() - .5) * 220, vy=-100 - randf() * 140, l=.6, t=0.0, c=Color("#d8f4ff") if f.ice else Color("#4f9a3a"), r=randf() * 6, w=5.0, k="chunk"})
		f.ice = false

## Whether fighter v is pinned against the wall (or the ship's rail) by fighter by.
func _pinned(v, by) -> bool:
	var lo: float = Sea.DECK_L + 14 if map == "ship" else 50.0
	var hi: float = Sea.DECK_R - 14 if map == "ship" else 910.0
	return (v.x <= lo + 30 and by.x > v.x) or (v.x >= hi - 30 and by.x < v.x)

## Thorn breaker: pinned, she bursts into thorns and throws everyone near her away (both players in co-op).
func _thorn_breaker(f) -> void:
	f.brk_cd = D.BREAKER.cd
	f.atk = ""; f.extra = null
	f.stun = 0.0
	set_st(f, "idle")
	f.vx = 0.0
	callout(f, Lang.t("sp_breaker"), f.ch.acc)
	sfx("roar", f, -6.0)
	sfx("whoosh", f)
	shake = max(shake, 10.0)
	if human(f): Haptics.play("ult")
	for v in F:
		if v == f or v.hidden or v.hp <= 0 or v.st == "ko" or v.st in DEATH_STATES:
			continue
		var dx: float = v.x - f.x
		if absf(dx) > D.BREAKER.r or absf(v.y - f.y) > 140:
			continue
		var dir: float = signf(dx) if absf(dx) > 2 else -f.face
		# against the wall there is only one way out: away from it
		if _pinned(f, v) or absf(dx) <= 2:
			dir = 1.0 if f.x < 480 else -1.0
		v.roots_t = 0.0
		_deal(f, v, D.BREAKER.dm, dir, .5, D.BREAKER.kbx * (.55 if v.boss else 1.0), D.BREAKER.kby)
	# a crown of thorns around her
	for k in 26:
		var a: float = TAU * k / 26.0
		parts.append({x=f.x + cos(a) * 30, y=GY + f.y - 90 + sin(a) * 60, vx=cos(a) * 420, vy=sin(a) * 300, l=.45, t=0.0, c=Color("#3f8a2a") if k % 3 else f.ch.acc, r=a, w=6.0, k="chunk"})
	sparks(f.x, GY + f.y - 100, f.ch.acc, 18, 1.0, 6.3)

func has_golems(f) -> bool:
	return golems.any(func(q): return q.owner == f.i and q.ph != "dead")

## Special: two plant golems grow out of the ground on either side of her and go after the enemy.
func _summon_golems(f) -> void:
	var lo: float = Sea.DECK_L + 30 if map == "ship" else 60.0
	var hi: float = Sea.DECK_R - 30 if map == "ship" else 900.0
	for side in [-1.0, 1.0]:
		var x: float = clampf(f.x + side * 70.0, lo, hi)
		golems.append({x=x, owner=f.i, face=f.face, hp=D.GOLEM.hp, ph="rise", t=0.0, life=D.GOLEM.life, cd=.3, hit_cd=0.0, step=randf() * 6.0, hit=false, seed=randi() % 1000})
		puff(x, 6)
		chunks(x, GY - 10, Color("#6a4a2a"), 5)
	sfx("crank", f, -2.0)
	sfx("thud", f, -4.0)
	shake = max(shake, 6.0)
	callout(f, Lang.t("sp_golems"), f.ch.acc)

func _golem_step(dt: float) -> void:
	if golems.is_empty():
		return
	var lo: float = Sea.DECK_L + 30 if map == "ship" else 60.0
	var hi: float = Sea.DECK_R - 30 if map == "ship" else 900.0
	for q in golems:
		if q.ph == "dead":
			continue
		q.t += dt
		q.hit_cd = max(0.0, q.hit_cd - dt)
		var own = F[q.owner] if q.owner < F.size() else null
		if own == null or own.hp <= 0 or ph != "fight":
			if q.ph != "crumble": _golem_crumble(q)
		if q.ph == "crumble":
			if q.t > .7: q.ph = "dead"
			continue
		q.life -= dt
		if q.life <= 0:
			_golem_crumble(q)
			continue
		# strikes that reach it chip it apart (three hits)
		for e in foes_of(q.owner):
			if e.atk != "" and not e.A.is_empty() and e.t >= e.A.a0 and e.t <= e.A.a1 + .05 and absf(e.x + e.face * 60 - q.x) < 58 and e.y > -110 and q.hit_cd <= 0:
				q.hit_cd = .3
				q.hp -= 1
				chunks(q.x, GY - 70, Color("#5a3a22"), 4)
				sfx("thud", Vector2(q.x, GY), -4.0)
				if q.hp <= 0:
					_golem_crumble(q)
					break
		if q.ph == "crumble" or q.ph == "rise" and q.t < .7:
			continue
		if q.ph == "rise":
			q.ph = "walk"; q.t = 0.0
		var v = near_foe(q.owner, q.x)
		if v == null:
			continue
		var busy: bool = cut != null or grab != null or fin != null or v.hidden or v.hp <= 0 or v.st == "ko" or v.st in DEATH_STATES
		var dx: float = v.x - q.x
		if q.ph == "walk":
			q.cd -= dt
			if absf(dx) > 8: q.face = signf(dx)
			if absf(dx) > 74:
				q.x = clampf(q.x + q.face * D.GOLEM.spd * dt, lo, hi)
				q.step += dt * 6.0
			elif q.cd <= 0 and not busy:
				q.ph = "wind"; q.t = 0.0; q.hit = false
		elif q.ph == "wind":
			# a slow, heavy haymaker: wound up, then brought down
			if q.t > .5 and not q.hit:
				q.hit = true
				if absf(v.x - (q.x + q.face * 50)) < 70 and v.y > -90 and not busy:
					_deal(own, v, D.GOLEM.dm * own.ch.dm, q.face, .6, D.GOLEM.kbx * (.5 if v.boss else 1.0), D.GOLEM.kby)
					shake = max(shake, 9.0)
					sfx("k", v)
					sparks(v.x, GY + v.y - 120, Color("#d8ff9a"), 12, q.face)
				else:
					puff(q.x + q.face * 50, 3)
			if q.t > .85:
				q.ph = "walk"; q.t = 0.0; q.cd = D.GOLEM.cd
	golems = golems.filter(func(q): return q.ph != "dead")

func _golem_crumble(q: Dictionary) -> void:
	q.ph = "crumble"
	q.t = 0.0
	chunks(q.x, GY - 60, Color("#5a3a22"), 8)
	for k in 8:
		parts.append({x=q.x + (randf() - .5) * 50, y=GY - 40 - randf() * 80, vx=(randf() - .5) * 200, vy=-120 - randf() * 120, l=.7, t=0.0, c=Color("#4f9a3a"), r=randf() * 6, w=5.0, k="chunk"})
	puff(q.x, 5)
	sfx("thud", Vector2(q.x, GY), -6.0)


# ======================= multiplayer: sharing the bot =======================
## Both devices connected. Player 2 uploads what its bot learned in solo fights; player 1 (the host) checks
## its own bot's data the same way, so a broken memory file never reaches a match.
func _bot_handshake() -> void:
	if Net.is_client():
		Net.send({t="bot_up", m=brain.export_model()})
		Net.bot_note = Lang.t("bot_up_sent")
	else:
		use_level(mp_level())
		Net.host_ai = host_ai()
		Net.send({t="ai", lvl=Net.host_ai.lvl, fights=Net.host_ai.fights})
		var own := Brain.validate(brain.export_model())
		Net.bot_note = Lang.t("bot_own_ok", {c=own.cells, n=own.ctx}) if own.ok else Lang.t("bot_own_bad")
	Net.changed.emit()

## Host: player 2's training data. Checked; if sound, it is folded into the host's bot, which then trains on the match.
func _bot_up(m) -> void:
	var rep := Brain.validate(m)
	if rep.ok:
		brain.merge(rep.model, .35)
		brain.save()
		Net.bot_note = Lang.t("bot_up_ok", {c=rep.cells, n=rep.ctx, d=rep.dropped})
	else:
		Net.bot_note = Lang.t("bot_up_bad", {why=rep.why})
	Net.send({t="bot_ack", ok=rep.ok, cells=rep.cells, ctx=rep.ctx})
	Net.changed.emit()

## Player 2: the model the host trained during the match. Checked again, then this device's bot plays with it.
func _bot_model(m) -> void:
	var rep := Brain.validate(m)
	if rep.ok:
		brain.apply_model(rep.model)
		brain.save()
		Net.bot_note = Lang.t("bot_model_got", {c=rep.cells, l=int(rep.model.lessons)})
	else:
		Net.bot_note = Lang.t("bot_model_bad", {why=rep.why})
	Net.changed.emit()
