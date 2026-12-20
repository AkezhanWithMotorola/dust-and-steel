extends Node
## Haptics: textured vibration patterns for phones (Input.vibrate_handheld with amplitude) and gamepads.
## A pattern is a list of [ms, amplitude 0..1, pause_ms]. Pulses play one after another, so a pattern
## can rise, fall, stutter or beat like a heart instead of one flat buzz.
## Impacts with items (weapons, thrown things, arena objects, pick-ups) go through feel(): the vibration AI
## (scripts/haptic_ai.gd, a neural network trained by tools/train_haptic.gd) makes their pattern.

const PATTERNS := {
	# menu
	"tap": [[9, .28, 0]],
	"select": [[12, .35, 35], [20, .6, 0]],
	"confirm": [[14, .45, 45], [14, .55, 45], [38, .9, 0]],
	"coin": [[8, .3, 30], [8, .5, 0]],
	# fighting: what you deal
	"hit": [[14, .4, 0]],
	"hit_heavy": [[22, .65, 20], [10, .3, 0]],
	"combo": [[16, .5, 25], [16, .65, 25], [40, 1.0, 0]],
	"zap": [[6, .9, 12], [6, .5, 12], [6, .9, 12], [6, .5, 0]],
	# fighting: what you take
	"hurt": [[30, .7, 15], [14, .35, 0]],
	"hurt_heavy": [[55, 1.0, 20], [30, .5, 20], [15, .25, 0]],
	"block": [[10, .22, 0]],
	"parry": [[14, .7, 45], [14, .7, 0]],
	"grab": [[40, .5, 30], [60, .8, 0]],
	"slip": [[45, .6, 30], [20, .3, 0]],
	"egg": [[12, .45, 20], [8, .2, 0]],
	# fighting: the enemy's own strikes, felt as they happen
	"foe_swing": [[16, .16, 0]],                    # soft nudge as the enemy winds up
	"foe_beat1": [[20, .42, 0]],                    # 2nd strike of an enemy combo, on the impact frame
	"foe_beat2": [[26, .62, 16], [12, .3, 0]],      # 3rd strike
	"foe_beat_named": [[34, .85, 18], [16, .4, 0]], # a named combo's finishing blow
	# big moments
	"ult": [[10, .2, 10], [12, .35, 10], [14, .5, 10], [18, .7, 10], [30, 1.0, 0]],
	"finisher": [[45, .8, 110], [80, 1.0, 260], [45, .8, 110], [80, 1.0, 0]],
	"fin_hit": [[38, .75, 0]],                      # each blow inside a finisher
	"fin_heavy": [[70, 1.0, 25], [30, .5, 0]],      # slams, explosions inside a finisher
	"fin_kill": [[120, 1.0, 50], [60, .7, 40], [40, .45, 40], [25, .25, 0]],
	"ko": [[90, 1.0, 60], [50, .6, 50], [30, .35, 40], [15, .2, 0]],
	"boom": [[70, 1.0, 20], [40, .5, 0]],
	"quake": [[120, .4, 40], [120, .6, 40], [200, .9, 0]],
	"wave": [[60, .3, 30], [120, .6, 40], [200, .9, 60], [120, .45, 40], [60, .2, 0]],
	"sway": [[90, .1, 50], [140, .16, 70], [90, .08, 0]],
	"overboard": [[200, 1.0, 120], [120, .5, 80], [60, .25, 0]],
	"revive": [[20, .3, 40], [30, .5, 40], [60, .9, 0]],
	# results
	"win_round": [[20, .5, 60], [20, .6, 60], [60, 1.0, 0]],
	"lose_round": [[140, .8, 90], [100, .5, 90], [60, .25, 0]],
	"win_match": [[20, .5, 50], [20, .6, 50], [20, .7, 50], [80, 1.0, 120], [30, .5, 0]],
	"lose_match": [[220, .9, 140], [160, .55, 140], [120, .3, 140], [80, .15, 0]],
}

var enabled = true
var _queue: Array = []      # pulses still to play
var _wait = 0.0
var _busy_until = 0.0       # stops cheap patterns from drowning important ones
var _prio = 0
var played: Array = []      # names, for tests
var tap: Callable           # sees every pattern asked for (multiplayer forwards some to player 2)
var ai = null               # the vibration AI, loaded on first use
var ai_on := true           # settings: items vibrate by the AI (off: the plain hit / hurt patterns)
var last_ai: Array = []     # the last pattern the AI made, for tests
const HapticAI := preload("res://scripts/haptic_ai.gd")

const PRIO := {"ko": 3, "finisher": 3, "fin_kill": 3, "fin_heavy": 3, "fin_hit": 3, "win_match": 3, "lose_match": 3, "overboard": 3, "ult": 2, "lose_round": 2, "win_round": 2,
	"hurt_heavy": 2, "boom": 2, "quake": 2, "combo": 1, "hurt": 1, "foe_beat1": 1, "foe_beat2": 1, "foe_beat_named": 1, "grab": 1, "parry": 1, "slip": 1, "revive": 2}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	enabled = bool(Save.get_value("haptics", true))
	ai_on = bool(Save.get_value("haptic_ai", true))

func set_ai(on: bool) -> void:
	ai_on = on
	Save.set_value("haptic_ai", on)

func set_enabled(on: bool) -> void:
	enabled = on
	Save.set_value("haptics", on)
	if on:
		play("select")

## Plays a named pattern. Weaker patterns do not cut into a stronger one that is still running.
func play(name: String) -> void:
	if not PATTERNS.has(name):
		return
	if tap.is_valid():
		tap.call(name)
	_start(name, PATTERNS[name], PRIO.get(name, 0))

## An impact with an item: the vibration AI makes the pattern from what the item is and how hard it hit.
## role: hurt (it hit you), hit (you hit with it), block, near (went off near you), pick, break.
## fallback: the plain pattern to use when the AI is switched off (and what multiplayer forwards).
func feel(item: String, role: String, dm := 8.0, v := .5, dist := 0.0, fallback := "") -> void:
	if fallback == "":
		fallback = {"hurt": "hurt_heavy" if dm >= 13 else "hurt", "hit": "hit_heavy" if dm >= 13 else "hit", "block": "block",
			"near": "boom", "pick": "coin", "break": "slip"}.get(role, "tap")
	if not ai_on or not HapticAI.ITEMS.has(item):
		play(fallback)
		return
	if tap.is_valid():
		tap.call(fallback)
	if ai == null:
		ai = HapticAI.new()
	var pat: Array = ai.pattern({item=item, role=role, dm=dm, v=v, dist=dist})
	if pat.is_empty():
		return
	last_ai = pat
	var pk: float = HapticAI.peak(pat)
	_start("ai:%s:%s" % [item, role], pat, 2 if pk > .85 else (1 if pk > .45 else 0))

func _start(name: String, pattern: Array, p: int) -> void:
	var now = Time.get_ticks_msec() / 1000.0
	if now < _busy_until and p < _prio:
		return
	played.append(name)
	if played.size() > 64: played.pop_front()
	if not enabled:
		return
	_queue = pattern.duplicate(true)
	_prio = p
	var total = 0.0
	for q in _queue: total += (q[0] + q[2]) / 1000.0
	_busy_until = now + total
	_wait = 0.0

func _process(dt: float) -> void:
	if _queue.is_empty():
		return
	_wait -= dt
	if _wait > 0:
		return
	var q: Array = _queue.pop_front()
	_pulse(int(q[0]), float(q[1]))
	_wait = (q[0] + q[2]) / 1000.0

func _pulse(ms: int, amp: float) -> void:
	if OS.has_feature("mobile") or OS.has_feature("web"):
		Input.vibrate_handheld(ms, clampf(amp, .05, 1.0))
	for pad in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, clampf(amp * 1.1, 0, 1), clampf(amp * amp, 0, 1), ms / 1000.0)
