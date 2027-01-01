extends Node
## Ads of the Yandex Advertising Network (РСЯ) in the "Android (Store)" build. In every other build there is no
## plugin (native/android_ads, addons/yandex_ads) and every call is a no-op, so no ad code runs there.
##
## Two places: a full-screen ad between matches, rarely, and a video the player chooses to watch to get up after a
## knockout. Never in a fight and never in multiplayer.

## Ad unit ids from the partner interface ("R-M-1234567-1"). Not a secret. Empty: no ads of this kind in a release
## build; a debug build shows Yandex's demo ads instead.
const UNITS := {"interstitial": "", "rewarded": ""}
const DEMO := {"interstitial": "demo-interstitial-yandex", "rewarded": "demo-rewarded-yandex"}

const GAP := 180.0          # seconds between full-screen ads
const FREE_MATCHES := 1     # matches in a session before the first one
const RETRY := [15.0, 30.0, 60.0, 120.0, 300.0]   # after a failed load
const LIFE := 3000.0        # a loaded ad is replaced after 50 minutes: it stops being valid after an hour
const START_WAIT := 6.0     # an ad that has not appeared by then is given up

var api = null              # the Android plugin (tests put a fake one here)
var units := {}
var is_ready := false
var have := {}              # kind -> when it was loaded
var fails := {}
var _again := {}            # kind -> when to ask again
var clock := 0.0
var matches := 0
var last_full := -1e9
var showing := ""           # kind on the screen or about to be
var _shown := false
var _back := -1.0           # when the game came back to the front while an ad was still marked as open
var _since := 0.0
var _earned := false
var _done := Callable()
var _was_mute := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Engine.has_singleton("DustAds"):
		begin(Engine.get_singleton("DustAds"), pick_units(OS.is_debug_build()))

static func pick_units(debug: bool) -> Dictionary:
	var out := {}
	for k in UNITS:
		var id: String = UNITS[k] if UNITS[k] != "" else (DEMO[k] if debug else "")
		if id != "": out[k] = id
	return out

func begin(plugin, ids: Dictionary) -> void:
	if ids.is_empty(): return      # no ids yet: the SDK is not even started
	api = plugin
	units = ids
	api.connect("ready", _on_ready)
	api.connect("loaded", _on_loaded)
	api.connect("failed", _on_failed)
	api.connect("shown", _on_shown)
	api.connect("rewarded", _on_rewarded)
	api.connect("closed", _on_closed)
	# personalised ads only with the player's consent; nobody has asked for it yet, so: no
	api.start(bool(Save.get_value("ads_consent", false)), OS.is_debug_build())

func _process(dt: float) -> void:
	if api == null: return
	clock += dt
	if is_ready and showing == "":
		for k in units:
			if have.has(k) and clock - have[k] > LIFE: have.erase(k)
			if not have.has(k) and clock >= _again.get(k, 0.0):
				_again[k] = clock + 60.0          # no answer at all: ask again in a minute
				api.load(k, units[k])
	if showing != "":
		if not _shown and clock - _since > START_WAIT: _finish()
		elif _back >= 0.0 and clock - _back > 2.5: _finish()

func _notification(what: int) -> void:
	# the ad is an Android screen of its own; if its "closed" got lost, the game must not wait for ever
	if what == NOTIFICATION_APPLICATION_RESUMED and showing != "" and _shown: _back = clock

func has_video() -> bool:
	return api != null and have.has("rewarded") and showing == ""

## Between two matches: shows a full-screen ad when it is time for one, then calls `done`, always exactly once.
func between(done: Callable) -> void:
	if showing != "": return                # the button was pressed twice
	if api == null:
		Poki.commercial_break(done)
		return
	matches += 1
	if matches <= FREE_MATCHES or clock - last_full < GAP or not have.has("interstitial"):
		done.call()
		return
	_open("interstitial", func(_ok): done.call())

## The player asked for the video: `done` gets true when it was watched to the end.
func watch(done: Callable) -> void:
	if not has_video():
		if showing == "": done.call(false)
		return
	_open("rewarded", done)

func _open(kind: String, done: Callable) -> void:
	showing = kind
	_shown = false
	_earned = false
	_back = -1.0
	_since = clock
	_done = done
	have.erase(kind)
	_was_mute = AudioServer.is_bus_mute(0)
	AudioServer.set_bus_mute(0, true)
	api.show(kind)

func _finish() -> void:
	if showing == "": return
	if _shown: last_full = clock            # a video counts too: no second ad right after it
	showing = ""
	AudioServer.set_bus_mute(0, _was_mute)
	var d := _done
	_done = Callable()
	if d.is_valid(): d.call(_earned)

func _on_ready() -> void: is_ready = true

func _on_loaded(kind: String) -> void:
	have[kind] = clock
	fails[kind] = 0

func _on_failed(kind: String, why: String) -> void:
	if kind == showing:
		_finish()
		return
	var n: int = fails.get(kind, 0)
	_again[kind] = clock + RETRY[mini(n, RETRY.size() - 1)]
	fails[kind] = n + 1
	if OS.is_debug_build(): print("ads: ", kind, " not loaded: ", why)

func _on_shown(kind: String) -> void:
	if kind == showing: _shown = true

func _on_rewarded() -> void:
	if showing == "rewarded": _earned = true

func _on_closed(kind: String) -> void:
	if kind == showing:
		_shown = true
		_finish()
