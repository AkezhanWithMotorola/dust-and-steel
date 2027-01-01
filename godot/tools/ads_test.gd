extends SceneTree
## Ads (scripts/ads.gd) with a fake plugin in place of the Android one.
##   godot --headless --path . --fixed-fps 60 -s tools/ads_test.gd

class Fake extends Object:
	signal ready
	signal loaded(kind)
	signal failed(kind, why)
	signal shown(kind)
	signal rewarded
	signal closed(kind)
	var log := []
	func start(consent: bool, _logs: bool): log.append("start %s" % consent)
	func load(kind: String, unit: String): log.append("load " + kind + " " + unit)
	func show(kind: String): log.append("show " + kind)

var game
var ads
var api := Fake.new()
var fails := 0

func ok(c: bool, what: String) -> void:
	print(("PASS " if c else "FAIL ") + what)
	if not c: fails += 1

func fr(n: int) -> void:
	for i in n: await process_frame

func _initialize() -> void:
	_run()

func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await fr(10)
	ads = root.get_node("Ads")
	var n := [0]
	var count := func(): n[0] += 1
	ads.between(count)
	ok(n[0] == 1 and not ads.has_video(), "no plugin: the match starts at once, no video is offered")
	ok(ads.pick_units(true).size() == 2 and ads.pick_units(false).values().all(func(u): return not u.begins_with("demo")), "demo ads only in debug builds")
	ads.begin(api, {})
	ok(api.log.is_empty() and ads.api == null, "no ad unit ids: the SDK is not started")
	ads.begin(api, {"interstitial": "i", "rewarded": "r"})
	ok(api.log == ["start false"], "started without consent to personal ads")
	await fr(3)
	ok(api.log.size() == 1, "nothing is loaded before the SDK is ready")
	api.ready.emit()
	await fr(3)
	ok("load interstitial i" in api.log and "load rewarded r" in api.log and api.log.size() == 3, "both kinds are loaded once")
	api.failed.emit("rewarded", "no fill")
	await fr(60 * 16)
	ok(api.log.count("load rewarded r") == 2, "a failed load is repeated after a pause, not every frame")
	api.loaded.emit("interstitial"); api.loaded.emit("rewarded")

	n[0] = 0
	ads.between(count)
	ok(n[0] == 1 and not "show interstitial" in api.log, "the first match starts without an ad")
	ads.between(count)
	ok(n[0] == 1 and "show interstitial" in api.log and AudioServer.is_bus_mute(0), "before the second one an ad, with the game's sound off")
	ads.between(count)
	ok(api.log.count("show interstitial") == 1, "a second press while it opens does nothing")
	api.shown.emit("interstitial")
	await fr(600)
	ok(n[0] == 1, "the match waits while the ad is open")
	api.closed.emit("interstitial")
	ok(n[0] == 2 and not AudioServer.is_bus_mute(0), "closed: the match starts, the sound is back")
	api.closed.emit("interstitial")
	ok(n[0] == 2, "and starts only once")
	await fr(3)
	api.loaded.emit("interstitial")
	ads.between(count)
	ok(n[0] == 3 and api.log.count("show interstitial") == 1, "no second ad within three minutes")
	ads.last_full = -1e9
	ads.between(count)
	await fr(60 * 7)
	ok(n[0] == 4, "an ad that never appears does not hold the match")
	await fr(3)
	api.loaded.emit("interstitial")
	ads.last_full = -1e9
	ads.between(count)
	api.shown.emit("interstitial")
	ads.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await fr(60 * 4)
	ok(n[0] == 5, "nor does one whose closing was never reported")

	# the revive
	game.sel = [3, 4]
	game.start_match()
	game.loading = null; game.ui.hide_all()
	game.ph = "fight"; game.pT = 5.0; game.boss_plan = {}
	await fr(2)
	game.bunty = 0
	if not ads.has_video():
		await fr(60 * 65)
		game.ph = "fight"
		api.loaded.emit("rewarded")
	ok(game.can_revive(), "no Bunty, but a video is there: a revive is offered")
	game.F[0].hp = 0.0
	game.offer_revive(); game.pT = 1.0
	await fr(3)
	ok(game.ui.rev_ad.visible and not game.ui.rev_yes.visible, "only the video button, no Bunty button")
	game.accept_revive()
	ok(game.ph == "revive" and game.bunty == 0, "a revive without Bunty and without the video is refused")
	game.revive_by_video()
	api.shown.emit("rewarded")
	await fr(60 * 9)
	ok(game.ph == "revive", "the countdown stands still during the video")
	api.closed.emit("rewarded")
	ok(game.ph == "revive" and game.pT <= 3.01 and game.revives == 0, "closed early: no revive, three seconds to choose")
	await fr(3)
	api.loaded.emit("rewarded")
	game.revive_by_video()
	api.shown.emit("rewarded"); api.rewarded.emit(); api.closed.emit("rewarded")
	ok(game.ph == "rise" and game.revives == 1 and game.bunty == 0 and game.F[0].hp > 0, "watched: back on the feet, no Bunty spent")
	game.mp_playing = true
	api.loaded.emit("rewarded")
	ok(not game.can_revive(), "never in multiplayer")
	game.mp_playing = false
	print("ADS TEST " + ("OK" if fails == 0 else "FAILED (%d)" % fails))
	quit(0 if fails == 0 else 1)
