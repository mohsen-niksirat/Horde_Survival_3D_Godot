extends Control
## Storefront (V33A rewrite).
##
## Two sections in one scroll:
##   1. BIRD COMPANIONS — the five flock members. Cards show the shot pattern,
##      damage and a DPS estimate so the choice is informed; buying equips,
##      owned birds get a USE button.
##   2. SUPPLIES — the gem packs, unlocks and reroll tokens.
##
## Rows are rebuilt on open, so prices, ownership, selection and the gem balance
## are always current. Money items go through the billing provider (LocalProvider
## until a storefront SDK is wired in); gem-priced items are deducted directly.

@onready var balance_label: Label = $Center/Panel/Layout/Balance
@onready var message_label: Label = $Center/Panel/Layout/Message
@onready var rows: VBoxContainer = $Center/Panel/Layout/Scroll/Rows
@onready var close_button: Button = $Center/Panel/Layout/Close

const StoreCatalog := preload("res://scripts/store/store_catalog.gd")

var _store: Node
var _busy := false
var _row_refs: Array = []

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("back_handler")
	_store = get_node("/root/StoreManager") if get_node_or_null("/root/StoreManager") != null else null
	close_button.pressed.connect(func(): visible = false; _reset_message())
	UIKit.apply_button(close_button, "primary", 18, 50)
	UIKit.apply_panel($Center/Panel, UIKit.sheet(UIKit.RADIUS_LG))
	var title: Label = $Center/Panel/Layout/Title
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", UIKit.GOLD)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	title.add_theme_constant_override("outline_size", 5)
	get_viewport().size_changed.connect(_fit_panel)
	call_deferred("_fit_panel")
	if _store != null:
		_store.purchase_succeeded.connect(_on_purchase_succeeded)
		_store.purchase_failed.connect(_on_purchase_failed)

## Keep the sheet inside the screen (and inside the display safe area) so the
## CLOSE button is reachable on every phone aspect ratio.
func _fit_panel() -> void:
	if not is_inside_tree():
		return
	var pads := SafeArea.insets_for(self)
	var vp := get_viewport_rect().size
	var panel: Control = $Center/Panel
	panel.custom_minimum_size = Vector2(clampf(vp.x - pads.x - pads.z - 32.0, 320.0, 820.0), 0)
	var scroll: Control = $Center/Panel/Layout/Scroll
	scroll.custom_minimum_size = Vector2(0, clampf(vp.y - pads.y - pads.w - 210.0, 220.0, 460.0))
	$Center.offset_left = pads.x
	$Center.offset_top = pads.y
	$Center.offset_right = -pads.z
	$Center.offset_bottom = -pads.w

func open() -> void:
	_fit_panel()
	_build_rows()
	visible = true
	_refresh()

func handle_back_request() -> bool:
	if not visible:
		return false
	visible = false
	return true

func _reset_message() -> void:
	message_label.text = ""

func _refresh() -> void:
	if _store == null:
		message_label.text = "StoreManager is missing."
		return
	balance_label.text = tr("SHOP_GEMS_BALANCE").replace("{gems}", str(_store.gems()))
	balance_label.add_theme_color_override("font_color", UIKit.CYAN)
	for entry in _row_refs:
		_update_row_affordance(entry)

func _on_purchase_attempted(item: Dictionary) -> void:
	if _busy:
		return
	_busy = true
	message_label.text = ""
	AudioManager.play_game_sfx("ui_click")
	if _store == null:
		message_label.text = "StoreManager is missing."
		_busy = false
		return
	var ok: bool = _store.purchase(item["id"])
	if not ok:
		# Rejected synchronously: _on_purchase_failed already set a message.
		_busy = false

func _on_purchase_succeeded(item_id: String) -> void:
	_busy = false
	message_label.text = tr("SHOP_BOUGHT").replace("{name}", StoreCatalog.get_item(item_id).get("name", item_id))
	message_label.add_theme_color_override("font_color", UIKit.MINT)
	_build_rows()
	_refresh()

func _on_purchase_failed(item_id: String, reason: String) -> void:
	_busy = false
	message_label.text = tr("SHOP_FAILED").replace("{reason}", str(reason))
	message_label.add_theme_color_override("font_color", UIKit.DANGER)

# --------------------------------------------------------------------- rows

func _build_rows() -> void:
	for c in rows.get_children():
		rows.remove_child(c)
		c.queue_free()
	_row_refs.clear()
	if _store == null:
		return
	rows.add_child(_section_header(_tr_safe("SHOP_COMPANIONS_TITLE", "BIRD COMPANIONS")))
	for bird in CompanionCatalog.BIRDS:
		var card_entry := _make_companion_card(bird)
		_row_refs.append(card_entry)
		rows.add_child(card_entry["row"])
	rows.add_child(_section_header(_tr_safe("SHOP_SUPPLIES_TITLE", "SUPPLIES")))
	for item in StoreCatalog.ITEMS:
		var item_entry: Dictionary = _make_row(item)
		_row_refs.append(item_entry)
		rows.add_child(item_entry["row"])

## Safe translation helper: never let a raw key reach the player.
func _tr_safe(key: String, fallback: String) -> String:
	var res := tr(key)
	if res == key or res.is_empty():
		return fallback
	return res

func _section_header(text: String) -> Control:
	var label := Label.new()
	label.text = text.to_upper()
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", UIKit.TEXT_SECTION)
	var spacer := MarginContainer.new()
	spacer.add_theme_constant_override("margin_top", 8)
	spacer.add_theme_constant_override("margin_left", 4)
	spacer.add_child(label)
	return spacer

## One bird card: identity, shot statistics, owning state and the action button.
func _make_companion_card(bird: Dictionary) -> Dictionary:
	var bird_id := str(bird["id"])
	var item_id := "companion_%s" % bird_id
	var card := PanelContainer.new()
	var tint: Color = bird.get("tint", UIKit.CYAN)
	var box := UIKit.glass(0.92, UIKit.RADIUS, Color(tint.r, tint.g, tint.b, 0.75))
	card.add_theme_stylebox_override("panel", box)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	card.add_child(margin)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	margin.add_child(hb)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)

	var name := Label.new()
	name.text = CompanionCatalog.display_name(bird_id)
	name.add_theme_font_size_override("font_size", 19)
	name.add_theme_color_override("font_color", tint.lightened(0.35))
	info.add_child(name)

	var stats := Label.new()
	stats.text = "%s  ·  %d dmg ×%d  ·  %.0f DPS  ·  %.1f s" % [
		CompanionCatalog.shot_label(str(bird["shot"])),
		int(bird["damage"]), int(bird["count"]),
		CompanionCatalog.dps(bird), float(bird["cooldown"]),
	]
	stats.add_theme_font_size_override("font_size", 13)
	stats.add_theme_color_override("font_color", UIKit.TEXT_SECTION)
	info.add_child(stats)

	var desc := Label.new()
	desc.text = CompanionCatalog.description(bird_id)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 13)
	desc.add_theme_color_override("font_color", UIKit.TEXT_MUTED)
	info.add_child(desc)
	hb.add_child(info)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	hb.add_child(actions)

	var buy := Button.new()
	buy.custom_minimum_size = Vector2(150, 48)
	buy.text = tr("SHOP_BUY")
	UIKit.apply_button(buy, "primary", 16, 48)
	buy.pressed.connect(_on_purchase_attempted.bind(StoreCatalog.get_item(item_id)))
	actions.add_child(buy)

	var use := Button.new()
	use.custom_minimum_size = Vector2(120, 48)
	use.text = _tr_safe("SHOP_USE", "USE")
	UIKit.apply_button(use, "secondary", 16, 48)
	use.pressed.connect(_on_use_companion.bind(bird_id))
	actions.add_child(use)

	card.set_meta("item_id", item_id)
	card.set_meta("companion", bird_id)
	return {"row": card, "action": buy, "use": use, "companion": bird_id}

func _on_use_companion(bird_id: String) -> void:
	if _store == null:
		return
	AudioManager.play_game_sfx("ui_click")
	if _store.select_companion(bird_id):
		message_label.text = _tr_safe("SHOP_COMPANION_EQUIPPED", "%s is flying with you now") % CompanionCatalog.display_name(bird_id)
		message_label.add_theme_color_override("font_color", UIKit.MINT)
	else:
		message_label.text = _tr_safe("SHOP_COMPANION_LOCKED", "Buy this bird first")
		message_label.add_theme_color_override("font_color", UIKit.DANGER)
	_refresh()

## Supply row: name, description, one BUY button.
func _make_row(item: Dictionary) -> Dictionary:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UIKit.glass(0.88, UIKit.RADIUS))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	row.add_child(margin)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	margin.add_child(hb)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name := Label.new()
	name.text = str(item["name"])
	name.add_theme_font_size_override("font_size", 17)
	name.add_theme_color_override("font_color", UIKit.TEXT)
	var desc := Label.new()
	desc.text = str(item.get("description", ""))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_color_override("font_color", UIKit.TEXT_MUTED)
	desc.add_theme_font_size_override("font_size", 13)
	info.add_child(name)
	info.add_child(desc)
	hb.add_child(info)

	var action := Button.new()
	action.custom_minimum_size = Vector2(150, 48)
	action.text = tr("SHOP_BUY")
	action.add_theme_font_size_override("font_size", 16)
	UIKit.apply_button(action, "secondary", 16, 48)
	action.pressed.connect(_on_purchase_attempted.bind(item))
	hb.add_child(action)

	row.set_meta("item_id", item["id"])
	return {"row": row, "action": action}

## Refresh the buy/owned/use state of one card.
func _update_row_affordance(entry: Dictionary) -> void:
	if _store == null:
		return
	var row: Control = entry["row"]
	var item: Dictionary = StoreCatalog.get_item(str(row.get_meta("item_id", "")))
	if item.is_empty():
		return
	var action: Button = entry["action"]
	var owned: bool = bool(_store.is_owned_item(item["id"]))
	var is_companion: bool = entry.has("use")
	if is_companion:
		var bird_id := str(entry["companion"])
		var selected: bool = str(_store.selected_companion()) == bird_id
		action.visible = not owned
		action.text = tr("SHOP_BUY")
		action.disabled = owned or (_store.gems() < int(item.get("price", 0)))
		var use: Button = entry["use"]
		use.visible = owned
		use.disabled = selected
		use.text = _tr_safe("SHOP_EQUIPPED", "FLYING") if selected else _tr_safe("SHOP_USE", "USE")
		return
	if item["kind"] == "nonconsumable" and owned:
		action.text = tr("SHOP_OWNED")
		action.disabled = true
	elif StoreCatalog.is_currency_item(item["id"]) and not _store.can_afford_gems(item["id"]):
		action.text = tr("SHOP_BUY")
		action.disabled = true
	else:
		action.text = tr("SHOP_BUY")
		action.disabled = false
