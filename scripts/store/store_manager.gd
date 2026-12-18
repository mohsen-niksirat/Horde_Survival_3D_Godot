extends Node
## In-game store: ownership, currency, and purchase routing.
##
## Billing is behind a provider seam because Bazaar, Myket and Google Play
## ship mutually exclusive native SDKs; the game must build and run before
## any of them are wired in. LocalProvider simulates a successful charge so
## the whole flow is testable headless. A real provider overrides `purchase()`
## and calls `deliver()` once the storefront confirms payment.

signal purchase_started(item_id: String)
signal purchase_succeeded(item_id: String)
signal purchase_failed(item_id: String, reason: String)
signal balance_changed(gems: int)

const StoreCatalogScript := preload("res://scripts/store/store_catalog.gd")

## Where owned item ids and gems live inside the save file.
const META_OWNED := "owned_items"
const META_GEMS := "gems"
const META_NO_ADS := "no_ads"
const META_REROLL := "reroll_tokens"
const META_COMPANION := "companion_id"

var provider: Object = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if provider == null:
		provider = load("res://scripts/store/local_provider.gd").new()

# ---------------------------------------------------------------- balance

func gems() -> int:
	return int(SaveManager.get_meta_data(META_GEMS, 0))

func add_gems(amount: int) -> int:
	var next := maxi(gems() + amount, 0)
	SaveManager.set_meta_data(META_GEMS, next)
	balance_changed.emit(next)
	return next

func reroll_tokens() -> int:
	return int(SaveManager.get_meta_data(META_REROLL, 0))

func owns(item_id: String) -> bool:
	var owned: Array = SaveManager.get_meta_data(META_OWNED, [])
	return owned.has(item_id)

func is_owned_item(item_id: String) -> bool:
	var item := StoreCatalogScript.get_item(item_id)
	return not item.is_empty() and item["kind"] == "nonconsumable" and owns(item_id)

func has_removed_ads() -> bool:
	return bool(SaveManager.get_meta_data(META_NO_ADS, false))

## True when the player has enough gems to buy a gem-priced item right now.
func can_afford_gems(item_id: String) -> bool:
	if not StoreCatalogScript.is_currency_item(item_id):
		return false
	return gems() >= int(StoreCatalogScript.get_item(item_id).get("price", 0))

## Characters unlocked by purchase (used by character select alongside wins).
func purchased_characters() -> Array:
	var out: Array = []
	for item_id in SaveManager.get_meta_data(META_OWNED, []):
		var item := StoreCatalogScript.get_item(str(item_id))
		if item.is_empty():
			continue
		var grants: Dictionary = item.get("grants", {})
		if grants.has("unlock_character"):
			out.append(str(grants["unlock_character"]))
	return out

## Cheapest store item that unlocks this character, as {id, price, currency}.
## Empty when the character has no store unlock (win-gated only).
func store_unlock_for(character_id: String) -> Dictionary:
	var best: Dictionary = {}
	for item in StoreCatalogScript.ITEMS:
		if str(item.get("grants", {}).get("unlock_character", "")) != character_id:
			continue
		if best.is_empty() or int(item["price"]) < int(best["price"]):
			best = {"id": item["id"], "price": int(item["price"]), "currency": str(item.get("currency", "tomans"))}
	return best

# ---------------------------------------------------------------- companions

## Bird companions the player owns, as catalog ids. The starter bird is always
## available so a fresh save still flies with something.
func owned_companions() -> Array:
	var out: Array = [CompanionCatalog.STARTER]
	for item_id in SaveManager.get_meta_data(META_OWNED, []):
		var item := StoreCatalogScript.get_item(str(item_id))
		if item.is_empty():
			continue
		var bird := str(item.get("grants", {}).get("unlock_companion", ""))
		if bird != "" and not out.has(bird):
			out.append(bird)
	return out

func has_companion(bird_id: String) -> bool:
	return owned_companions().has(bird_id)

## The bird currently flying beside the player (falls back to the starter when
## the saved choice is missing or was never bought on this device).
func selected_companion() -> String:
	var saved := str(SaveManager.get_meta_data(META_COMPANION, CompanionCatalog.STARTER))
	if saved == "" or not CompanionCatalog.has_bird(saved) or not has_companion(saved):
		return CompanionCatalog.STARTER
	return saved

## Choose an owned bird. Returns false when it is not owned.
func select_companion(bird_id: String) -> bool:
	if not CompanionCatalog.has_bird(bird_id) or not has_companion(bird_id):
		return false
	SaveManager.set_meta_data(META_COMPANION, bird_id)
	return true

# ---------------------------------------------------------------- purchase

## True when the item can be bought right now, with the reason otherwise.
func can_purchase(item_id: String) -> Dictionary:
	var item := StoreCatalogScript.get_item(item_id)
	if item.is_empty():
		return {"ok": false, "reason": "Unknown item."}
	if item["kind"] == "nonconsumable" and owns(item_id):
		return {"ok": false, "reason": "Already owned."}
	if StoreCatalogScript.is_currency_item(item_id) and not can_afford_gems(item_id):
		return {"ok": false, "reason": "Not enough gems."}
	return {"ok": true, "reason": ""}

## Begin a purchase. Returns false when the request was rejected outright;
## otherwise the outcome arrives via purchase_succeeded / purchase_failed.
func purchase(item_id: String) -> bool:
	var check := can_purchase(item_id)
	if not check["ok"]:
		purchase_failed.emit(item_id, str(check["reason"]))
		return false
	# Gem-priced items never hit the billing provider; they are an in-game
	# currency sink resolved immediately.
	if StoreCatalogScript.is_currency_item(item_id):
		return buy_with_gems(item_id)
	purchase_started.emit(item_id)
	if provider == null or not provider.has_method("purchase"):
		purchase_failed.emit(item_id, "No billing provider available.")
		return false
	provider.purchase(item_id, Callable(self, "_on_provider_result"))
	return true

## Provider callback: `ok` true means the charge cleared.
func _on_provider_result(item_id: String, ok: bool, reason: String = "") -> void:
	if not ok:
		purchase_failed.emit(item_id, reason if reason != "" else "Purchase cancelled.")
		return
	deliver(item_id)

## Buy an item paid with gems directly. Deducts the price then delivers.
func buy_with_gems(item_id: String) -> bool:
	var check := can_purchase(item_id)
	if not check["ok"]:
		purchase_failed.emit(item_id, str(check["reason"]))
		return false
	var price := int(StoreCatalogScript.get_item(item_id).get("price", 0))
	if price > gems():
		purchase_failed.emit(item_id, "Not enough gems.")
		return false
	add_gems(-price)
	deliver(item_id)
	return true

## Apply an item's grants. Safe to call directly (support / restore flows).
func deliver(item_id: String) -> void:
	var item := StoreCatalogScript.get_item(item_id)
	if item.is_empty():
		purchase_failed.emit(item_id, "Unknown item.")
		return
	var grants: Dictionary = item.get("grants", {})

	if grants.has("gems"):
		add_gems(int(grants["gems"]))
	if grants.has("no_ads"):
		SaveManager.set_meta_data(META_NO_ADS, true)
	if grants.has("unlock_character"):
		# Same channel the win-based unlocks use, so character select sees it.
		SaveManager.set_meta_data(META_OWNED, _owned_with(item_id))
	if grants.has("reroll_tokens"):
		SaveManager.set_meta_data(META_REROLL, reroll_tokens() + int(grants["reroll_tokens"]))
	if grants.has("unlock_companion"):
		# Buying a bird also equips it — nobody wants to hunt for a second tap.
		var bird := str(grants["unlock_companion"])
		SaveManager.set_meta_data(META_OWNED, _owned_with(item_id))
		if CompanionCatalog.has_bird(bird):
			SaveManager.set_meta_data(META_COMPANION, bird)

	# Consumables are repeatable; only non-consumables are recorded as owned.
	if item["kind"] == "nonconsumable":
		SaveManager.set_meta_data(META_OWNED, _owned_with(item_id))

	purchase_succeeded.emit(item_id)

func _owned_with(item_id: String) -> Array:
	var owned: Array = SaveManager.get_meta_data(META_OWNED, []).duplicate()
	if not owned.has(item_id):
		owned.append(item_id)
	return owned
