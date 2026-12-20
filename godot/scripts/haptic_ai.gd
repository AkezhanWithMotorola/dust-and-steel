extends RefCounted
## Vibration AI: a small neural network that turns an impact into a vibration pattern.
##
## Input: what touched you (an item of the game with its physical properties: mass, hardness, sharpness, metal
## ring, and its effect: explosive, electric, cold, shatter, thorns, fire, hollow, flutter, heal, ammo, pickup),
## your role (you were hit, you hit, you blocked, it went off near you, you picked it up, your weapon broke),
## the damage, the speed and the distance.
## Output: the amplitude of the vibration in 16 frames of 20 ms (320 ms), turned into pulses for
## Input.vibrate_handheld / joypad rumble by `to_pulses`.
##
## The network is trained by tools/train_haptic.gd in epochs. Its teacher (`teacher`) is the set of rules of a
## good vibration written down from haptic design: the strike's energy sets the strength (perceived on a log
## scale), mass sets the length, hard and sharp things start crisply and soft ones swell, metal rings in a
## stutter, each effect has its own texture, what you deal is lighter and shorter than what you take, a block is
## one dry tick. Bare hands follow the game's hand-made patterns. The network learns all items at once from
## their properties, so a new item (or a damage the rules were never shown) still gets a fitting vibration.

const FRAMES := 16
const FRAME_MS := 20
const NET_PATH := "res://ai/haptic_net.json"
const NN := preload("res://scripts/nn.gd")

## Every item of the game that can touch a fighter. m = mass, hard = hardness, sharp = edge/point,
## ring = metal ringing, fx = effect. Values 0..1.
const ITEMS := {
	# bare hands
	"fist": {m=.25, hard=.4, sharp=0.0, ring=0.0, fx=""},
	"kick": {m=.4, hard=.45, sharp=0.0, ring=0.0, fx=""},
	# weapons in hand
	"stick": {m=.3, hard=.45, sharp=.05, ring=.1, fx=""},
	"sword": {m=.45, hard=.9, sharp=.9, ring=.8, fx=""},
	"club": {m=.8, hard=.6, sharp=0.0, ring=.1, fx=""},
	"dagger": {m=.15, hard=.85, sharp=.95, ring=.5, fx=""},
	"gloves": {m=.35, hard=.3, sharp=0.0, ring=0.0, fx=""},
	"boots": {m=.5, hard=.5, sharp=0.0, ring=0.0, fx=""},
	# thrown and fired
	"rock": {m=.55, hard=.85, sharp=.1, ring=.05, fx=""},
	"snowball": {m=.2, hard=.1, sharp=0.0, ring=0.0, fx="cold"},
	"pot": {m=.4, hard=.7, sharp=.1, ring=.2, fx="shatter"},
	"barrel": {m=.9, hard=.5, sharp=0.0, ring=.1, fx="explosive"},
	"bomb": {m=.5, hard=.6, sharp=0.0, ring=.1, fx="explosive"},
	"kunai": {m=.12, hard=.9, sharp=1.0, ring=.4, fx=""},
	"knives": {m=.15, hard=.9, sharp=.95, ring=.5, fx=""},
	"shuriken": {m=.1, hard=.9, sharp=.9, ring=.6, fx=""},
	"crossbow": {m=.15, hard=.7, sharp=.9, ring=.1, fx=""},
	"coconut": {m=.6, hard=.6, sharp=0.0, ring=0.0, fx="hollow"},
	"zap": {m=.05, hard=0.0, sharp=0.0, ring=0.0, fx="electric"},
	"laser": {m=0.0, hard=0.0, sharp=.3, ring=0.0, fx="electric"},
	"bullet": {m=.05, hard=.95, sharp=.7, ring=.2, fx=""},
	"anchor": {m=1.0, hard=.95, sharp=.2, ring=.7, fx=""},
	"sparkball": {m=.1, hard=0.0, sharp=0.0, ring=0.0, fx="electric"},
	"boomer": {m=.6, hard=.6, sharp=0.0, ring=.1, fx=""},
	"crow": {m=.15, hard=.1, sharp=.4, ring=0.0, fx="flutter"},
	"rocket": {m=.35, hard=.6, sharp=.1, ring=.1, fx="explosive"},
	# things on the arenas
	"hay": {m=.2, hard=.05, sharp=.1, ring=0.0, fx=""},
	"crystal": {m=.3, hard=1.0, sharp=.7, ring=.9, fx="cold"},
	"cactus": {m=.3, hard=.3, sharp=.6, ring=0.0, fx="thorn"},
	"snowman": {m=.5, hard=.15, sharp=0.0, ring=0.0, fx="cold"},
	"lantern": {m=.3, hard=.6, sharp=.1, ring=.3, fx="fire"},
	"crates": {m=.6, hard=.55, sharp=.1, ring=0.0, fx="shatter"},
	"palm": {m=.7, hard=.5, sharp=0.0, ring=0.0, fx=""},
	# picked up
	"medkit": {m=.1, hard=0.0, sharp=0.0, ring=0.0, fx="heal"},
	"mag": {m=.2, hard=.8, sharp=0.0, ring=.3, fx="ammo"},
	"weapon": {m=.3, hard=.6, sharp=0.0, ring=.2, fx="pickup"},
}
const ITEM_KEYS := ["fist", "kick", "stick", "sword", "club", "dagger", "gloves", "boots", "rock", "snowball", "pot", "barrel",
	"bomb", "kunai", "knives", "shuriken", "crossbow", "coconut", "zap", "laser", "bullet", "anchor", "sparkball", "boomer", "crow",
	"rocket", "hay", "crystal", "cactus", "snowman", "lantern", "crates", "palm", "medkit", "mag", "weapon"]
const FX := ["", "explosive", "electric", "cold", "shatter", "thorn", "fire", "hollow", "flutter", "heal", "ammo", "pickup"]
## hurt = it hit you, hit = you hit with it, block = you blocked it, near = it went off near you,
## pick = you picked it up, break = your weapon broke
const ROLES := ["hurt", "hit", "block", "near", "pick", "break"]
const ROLE_K := {"hurt": 1.0, "hit": .72, "block": .42, "near": .6, "pick": .55, "break": .6}
const ROLE_LEN := {"hurt": 16, "hit": 10, "block": 3, "near": 14, "pick": 10, "break": 8}
const N_IN := 36 + 4 + 12 + 6 + 4

var net = null
var meta := {}
var _cache := {}

func _init(path := NET_PATH) -> void:
	var d = _load(path)
	var n = NN.new()
	if d.has("net") and n.from_dict(d.net) and n.sizes[0] == N_IN and n.sizes[-1] == FRAMES:
		net = n
		meta = d.get("meta", {})

static func _load(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text()) if f else null
	return d if d is Dictionary else {}

## ctx: {item, role, dm (damage), v (speed 0..1), dist (0..1, for "near")}
static func features(ctx: Dictionary) -> PackedFloat32Array:
	var x := PackedFloat32Array()
	x.resize(N_IN)
	x.fill(0.0)
	var it: String = ctx.get("item", "fist")
	var p: Dictionary = ITEMS.get(it, ITEMS.fist)
	var k := ITEM_KEYS.find(it)
	if k >= 0: x[k] = 1.0
	x[36] = p.m; x[37] = p.hard; x[38] = p.sharp; x[39] = p.ring
	x[40 + maxi(0, FX.find(p.fx))] = 1.0
	x[52 + maxi(0, ROLES.find(ctx.get("role", "hurt")))] = 1.0
	x[58] = clampf(float(ctx.get("dm", 8.0)) / 30.0, 0.0, 1.0)
	x[59] = clampf(float(ctx.get("v", .5)), 0.0, 1.0)
	x[60] = clampf(float(ctx.get("dist", 0.0)), 0.0, 1.0)
	x[61] = 1.0
	return x

## The rules of a good vibration (the teacher). Returns FRAMES amplitudes 0..1.
static func teacher(ctx: Dictionary) -> PackedFloat32Array:
	var it: String = ctx.get("item", "fist")
	var p: Dictionary = ITEMS.get(it, ITEMS.fist)
	var role: String = ctx.get("role", "hurt")
	var dm: float = clampf(float(ctx.get("dm", 8.0)) / 30.0, 0.0, 1.0)
	var v: float = clampf(float(ctx.get("v", .5)), 0.0, 1.0)
	var dist: float = clampf(float(ctx.get("dist", 0.0)), 0.0, 1.0)
	var e := PackedFloat32Array()
	e.resize(FRAMES)
	e.fill(0.0)
	if it in ["fist", "kick"] and role in ["hurt", "hit", "block"]:
		return _designed(it, role, dm)
	# strength: the strike's energy, felt on a log-like scale
	var energy: float = .55 * dm + .3 * p.m + .15 * v * p.m
	var peak: float = (.3 + .7 * sqrt(clampf(energy, 0.0, 1.0))) * ROLE_K[role]
	if role == "near":
		peak *= 1.0 - .7 * dist
	if role == "pick" or role == "break":
		peak = ROLE_K[role] * (.6 + .4 * p.m)
	peak = clampf(peak, 0.0, 1.0)
	var length: int = ROLE_LEN[role]
	match p.fx if role != "break" else "shatter":
		"explosive":
			if role == "pick": _pickup(e, peak)
			else:
				var big: float = clampf(peak * 1.15, 0.0, 1.0)
				e[0] = big; e[1] = big; e[2] = big * .8
				for t in range(3, length):
					e[t] = big * .62 * exp(-(t - 3) / 5.0) * (.78 + .22 * float((t * 7) % 3) / 2.0)
		"electric":
			for t in mini(length, 9):
				e[t] = peak * (.95 if t % 2 == 0 else .28) * (1.0 - t * .05)
		"cold":
			e[0] = peak * .75; e[1] = peak * .2; e[2] = peak * .55
			for t in range(3, mini(length, 6)): e[t] = peak * .35 * exp(-(t - 3) / 1.2)
		"shatter":
			e[0] = peak; e[1] = peak * .45
			for q in [[3, .4], [5, .3], [8, .2]]:
				if q[0] < length: e[q[0]] = peak * q[1]
		"thorn":
			for q in [[0, .8], [2, .6], [4, .42], [6, .28]]:
				if q[0] < length: e[q[0]] = peak * q[1]
		"fire":
			e[0] = peak; e[1] = peak * .6
			for t in range(2, mini(length, 10)): e[t] = peak * .3 * (1.0 - (t - 2) / 10.0)
		"hollow":
			e[0] = peak; e[1] = peak * .85; e[2] = peak * .2
			if length > 4: e[4] = peak * .5
			if length > 5: e[5] = peak * .2
		"flutter":
			for t in mini(length, 8): e[t] = peak * (.45 if t % 2 == 0 else .12)
		"heal":
			for q in [[0, .5], [1, .3], [4, .7], [5, .4], [8, .95], [9, .55]]:
				if q[0] < length: e[q[0]] = peak * q[1]
		"ammo":
			e[0] = peak * .7; e[2] = peak * .9; e[3] = peak * .3
		"pickup":
			_pickup(e, peak)
		_:
			# a plain strike: attack, then a decay as long as the thing is heavy; metal rings in a stutter
			var att: int = 1 if (p.hard > .6 or p.sharp > .6) else (2 if p.hard > .3 else 3)
			var tau: float = .8 + 4.5 * p.m + 2.5 * p.ring * p.hard
			if role == "hit": tau *= .7
			if role == "block": tau *= .4
			for t in length:
				var a: float
				if t < att: a = peak * float(t + 1) / att
				else: a = peak * exp(-(t - att + 1) / tau)
				if t >= att and p.ring > .3 and t % 2 == 1: a *= 1.0 - .5 * p.ring
				e[t] = a
			if p.sharp > .6 and length > 1:
				e[0] = peak; e[1] *= .55
	for t in FRAMES:
		if t >= length or e[t] < .07: e[t] = 0.0
		e[t] = clampf(e[t], 0.0, 1.0)
	return e

static func _pickup(e: PackedFloat32Array, peak: float) -> void:
	e[0] = peak * .55; e[2] = peak * .85

## The game's hand-made patterns for bare-hand blows (haptics.gd), on the 20 ms grid.
static func _designed(it: String, role: String, dm: float) -> PackedFloat32Array:
	var heavy: bool = dm * 30.0 >= 13.0 or (it == "kick" and dm * 30.0 >= 10.0)
	var pat: Array
	match role:
		"hurt": pat = [[55, 1.0, 20], [30, .5, 20], [15, .25, 0]] if heavy else [[30, .7, 15], [14, .35, 0]]
		"hit": pat = [[22, .65, 20], [10, .3, 0]] if heavy else [[14, .4, 0]]
		_: pat = [[10, .22, 0]]
	var e := PackedFloat32Array()
	e.resize(FRAMES)
	e.fill(0.0)
	var t0 := 0.0
	for q in pat:
		var a: int = int(t0 / FRAME_MS)
		var b: int = maxi(a + 1, int(round((t0 + q[0]) / FRAME_MS)))
		for t in range(a, mini(b, FRAMES)):
			e[t] = maxf(e[t], q[1])
		t0 += q[0] + q[2]
	return e

## The network's vibration (or the teacher's, when no trained network is shipped).
func envelope(ctx: Dictionary) -> PackedFloat32Array:
	if net == null:
		return teacher(ctx)
	var y: PackedFloat32Array = net.forward(features(ctx))
	var e := PackedFloat32Array()
	e.resize(FRAMES)
	for t in FRAMES:
		var a: float = clampf(y[t], 0.0, 1.0)
		e[t] = a if a >= .07 else 0.0
	return e

## A pattern for haptics.gd: [[ms, amplitude, pause_ms], ...], cached by item, role and rounded damage.
func pattern(ctx: Dictionary) -> Array:
	var key := "%s|%s|%d|%d|%d" % [ctx.get("item", ""), ctx.get("role", ""), int(float(ctx.get("dm", 8.0)) / 2.0),
		int(float(ctx.get("v", .5)) * 4.0), int(float(ctx.get("dist", 0.0)) * 4.0)]
	if _cache.has(key):
		return _cache[key]
	var p := to_pulses(envelope(ctx))
	if _cache.size() > 512: _cache.clear()
	_cache[key] = p
	return p

## Frames -> pulses: neighbouring frames of nearly the same strength become one pulse, silent frames a pause.
static func to_pulses(e: PackedFloat32Array) -> Array:
	var out := []
	var t := 0
	while t < e.size():
		if e[t] <= 0.0:
			if not out.is_empty(): out[-1][2] += FRAME_MS
			t += 1
			continue
		var a: float = e[t]
		var n := 1
		while t + n < e.size() and e[t + n] > 0.0 and absf(e[t + n] - a) < maxf(.05, .2 * a):
			a = (a * n + e[t + n]) / (n + 1)
			n += 1
		out.append([n * FRAME_MS, snappedf(a, .01), 0])
		t += n
	if not out.is_empty():
		out[-1][2] = 0   # no pause after the last pulse
	return out

## Peak strength of a pattern: haptics.gd uses it as the pattern's priority.
static func peak(p: Array) -> float:
	var m := 0.0
	for q in p: m = maxf(m, q[1])
	return m
