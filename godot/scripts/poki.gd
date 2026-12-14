extends Node
## Poki SDK bridge. Active only in the "Web (Poki)" export (feature tag "poki")
## when web/poki_shell.html has loaded window.PokiSDK. Everywhere else every call is a no-op,
## so the same project builds the regular Web, Android and desktop versions.

var enabled = false
var _sdk: JavaScriptObject
var _cb_hold: Array = []
var _playing = false

func _ready() -> void:
	if OS.has_feature("web") and OS.has_feature("poki"):
		var ok = JavaScriptBridge.eval("typeof window.PokiSDK !== 'undefined'", true)
		if ok:
			_sdk = JavaScriptBridge.get_interface("PokiSDK")
			enabled = _sdk != null

## Call once when the main menu is ready.
func loading_finished() -> void:
	if enabled:
		_sdk.gameLoadingFinished()

func gameplay_start() -> void:
	if enabled and not _playing:
		_playing = true
		_sdk.gameplayStart()

func gameplay_stop() -> void:
	if enabled and _playing:
		_playing = false
		_sdk.gameplayStop()

## Shows an interstitial between matches; `done` is called afterwards (always, even without ads).
func commercial_break(done: Callable) -> void:
	gameplay_stop()
	if not enabled:
		done.call()
		return
	AudioServer.set_bus_mute(0, true)
	var cb = JavaScriptBridge.create_callback(func(_args):
		AudioServer.set_bus_mute(0, false)
		_cb_hold.clear()
		done.call())
	_cb_hold.append(cb)
	_sdk.commercialBreak().then(cb)
