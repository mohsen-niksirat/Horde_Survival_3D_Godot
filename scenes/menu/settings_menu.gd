extends Control
## Settings sheet (V33A rewrite).
##
## Structure: the panel is a ScrollContainer with a fixed maximum height, so a
## phone in landscape scrolls instead of pushing CLOSE off-screen (the old sheet
## was a plain VBox that overflowed by ~300 px on a 720 px display). Rows are
## grouped under AUDIO / GRAPHICS / CONTROLS / GAME headers and every slider
## shows its live value on the right.
##
## Every node the UI tests address keeps its original path and name
## (`Center/Panel/Layout/QualityRow/QualityOption`, `.../LocaleButton`, …).

@onready var panel: ScrollContainer = $Center/Panel
@onready var layout: VBoxContainer = $Center/Panel/Layout
@onready var master_slider: HSlider = $Center/Panel/Layout/MasterRow/MasterSlider
@onready var music_slider: HSlider = $Center/Panel/Layout/MusicRow/MusicSlider
@onready var sfx_slider: HSlider = $Center/Panel/Layout/SfxRow/SfxSlider
@onready var sensitivity_slider: HSlider = $Center/Panel/Layout/SensRow/SensSlider
@onready var touch_sens_slider: HSlider = $Center/Panel/Layout/TouchSensRow/TouchSensSlider
@onready var haptics_check: CheckButton = $Center/Panel/Layout/HapticsCheck
@onready var fullscreen_check: CheckButton = $Center/Panel/Layout/FullscreenCheck
@onready var shake_check: CheckButton = $Center/Panel/Layout/ShakeCheck
@onready var quality_option: OptionButton = $Center/Panel/Layout/QualityRow/QualityOption
@onready var close_button: Button = $Center/Panel/Layout/CloseButton
@onready var feedback_button: Button = $Center/Panel/Layout/FeedbackButton

const Q_ITEMS := ["Very Low (fastest)", "Low", "Medium", "High", "Ultra", "Auto"]

var scale_label: Label
var ui_scale_slider: HSlider
var reduced_vfx_check: CheckButton
var music_mute_check: CheckButton
var sfx_mute_check: CheckButton
var damage_numbers_check: CheckButton
var locale_button: Button
var analytics_check: CheckButton
var _message_label: Label
var _save_timer: Timer
var _value_labels: Dictionary = {}

## Live-update a setting in memory and schedule a single debounced disk write.
func _set_setting_debounced(key: String, value) -> void:
	if not SaveManager.data.has("settings"):
		SaveManager.data["settings"] = {}
	SaveManager.data["settings"][key] = value
	_save_timer.start()

func _on_save_debounce() -> void:
	SaveManager.save_game()
	EventBus.settings_changed.emit()

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Hardware/gesture back closes this sheet before GameManager changes state
	# (otherwise back would resume a paused run behind a still-open panel).
	add_to_group("back_handler")

	# Debounced persistence: sliders update live but SaveManager.set_setting
	# writes to disk, so per-tick writes are replaced by one save after the drag.
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.5
	_save_timer.timeout.connect(_on_save_debounce)
	add_child(_save_timer)

	quality_option.clear()
	for item in Q_ITEMS:
		quality_option.add_item(item)

	_style_sheet()
	_sync_value_labels()
	_build_dynamic_rows()

	master_slider.value = SaveManager.get_setting("master_volume", 0.8)
	music_slider.value = SaveManager.get_setting("music_volume", 0.7)
	sfx_slider.value = SaveManager.get_setting("sfx_volume", 0.8)
	sensitivity_slider.value = SaveManager.get_setting("look_sensitivity", 1.0)
	touch_sens_slider.value = SaveManager.get_setting("touch_sensitivity", 1.0)
	haptics_check.button_pressed = SaveManager.get_setting("haptics", false)
	fullscreen_check.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	shake_check.button_pressed = SaveManager.get_setting("screen_shake", true)
	if ui_scale_slider != null:
		ui_scale_slider.value = SaveManager.get_setting("ui_scale", 1.0)
	if reduced_vfx_check != null:
		reduced_vfx_check.button_pressed = SaveManager.get_setting("reduced_vfx", false)
	var q: int = int(SaveManager.get_setting("quality", 0))
	if PerformanceManager != null and PerformanceManager.auto_mode:
		quality_option.selected = 5
	elif q == 5:
		quality_option.selected = 5
	else:
		quality_option.selected = clampi(int(PerformanceManager.quality if PerformanceManager != null else q), 0, 4)

	master_slider.value_changed.connect(_on_volume.bind("master_volume"))
	music_slider.value_changed.connect(_on_volume.bind("music_volume"))
	sfx_slider.value_changed.connect(_on_volume.bind("sfx_volume"))
	sensitivity_slider.value_changed.connect(_on_sensitivity)
	touch_sens_slider.value_changed.connect(_on_touch_sensitivity)
	haptics_check.toggled.connect(_on_haptics)
	fullscreen_check.toggled.connect(_on_fullscreen)
	shake_check.toggled.connect(_on_shake)
	quality_option.item_selected.connect(_on_quality)
	if ui_scale_slider != null:
		ui_scale_slider.value_changed.connect(_on_ui_scale)
	if reduced_vfx_check != null:
		reduced_vfx_check.toggled.connect(_on_reduced_vfx)
	close_button.pressed.connect(_on_close)
	if feedback_button != null:
		feedback_button.pressed.connect(_on_feedback_pressed)
	EventBus.game_state_changed.connect(_on_state_changed)
	_apply_ui_scale(float(SaveManager.get_setting("ui_scale", 1.0)))
	# Android notch / punch-hole: keep the sheet clear of the cutout.
	get_viewport().size_changed.connect(_apply_safe_area)
	call_deferred("_apply_safe_area")
	_sync_value_labels()

# ------------------------------------------------------------------ styling

func _style_sheet() -> void:
	var title: Label = layout.get_node_or_null("Title")
	if title != null:
		title.add_theme_font_size_override("font_size", 30)
		title.add_theme_color_override("font_color", UIKit.GOLD)
		title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		title.add_theme_constant_override("outline_size", 5)
	var hint: Label = layout.get_node_or_null("Hint")
	if hint != null:
		hint.add_theme_font_size_override("font_size", 13)
		hint.add_theme_color_override("font_color", UIKit.TEXT_MUTED)

	UIKit.apply_panel(panel, UIKit.sheet(UIKit.RADIUS_LG))
	for header_name in ["AudioHeader", "VideoHeader", "ControlsHeader", "GameHeader"]:
		var header: Label = layout.get_node_or_null(header_name)
		if header != null:
			header.add_theme_font_size_override("font_size", 13)
			header.add_theme_color_override("font_color", UIKit.TEXT_SECTION)
			header.add_theme_constant_override("outline_size", 0)

	for row_name in ["MasterRow", "MusicRow", "SfxRow", "SensRow", "TouchSensRow", "QualityRow"]:
		var row: Node = layout.get_node_or_null(row_name)
		if row == null:
			continue
		var label: Label = row.get_node_or_null("Label")
		if label != null:
			label.add_theme_font_size_override("font_size", 16)
			label.add_theme_color_override("font_color", UIKit.TEXT)

	UIKit.apply_slider(master_slider, UIKit.CYAN)
	UIKit.apply_slider(music_slider, UIKit.MINT)
	UIKit.apply_slider(sfx_slider, UIKit.GOLD)
	UIKit.apply_slider(sensitivity_slider, UIKit.CYAN)
	UIKit.apply_slider(touch_sens_slider, UIKit.CYAN)
	_style_option(quality_option)
	for check in [fullscreen_check, shake_check, haptics_check]:
		UIKit.apply_check(check, 16)
	UIKit.apply_button(feedback_button, "secondary", 18, 48)
	UIKit.apply_button(close_button, "primary", 19, 50)

func _style_option(opt: OptionButton) -> void:
	if opt == null:
		return
	var norm := UIKit.glass(0.90, UIKit.RADIUS)
	opt.add_theme_stylebox_override("normal", norm)
	opt.add_theme_stylebox_override("hover", UIKit.glass(0.96, UIKit.RADIUS, UIKit.LINE_HOT))
	opt.add_theme_stylebox_override("pressed", UIKit.glass(0.98, UIKit.RADIUS))
	opt.add_theme_stylebox_override("focus", norm)
	opt.add_theme_color_override("font_color", UIKit.TEXT)
	opt.add_theme_font_size_override("font_size", 16)
	opt.custom_minimum_size.y = maxf(opt.custom_minimum_size.y, 44.0)
	var popup := opt.get_popup()
	if popup != null:
		popup.add_theme_font_size_override("font_size", 16)
		popup.add_theme_color_override("font_color", UIKit.TEXT)
		popup.add_theme_stylebox_override("panel", UIKit.sheet(10))

## Keep the right-hand value column in sync with every slider.
func _sync_value_labels() -> void:
	_bind_value(master_slider, "MasterRow")
	_bind_value(music_slider, "MusicRow")
	_bind_value(sfx_slider, "SfxRow")
	_bind_value(sensitivity_slider, "SensRow")
	_bind_value(touch_sens_slider, "TouchSensRow")
	for slider in _value_labels.keys():
		_update_value(slider)

func _bind_value(slider: HSlider, row_name: String) -> void:
	var row: Node = layout.get_node_or_null(row_name)
	if row == null or slider == null:
		return
	var value_label: Label = row.get_node_or_null("Value")
	if value_label == null:
		return
	value_label.add_theme_font_size_override("font_size", 15)
	value_label.add_theme_color_override("font_color", UIKit.CYAN)
	_value_labels[slider] = value_label
	if not slider.value_changed.is_connected(_on_slider_value_changed):
		slider.value_changed.connect(_on_slider_value_changed)

func _on_slider_value_changed(_v: float) -> void:
	for slider in _value_labels.keys():
		_update_value(slider)

func _update_value(slider: HSlider) -> void:
	var label: Label = _value_labels.get(slider, null)
	if label == null or not is_instance_valid(label):
		return
	if slider == sensitivity_slider or slider == touch_sens_slider:
		label.text = "%.1fx" % slider.value
	else:
		label.text = "%d%%" % roundi(slider.value * 100.0)

# --------------------------------------------------------- dynamic rows

## Rows that used to be appended in one flat block are now inserted into the
## matching section so the sheet reads top-to-bottom on a phone.
func _build_dynamic_rows() -> void:
	var sfx_row: Node = layout.get_node_or_null("SfxRow")
	music_mute_check = _add_check("MusicMuteCheck", "Mute music", AudioManager.is_music_muted(),
		func(p: bool): AudioManager.set_music_muted(p))
	_place_after(music_mute_check, sfx_row)
	sfx_mute_check = _add_check("SfxMuteCheck", "Mute sound effects", AudioManager.is_sfx_muted(),
		func(p: bool): AudioManager.set_sfx_muted(p))
	_place_after(sfx_mute_check, music_mute_check)

	var shake: Node = layout.get_node_or_null("ShakeCheck")
	reduced_vfx_check = _add_check("ReducedVfxCheck", tr("SETTINGS_REDUCED_VFX"), SaveManager.get_setting("reduced_vfx", false),
		func(p: bool): _on_reduced_vfx(p))
	_place_after(reduced_vfx_check, shake)

	# UI scale row (slider + live percentage).
	var scale_row := HBoxContainer.new()
	scale_row.name = "UiScaleRow"
	scale_row.add_theme_constant_override("separation", 12)
	scale_label = Label.new()
	scale_label.text = tr("SETTINGS_UI_SCALE")
	scale_label.custom_minimum_size = Vector2(150, 0)
	scale_label.add_theme_font_size_override("font_size", 16)
	scale_label.add_theme_color_override("font_color", UIKit.TEXT)
	ui_scale_slider = HSlider.new()
	ui_scale_slider.name = "UiScaleSlider"
	ui_scale_slider.min_value = 0.75
	ui_scale_slider.max_value = 1.5
	ui_scale_slider.step = 0.05
	ui_scale_slider.value = float(SaveManager.get_setting("ui_scale", 1.0))
	ui_scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ui_scale_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UIKit.apply_slider(ui_scale_slider, UIKit.GOLD)
	scale_row.add_child(scale_label)
	scale_row.add_child(ui_scale_slider)
	layout.add_child(scale_row)
	_place_after(scale_row, reduced_vfx_check)

	var haptics: Node = layout.get_node_or_null("HapticsCheck")
	damage_numbers_check = _add_check("DamageNumbersCheck", "Damage numbers",
		SaveManager.get_setting("show_damage_numbers", true),
		func(p: bool): SaveManager.set_setting("show_damage_numbers", p))
	_place_after(damage_numbers_check, haptics)

	# V28A: language switcher (EN / FA). RTL locales mirror the layout.
	locale_button = Button.new()
	locale_button.name = "LocaleButton"
	locale_button.text = tr("SETTINGS_LANGUAGE") + ": " + Localization.locale_display_name(Localization.current_locale)
	locale_button.custom_minimum_size = Vector2(360, 48)
	UIKit.apply_button(locale_button, "secondary", 18, 48)
	locale_button.pressed.connect(_on_locale_pressed)
	layout.add_child(locale_button)
	_place_after(locale_button, damage_numbers_check)

	# V29A: opt-in local analytics. Nothing is recorded while it is off.
	analytics_check = _add_check("AnalyticsCheck", tr("SETTINGS_ANALYTICS"), Analytics.enabled,
		func(p: bool): Analytics.set_enabled(p))
	_place_after(analytics_check, locale_button)

	# CC BY 3.0 obligations for the bird GLBs: name the authors + the licence in
	# a place the player can actually reach (docs/ASSET_CREDITS.md has the full
	# table with links).
	var credits := UIKit.body(tr("CREDITS_ART"), 11, UIKit.TEXT_DIM)
	credits.name = "CreditsLabel"
	credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	layout.add_child(credits)
	_place_after(credits, analytics_check)

func _add_check(node_name: String, text: String, pressed: bool, on_toggle: Callable) -> CheckButton:
	var check := CheckButton.new()
	check.name = node_name
	check.text = text
	check.button_pressed = pressed
	UIKit.apply_check(check, 16)
	check.toggled.connect(on_toggle)
	layout.add_child(check)
	return check

## Insert `node` directly after `anchor` inside the layout.
func _place_after(node: Control, anchor: Node) -> void:
	if node == null or anchor == null:
		return
	layout.move_child(node, anchor.get_index() + 1)

# ------------------------------------------------------------------ actions

func _on_ui_scale(value: float) -> void:
	_set_setting_debounced("ui_scale", value)
	_apply_ui_scale(value)

## Show a short message in the settings panel. Uses a dedicated label so the
## message does not overwrite any setting row.
func _label(text: String) -> void:
	if _message_label == null:
		_message_label = Label.new()
		_message_label.name = "Message"
		_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_message_label.custom_minimum_size = Vector2(360, 0)
		_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_message_label.add_theme_font_size_override("font_size", 14)
		_message_label.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
		layout.add_child(_message_label)
		layout.move_child(_message_label, close_button.get_index())
	_message_label.text = text
	_message_label.visible = text != ""

func _apply_ui_scale(value: float) -> void:
	var win := get_window()
	if win != null:
		win.content_scale_factor = clampf(value, 0.75, 1.5)

func _on_reduced_vfx(pressed: bool) -> void:
	SaveManager.set_setting("reduced_vfx", pressed)
	if PerformanceManager != null and PerformanceManager.has_method("notify_reduced_vfx"):
		PerformanceManager.notify_reduced_vfx()

func _on_sensitivity(value: float) -> void:
	_set_setting_debounced("look_sensitivity", value)

func _on_touch_sensitivity(value: float) -> void:
	_set_setting_debounced("touch_sensitivity", value)

func _on_haptics(pressed: bool) -> void:
	SaveManager.set_setting("haptics", pressed)

func _on_fullscreen(pressed: bool) -> void:
	var is_fs: bool = InputManager.is_fullscreen()
	if pressed != is_fs:
		InputManager.toggle_fullscreen()

func _on_state_changed(_new_state: int, _old: int) -> void:
	pass

## Inset the sheet to the display safe area (Android notch / punch-hole) and cap
## its height so CLOSE is always reachable without scrolling past the bottom.
func _apply_safe_area() -> void:
	if not is_inside_tree():
		return
	var pads := SafeArea.insets_for(self)
	var vp := get_viewport_rect().size
	var max_h := maxf(vp.y - pads.y - pads.w - 24.0, 320.0)
	panel.custom_minimum_size = Vector2(clampf(vp.x - pads.x - pads.z - 32.0, 320.0, 660.0), max_h)
	$Center.offset_left = pads.x
	$Center.offset_top = pads.y
	$Center.offset_right = -pads.z
	$Center.offset_bottom = -pads.w

func open() -> void:
	visible = true
	_apply_safe_area()
	# Keep the toggles in sync with the live audio state.
	if music_mute_check != null:
		music_mute_check.set_pressed_no_signal(AudioManager.is_music_muted())
	if sfx_mute_check != null:
		sfx_mute_check.set_pressed_no_signal(AudioManager.is_sfx_muted())
	_refresh_locale_labels()
	_sync_value_labels()
	layout_direction = Control.LAYOUT_DIRECTION_RTL if Localization.is_rtl() else Control.LAYOUT_DIRECTION_LTR
	# Always open at the top of the sheet — a stale scroll offset would hide the
	# title and the audio rows.
	await get_tree().process_frame
	if is_instance_valid(panel):
		panel.scroll_vertical = 0

func _on_volume(value: float, key: String) -> void:
	_set_setting_debounced(key, value)
	AudioManager.apply_saved_volumes()

func _on_shake(pressed: bool) -> void:
	SaveManager.set_setting("screen_shake", pressed)

func _on_quality(index: int) -> void:
	if index == 5:
		# Auto: start from lowest, let FPS monitor climb if the machine can
		PerformanceManager.set_auto_mode(true)
		PerformanceManager.set_quality(PerformanceManager.Quality.VERY_LOW, false)
	else:
		PerformanceManager.set_auto_mode(false)
		PerformanceManager.set_quality(index, true)

func _on_close() -> void:
	visible = false

## Android back while the sheet is open: close it, keep the game state.
func handle_back_request() -> bool:
	if not visible:
		return false
	_on_close()
	AudioManager.play_game_sfx("ui_click")
	return true

## Open the GitHub issue form in the player's browser. This is the in-game
## feedback channel required before a public release.
func _on_feedback_pressed() -> void:
	AudioManager.play_game_sfx("ui_click")
	if not ExternalLinks.open_feedback():
		# The platform refused to open a URL — tell the player where to go.
		_label("Could not open the browser. Please visit:\n%s" % ExternalLinks.FEEDBACK_URL)

## Cycle the UI language (EN <-> FA) and remember the choice.
func _on_locale_pressed() -> void:
	AudioManager.play_game_sfx("ui_click")
	var applied: String = Localization.toggle_locale()
	SaveManager.set_setting("locale", applied)
	_refresh_locale_labels()
	# The whole panel mirrors for right-to-left locales.
	layout_direction = Control.LAYOUT_DIRECTION_RTL if Localization.is_rtl() else Control.LAYOUT_DIRECTION_LTR

func _refresh_locale_labels() -> void:
	if locale_button != null:
		locale_button.text = tr("SETTINGS_LANGUAGE") + ": " + Localization.locale_display_name(Localization.current_locale)
	if scale_label != null:
		scale_label.text = tr("SETTINGS_UI_SCALE")
	if reduced_vfx_check != null:
		reduced_vfx_check.text = tr("SETTINGS_REDUCED_VFX")
	if music_mute_check != null:
		music_mute_check.text = tr("SETTINGS_MUTE_MUSIC")
	if sfx_mute_check != null:
		sfx_mute_check.text = tr("SETTINGS_MUTE_SFX")
	if feedback_button != null:
		feedback_button.text = tr("SETTINGS_FEEDBACK")
	if close_button != null:
		close_button.text = tr("SETTINGS_CLOSE")
	if _message_label != null:
		_message_label.visible = false
