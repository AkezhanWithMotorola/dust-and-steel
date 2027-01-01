extends Node
## "No more ads" for money, through OpenIAP (Google Play Billing) in the "Android (Store)" builds
## (addons/openiap, native/openiap_pay). Everywhere else there is no plugin and nothing is offered; where the store
## gives no price (the game was not installed from Google Play, no product yet), nothing is offered either.
##
## The purchase lives in the player's Google account. The game keeps a copy so that it also holds offline, and asks
## the store again at every start: after a reinstall the purchase comes back, after a refund the ads do.
## It removes the full-screen ads and the banner. The video a player chooses to watch for a revive stays.

signal changed

const PRODUCT := "no_ads"    # the id of the non-consumable product in the Google Play Console

var api = null               # the Android plugin (tests put a fake one here)
var no_ads := false
var price := ""              # as the store writes it, with the currency; empty: cannot be sold now
var state := ""              # "", "buying", "pending", "error"
var why := ""

func _ready() -> void:
	no_ads = bool(Save.get_value("no_ads", false))
	if Engine.has_singleton("DustPay") and Engine.has_singleton("GodotIap"):
		begin(Engine.get_singleton("DustPay"), Engine.get_singleton("GodotIap"))

## plugin: our questions to the store; iap: OpenIAP's own plugin, which reports the purchase.
func begin(plugin, iap) -> void:
	api = plugin
	api.connect("product", _on_product)
	api.connect("owned", _on_owned)
	api.connect("failed", _on_failed)
	iap.connect("purchase_updated", _on_purchase)
	iap.connect("purchase_error", _on_purchase_error)
	api.refresh(PRODUCT)

func can_sell() -> bool:
	return api != null and not no_ads and price != ""

func buy() -> void:
	if not can_sell() or state in ["buying", "pending"]: return
	state = "buying"
	changed.emit()
	api.buy(PRODUCT)

func _notification(what: int) -> void:
	# back from the payment screen or from Google Play itself: the answer may have been lost on the way
	if what == NOTIFICATION_APPLICATION_RESUMED and api != null: api.refresh(PRODUCT)

func _set_no_ads(on: bool) -> void:
	if no_ads != on:
		no_ads = on
		Save.set_value("no_ads", on)
	changed.emit()

func _on_product(id: String, label: String) -> void:
	if id == PRODUCT:
		price = label
		changed.emit()

## The store's own list for this account. No answer (offline) changes nothing.
func _on_owned(id: String, yes: bool) -> void:
	if id != PRODUCT: return
	if yes: state = ""
	_set_no_ads(yes)

## OpenIAP: a purchase went through, or (cash, a parent's approval) is still waiting for the money.
func _on_purchase(json: String) -> void:
	var p = JSON.parse_string(json)
	if not p is Dictionary or p.get("productId") != PRODUCT: return
	if p.get("purchaseState") == "purchased":
		state = ""
		_set_no_ads(true)
		api.finish(json)       # confirmed only after it is written down; otherwise Google returns the money
	elif p.get("purchaseState") == "pending":
		state = "pending"
		changed.emit()

func _on_purchase_error(json: String) -> void:
	var e = JSON.parse_string(json)
	var code: String = str(e.get("code", "")) if e is Dictionary else ""
	if state != "buying": return
	if code == "user-cancelled": state = ""
	elif code == "already-owned":
		state = ""
		api.refresh(PRODUCT)
	else:
		why = json
		state = "error"
	changed.emit()

## A question to the store failed. A missing price or list is not a failed purchase.
func _on_failed(what: String, reason: String) -> void:
	why = reason
	if what == "buy" and state == "buying": state = "error"
	changed.emit()
