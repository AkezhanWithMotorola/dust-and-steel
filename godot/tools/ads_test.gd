extends SceneTree
## Ads (scripts/ads.gd) and the "no ads" purchase (scripts/shop.gd) with fake plugins in place of the Android ones.
##   godot --headless --path . --fixed-fps 60 -s tools/ads_test.gd

class Fake extends Object:
	signal ready(net)
	signal loaded(kind)
	signal failed(kind, why)
	signal shown(kind)
	signal rewarded
	signal closed(kind)
	signal banner(px)
	var log := []
	func start(net: String, key: String, consent: bool, _logs: bool): log.append("start %s %s %s" % [net, key, consent])
	func load(kind: String, net: String, unit: String): log.append("load %s %s %s" % [kind, net, unit])
	func setBanner(unit: String, on: bool): log.append("banner %s %s" % [unit, on])
	func show(kind: String): log.append("show " + kind)

class FakePay extends Object:
	signal product(id, label)
	signal owned(id, yes)
	signal failed(what, why)
	var log := []
	func refresh(id: String): log.append("refresh " + id)
	func buy(id: String): log.append("buy " + id)
	func finish(_json: String): log.append("finish")

class FakeIap extends Object:
	signal purchase_updated(json)
	signal purchase_error(json)
	func bought(id: String, state := "purchased"): purchase_updated.emit(JSON.stringify({"productId": id, "purchaseState": state, "purchaseToken": "t"}))
	func wrong(code: String): purchase_error.emit(JSON.stringify({"code": code}))

var game
var ads
var shop
var pay := FakePay.new()
var iap := FakeIap.new()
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
	shop = root.get_node("Shop")
	shop.no_ads = false
	var n := [0]
	var count := func(): n[0] += 1
	ads.between(count)
	ok(n[0] == 1 and not ads.has_video(), "no plugin: the match starts at once, no video is offered")
	ok(ads.pick_units(true).size() == 3 and ads.pick_units(true).values().all(func(u): return u[1].begins_with("demo")), "a debug build shows demo ads only")
	var rel: Dictionary = ads.pick_units(false)
	ok(rel.banner == ["yandex", "R-M-20781515-1"] and rel.values().all(func(u): return u[1] != "" and not u[1].begins_with("demo")), "a release build has the real banner and no demo ads")
	ok(rel.has("rewarded") == (ads.LEVELPLAY_APP_KEY != ""), "LevelPlay starts only with its App Key")
	ads.begin(api, {})
	ok(api.log.is_empty() and ads.api == null, "no ad unit ids: the SDK is not started")
	ads.begin(api, {"interstitial": ["yandex", "i"], "rewarded": ["levelplay", "r"], "banner": ["yandex", "b"]})
	ok(api.log.size() == 2 and api.log.all(func(l): return l.begins_with("start") and l.ends_with("false")), "both SDKs started without consent to personal ads")
	await fr(3)
	ok(api.log.size() == 2, "nothing is loaded before the SDK is ready")
	api.ready.emit("yandex")
	await fr(3)
	ok("load interstitial yandex i" in api.log and not "load rewarded levelplay r" in api.log, "each ad waits for its own network")
	ok("banner b true" in api.log, "the menu asks for the banner")
	api.ready.emit("levelplay")
	await fr(3)
	ok(api.log.count("load interstitial yandex i") == 1 and api.log.count("load rewarded levelplay r") == 1, "both are loaded once")
	root.size = Vector2i(960, 540)
	api.banner.emit(54)
	await fr(60)
	var card: Control = game.ui.menu
	ok(absf(card.scale.y - .9) < .01, "the menu shrinks to %.2f and leaves the banner its place" % card.scale.y)
	api.failed.emit("rewarded", "no fill")
	await fr(60 * 16)
	ok(api.log.count("load rewarded levelplay r") == 2, "a failed load is repeated after a pause, not every frame")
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

	# the offer after an ad, and the purchase
	ok(not game.ui.offer_o.visible, "nothing to sell: no offer")
	shop.begin(pay, iap)
	ok(pay.log == ["refresh no_ads"] and not shop.can_sell(), "the store is asked for the price and the purchases")
	pay.product.emit("no_ads", "99 ₽")
	pay.owned.emit("no_ads", false)
	ok(shop.can_sell() and game.ui.noads_b.visible and "99 ₽" in game.ui.noads_b.text, "the menu button shows the store's own price")
	var ad := func():
		await fr(3)
		api.loaded.emit("interstitial")
		ads.last_full = -1e9
		ads.between(count)
		api.shown.emit("interstitial"); api.closed.emit("interstitial")
	n[0] = 0
	await ad.call()
	ads.between(count)
	ok(game.ui.offer_o.visible and n[0] == 0, "after the ad: the offer, the match waits")
	game.ui._offer_close()
	ok(not game.ui.offer_o.visible and n[0] == 1, "not now: the match starts")
	await ad.call()
	game.ui.offer_b.pressed.emit(); game.ui.offer_b.pressed.emit()
	ok(pay.log.count("buy no_ads") == 1 and game.ui.offer_b.disabled, "two presses, one payment")
	iap.wrong("user-cancelled")
	ok(not shop.no_ads and game.ui.offer_o.visible and not game.ui.offer_b.disabled, "cancelled: nothing is taken, nothing is given")
	shop.buy()
	iap.wrong("service-error")
	ok(not shop.no_ads and shop.state == "error", "failed: the ads stay")
	pay.failed.emit("product", "no network")
	shop.buy()
	pay.failed.emit("buy", "no connection to the store")
	ok(shop.state == "error", "the payment did not even open: the same")
	shop.buy()
	iap.bought("something_else")
	ok(not shop.no_ads, "another product changes nothing")
	iap.bought("no_ads", "pending")
	ok(not shop.no_ads and shop.state == "pending" and not "finish" in pay.log, "money not there yet: wait, give nothing")
	game.ui._offer_close()
	ok(not game.ui.offer_o.visible and n[0] == 2, "and the match need not wait for it")
	await ad.call()
	iap.bought("no_ads")
	ok(pay.log[-1] == "finish", "a purchase is confirmed to Google")
	ok(shop.no_ads and not game.ui.offer_o.visible and n[0] == 3, "paid: the card closes and the match starts")
	ok(bool(root.get_node("Save").get_value("no_ads", false)), "and it is remembered for playing offline")
	game.ui.show_menu()
	await fr(60)
	ok(api.log[-1] == "banner b false" or not "banner b true" in api.log.slice(api.log.rfind("banner b false")), "the banner is gone")
	ok(card.scale.y > .995 and not game.ui.noads_b.visible, "the menu has its full size, the button is gone")
	var shows: int = api.log.count("show interstitial")
	ads.last_full = -1e9; ads.have["interstitial"] = ads.clock
	ads.between(count)
	ok(n[0] == 4 and api.log.count("show interstitial") == shows, "no more ads between matches")
	pay.failed.emit("owned", "offline")
	ok(shop.no_ads, "offline: the purchase still holds")
	pay.owned.emit("no_ads", false)
	ok(not shop.no_ads, "refunded: the ads are back")
	pay.owned.emit("no_ads", true)
	ok(shop.no_ads, "a reinstall: the store gives the purchase back")
	shop._set_no_ads(false)

	# the revive
	# the real button: nothing moves behind the offer
	game.sel = [3, 4]
	game.ui._on_go()
	await fr(3)
	pay.owned.emit("no_ads", false)
	api.loaded.emit("interstitial")
	ads.last_full = -1e9
	game.ui._on_fight()
	api.shown.emit("interstitial"); api.closed.emit("interstitial")
	await fr(60)
	ok(game.ph == "sel" and game.ui.offer_o.visible and game.ui.sel.visible, "behind the offer the game stays in the menu")
	game.ui._offer_close()
	await fr(2)
	ok(game.loading != null and not game.ui.offer_o.visible, "then the match loads")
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
	await fr(100)
	ok(game.ph == "revive" and ads.showing == "" and game.pT <= 3.3 and game.revives == 0, "closed early: no revive, three seconds to choose")
	await fr(3)
	api.loaded.emit("rewarded")
	game.revive_by_video()
	api.shown.emit("rewarded"); api.rewarded.emit(); api.closed.emit("rewarded")
	ok(game.ph == "rise" and game.revives == 1 and game.bunty == 0 and game.F[0].hp > 0, "watched: back on the feet, no Bunty spent")
	game.ph = "revive"; game.pT = 1.0
	await fr(3)
	api.loaded.emit("rewarded")
	game.revive_by_video()
	api.shown.emit("rewarded"); api.closed.emit("rewarded")
	await fr(20)
	api.rewarded.emit()
	ok(game.ph == "rise" and game.revives == 2, "a reward reported just after the closing counts too")
	game.mp_playing = true
	api.loaded.emit("rewarded")
	ok(not game.can_revive(), "never in multiplayer")
	game.mp_playing = false
	print("ADS TEST " + ("OK" if fails == 0 else "FAILED (%d)" % fails))
	quit(0 if fails == 0 else 1)
