extends Node
## Ads in the "Android (Store)" build: the Yandex Advertising Network (РСЯ) for the banner and the full-screen ad,
## Unity LevelPlay (ironSource) for the video with a reward. In every other build there is no
## plugin (native/android_ads, addons/yandex_ads) and every call is a no-op, so no ad code runs there.
##
## Three places: a banner under the menus, a full-screen ad between matches, rarely, and a video the player chooses
## to watch to get up after a knockout. Never in a fight and never in multiplayer. Shop.no_ads (paid) removes the
## first two.

## Ad unit ids from the partner interfaces. Not a secret. Empty: no ads of this kind in a release build; a debug
## build shows Yandex's demo ads instead.
const UNITS := {"banner": "R-M-20781515-1", "interstitial": "", "rewarded": "55jw5sfno1rhp319"}
const NETS := {"banner": "yandex", "interstitial": "yandex", "rewarded": "levelplay"}
## The App Key of the game in LevelPlay (not the ad unit id). Without it LevelPlay does not start.
const LEVELPLAY_APP_KEY := "2b4828c05"
const DEMO := {"banner": "demo-banner-yandex", "interstitial": "demo-interstitial-yandex", "rewarded": "demo-rewarded-yandex"}

const GAP := 180.0          # seconds between full-screen ads
const FREE_MATCHES := 1     # matches in a session before the first one
const RETRY := [15.0, 30.0, 60.0, 120.0, 300.0]   # after a failed load
const LIFE := 3000.0        # a loaded ad is replaced after 50 minutes: it stops being valid after an hour
const START_WAIT := 6.0     # an ad that has not appeared by then is given up

var api = null              # the Android plugin (tests put a fake one here)
var units := {}             # kind -> [net, ad unit id]
var nets := {}              # net -> its SDK has started
var offer := Callable()     # the menu's "tired of ads?" card, shown after a full-screen ad
var _held := false          # a match waits for an ad or for the offer after it
var banner_px := 0          # height of the banner on the screen now
var _banner_on := false
var _closing := -1.0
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
		# a debug build never shows real ads: clicks on one's own ads are against the networks' rules
		if debug: out[k] = ["yandex", DEMO[k]]
		elif UNITS[k] != "" and (NETS[k] != "levelplay" or LEVELPLAY_APP_KEY != ""): out[k] = [NETS[k], UNITS[k]]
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
	api.connect("banner", _on_banner)
	# personalised ads only with the player's consent; nobody has asked for it yet, so: no
	for net in ["yandex", "levelplay"]:
		if units.values().any(func(u): return u[0] == net):
			api.start(net, LEVELPLAY_APP_KEY, bool(Save.get_value("ads_consent", false)), OS.is_debug_build())

func _process(dt: float) -> void:
	if api == null: return
	clock += dt
	if showing == "":
		for k in units:
			if k == "banner" or not nets.has(units[k][0]): continue
			if k == "interstitial" and Shop.no_ads: continue
			if have.has(k) and clock - have[k] > LIFE: have.erase(k)
			if not have.has(k) and clock >= _again.get(k, 0.0):
				_again[k] = clock + 60.0          # no answer at all: ask again in a minute
				api.load(k, units[k][0], units[k][1])
	if showing != "":
		if not _shown and clock - _since > START_WAIT: _finish()
		elif _back >= 0.0 and clock - _back > 2.5: _finish()
		elif _closing >= 0.0 and clock - _closing > 1.5: _finish()

func _notification(what: int) -> void:
	# the ad is an Android screen of its own; if its "closed" got lost, the game must not wait for ever
	if what == NOTIFICATION_APPLICATION_RESUMED and showing != "" and _shown: _back = clock

func has_video() -> bool:
	return api != null and have.has("rewarded") and showing == ""

## Between two matches: shows a full-screen ad when it is time for one, then calls `done`, always exactly once.
func between(done: Callable) -> void:
	if showing != "" or _held: return       # the button was pressed twice
	if api == null:
		Poki.commercial_break(done)
		return
	matches += 1
	if Shop.no_ads or matches <= FREE_MATCHES or clock - last_full < GAP or not have.has("interstitial"):
		done.call()
		return
	_held = true
	var go := func():
		_held = false
		done.call()
	_open("interstitial", func(_ok):
		if offer.is_valid() and Shop.can_sell() and last_full == clock: offer.call(go)
		else: go.call())

## Called every frame by the menus: whether a banner may be there now.
func want_banner(on: bool) -> void:
	on = on and api != null and units.has("banner") and nets.has(units.banner[0]) and not Shop.no_ads and showing == ""
	if on and not _banner_on and clock < _again.get("banner", 0.0): return   # it failed to load a moment ago
	if on == _banner_on: return
	_banner_on = on
	if not on: banner_px = 0
	api.setBanner(units.banner[1], on)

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
	_closing = -1.0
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

func _on_ready(net: String) -> void: nets[net] = true

func _on_banner(px: int) -> void: banner_px = px if _banner_on else 0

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
	if kind == "banner":
		_banner_on = false
		banner_px = 0
	if OS.is_debug_build(): print("ads: ", kind, " not loaded: ", why)

func _on_shown(kind: String) -> void:
	if kind == showing: _shown = true

func _on_rewarded() -> void:
	if showing != "rewarded": return
	_earned = true
	if _closing >= 0.0: _finish()

func _on_closed(kind: String) -> void:
	if kind != showing: return
	_shown = true
	# LevelPlay may report the reward a moment after the closing
	if kind == "rewarded" and not _earned: _closing = clock
	else: _finish()
