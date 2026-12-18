extends Control
## Pause overlay (V33A rewrite).
##
## Reads as a proper mobile "in-run menu": run stats on top, one gold RESUME
## card, quieter secondary actions below, and a destructive exit that asks for
## confirmation because leaving the run banks rewards but ends the attempt.
## Everything is styled through UIKit so it matches the main menu sheet.

@onready var resume_button: Button = $Center/Panel/Layout/ResumeButton
@onready var settings_button: Button = $Center/Panel/Layout/SettingsButton
@onready var restart_button: Button = $Center/Panel/Layout/RestartButton
@onready var menu_button: Button = $Center/Panel/Layout/MenuButton
@onready var layout: VBoxContainer = $Center/Panel/Layout

var _stats_label: Label
var _confirm: Control = null

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("back_handler")
	resume_button.pressed.connect(_on_resume)
	settings_button.pressed.connect(_on_settings)
	restart_button.pressed.connect(_on_restart)
	menu_button.pressed.connect(_on_menu)
	EventBus.game_state_changed.connect(_on_state_changed)
	_build_stats_line()
	_style_sheet()
	_build_confirm()
	get_viewport().size_changed.connect(_apply_safe_area)
	call_deferred("_apply_safe_area")

# ------------------------------------------------------------------ styling

func _build_stats_line() -> void:
	_stats_label = Label.new()
	_stats_label.name = "RunStats"
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_label.add_theme_font_size_override("font_size", 15)
	_stats_label.add_theme_color_override("font_color", UIKit.MINT)
	_stats_label.custom_minimum_size = Vector2(320, 0)
	layout.add_child(_stats_label)
	# Directly under the title, above the buttons.
	layout.move_child(_stats_label, 1)

func _style_sheet() -> void:
	UIKit.apply_panel($Center/Panel, UIKit.sheet(UIKit.RADIUS_LG))
	var title: Label = layout.get_node_or_null("Title")
	if title != null:
		title.add_theme_font_size_override("font_size", 38)
		title.add_theme_color_override("font_color", UIKit.GOLD)
		title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		title.add_theme_constant_override("outline_size", 6)
	var hint: Label = layout.get_node_or_null("Hint")
	if hint != null:
		hint.add_theme_font_size_override("font_size", 14)
		hint.add_theme_color_override("font_color", UIKit.TEXT_MUTED)
	UIKit.apply_button(resume_button, "primary", 21, 56)
	UIKit.apply_button(restart_button, "secondary", 17, 50)
	UIKit.apply_button(settings_button, "secondary", 17, 50)
	UIKit.apply_button(menu_button, "secondary", 17, 50)
	menu_button.add_theme_color_override("font_color", UIKit.DANGER)
	menu_button.add_theme_color_override("font_hover_color", UIKit.DANGER.lightened(0.25))

func _apply_safe_area() -> void:
	if not is_inside_tree():
		return
	var pads := SafeArea.insets_for(self)
	$Center.offset_left = pads.x
	$Center.offset_top = pads.y
	$Center.offset_right = -pads.z
	$Center.offset_bottom = -pads.w

func _refresh_stats() -> void:
	if _stats_label == null:
		return
	var win_txt := ""
	if not RunManager.endless:
		var left: float = maxf(RunManager.target_duration - RunManager.elapsed_time, 0.0)
		win_txt = "  ·  Win in %d:%02d" % [int(left) / 60, int(left) % 60]
	_stats_label.text = "Time %s  ·  Kills %d  ·  Level %d  ·  Gold %d%s" % [
		RunManager.get_time_string(),
		RunManager.kills,
		_player_level(),
		int(RunManager.gold_earned),
		win_txt,
	]

func _player_level() -> int:
	var players := get_tree().get_nodes_in_group("player") if get_tree() != null else []
	for p in players:
		if p.get("experience") != null:
			return p.experience.level
	return 1

func _on_settings() -> void:
	AudioManager.play_game_sfx("ui_click")
	# Open the in-game settings (Main hosts one under HUD)
	var found: Array = get_tree().root.find_children("SettingsMenu", "Control", true, false)
	if found.size() > 0:
		found[0].open()

func _on_state_changed(new_state: int, _old: int) -> void:
	visible = new_state == GameManager.State.PAUSED
	if visible:
		_refresh_stats()

func _on_resume() -> void:
	AudioManager.play_game_sfx("ui_click")
	GameManager.resume_game()

func _on_restart() -> void:
	# Bank run gold/best before start_run() zeroes gold_earned
	run_commit()
	GameManager.start_game()

func _on_menu() -> void:
	AudioManager.play_game_sfx("ui_click")
	_show_confirm()

func _on_menu_pause_commit() -> void:
	run_commit()

func run_commit() -> void:
	var run_manager: Node = get_tree().root.get_node_or_null("RunManager")
	if run_manager != null:
		run_manager.commit_partial_rewards()
		run_manager.is_running = false
	SaveManager.save_game()

# ------------------------------------------------------------ confirmation

## Same pattern as the main-menu quit sheet: the run is banked, but ending it is
## still worth one tap of confirmation.
func _build_confirm() -> void:
	var root := Control.new()
	root.name = "ExitConfirm"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.visible = false
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.04, 0.8)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.sheet())
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	var title := Label.new()
	title.text = tr("PAUSE_EXIT_TITLE")
	if title.text == "PAUSE_EXIT_TITLE" or title.text.is_empty():
		title.text = "End this run?"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", UIKit.GOLD)
	box.add_child(title)

	var body := UIKit.body(tr("PAUSE_EXIT_BODY"), 15, UIKit.TEXT_MUTED)
	if body.text == "PAUSE_EXIT_BODY" or body.text.is_empty():
		body.text = "Gold, kills and best time are saved. The run itself ends here."
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.custom_minimum_size = Vector2(340, 0)
	box.add_child(body)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)

	var stay := Button.new()
	stay.text = "KEEP PLAYING"
	stay.custom_minimum_size = Vector2(170, 50)
	UIKit.apply_button(stay, "primary", 17, 50)
	stay.pressed.connect(_hide_confirm)
	row.add_child(stay)

	var leave := Button.new()
	leave.text = "SAVE & EXIT"
	leave.custom_minimum_size = Vector2(170, 50)
	UIKit.apply_button(leave, "danger", 17, 50)
	leave.pressed.connect(_confirm_exit)
	row.add_child(leave)

	_confirm = root

func _show_confirm() -> void:
	if _confirm == null:
		_build_confirm()
	if _confirm == null:
		_confirm_exit()
		return
	_confirm.visible = true
	_confirm.move_to_front()

func _hide_confirm() -> void:
	if _confirm != null:
		_confirm.visible = false

func _confirm_exit() -> void:
	_hide_confirm()
	run_commit()
	GameManager.goto_menu()

## Android back: close the confirmation, otherwise GameManager would see
## PAUSED and resume the run underneath the sheet.
func handle_back_request() -> bool:
	if _confirm != null and _confirm.visible:
		_hide_confirm()
		return true
	if not visible:
		return false
	GameManager.resume_game()
	return true
