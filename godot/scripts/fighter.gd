extends RefCounted
## One fighter's state + target pose for the current state.

const D := preload("res://scripts/data.gd")

var i = 0
var id = 0
var ch: Dictionary
var hpmax = 100.0
var hp = 100.0
var lag = 100.0
var x = 300.0
var y = 0.0
var vx = 0.0
var vy = 0.0
var face = 1.0
var en = 0.0
var ul = 0.0
var st = "idle"
var t = 0.0
var atk = ""          # "", "p", "k", "s", "w"
var A: Dictionary = {}
var combo = 0
var buf = ""
var hit_done = false
var beat_done = false     # enemy combo strike already felt by the player (haptics)
var stun = 0.0
var flash = 0.0
var anim = 0.0
var koA = 0.0
var koV = 0.0
var ko_land = false
var spin_t = 0.0
var spin_a = 0.0          # spinning knockout: rotation of the whole body (radians)
var chute = 0.0           # ship exit: parachute opening, 0..1
## How it falls when knocked out. Any blow: 0 back, 1 face down, 2 cartwheel, 3 knees buckle, 4 bounce, 10 sits down
## first. By the blow (see FALL_BY in game.gd): 5 backflip, 6 legs swept away, 7 long skid on the back, 8 corkscrew,
## 9 driven into the ground.
var ko_style = 0
var tumble := ""         # what a combo's last blow does to the body while it flies: flip, twirl, skid, slam
var sore := {}           # damage taken by each part: head, body, arm, leg
var sore_k := 0.0        # 0..1, smoothed: how red the sorest part is (from 20 HP down)
var hurt_v = "high"
var wp = null          # inventory item dict {type, hits}
var gl = null          # gloves item dict {type, t}
var inv: Array = []
var cur = -1
var boots = 0.0
var leak = 0.0
var last_p = -9.0
var last_b = -9.0
var seq: Array = []
var rain = false
var rain_seen = false
var rain_t = 0.0         # rainbow coolant left: when it runs out the leak turns back to normal
var skull = false
var grab_cd = 3.0
var trail: Array = []
var pose: Dictionary
var chain = 0
var chain_t = 0.0
var throw_t = 0.0
var extra = null
var turn_t = 0.0
# filled by the renderer
var hand_pos = Vector2.ZERO
var head_pos = Vector2.ZERO
var sh_pos = Vector2.ZERO
var glows: Array = []
var steam = false
var boss = false
var av = 0              # strike variant (P_VAR / K_VAR index)
var cmb = ""            # named combo in progress
var cmb_face = 1.0
var win_v = 0           # victory animation
var hop_t = 0.0
var land_t = 0.0        # landing squash
var leap = {}           # boss leap {ph, t, tx}
var leap_cd = 3.0
var shield_t = 0.0      # invulnerable after a revive
var hidden = false      # not drawn, can't be hit (Shade's vanish, shattered Frost)
var slow_turn = 0.0
var leave_v = 0          # how the winner leaves after the player loses
var armor_t = 0.0       # Frost's ice armour: blocks hits from the front
var slow_t = 0.0        # chilled: walks slower
var sp_cd = 4.0         # boss special cooldowns
var sp2_cd = 7.0
var sp = {}             # boss special state
var bkey = ""           # boss kind
var thr = null          # equipped throwable {type, n}
var released = false
var flee_dir = 1.0
var flee_done = false
var flee_jump = false
var stride := 0.0
var stride_x := 0.0
var stride_weight := 0.0
var pose_ovr = null      # pose forced by a finisher
var finished = false     # knocked out by a finisher (no revive)
var form = ""            # Hamilion: which boss it is copying ("" = itself)
var form_t = 4.0
var ch0 = {}             # Hamilion: its own look
var rage_said = false    # Tiger: berserk callout shown
var yolk_t = 0.0         # beach: egg on the head
var overboard = false    # ship: fell into the sea
var cpress = 0            # hits taken while pinned against a wall (corner finisher)
var cpress_t = -9.0
var alt = false          # mirror match: player 2's second costume (other colours, a headband)
var grab_k := 0.0           # grab: -1..1, the free fist winding up (<0) and punching (>0)
var thr_pop := 0.0
var milk_t := 0.0           # coconut milk running down the head          # a tucked-away throwable popping back into the hand
var grab_up := 0.0          # 0..1: how far up a grabber has to reach for a bigger victim
var ammo := 0               # Gunner / Sentry: rounds left for the turret
var tur_cd := 0.0           # until a new turret can be set up
var mag_t := 0.0            # next magazine from the sky while ammo is low
var regen_t := 0.0          # Panda: time since the last hit taken
var regen_hp := 0.0
var air_j := false          # Raven: second jump used
var nick := ""              # multiplayer nickname shown over the HUD bar
var corner_t := 0.0         # Captain: time spent pinned in a corner (starts the bull charge)
var bull_cd := 0.0          # Captain: bull charge cooldown
var heal := 0.0             # medicine: HP still to be restored, a little every frame
var sink_v := 0             # which of the 5 ways a dead body goes under the water
var slide_t := 0.0          # thrown by a boss: skidding along the ground
var roots_t := 0.0          # held in Chrysanthemum's twigs: can't move or strike
var golem_cd := 0.0         # Chrysanthemum: until the next pair of golems
var brk_cd := 0.0           # Chrysanthemum: until the next thorn breaker
var spk := ""               # the fighter's own Special in progress (scripts/specials.gd)
var spx := {}               # its state
var burn_t := 0.0           # set alight by Fox: loses a little HP every half second
var burn_k := 0.0
var dazed_t := 0.0          # stunned by Wolf's howl: stars over the head
var ice := false            # the roots holding it are Aquarius's ice, not vines

var sigil := {}  # Deimas only. Network snapshots send ids, never a second fighter instance.

## Whose body is on the screen: my own or, for Deimas, the one he turned into.
func shape() -> int:
	return int(sigil.form) if not sigil.is_empty() and int(sigil.form) >= 0 else id

var worn := -1           # the shape and the costume ch was made for
func wear(source: int, second: bool) -> void:
	if worn == source and alt == second: return
	ch = D.char_of(source)
	worn = source
	alt = false
	if second: make_alt()

func refresh_form() -> void:
	if not sigil.is_empty(): wear(shape(), alt)

## No two fighters on the screen look the same. Those in their own bodies dress first (a mirror match: the later
## one takes the second costume), then the transformed: a copy of a fighter who is here takes the costume that
## fighter is not wearing. Works from ids and forms only, so both devices of a multiplayer match agree.
static func dress(all: Array) -> void:
	var taken := {}
	for turned in [false, true]:
		for f in all:
			if f == null or f.boss or (f.shape() != f.id) != turned: continue
			var second: bool = taken.has([f.shape(), false]) and not taken.has([f.shape(), true])
			f.wear(f.shape(), second)
			taken[[f.shape(), second]] = true

func _init(side: int, char_id: int) -> void:
	i = side
	id = char_id
	ch = D.char_of(char_id)
	worn = char_id
	if ch.key == "deimas":
		sigil = {form=-1, life=0.0, choice=0, menu=0.0, used=false, echo={}, queue=0.0, keep={}}
	boss = ch.has("arena")
	bkey = ch.key if boss else ""
	if bkey == "chameleon":
		ch = ch.duplicate(true)
		ch0 = ch.duplicate(true)
	hpmax = ch.hp
	hp = hpmax
	if ch.get("turret", false):
		ammo = D.TURRET.ammo
	lag = hpmax
	x = 660.0 if side == 1 else 300.0
	stride_x = x
	face = -1.0 if side == 1 else 1.0
	anim = randf() * 9.0
	pose = pose0()
	if ch.wp != "":
		if ch.wp == "gloves":
			inv = [{type="gloves", t=D.ITEM_DUR}]
		else:
			inv = [{type=ch.wp, hits=0}]
			if D.THROW.has(ch.wp): inv[0]["n"] = D.THROW[ch.wp].n
		cur = 0
	equip()

## Second costume for a mirror match: shifts the colours (dark for pale bodies) so the two copies never look alike.
func make_alt() -> void:
	if alt:
		return
	alt = true
	ch = ch.duplicate(true)
	var sh = func(c: Color, k: float) -> Color:
		if c.s < .22:
			# white or grey: a dark "shadow" version with a cool tint
			return Color.from_hsv(.62, .25, clampf(c.v * .42 + .06, 0, 1), c.a)
		return Color.from_hsv(fposmod(c.h + k, 1.0), c.s, c.v, c.a)
	for key in ["main", "mainD", "leg", "legD"]:
		ch[key] = sh.call(ch[key], .5)
	if not ch.org:
		ch["skin"] = sh.call(ch.skin, .5)
	ch["acc"] = Color.from_hsv(fposmod(ch.acc.h + .42, 1.0), max(.65, ch.acc.s), max(.85, ch.acc.v))
	if ch.has("fl"):
		ch["fl"] = Color.from_hsv(fposmod(ch.fl.h + .42, 1.0), ch.fl.s, ch.fl.v)
	ch["bar"] = [Color.from_hsv(fposmod(ch.bar[0].h + .42, 1.0), max(.35, ch.bar[0].s), ch.bar[0].v), Color.from_hsv(fposmod(ch.bar[1].h + .42, 1.0), max(.6, ch.bar[1].s), ch.bar[1].v)]

## 1 when the body topples backwards, -1 when it goes down face first.
func ko_dir() -> float:
	return -1.0 if ko_style in [1, 3, 9] else 1.0

## The part that took the most.
func sorest() -> String:
	var best := "body"
	for k in sore:
		if float(sore[k]) > float(sore.get(best, 0.0)): best = k
	return best

## Turning of the whole body in the air after a combo's last blow. Only a look: the fight does not know about it.
func tumble_angle() -> float:
	if tumble == "" or st != "hurt": return 0.0
	var k := clampf(t / (.62 if tumble == "flip" else .5), 0.0, 1.0)
	match tumble:
		"flip": return TAU * k * k * (3.0 - 2.0 * k)          # over backwards, once
		"twirl": return -TAU * 2.0 * (1.0 - pow(1.0 - k, 2.0))   # two quick turns
		"skid": return 1.05 * sin(PI * clampf(t / .7, 0.0, 1.0)) # thrown back flat, then up again
		"slam": return -1.2 * sin(PI * clampf(t / .9, 0.0, 1.0)) # bent double, nose to the ground
	return 0.0

func _ko_pose() -> Dictionary:
	var tw = sin(t * 40.0) * .15 if (ko_land and t > 1.2 and t < 1.5) else 0.0
	if ko_style == 5 and not ko_land:    # tucked in for the backflip
		return {lean=.5, fUa=1.2, fFa=2.0, bUa=1.0, bFa=1.9, bTh=1.3, bSh=-.9, fTh=1.7, fSh=-.5}
	if ko_style == 8 and not ko_land:    # a corkscrew: arms and legs trail behind the turn
		return {lean=-.2, fUa=2.6, fFa=2.9, bUa=-.5, bFa=-1.0, bTh=-.5, bSh=-.8, fTh=-.1, fSh=-.5}
	if ko_style == 6:                    # the legs went first
		if not ko_land: return {lean=-.55, fUa=-.9, fFa=-.5, bUa=-1.4, bFa=-1.0, bTh=1.2, bSh=1.0, fTh=1.6, fSh=1.5}
		return {lean=0.0, fUa=1.5 + tw, fFa=2.6, bUa=-1.4, bFa=-1.5, bTh=.1, bSh=-.1, fTh=.8 + tw, fSh=-.7}
	if ko_style == 7:                    # sliding on the back, heels up, then still
		var up := clampf(1.0 - t, 0.0, 1.0) if ko_land else 1.0
		return {lean=-.05, fUa=3.0, fFa=3.1, bUa=2.7, bFa=2.9 + tw, bTh=.1 + .4 * up, bSh=.6 * up, fTh=.2 + .7 * up, fSh=.8 * up}
	if ko_style == 9:                    # flat on the face, limbs spread
		if not ko_land: return {lean=.9, fUa=.6, fFa=.2, bUa=.2, bFa=0.0, bTh=.6, bSh=-1.3, fTh=.9, fSh=-1.2}
		return {lean=0.0, fUa=2.2 + tw, fFa=2.0, bUa=-2.0, bFa=-1.8, bTh=-.5, bSh=-.6, fTh=.5, fSh=.6}
	if ko_style == 10:
		if not ko_land:    # sits down with a bump, sways, then rolls over backwards from where it sits
			var sway := sin(t * 7.0) * .16
			var sat := 1.0 - clampf(koA / 1.4, 0.0, 1.0)
			return {lean=-.15 + sway * sat, fUa=-.4, fFa=-.2, bUa=-.7, bFa=-.5, bTh=1.25 * sat, bSh=1.45 * sat, fTh=.3 + 1.15 * sat, fSh=1.55 * sat}
		return {lean=-.05, fUa=1.9 + tw, fFa=2.3, bUa=-1.8, bFa=-2.0, bTh=.05, bSh=-.1, fTh=.6, fSh=-.6}
	if ko_style == 1 or ko_style == 3:
		if ko_style == 3 and not ko_land and koA < .05:
			# knees buckle first: sinks to the knees, arms hanging, head down
			return {lean=.55, fUa=.3, fFa=.15, bUa=-.1, bFa=0.0, bTh=.7, bSh=-1.5, fTh=1.0, fSh=-1.4}
		if not ko_land:   # pitching forward, hands out to break the fall
			return {lean=.35, fUa=1.7, fFa=1.4, bUa=1.4, bFa=1.2, bTh=-.45, bSh=-.9, fTh=.25, fSh=-.3}
		return {lean=.05, fUa=2.7 + tw, fFa=2.9, bUa=.15, bFa=.05, bTh=-.05, bSh=-.2 + tw, fTh=.1, fSh=-.1}
	if ko_style == 2 and not ko_land:   # spinning, arms flung wide
		return {lean=-.3, fUa=1.7, fFa=1.9, bUa=-1.6, bFa=-1.4, bTh=-.3, bSh=-.2, fTh=.6, fSh=.2}
	if not ko_land:
		return {lean=-.7, fUa=2.7, fFa=3.1, bUa=2.2, bFa=2.6, bTh=.6, bSh=.1, fTh=1.0, fSh=.5}
	if ko_style == 4:   # sprawled after the bounce, one leg up
		return {lean=-.05, fUa=2.2 + tw, fFa=2.6, bUa=-1.2, bFa=-1.5, bTh=-.05, bSh=-.15, fTh=1.1 + tw, fSh=.9}
	return {lean=-.05, fUa=2.5 + tw, fFa=2.9, bUa=-1.5, bFa=-1.8, bTh=-.05, bSh=-.15 + tw, fTh=.35, fSh=-.05}

static func pose0() -> Dictionary:
	return {lean=.12, bUa=.55, bFa=2.45, fUa=.85, fFa=2.3, bTh=-.2, bSh=-.5, fTh=.45, fSh=.1}

func rage() -> bool:
	return hp > 0 and hp < hpmax * .25 and st != "ko"

func equip() -> void:
	var it = inv[cur] if cur >= 0 and cur < inv.size() else null
	wp = it if it != null and D.WP.has(it.type) else null
	gl = it if it != null and it.type == "gloves" else null
	thr = it if it != null and D.THROW.has(it.type) else null

# Two footfalls per cycle. Signed travel reverses a step instead of flipping
# the sine wave when changing direction. Large offsets are teleports.
func advance_stride(dt: float) -> bool:
	var scale: float = ch.get("scale", 1.3) if boss else 1.0
	var travel: float = (x - stride_x) * face / scale
	stride_x = x
	var walking: bool = st in ["walk", "leave", "win"] and y >= 0 and absf(travel) < 32
	var weight := clampf(absf(travel) / maxf(1.0, 100.0 * dt), 0, 1) if walking else 0.0
	stride_weight = lerpf(stride_weight, weight, 1.0 - exp(-24.0 * dt))
	if not walking: return false
	var old := stride
	stride = fposmod(stride + travel / 120.0, 1.0)
	return (old < .5) != (stride < .5) and stride_weight > .2

# Equal 36 px thigh and shin. The stance foot travels opposite the hip,
# while the other foot swings over the ground on a shallow arc.
static func _leg_angles(phase: float, hip: float) -> Vector2:
	var swing := phase > .5
	var t := phase * 2.0 - (1.0 if swing else 0.0)
	var dx := lerpf(-30, 30, smoothstep(0, 1, t)) if swing else 30.0 - 60.0 * t
	var dy := hip - (sin(PI * t) * 14.0 if swing else 0.0)
	var angle := atan2(dx, dy)
	var bend := acos(clampf(Vector2(dx, dy).length() / 72.0, 0, 1))
	return Vector2(angle + bend, angle - bend)

## Poses of the fighters' own Specials (scripts/specials.gd).
func _spec_pose() -> Dictionary:
	var r = anim * 26.0
	var run = {bTh=sin(r) * .6, bSh=sin(r) * .6 - .5, fTh=-sin(r) * .6 + .2, fSh=-sin(r) * .6 - .4}
	var p: Dictionary
	match spk:
		"echo":
			return {lean=-.17, fUa=1.25, fFa=1.88, bUa=-.8, bFa=1.6, bTh=-.25, bSh=-.42, fTh=.42, fSh=.05}
		"flame":
			p = {lean=.7, fUa=1.5, fFa=1.4, bUa=-1.0, bFa=-.4}
			p.merge(run)
		"howl":
			return {lean=-.6, fUa=-.6, fFa=-.3, bUa=-.9, bFa=-.5, bTh=-.3, bSh=-.6, fTh=.6, fSh=.1} if t > .2 else {lean=.45, fUa=.6, fFa=1.2, bUa=.4, bFa=1.0, bTh=-.1, bSh=-.6, fTh=.7, fSh=-.2}
		"dive":
			if spx.get("down", false):
				return {lean=.9, fUa=-.9, fFa=-.6, bUa=-1.0, bFa=-.7, bTh=-.2, bSh=-.3, fTh=1.4, fSh=1.2}
			return {lean=-.1, fUa=2.4, fFa=2.8, bUa=2.6, bFa=3.0, bTh=.8, bSh=-.9, fTh=1.1, fSh=-.8}
		"quake":
			if t < .32:
				return {lean=-.2, fUa=2.6, fFa=3.0, bUa=2.5, bFa=2.9, bTh=-.1, bSh=-.3, fTh=1.4, fSh=-.2}
			return {lean=.6, fUa=1.0, fFa=.6, bUa=.9, bFa=.5, bTh=-.5, bSh=-.9, fTh=.9, fSh=-.1}
		"ball", "boomer", "flock":
			if t < .2:
				return {lean=-.25, fUa=-2.0, fFa=-1.4, bUa=1.0, bFa=1.8, bTh=-.3, bSh=-.5, fTh=.6, fSh=.15}
			return {lean=.4, fUa=1.6, fFa=1.5, bUa=-.6, bFa=-.2, bTh=-.4, bSh=-.6, fTh=.8, fSh=.2}
		"stance":
			if spx.get("countered", false):
				return {lean=.35, fUa=1.55, fFa=1.55, bUa=.2, bFa=2.2, bTh=-.4, bSh=-.6, fTh=.7, fSh=.1}
			return {lean=-.05, fUa=1.1, fFa=2.9, bUa=.9, bFa=2.7, bTh=-.45, bSh=-.75, fTh=.7, fSh=.0}
		"blink":
			if t < .3:
				return {lean=.4, fUa=1.9, fFa=-.6, bUa=1.8, bFa=-.4, bTh=.7, bSh=-.6, fTh=1.0, fSh=-.4}
			return {lean=-.2, fUa=.4, fFa=1.8, bUa=1.0, bFa=1.9, fTh=1.5, fSh=1.5, bTh=-.4, bSh=-.6}
		"steam":
			var sj = sin(anim * 30.0) * .04
			return {lean=-.2 + sj, fUa=2.2, fFa=2.6, bUa=2.0, bFa=2.4, bTh=-.4, bSh=-.6, fTh=.6, fSh=.1}
		"iaido":
			if t < .12:
				return {lean=.5, fUa=-.4, fFa=.6, bUa=.6, bFa=1.6, bTh=-.6, bSh=-.9, fTh=1.0, fSh=-.2}
			return {lean=.5, fUa=1.7, fFa=1.9, bUa=-.6, bFa=-.2, bTh=-.6, bSh=-.9, fTh=1.0, fSh=.1}
		"claws":
			var cl = sin(t * 31.0)
			p = {lean=.5, fUa=1.4 + cl * .9, fFa=1.0 + cl * .6, bUa=1.4 - cl * .9, bFa=1.0 - cl * .6}
			p.merge(run)
		"sweep":
			return {lean=.9, fUa=1.6, fFa=1.4, bUa=-.4, bFa=.2, bTh=-1.2, bSh=-1.4, fTh=1.3, fSh=-.5}
		"bolt":
			var c2 = sin(anim * 18.0) * .05
			return {lean=-.15, fUa=3.0 + c2, fFa=3.1, bUa=.3, bFa=1.2, bTh=-.25, bSh=-.5, fTh=.45, fSh=.12}
		"charge":
			p = {lean=.6, fUa=1.3, fFa=2.6, bUa=.9, bFa=2.4}
			p.merge(run)
		"roll":
			return {lean=1.2, fUa=1.9, fFa=-.6, bUa=1.8, bFa=-.4, bTh=1.6, bSh=-1.6, fTh=1.7, fSh=-1.5}
		"water", "backstab":
			if t > .62 and spk == "backstab":
				return {lean=.35, fUa=1.55, fFa=1.55, bUa=.2, bFa=2.2, bTh=-.4, bSh=-.6, fTh=.7, fSh=.1}
			return {lean=-.1, fUa=2.6, fFa=3.0, bUa=2.4, bFa=2.9, bTh=-.1, bSh=-.3, fTh=.3, fSh=.1}
		_:
			return {lean=.12, bUa=.55, bFa=2.45, fUa=.85, fFa=2.3, bTh=-.2, bSh=-.5, fTh=.45, fSh=.1}
	return p

func target(grab_crush: bool) -> Dictionary:
	var s = sin(anim * 3.0) * .05
	var bob = (1.0 + sin(anim * 3.0)) * .05
	var b = {lean=.12 + sin(anim * 1.3) * .03, bUa=.55 + s, bFa=2.45 + s, fUa=.85 + s, fFa=2.3 + s, bTh=-.2 + bob, bSh=-.5 - bob, fTh=.45 + bob, fSh=.1 - bob}
	var air = y < -2
	if st == "ko":
		return _ko_pose()
	if (st == "fin" or st == "fin_d") and pose_ovr != null:
		return pose_ovr
	if st == "fin_d":   # dazed, swaying
		var dz = sin(anim * 5.0)
		return {lean=-.25 + dz * .12, fUa=.2 + dz * .3, fFa=.5, bUa=-.2 - dz * .3, bFa=.3, bTh=-.05, bSh=-.35, fTh=.35, fSh=-.1}
	if st == "morph":  # Hamilion changes colour: hunched, shaking
		var mj = sin(anim * 45.0) * .06
		return {lean=.45 + mj, fUa=1.9, fFa=-.5, bUa=1.8, bFa=-.4, bTh=.6, bSh=-.6, fTh=.9, fSh=-.3}
	if st == "molt":
		if t < .8:
			var mj2 = sin(anim * 50.0) * .07
			return {lean=-.1 + mj2, fUa=.9 + mj2, fFa=1.6, bUa=.7 - mj2, bFa=1.5, bTh=-.15, bSh=-.2, fTh=.25, fSh=.1}
		return {lean=.55, fUa=.6, fFa=1.4, bUa=.3, bFa=1.0, bTh=1.3, bSh=-1.2, fTh=.2, fSh=-1.4}
	if st == "cast":   # Frost: both fists up, then a slam into the ground
		if t < .3:
			return {lean=-.25, fUa=2.9, fFa=3.2, bUa=2.8, bFa=3.1, bTh=-.2, bSh=-.4, fTh=.4, fSh=.1}
		return {lean=.75, fUa=1.0, fFa=.5, bUa=.9, bFa=.4, bTh=-.5, bSh=-.9, fTh=.9, fSh=-.1}
	if st == "vanish":   # Shade: crouch, arms crossed, then gone in smoke
		return {lean=.4, fUa=1.9, fFa=-.6, bUa=1.8, bFa=-.4, bTh=.7, bSh=-.6, fTh=1.0, fSh=-.4}
	if st == "kunai":    # Shade: airborne fan throw
		if t < .33:
			return {lean=-.3, fUa=-2.0, fFa=-1.2, bUa=2.2, bFa=2.6, bTh=.7, bSh=-.5, fTh=1.2, fSh=.1}
		return {lean=.4, fUa=1.6, fFa=1.5, bUa=-.8, bFa=-.2, bTh=.3, bSh=-.4, fTh=.9, fSh=.3}
	if st == "bull":     # Captain: head down like a bull, pawing the deck, then a charge
		if t < .45:
			var paw = sin(anim * 22.0)
			return {lean=.85, fUa=-.6, fFa=.5, bUa=-.8, bFa=.4, bTh=-.3 + paw * .35, bSh=-.6 - absf(paw) * .4, fTh=.9, fSh=-.2}
		var bp = anim * 30.0
		return {lean=1.0, fUa=-.9, fFa=-.2, bUa=-1.1, bFa=-.3, bTh=sin(bp) * .7, bSh=sin(bp) * .6 - .55, fTh=-sin(bp) * .7 + .25, fSh=-sin(bp) * .6 - .45}
	if st == "rush":     # Thunder: hunched charge, arms swept back
		var rv = sin(anim * 50.0) * .03 if t < .7 else 0.0
		var rp = anim * 26.0
		var legs = {bTh=sin(rp) * .6, bSh=sin(rp) * .6 - .5, fTh=-sin(rp) * .6 + .2, fSh=-sin(rp) * .6 - .4} if t >= .7 else {bTh=-.4, bSh=-.7, fTh=.8, fSh=.1}
		var r = {lean=.75 + rv, fUa=-.9, fFa=-.3, bUa=-1.1, bFa=-.5}
		r.merge(legs, true)
		return r
	if st == "wind":     # Confetti: hunched over the box, front hand cranking the key, then a lob
		if t < .8:
			var cr = t * 22.0
			return {lean=.35, fUa=1.3 + sin(cr) * .45, fFa=2.2 + cos(cr) * .6, bUa=1.0, bFa=1.9, bTh=-.1, bSh=-.5, fTh=.6, fSh=0.0}
		return {lean=-.1, fUa=2.6, fFa=2.6, bUa=.3, bFa=1.6, bTh=-.4, bSh=-.6, fTh=.5, fSh=.2}
	if st == "blast":    # Confetti: toy blaster held out at arm's length, a kick back on each shot
		var rc = .12 * max(0.0, 1.0 - fmod(t - .35, .2) / .08) if t > .35 and t < .9 else 0.0
		return {lean=-.05 - rc, fUa=1.6 + rc, fFa=1.6 + rc * 1.5, bUa=1.2, bFa=1.9, bTh=-.35, bSh=-.6, fTh=.55, fSh=.15}
	if st == "deflate":  # Confetti: shrivels and wheezes, then flails while zipping around
		if t < .7:
			var dj = sin(anim * 40.0) * .06
			return {lean=.3 + dj, fUa=.4, fFa=.6, bUa=.3, bFa=.5, bTh=.3, bSh=-.9, fTh=.7, fSh=-.6}
		var fl = sin(anim * 30.0)
		return {lean=-.5, fUa=2.5 + fl * .5, fFa=3.0, bUa=-1.0 - fl * .5, bFa=-.5, bTh=.6 + fl * .3, bSh=.2, fTh=-.2 - fl * .3, fSh=-.4}
	if st == "spec":
		return _spec_pose()
	if st == "clash":    # locked fists against the other's, trembling
		var cj = sin(anim * 40.0) * .05
		return {lean=.35 + cj, fUa=1.6 + cj, fFa=1.55, bUa=1.25, bFa=1.95, bTh=-.55, bSh=-.85, fTh=.75, fSh=.1}
	if st == "stun":     # dizzy wobble
		var w = sin(anim * 7.0)
		return {lean=-.2 + w * .15, fUa=.3 + w * .2, fFa=.6, bUa=.1 - w * .2, bFa=.5, bTh=-.1, bSh=-.3, fTh=.3, fSh=.05}
	if st == "call":     # Thunder: antenna arm raised
		var c2 = sin(anim * 18.0) * .05
		return {lean=-.15, fUa=3.0 + c2, fFa=3.1, bUa=.3, bFa=1.2, bTh=-.25, bSh=-.5, fTh=.45, fSh=.12}
	if st == "shatter":  # Frost: rigid, trembling
		var j = sin(anim * 60.0) * .05
		return {lean=-.1 + j, fUa=.9 + j, fFa=1.6, bUa=.7 - j, bFa=1.5, bTh=-.15, bSh=-.2, fTh=.25, fSh=.1}
	if st == "crows":    # Shade: kneels before dissolving
		return {lean=.55, fUa=.6, fFa=1.4, bUa=.3, bFa=1.0, bTh=1.3, bSh=-1.2, fTh=.2, fSh=-1.4}
	if st == "eject":
		return {lean=-.7, fUa=2.7, fFa=3.1, bUa=2.2, bFa=2.6, bTh=.6, bSh=.1, fTh=1.0, fSh=.5}
	if st == "pick":
		return {lean=.6, fUa=.4, fFa=.6, bUa=.2, bFa=1.2, bTh=.6, bSh=-.7, fTh=1.0, fSh=-.4}
	if st == "rise":
		var u = clampf(t / .9, 0, 1)
		return {lean=-.25 * u, fUa=2.7, fFa=3.05, bUa=2.5, bFa=2.95, bTh=-.1, bSh=-.2, fTh=.25, fSh=.1}
	if st == "leap":
		if leap.get("ph", "") == "prep":
			var q = sin(anim * 30.0) * .04
			return {lean=.5 + q, fUa=-.7, fFa=-.2, bUa=-.9, bFa=-.4, bTh=.8, bSh=-.55, fTh=1.15, fSh=-.25}
		if vy < 0:
			return {lean=-.15, fUa=2.95, fFa=3.15, bUa=2.8, bFa=3.05, bTh=.7, bSh=-.5, fTh=1.2, fSh=.15}
		return {lean=.45, fUa=1.7, fFa=1.0, bUa=1.6, bFa=.9, bTh=.1, bSh=-.05, fTh=.45, fSh=.35}
	if st == "float":
		var sw = sin(anim * 2.4)
		return {lean=-.15 + sw * .08, fUa=-.4 + sw * .25, fFa=-.2, bUa=.5 - sw * .25, bFa=.3, bTh=.35 + sw * .2, bSh=-.6, fTh=-.1 - sw * .2, fSh=-.9}
	if st == "flee":
		if t < .8:
			var sh = sin(t * 46.0) * .12
			return {lean=-.35 + sh, fUa=2.6, fFa=3.0, bUa=2.3, bFa=2.9, bTh=-.3 + sh, bSh=-.5, fTh=.4, fSh=.1}
		var r = anim * 24.0
		return {lean=.55, fUa=-1.2 + sin(r) * 1.1, fFa=-.4, bUa=1.4 - sin(r) * 1.1, bFa=2.2, bTh=sin(r) * .95, bSh=sin(r) * .95 - .6 - max(0.0, cos(r)) * .6, fTh=-sin(r) * .95, fSh=-sin(r) * .95 - .6 - max(0.0, -cos(r)) * .6}
	if st == "hurt":
		if hurt_v == "coco":
			# whiplash from a coconut: the head snaps back, the hips are thrown forward, arms flung out
			var k: float = clampf(t / .12, 0, 1)
			var rec: float = clampf((t - .35) / .4, 0, 1)
			var hk: float = k * (1.0 - rec * .6)
			return {lean=-.85 * hk, fUa=-1.3 * hk + .4, fFa=-.7 * hk + .6, bUa=-1.6 * hk + .2, bFa=-1.1 * hk + .4, bTh=.35 * hk - .1, bSh=-.55 - .2 * hk, fTh=.75 * hk + .2, fSh=-.1 - .3 * hk}
		if hurt_v == "low":
			return {lean=.55, fUa=.4, fFa=.9, bUa=.3, bFa=1.0, bTh=-.35, bSh=-.7, fTh=.65, fSh=.1}
		return {lean=-.5, fUa=-.9, fFa=-.4, bUa=-1.1, bFa=-.7, bTh=-.4, bSh=-.45, fTh=.3, fSh=.25}
	if hp < hpmax * .35 and st != "win":
		var h = sin(anim * 5.0) * .06
		b.lean += .14 + h
		b.bUa = .25
		b.bFa = 1.85
		b.fUa += h
	if st == "win" and absf(vx) < 1:
		return _win_pose()
	if st == "grab":
		# upright, front hand on the victim's collar (raised to reach a bigger one), back fist cocked
		var gu: float = grab_up
		var sq: float = sin(anim * 40.0) * .05 if grab_crush else 0.0
		# the free fist: cocked back, drawn further back, then driven into the face
		var gk: float = grab_k
		var bua: float = -.35 + (gk * .5 if gk < 0 else gk * 2.0)
		var bfa: float = 1.9 + (gk * .3 if gk < 0 else -gk * .35)
		return {lean=.06 - gu * .08 + maxf(0.0, gk) * .12, fUa=1.78 + gu * .45 + sq, fFa=1.62 + gu * .5, bUa=bua, bFa=bfa, bTh=-.3, bSh=-.55, fTh=.42, fSh=.08}
	if st == "grabbed":
		# held by the collar: leans away, both hands clawing at the wrist; the legs dangle when lifted
		var sh2 = sin(anim * 40.0) * .08 if grab_crush else 0.0
		var lift: bool = y < -6
		var lg = {bTh=.15 + sh2, bSh=-.15, fTh=.4 - sh2, fSh=.1} if lift else {bTh=-.25, bSh=-.45, fTh=.3, fSh=.1}
		var snap: float = maxf(0.0, grab_k) * .45   # the head snaps back under the punch
		var r = {lean=-.18 + sh2 - snap, fUa=1.45 + sh2, fFa=2.5, bUa=1.2 - sh2, bFa=2.35}
		r.merge(lg, true)
		return r
	if st == "ult":
		return {lean=-.25 + sin(anim * 30.0) * .03, fUa=-.6, fFa=.5, bUa=-.8, bFa=.2, bTh=-.55, bSh=-1.0, fTh=.8, fSh=.1}
	if air:
		var tuck := smoothstep(-490.0, -40.0, vy)
		var extend := smoothstep(40.0, 480.0, vy)
		b = mix(b, {bTh=-.05, bSh=-.15, fTh=.3, fSh=.1, lean=.02, fUa=1.35, bUa=1.15}, 1.0)
		b = mix(b, {bTh=.65, bSh=-.55, fTh=1.25, fSh=.15, lean=.18, fUa=.9, bUa=.6}, tuck)
		b = mix(b, {bTh=.15, bSh=-.1, fTh=.55, fSh=.35, lean=.08, fUa=.65, bUa=.25}, extend)
	elif st in ["walk", "leave", "win", "idle"] and stride_weight > .01:
		var hip := 62.5 - 2.6 * cos(stride * TAU * 2)
		var front := _leg_angles(stride, hip)
		var back := _leg_angles(fposmod(stride + .5, 1.0), hip)
		var swing := cos(TAU * stride) * .25
		var lean := clampf(vx * face / 240.0, -1.0, 1.5) * .12
		b = mix(b, {fTh=front.x, fSh=front.y, bTh=back.x, bSh=back.y,
			fUa=b.fUa - swing, bUa=b.bUa + swing, fFa=b.fFa - swing * .45,
			bFa=b.bFa + swing * .45, lean=b.lean + lean}, stride_weight)
	if st == "leave":
		match leave_v:
			0:   # waving goodbye over the shoulder
				var wv = sin(anim * 9.0) * .35
				b.merge({fUa=2.75 + wv * .3, fFa=3.4 + wv, lean=b.lean - .08}, true)
				if absf(vx) < 1:
					b.merge({lean=-.1, bTh=-.15, bSh=-.35, fTh=.35, fSh=.1}, true)
			1:   # sprint: deep lean, pumping arms
				var rp = anim * 15.0
				b.merge({lean=.5, fUa=.9 + sin(rp) * .8, fFa=2.4, bUa=.6 - sin(rp) * .8, bFa=2.3}, true)
			2:   # hands behind the head
				b.merge({lean=-.12, fUa=2.6, fFa=4.3, bUa=2.5, bFa=4.4}, true)
			3:   # ship: sprint, leap over the rail, then hang from the parachute lines
				if chute > 0:
					var sw = sin(anim * 2.4) * .12
					b.merge({lean=-.05 + sw * .3, fUa=2.75, fFa=3.05, bUa=2.85, bFa=3.15, bTh=.15 + sw, bSh=.05 + sw, fTh=.3 - sw, fSh=.2 - sw}, true)
				elif y < -2:
					b.merge({lean=.3, fUa=2.4, fFa=2.8, bUa=2.2, bFa=2.6, bTh=-.6, bSh=-1.2, fTh=.9, fSh=-.2}, true)
				else:
					var rp = anim * 15.0
					b.merge({lean=.5, fUa=.9 + sin(rp) * .8, fFa=2.4, bUa=.6 - sin(rp) * .8, bFa=2.3}, true)
		return b
	if land_t > 0 and atk == "" and not air:
		b = mix(b, {lean=.32, bTh=.6, bSh=-.6, fTh=1.0, fSh=-.3, fUa=.6, fFa=1.8, bUa=.3, bFa=2.0}, smoothstep(0, .16, land_t) * (.55 if st == "walk" else 1.0))
	if wp != null and atk == "":
		b.fUa = .7 + s
		b.fFa = 2.0 + s
	if st == "block":
		b.merge({lean=-.08, fUa=.15, fFa=2.95, bUa=.3, bFa=2.85, bTh=-.35, bSh=-.6, fTh=.5, fSh=.15}, true)
		return b
	if st == "parry":
		b.merge({lean=.3, fUa=1.9, fFa=2.4, bUa=.4, bFa=2.6}, true)
		return b
	if atk != "":
		var e: float = A.a1 + .04
		if atk == "t" and thr != null and thr.type == "crossbow":
			# aim and shoot: both arms level, small recoil after the release
			var aim = {lean=.05, fUa=1.5, fFa=1.55, bUa=1.35, bFa=1.6, bTh=-.3, bSh=-.55, fTh=.5, fSh=.15}
			var kick2 = {lean=-.12, fUa=1.75, fFa=1.9, bUa=1.6, bFa=1.95}
			if t < A.a0:
				return mix(b, aim, min(1.0, t / (A.a0 * .6)))
			return mix(mix(b, aim, 1.0), kick2, clampf(1.0 - (t - A.a0) / .2, 0, 1))
		if atk == "t":
			var back = {lean=-.18, fUa=-2.3, fFa=-1.5}
			var fwd = {lean=.45, fUa=1.75, fFa=1.6}
			if t < A.a0:
				return mix(b, back, t / A.a0)
			if t < A.a0 + .07:
				return mix(mix(b, back, 1.0), fwd, (t - A.a0) / .07)
			return mix(mix(b, fwd, 1.0), b, min(1.0, (t - A.a0 - .07) / (A.d - A.a0 - .07)))
		if atk == "w":
			var up = {lean=-.12, fUa=2.6, fFa=3.5}
			var dn = {lean=.38, fUa=1.45, fFa=1.15}
			if t < A.a0:
				return mix(b, up, t / A.a0)
			if t < e:
				return mix(mix(b, up, 1.0), dn, (t - A.a0) / (e - A.a0))
			return mix(mix(b, dn, 1.0), b, min(1.0, (t - e) / (A.d - e)))
		var k: float = _curve(t, A.a0, e, A.d)
		var a: Dictionary
		if cmb != "":
			a = CMB_POSE[cmb]
			if cmb == "hammer" and t < A.a0:
				return mix(b, {lean=-.2, fUa=2.9, fFa=3.2, bUa=2.8, bFa=3.1, bTh=-.1, bSh=-.2, fTh=.35, fSh=.1}, min(1.0, t / (A.a0 * .8)))
		elif atk == "d":
			# kneels and plants the turret on the ground in front
			a = {lean=.62, fUa=1.15, fFa=.7, bUa=.8, bFa=.9, fTh=1.25, fSh=-.55, bTh=.45, bSh=-1.15}
		elif atk == "p":
			a = _punch_pose(combo % 2 == 1, av)
		elif atk == "k":
			if combo == 0 and av == 1:
				a = {lean=-.05, fTh=1.05, fSh=1.2, bTh=-.35, bSh=-.75, fUa=.3, fFa=2.6, bUa=-.4, bFa=.6}
			elif combo == 0 and av == 2:
				a = {lean=-.6, fTh=2.15, fSh=2.25, bTh=-.05, bSh=-.1, fUa=-.2, fFa=.9, bUa=-1.1, bFa=-.3}
			elif combo == 2:
				a = {lean=-.5, fTh=2.0, fSh=2.15, bTh=-.1, bSh=-.2, fUa=-.4, fFa=.6, bUa=-1.0, bFa=-.2}
			elif combo == 1:
				a = {lean=-.22, bTh=1.5, bSh=1.55, fTh=0.0, fSh=-.1, fUa=.2, fFa=2.6, bUa=-.5, bFa=.4}
			else:
				a = {lean=-.28, fTh=1.55, fSh=1.62, bTh=-.05, bSh=-.1, fUa=.1, fFa=2.7, bUa=-.7, bFa=.3}
		else:
			a = {lean=.55, fUa=1.5, fFa=1.55, bUa=1.4, bFa=1.6, fTh=.7, fSh=.2, bTh=-.8, bSh=-.9}
		b = mix(b, a, k)
	return b

## Attack timing with more in-between frames: wind-up (pull back), accelerate into the hit
## with a small overshoot, settle, then an eased recovery.
static func _curve(t: float, a0: float, e: float, d: float) -> float:
	var w = a0 * .45
	if t < w:
		var u = t / w
		return -.28 * u * (2.0 - u)
	if t < a0:
		var u2 = (t - w) / (a0 - w)
		return lerpf(-.28, 1.12, u2 * u2)
	if t < e:
		return lerpf(1.12, 1.0, (t - a0) / max(.001, e - a0))
	var r = clampf((t - e) / max(.001, d - e), 0, 1)
	return 1.0 - r * r * (3.0 - 2.0 * r)

const CMB_POSE := {
	"whirl": {lean=-.55, bTh=2.05, bSh=2.3, fTh=-.1, fSh=-.2, fUa=-.8, fFa=.2, bUa=1.0, bFa=1.6},
	"ram": {lean=.8, fUa=.9, fFa=1.4, bUa=.2, bFa=2.0, bTh=-.65, bSh=-.85, fTh=.75, fSh=.4},
	"launch": {lean=.08, fUa=2.6, fFa=3.0, fTh=1.9, fSh=.25, bTh=-.1, bSh=-.25, bUa=.4, bFa=2.2},
	"hammer": {lean=.65, fUa=1.25, fFa=.9, bUa=1.2, bFa=.85, bTh=-.45, bSh=-.75, fTh=.75, fSh=.1},
}

static func _punch_pose(back_hand: bool, v: int) -> Dictionary:
	var p: Dictionary
	match v:
		1: p = {lean=.5, fUa=1.35, fFa=2.15, bUa=.5, bFa=2.6, bTh=-.3, fTh=.55}      # hook
		2: p = {lean=.16, fUa=2.15, fFa=2.85, bUa=.5, bFa=2.4, bTh=-.25, bSh=-.6, fTh=.4} # uppercut
		_: p = {lean=.32, fUa=1.55, fFa=1.58, bUa=.4, bFa=2.5}                       # straight
	if back_hand:
		var q = p.duplicate()
		q.bUa = p.fUa; q.bFa = p.fFa; q.fUa = p.bUa; q.fFa = p.bFa
		q.lean = p.lean + .06
		return q
	return p

## Six victory animations, one is picked at random every time a round is won.
func _win_pose() -> Dictionary:
	var q = anim
	var k = clampf(t / .5, 0, 1)
	match win_v:
		1:   # both arms waving, hopping
			var w = sin(q * 9.0)
			return {lean=-.05, fUa=2.8 + w * .3, fFa=3.0 + w * .45, bUa=2.8 - w * .3, bFa=3.0 - w * .45, bTh=-.1, bSh=-.3, fTh=.3, fSh=0.0}
		2:   # a slow bow
			var bw = clampf((t - .3) / .7, 0, 1) * (1.0 if fmod(t, 3.0) < 2.2 else .3)
			return {lean=.95 * bw, fUa=.35, fFa=.5, bUa=.2, bFa=.3, bTh=-.05, bSh=-.05, fTh=.1, fSh=.05}
		3:   # flexing
			var f2 = sin(q * 8.0) * .15
			return {lean=-.12 + sin(q * 4.0) * .04, fUa=1.6, fFa=3.0 + f2, bUa=1.3, bFa=2.9 - f2, bTh=-.25, bSh=-.4, fTh=.4, fSh=.15}
		4:   # little dance
			var d2 = q * 8.0
			return {lean=sin(d2 * .5) * .2, fUa=1.2 + sin(d2) * .6, fFa=2.2 + sin(d2) * .5, bUa=1.2 - sin(d2) * .6, bFa=2.2 - sin(d2) * .5,
				bTh=sin(d2) * .5, bSh=sin(d2) * .5 - .4, fTh=-sin(d2) * .5 + .2, fSh=-sin(d2) * .5 - .2}
		5:   # "come on" taunt
			return {lean=-.1, fUa=1.35, fFa=2.2 + sin(q * 10.0) * .5, bUa=.3, bFa=1.1, bTh=-.25, bSh=-.45, fTh=.45, fSh=.15}
		_:   # fist pump
			return {lean=0.0, fUa=2.9 + sin(q * 6.0) * .15 * k, fFa=3.1, bUa=-.4, bFa=.2, bTh=-.15, bSh=-.2, fTh=.2, fSh=.15}

static func mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var o = {}
	for key in a:
		o[key] = a[key] + (b.get(key, a[key]) - a[key]) * k
	return o
