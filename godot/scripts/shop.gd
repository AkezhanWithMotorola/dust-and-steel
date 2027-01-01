extends Node
## "No more ads" for money, through the RuStore Pay SDK in the "Android (Store)" build (native/rustore_pay).
## Everywhere else there is no plugin and nothing is offered.
##
## The purchase lives in the player's RuStore account. The game keeps a copy so that it also holds offline, and asks
## RuStore again at every start: after a reinstall the purchase comes back, after a refund the ads do.
## It removes the full-screen ads and the banner. The video a player chooses to watch for a revive stays.

signal changed

const PRODUCT := "no_ads"    # the id of the non-consumable product in the RuStore console

var api = null               # the Android plugin (tests put a fake one here)
var no_ads := false
var price := ""              # as RuStore writes it, with the currency; empty: cannot be sold now
var state := ""              # "", "buying", "error"
var why := ""

func _ready() -> void:
	no_ads = bool(Save.get_value("no_ads", false))
	if Engine.has_singleton("DustPay"): begin(Engine.get_singleton("DustPay"))

func begin(plugin) -> void:
	api = plugin
	api.connect("product", _on_product)
	api.connect("owned", _on_owned)
	api.connect("bought", _on_bought)
	api.connect("cancelled", _on_cancelled)
	api.connect("failed", _on_failed)
	api.refresh(PRODUCT)

func can_sell() -> bool:
	return api != null and not no_ads and price != ""

func buy() -> void:
	if not can_sell() or state == "buying": return
	state = "buying"
	changed.emit()
	api.buy(PRODUCT)

func _notification(what: int) -> void:
	# back from the payment screen or from RuStore itself: the answer may have been lost on the way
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

## RuStore's own answer about what this account has paid for. No answer (offline) changes nothing.
func _on_owned(id: String, yes: bool) -> void:
	if id != PRODUCT: return
	if yes: state = ""
	_set_no_ads(yes)

func _on_bought(id: String) -> void:
	if id != PRODUCT: return
	state = ""
	_set_no_ads(true)

func _on_cancelled() -> void:
	state = ""
	changed.emit()

func _on_failed(reason: String) -> void:
	why = reason
	# a failed price or list request is not a failed purchase
	if state == "buying": state = "error"
	changed.emit()
