extends RefCounted
class_name StoreCatalog
## Single source of truth for everything the in-game store can sell.
##
## Prices are display values in the local storefront currency (Toman); the
## actual charge is whatever the billing provider reports. `grants` is the
## payload applied on a successful purchase, interpreted by StoreManager.

## kind:
##   "consumable"    — repeatable; the grant applies every purchase
##   "nonconsumable" — one-time; ownership is recorded and re-purchase is refused
## `currency` items are priced in gems instead of Toman and hide the billing
## button in the storefront (they are an in-game sink, not a charge).
const ITEMS := [
	{
		"id": "gems_small",
		"name": "Pouch of Embers",
		"description": "200 gems for meta upgrades and rerolls.",
		"kind": "consumable",
		"price": 25000,
		"grants": {"gems": 200},
	},
	{
		"id": "gems_medium",
		"name": "Chest of Embers",
		"description": "650 gems — the best value per gem at small sizes.",
		"kind": "consumable",
		"price": 65000,
		"grants": {"gems": 650},
	},
	{
		"id": "gems_large",
		"name": "Vault of Embers",
		"description": "2000 gems. For players who want every upgrade now.",
		"kind": "consumable",
		"price": 180000,
		"grants": {"gems": 2000},
	},
	{
		"id": "unlock_paladin",
		"name": "Paladin",
		"description": "Unlock the Paladin without waiting for a victory.",
		"kind": "nonconsumable",
		"price": 45000,
		"grants": {"unlock_character": "paladin"},
	},
	{
		"id": "unlock_rogue",
		"name": "Rogue",
		"description": "Unlock the Rogue without waiting for three victories.",
		"kind": "nonconsumable",
		"price": 65000,
		"grants": {"unlock_character": "rogue"},
	},
	{
		"id": "unlock_stormcaller",
		"name": "Stormcaller",
		"description": "Unlock the Stormcaller without waiting for five victories.",
		"kind": "nonconsumable",
		"price": 85000,
		"grants": {"unlock_character": "stormcaller"},
	},
	{
		"id": "remove_ads",
		"name": "Silence the Herald",
		"description": "Removes all interstitial prompts permanently.",
		"kind": "nonconsumable",
		"price": 55000,
		"grants": {"no_ads": true},
	},
	{
		"id": "starter_bundle",
		"name": "Starter Bundle",
		"description": "500 gems and the Paladin in one purchase.",
		"kind": "nonconsumable",
		"price": 75000,
		"grants": {"gems": 500, "unlock_character": "paladin"},
	},
	{
		"id": "gem_reroll",
		"name": "Reroll Token",
		"description": "Spend 100 gems to reroll the upgrade choices once.",
		"kind": "consumable",
		"currency": "gems",
		"price": 100,
		"grants": {"reroll_tokens": 1},
	},
]

## Look up an item definition, or an empty dictionary when the id is unknown.
static func get_item(item_id: String) -> Dictionary:
	for item in ITEMS:
		if item["id"] == item_id:
			return item
	for item in companion_items():
		if item["id"] == item_id:
			return item
	return {}

## Bird companions sold in the storefront, generated from CompanionCatalog so a
## new bird only has to be described once. The free starter is not sold.
static func companion_items() -> Array:
	var out: Array = []
	for bird in CompanionCatalog.BIRDS:
		var price := int(bird.get("price", 0))
		if price <= 0:
			continue
		var bird_id := str(bird["id"])
		out.append({
			"id": "companion_%s" % bird_id,
			"name": "%s Companion" % str(bird["name"]),
			"description": str(bird["desc"]),
			"kind": "nonconsumable",
			"currency": "gems",
			"price": price,
			"grants": {"unlock_companion": bird_id},
			"companion": bird_id,
		})
	return out

## Everything the storefront shows: gem/money packs first, birds after them.
static func all_items() -> Array:
	var out: Array = ITEMS.duplicate()
	out.append_array(companion_items())
	return out

static func has_item(item_id: String) -> bool:
	return not get_item(item_id).is_empty()

## True for items paid with gems instead of real money.
static func is_currency_item(item_id: String) -> bool:
	return str(get_item(item_id).get("currency", "")) == "gems"

## Items grouped for the storefront's tab layout.
static func by_kind(kind: String) -> Array:
	var out: Array = []
	for item in ITEMS:
		if item["kind"] == kind:
			out.append(item)
	return out

## Human-readable price, e.g. 25000 -> "25,000".
static func format_price(price: int) -> String:
	var digits := str(maxi(price, 0))
	var out := ""
	var count := 0
	for i in range(digits.length() - 1, -1, -1):
		out = digits[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return out
