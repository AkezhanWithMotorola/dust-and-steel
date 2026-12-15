extends Node
## Haptics: textured vibration patterns for phones (Input.vibrate_handheld with amplitude) and gamepads.
## A pattern is a list of [ms, amplitude 0..1, pause_ms]. Pulses play one after another, so a pattern
## can rise, fall, stutter or beat like a heart instead of one flat buzz.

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
var _next_ms := 0
var _focused := true
var _busy_until := 0       # stops cheap patterns from drowning important ones
var _prio = 0
var played: Array = []      # names, for tests
var tap: Callable           # sees every pattern asked for (multiplayer forwards some to player 2)

const PRIO := {"sway": -1, "hit_heavy": 1, "zap": 1, "wave": 1, "ko": 3, "finisher": 3, "fin_kill": 3, "fin_heavy": 3, "fin_hit": 3, "win_match": 3, "lose_match": 3, "overboard": 3, "ult": 2, "lose_round": 2, "win_round": 2,
	"hurt_heavy": 2, "boom": 2, "quake": 2, "combo": 1, "hurt": 1, "foe_beat1": 1, "foe_beat2": 1, "foe_beat_named": 1, "grab": 1, "parry": 1, "slip": 1, "revive": 2}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	enabled = bool(Save.get_value("haptics", true))

func set_enabled(on: bool) -> void:
	enabled = on
	Save.set_value("haptics", on)
	if on:
		play("select")
	else:
		stop()

func stop() -> void:
	_queue.clear()
	_next_ms = 0
	_busy_until = 0
	_prio = 0
	for pad in Input.get_connected_joypads():
		Input.stop_joy_vibration(pad)
	if OS.has_feature("web"):
		Input.vibrate_handheld(0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_focused = false
		stop()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		_focused = true

## Plays a named pattern. Weaker patterns do not cut into a stronger one that is still running.
func play(name: String) -> void:
	if not PATTERNS.has(name):
		return
	if tap.is_valid():
		tap.call(name)
	var now := Time.get_ticks_msec()
	var p: int = PRIO.get(name, 0)
	if now < _busy_until and p < _prio:
		return
	played.append(name)
	if played.size() > 64: played.pop_front()
	if not enabled or not _focused:
		return
	_queue = PATTERNS[name].duplicate()
	_prio = p
	_busy_until = now
	for q in _queue: _busy_until += q[0] + q[2]
	_next_ms = now
	_advance(now)

func _process(_dt: float) -> void:
	if not _queue.is_empty():
		_advance(Time.get_ticks_msec())

# Keep pulse boundaries on the original timeline even when a frame runs
# late. Never burst through missed beats or stretch a short pulse into a pause.
func _advance(now: int) -> void:
	while not _queue.is_empty() and now >= _next_ms:
		var q: Array = _queue.pop_front()
		var end_ms: int = _next_ms + q[0]
		_next_ms = end_ms + q[2]
		if end_ms > now:
			_pulse(end_ms - now, float(q[1]))
			return

func _pulse(ms: int, amp: float) -> void:
	if OS.has_feature("mobile") or OS.has_feature("web"):
		Input.vibrate_handheld(ms, clampf(amp, .05, 1.0))
	for pad in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, clampf(amp * 1.1, 0, 1), clampf(amp * amp, 0, 1), ms / 1000.0)
