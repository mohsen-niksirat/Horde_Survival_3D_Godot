extends Control
## Main menu (V33A rewrite).
##
## Layout goals: everything reachable with a thumb in landscape on a phone, no
## panel under a notch, and a clear hierarchy (hero CTA → grid of destinations
## → quiet footer). The grid is a FlowColumns container, so the same node tree
## renders as one column on a narrow/short screen and two columns otherwise,
## while every button stays a direct child (`Center/Layout/<Name>`) so the UI
## regression tests keep addressing the same paths.
##
## Visual language: deep indigo glass cards over the animated backdrop, one
## warm gold call to action, cyan accents for secondary actions, and stat chips
## in the top-right corner (gold / gems / best time).

@onready var play_button: Button = $Center/Layout/PlayButton
@onready var characters_button: Button = $Center/Layout/CharactersButton
@onready var weapons_button: Button = $Center/Layout/WeaponsButton
@onready var store_button: Button = $Center/Layout/StoreButton
@onready var achievements_button: Button = $Center/Layout/AchievementsButton
@onready var settings_button: Button = $Center/Layout/SettingsButton
@onready var upgrades_button: Button = $Center/Layout/UpgradesButton
@onready var endless_check: CheckBox = $Center/Layout/EndlessCheck
@onready var how_to_play_button: Button = $Center/Layout/HowToPlayButton
@onready var quit_button: Button = $Center/Layout/QuitButton
@onready var notice_label: Label = $Notice
@onready var stats_label: Label = $Stats
@onready var header: VBoxContainer = $Header
@onready var top_bar: HBoxContainer = $TopBar
@onready var center: CenterContainer = $Center
@onready var layout: Container = $Center/Layout

var campaign_button: Button

var _chips: Dictionary = {}
var _exit_confirm: Control = null

func _ready() -> void:
	InputManager.release_pointer()
	play_button.pressed.connect(_on_play_pressed)
	characters_button.pressed.connect(_on_characters_pressed)
	weapons_button.pressed.connect(_on_weapons_pressed)
	store_button.pressed.connect(_on_store_pressed)
	achievements_button.pressed.connect(_on_achievements_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	upgrades_button.pressed.connect(_on_upgrades_pressed)
	how_to_play_button.pressed.connect(_on_placeholder_pressed.bind(tr("MENU_HOW_TO_PLAY_TEXT")))
	quit_button.pressed.connect(_on_quit_pressed)
	if OS.get_name() == "Web":
		# A browser tab cannot be closed from script; the QUIT card would be a
		# dead button, so it is dropped from the grid entirely.
		quit_button.visible = false
	notice_label.text = ""
	_apply_locale()
	# Bake the gameplay SFX/music PCM while the player is still in the menu.
	AudioManager.play_menu_music()
	# Deferred panel builds keep the first frame (and PLAY) instant.
	if get_node_or_null("AchievementPanel") == null:
		_instantiate_panel.call_deferred()
	if get_node_or_null("CampaignMenu") == null:
		_instantiate_campaign.call_deferred()
	_build_campaign_button()
	_build_top_bar()
	_style_menu_buttons()
	_build_exit_confirm()
	_update_stats()
	EventBus.exit_confirm_requested.connect(_on_exit_confirm_requested)
	call_deferred("_apply_locale")
	EventBus.settings_changed.connect(_on_settings_changed)
	get_viewport().size_changed.connect(_on_viewport_resized)
	call_deferred("_on_viewport_resized")
	_prefetch_run_scene.call_deferred()

## Warm the run scene while the player reads the menu (cold parse ~3.8 s).
## Skipped headless: the regression runner counts the worker-thread parse of
## Main.tscn as an error even though the load succeeds.
func _prefetch_run_scene() -> void:
	if not is_inside_tree():
		return
	if DisplayServer.get_name() == "headless" or OS.has_feature("headless"):
		return
	SceneLoader.prefetch(GameManager.MAIN_SCENE)

func _on_settings_changed() -> void:
	if is_inside_tree():
		_apply_locale()

## Safe translation helper ensuring raw keys are never shown to the user.
func _tr_safe(key: String, fallback: String) -> String:
	var res := tr(key)
	if res == key or res.is_empty():
		return fallback
	return res

## Apply the active locale to the menu labels. Called on ready, on a language
## switch and after the campaign card is created.
func _apply_locale() -> void:
	play_button.text = _tr_safe("MENU_PLAY", "⚔️ PLAY")
	characters_button.text = _tr_safe("MENU_CHARACTERS", "🧙 CHARACTERS")
	weapons_button.text = _tr_safe("MENU_WEAPONS", "🗡️ WEAPONS")
	store_button.text = _tr_safe("MENU_STORE", "🛒 STORE")
	achievements_button.text = _tr_safe("MENU_ACHIEVEMENTS", "🏆 ACHIEVEMENTS")
	settings_button.text = _tr_safe("MENU_SETTINGS", "⚙️ SETTINGS")
	upgrades_button.text = _tr_safe("MENU_UPGRADES", "⭐ UPGRADES")
	how_to_play_button.text = _tr_safe("MENU_HOW_TO_PLAY", "❓ HOW TO PLAY")
	quit_button.text = _tr_safe("MENU_QUIT", "🚪 QUIT")
	endless_check.text = _tr_safe("MENU_ENDLESS", "♾️ ENDLESS MODE (past 15:00)")
	if campaign_button != null:
		campaign_button.text = _tr_safe("MENU_CAMPAIGN", "📜 CAMPAIGN")
	# Right-to-left locales mirror the layout so the panel reads naturally.
	var dir := Control.LAYOUT_DIRECTION_RTL if Localization.is_rtl() else Control.LAYOUT_DIRECTION_LTR
	layout_direction = dir
	for child in [$Header, $TopBar, $Center/Layout]:
		if child is Control:
			(child as Control).layout_direction = dir

# ------------------------------------------------------------------ styling

## Apply the shared look: one gold CTA, glass cards for everything else.
func _style_menu_buttons() -> void:
	UIKit.apply_button(play_button, "primary", 25, 58)
	var secondary: Array = [
		characters_button, weapons_button, store_button, achievements_button,
		settings_button, upgrades_button, how_to_play_button, quit_button,
	]
	if campaign_button != null:
		secondary.append(campaign_button)
	for b in secondary:
		if b is Button:
			UIKit.apply_button(b, "secondary", 18, 48)
	UIKit.apply_check(endless_check, 16)
	endless_check.add_theme_color_override("font_color", UIKit.TEXT)
	endless_check.add_theme_color_override("font_hover_color", UIKit.CYAN)
	for b in secondary + [play_button]:
		if b is Button and not b.mouse_entered.is_connected(_on_btn_hover):
			b.mouse_entered.connect(_on_btn_hover)

func _on_btn_hover() -> void:
	AudioManager.play_game_sfx("ui_hover")

## Top-right stat chips: the three numbers a returning player looks for.
func _build_top_bar() -> void:
	for c in top_bar.get_children():
		c.queue_free()
	_chips.clear()
	_add_chip("gold", UIKit.GOLD)
	_add_chip("gems", UIKit.CYAN)
	_add_chip("best", UIKit.MINT)

func _add_chip(id: String, color: Color) -> void:
	var pill := UIKit.chip("", color, 15)
	top_bar.add_child(pill)
	_chips[id] = pill

func _set_chip(id: String, text: String) -> void:
	var pill: PanelContainer = _chips.get(id, null)
	if pill == null or not is_instance_valid(pill):
		return
	var label: Label = pill.get_meta("chip_label", null)
	if label != null:
		label.text = text

## Responsive pass: one column on a short/narrow viewport, two otherwise, plus
## safe-area insets so no card hides under the notch.
func _on_viewport_resized() -> void:
	if not is_inside_tree():
		return
	var vp := get_viewport_rect().size
	# Two columns whenever the width can hold two 300 px cards. A phone in
	# landscape stays at the 1280x720 design size, so this only collapses on a
	# genuinely narrow window (portrait / small desktop window).
	var narrow := vp.x < 760.0
	var short := vp.y < 640.0
	layout.columns = 1 if narrow else 2
	layout.h_sep = 8.0 if narrow else 14.0
	layout.v_sep = 6.0 if short else 10.0
	center.offset_top = 128.0 if narrow else 118.0
	center.offset_bottom = -56.0 if short else -72.0
	var title: Label = $Header/Title
	title.add_theme_font_size_override("font_size", 40 if narrow else 52)
	_apply_safe_insets()
	layout.queue_sort()

## Inset the three bands by the display cutout. Horizontal-only for the header
## and the chip bar (they are top-anchored with a fixed height), full insets for
## the centred grid and the footer text.
func _apply_safe_insets() -> void:
	var pads := SafeArea.insets_for(self)
	var pad_x := maxf(pads.x, 16.0)
	var pad_z := maxf(pads.z, 16.0)
	header.offset_left = pad_x
	header.offset_right = -pad_z
	top_bar.offset_right = -maxf(pads.z, 20.0)
	top_bar.offset_left = -420.0 - maxf(pads.z, 20.0)
	center.offset_left = maxf(pads.x, 16.0)
	center.offset_right = -maxf(pads.z, 16.0)
	notice_label.offset_left = maxf(pads.x, 8.0)
	notice_label.offset_right = -maxf(pads.z, 8.0)
	notice_label.offset_bottom = -maxf(pads.w, 50.0)
	stats_label.offset_left = maxf(pads.x, 8.0)
	stats_label.offset_right = -maxf(pads.z, 8.0)
	stats_label.offset_bottom = -maxf(pads.w, 8.0)

# ------------------------------------------------------------------- panels

func _instantiate_panel() -> void:
	if not is_inside_tree() or get_node_or_null("AchievementPanel") != null:
		return
	var ps: PackedScene = load("res://scenes/menu/AchievementPanel.tscn")
	if ps != null:
		var panel := ps.instantiate()
		panel.name = "AchievementPanel"
		add_child(panel)

func _instantiate_campaign() -> void:
	if not is_inside_tree() or get_node_or_null("CampaignMenu") != null:
		return
	var cps: PackedScene = load("res://scenes/menu/CampaignMenu.tscn")
	if cps != null:
		var cpanel := cps.instantiate()
		cpanel.name = "CampaignMenu"
		add_child(cpanel)

## The campaign card is created in code so an older save with no campaign
## progress still gets the same layout. Inserted right after PLAY.
func _build_campaign_button() -> void:
	if campaign_button != null or play_button == null:
		return
	var parent := play_button.get_parent()
	if parent == null:
		return
	campaign_button = Button.new()
	campaign_button.name = "CampaignButton"
	campaign_button.text = _tr_safe("MENU_CAMPAIGN", "📜 CAMPAIGN")
	campaign_button.custom_minimum_size = Vector2(300, 48)
	campaign_button.add_theme_font_size_override("font_size", 18)
	campaign_button.pressed.connect(_on_campaign_pressed)
	parent.add_child(campaign_button)
	parent.move_child(campaign_button, play_button.get_index() + 1)
	_style_menu_buttons()

# ------------------------------------------------------------------ actions

func _on_campaign_pressed() -> void:
	AudioManager.play_game_sfx("ui_click")
	var camp := get_node_or_null("CampaignMenu")
	if camp != null:
		camp.open()

func _on_play_pressed() -> void:
	AudioManager.play_game_sfx("ui_click")
	play_button.disabled = true
	RunManager.mission = null
	RunManager.endless = endless_check.button_pressed
	GameManager.start_game()

func _update_stats() -> void:
	var gold: int = SaveManager.get_meta_data("gold", 0)
	var best_time: float = SaveManager.get_meta_data("best_time", 0.0)
	var total_kills: int = SaveManager.get_meta_data("total_kills", 0)
	var achievements: Dictionary = SaveManager.get_meta_data("achievements", {})
	var victories: int = SaveManager.get_meta_data("victories", 0)
	var minutes := int(best_time) / 60
	var seconds := int(best_time) % 60
	_set_chip("gold", "🪙 %d" % gold)
	_set_chip("gems", "💎 %d" % (StoreManager.gems() if StoreManager != null else 0))
	_set_chip("best", "⏱ %02d:%02d" % [minutes, seconds])
	stats_label.text = "  ·  ".join([
		_tr_safe("MENU_STAT_WINS", "Wins: %d") % victories,
		_tr_safe("MENU_STAT_KILLS", "Kills: %d") % total_kills,
		_tr_safe("MENU_STAT_RUNS", "Runs: %d") % int(SaveManager.get_meta_data("total_runs", 0)),
		_tr_safe("MENU_STAT_MISSIONS", "Missions: %d/8") % SaveManager.get_meta_data("completed_missions", []).size(),
		_tr_safe("MENU_STAT_ENDLESS", "Endless best: %d min") % int(SaveManager.get_meta_data("endless_best_minutes", 0)),
		_tr_safe("MENU_STAT_ACH", "Achievements: %d") % achievements.size(),
	])
	# V29A: opt-in local analytics summary (only shown while it is enabled).
	if Analytics != null and Analytics.enabled:
		stats_label.text += "\n" + Analytics.summary()

func _on_characters_pressed() -> void:
	AudioManager.play_game_sfx("ui_click")
	$CharacterSelect.open()

func _on_weapons_pressed() -> void:
	AudioManager.play_game_sfx("ui_click")
	$WeaponCodex.open()

func _on_store_pressed() -> void:
	AudioManager.play_game_sfx("ui_click")
	$StorePanel.open()

func _on_upgrades_pressed() -> void:
	AudioManager.play_game_sfx("ui_click")
	$MetaShop.open()

func _on_achievements_pressed() -> void:
	AudioManager.play_game_sfx("ui_click")
	var panel := get_node_or_null("AchievementPanel")
	if panel != null and panel.has_method("open"):
		panel.open()
		return
	var achievements: Dictionary = SaveManager.get_meta_data("achievements", {})
	notice_label.text = "Unlocked achievements: %s" % (", ".join(achievements.keys()) if achievements.size() > 0 else "none yet")

func _on_settings_pressed() -> void:
	AudioManager.play_game_sfx("ui_click")
	$SettingsMenu.open()

func _on_placeholder_pressed(message: String) -> void:
	AudioManager.play_game_sfx("ui_click")
	notice_label.text = message

func _on_quit_pressed() -> void:
	if OS.get_name() == "Web":
		return
	_show_exit_confirm()

# ------------------------------------------------------------ back handling

## Android back on the main menu. Close the exit prompt first, then the
## topmost open panel; return false when nothing is open so GameManager can
## offer the exit confirmation.
func handle_back_request() -> bool:
	if _exit_confirm != null and _exit_confirm.visible:
		_hide_exit_confirm()
		return true
	var panels := [
		$CharacterSelect, $WeaponCodex, $StorePanel, $MetaShop, $SettingsMenu,
		get_node_or_null("AchievementPanel"), get_node_or_null("CampaignMenu"),
	]
	for panel in panels:
		if panel is Control and (panel as Control).visible:
			(panel as Control).visible = false
			AudioManager.play_game_sfx("ui_click")
			return true
	return false

## Styled "quit?" sheet. Built in code so it never costs a frame on the
## startup path and can follow the shared UIKit palette.
func _build_exit_confirm() -> void:
	if _exit_confirm != null:
		return
	var root := Control.new()
	root.name = "ExitConfirm"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.visible = false
	root.add_to_group("back_handler")
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.04, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.sheet())
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	var title := Label.new()
	title.text = _tr_safe("MENU_QUIT_TITLE", "Leave the arena?")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", UIKit.GOLD)
	box.add_child(title)

	var body := UIKit.body(_tr_safe("MENU_QUIT_BODY", "Your gold and progress are already saved."), 16, UIKit.TEXT_MUTED)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.custom_minimum_size = Vector2(360, 0)
	box.add_child(body)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)

	var stay := Button.new()
	stay.text = _tr_safe("MENU_QUIT_NO", "STAY")
	stay.custom_minimum_size = Vector2(160, 50)
	UIKit.apply_button(stay, "secondary", 18, 50)
	stay.pressed.connect(_hide_exit_confirm)
	row.add_child(stay)

	var quit := Button.new()
	quit.text = _tr_safe("MENU_QUIT_YES", "QUIT")
	quit.custom_minimum_size = Vector2(160, 50)
	UIKit.apply_button(quit, "danger", 18, 50)
	quit.pressed.connect(_on_exit_confirmed)
	row.add_child(quit)

	_exit_confirm = root

func _show_exit_confirm() -> void:
	if _exit_confirm == null:
		_build_exit_confirm()
	if _exit_confirm == null:
		_on_exit_confirmed()
		return
	_exit_confirm.visible = true
	_exit_confirm.move_to_front()

func _hide_exit_confirm() -> void:
	if _exit_confirm != null:
		_exit_confirm.visible = false

## Android back button on the main menu — confirm before leaving the app.
func _on_exit_confirm_requested() -> void:
	if DisplayServer.get_name() == "headless" or OS.has_feature("headless"):
		# No one can tap the sheet in CI; never leave the tree waiting.
		return
	_show_exit_confirm()

func _on_exit_confirmed() -> void:
	# Web builds cannot close the tab from script; Android/native can.
	if OS.get_name() == "Web":
		_hide_exit_confirm()
		return
	get_tree().quit()
