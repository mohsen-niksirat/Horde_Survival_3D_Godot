extends SceneTree
## Store logic guard: catalog integrity, purchase grants, ownership, failure.
##
## Runs headless with a fresh save so results never depend on prior state.
##   godot --headless --path . --script tests/test_store.gd

var failures := 0

func _initialize() -> void:
	await process_frame

	var save := root.get_node("SaveManager")
	save.data = save._default_data()
	var store: Node = root.get_node("StoreManager")
	var catalog = load("res://scripts/store/store_catalog.gd")
	var provider = load("res://scripts/store/local_provider.gd").new()
	store.provider = provider

	# --- catalog integrity ----------------------------------------------
	_check(catalog.ITEMS.size() >= 6, "catalog has items (%d)" % catalog.ITEMS.size())
	var ids := {}
	for item in catalog.ITEMS:
		ids[item["id"]] = true
		_check(item.has("kind") and item["kind"] in ["consumable", "nonconsumable"],
			"%s has a valid kind" % item["id"])
		_check(int(item["price"]) > 0, "%s has a positive price" % item["id"])
		_check(not item["grants"].is_empty(), "%s grants something" % item["id"])
	_check(ids.size() == catalog.ITEMS.size(), "item ids are unique")
	_check(not catalog.get_item("does_not_exist").size() > 0, "unknown id returns empty")
	_check(catalog.format_price(25000) == "25,000", "price formats with separators")

	# --- consumable: gems are granted and repeatable --------------------
	_check(store.gems() == 0, "starts with no gems")
	_check(store.purchase("gems_small"), "consumable purchase starts")
	_check(store.gems() == 200, "200 gems granted (got %d)" % store.gems())
	_check(store.purchase("gems_small"), "consumable can be bought twice")
	_check(store.gems() == 400, "gems stack to 400 (got %d)" % store.gems())
	_check(not store.is_owned_item("gems_small"), "consumable is never 'owned'")

	# --- non-consumable: one-time only ----------------------------------
	_check(store.purchase("unlock_paladin"), "non-consumable purchase starts")
	_check(store.is_owned_item("unlock_paladin"), "paladin recorded as owned")
	_check(store.purchased_characters().has("paladin"), "paladin appears in purchased characters")
	var gold_before: int = store.gems()
	_check(not store.purchase("unlock_paladin"), "re-buying an owned item is refused")
	_check(store.gems() == gold_before, "refused purchase grants nothing")

	# --- bundled grants -------------------------------------------------
	_check(store.purchase("starter_bundle"), "bundle purchase starts")
	_check(store.gems() == gold_before + 500, "bundle grants 500 gems (got %d)" % store.gems())
	_check(store.is_owned_item("starter_bundle"), "bundle recorded as owned")

	# --- remove ads flag ------------------------------------------------
	_check(not store.has_removed_ads(), "ads present initially")
	_check(store.purchase("remove_ads"), "remove-ads purchase starts")
	_check(store.has_removed_ads(), "ads removed flag set")

	# --- failure path grants nothing ------------------------------------
	provider.succeed = false
	var gems_before_fail: int = store.gems()
	_check(store.purchase("gems_medium"), "purchase attempt reaches provider")
	_check(store.gems() == gems_before_fail, "failed purchase grants nothing")

	# --- unknown item ----------------------------------------------------
	_check(not store.purchase("nope"), "unknown item is rejected")

	# --- gem-priced item: spends the balance, grants the token ----------
	save.data = save._default_data()
	store.add_gems(250)
	_check(catalog.is_currency_item("gem_reroll"), "reroll is a gem-priced item")
	_check(store.can_afford_gems("gem_reroll"), "250 gems afford the 100-gem reroll")
	_check(store.reroll_tokens() == 0, "starts with no reroll tokens")
	_check(store.purchase("gem_reroll"), "gem purchase succeeds without a provider")
	_check(store.gems() == 150, "100 gems deducted (got %d)" % store.gems())
	_check(store.reroll_tokens() == 1, "one reroll token granted")

	# --- gem-priced item: unaffordable is refused, nothing deducted ----
	store.add_gems(-100)
	var gems_low: int = store.gems()
	_check(not store.can_afford_gems("gem_reroll"), "50 gems cannot afford the reroll")
	_check(not store.purchase("gem_reroll"), "unaffordable gem purchase is refused")
	_check(store.gems() == gems_low, "refused gem purchase deducts nothing")
	_check(store.reroll_tokens() == 1, "refused gem purchase grants no token")

	# --- purchased character unlock is visible to the menu -------------
	save.data = save._default_data()
	provider.succeed = true
	_check(store.purchase("unlock_rogue"), "rogue unlock purchase starts")
	_check(store.purchased_characters().has("rogue"), "rogue unlock is exposed to character select")

	# --- store_unlock_for points at the cheapest unlock item ----------
	var rogue_unlock: Dictionary = store.store_unlock_for("rogue")
	_check(not rogue_unlock.is_empty(), "rogue has a store unlock")
	_check(rogue_unlock.get("id", "") == "unlock_rogue", "cheapest rogue unlock is unlock_rogue (got %s)" % rogue_unlock.get("id", ""))
	_check(store.store_unlock_for("mage").is_empty(), "mage has no store unlock (free starter)")
	_check(store.store_unlock_for("cleric").is_empty(), "cleric has no store unlock (win-gated)")

	_finish()

func _check(cond: bool, label: String) -> void:
	if cond:
		print("OK: ", label)
	else:
		push_error("FAIL: " + label)
		failures += 1

func _finish() -> void:
	if failures == 0:
		print("STORE_PASS")
	else:
		print("STORE_FAIL failures=", failures)
	quit(0 if failures == 0 else 1)
