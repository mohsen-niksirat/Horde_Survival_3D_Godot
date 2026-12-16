extends Control
## Store panel: buy gems and unlocks, or spend gems on consumables.
##
## Laid out like MetaShop (dim + centered panel). Rows are rebuilt on open so
## prices, ownership and balance are always fresh. Money items go through the
## billing provider (LocalProvider until a storefront SDK is wired in);
## gem-priced items are deducted from the player's gem balance directly.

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
	_store = get_node("/root/StoreManager") if get_node_or_null("/root/StoreManager") != null else null
	close_button.pressed.connect(func(): visible = false; _reset_message())
	if _store != null:
		_store.purchase_succeeded.connect(_on_purchase_succeeded)
		_store.purchase_failed.connect(_on_purchase_failed)

func open() -> void:
	_build_rows()
	visible = true
	_refresh()

func _reset_message() -> void:
	message_label.text = ""

func _refresh() -> void:
	if _store == null:
		message_label.text = "StoreManager is missing."
		return
	balance_label.text = tr("SHOP_GEMS_BALANCE").replace("{gems}", str(_store.gems()))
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
	_build_rows()
	_refresh()

func _on_purchase_failed(item_id: String, reason: String) -> void:
	_busy = false
	message_label.text = tr("SHOP_FAILED").replace("{reason}", str(reason))

func _build_rows() -> void:
	for c in rows.get_children():
		rows.remove_child(c)
		c.queue_free()
	_row_refs.clear()
	if _store == null:
		return
	for item in StoreCatalog.ITEMS:
		var entry: Dictionary = _make_row(item)
		_row_refs.append(entry)
		rows.add_child(entry["row"])

func _make_row(item: Dictionary) -> Dictionary:
	var row := PanelContainer.new()
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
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
	var desc := Label.new()
	desc.text = StoreCatalog.get_item(item["id"]).get("description", "")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_color_override("font_color", Color(0.8, 0.84, 0.92))
	desc.add_theme_font_size_override("font_size", 13)
	info.add_child(name)
	info.add_child(desc)
	hb.add_child(info)

	var action := Button.new()
	action.custom_minimum_size = Vector2(150, 44)
	action.text = tr("SHOP_BUY")
	action.add_theme_font_size_override("font_size", 16)
	_apply_button_style(action)
	action.pressed.connect(_on_purchase_attempted.bind(item))
	hb.add_child(action)

	row.set_meta("item_id", item["id"])
	return {"row": row, "action": action}

## Rebuild the buy button label / disabled state for one row.
func _update_row_affordance(entry: Dictionary) -> void:
	var item: Dictionary = StoreCatalog.get_item(str(entry["row"].get_meta("item_id", "")))
	if item.is_empty() or _store == null:
		return
	var action: Button = entry["action"]
	if item["kind"] == "nonconsumable" and _store.is_owned_item(item["id"]):
		action.text = tr("SHOP_OWNED")
		action.disabled = true
	elif StoreCatalog.is_currency_item(item["id"]) and not _store.can_afford_gems(item["id"]):
		action.text = tr("SHOP_BUY")
		action.disabled = true
	else:
		action.text = tr("SHOP_BUY")
		action.disabled = false

func _apply_button_style(b: Button) -> void:
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color(0.16, 0.22, 0.34, 0.95)
	norm.corner_radius_top_left = 8
	norm.corner_radius_top_right = 8
	norm.corner_radius_bottom_left = 8
	norm.corner_radius_bottom_right = 8
	norm.border_width_left = 1
	norm.border_width_top = 1
	norm.border_width_right = 1
	norm.border_width_bottom = 1
	norm.border_color = Color(0.4, 0.6, 0.9, 0.9)
	b.add_theme_stylebox_override("normal", norm)
	var hover := norm.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.24, 0.34, 0.5, 1.0)
	hover.border_color = Color(0.6, 0.85, 1.0, 1.0)
	b.add_theme_stylebox_override("hover", hover)
	var pressed := norm.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.1, 0.14, 0.22, 1.0)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 1.0))
	b.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
