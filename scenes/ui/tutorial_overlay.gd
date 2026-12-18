extends Control
## First-time tutorial: step-by-step control guide shown ONCE before the
## first run starts. Next/Skip buttons. Steps adapt to touch vs desktop.

const SAVE_KEY := "tutorial_done"

const DESKTOP_STEPS := [
	{"t": "TUT_MOVE_TITLE", "d": "WASD or Arrow Keys to walk. Your character moves relative to the camera."},
	{"t": "TUT_CAMERA_TITLE", "d": "Move the MOUSE to rotate the camera (cursor is locked while playing)."},
	{"t": "TUT_ZOOM_TITLE", "d": "MOUSE WHEEL or the +/- buttons to zoom in and out."},
	{"t": "TUT_COMBAT_TITLE", "d": "Weapons fire AUTOMATICALLY at nearby enemies. Just stay close and dodge."},
	{"t": "TUT_XP_TITLE", "d": "Cyan crystals = XP. Hearts heal. Every kill drops gold for UPGRADES."},
	{"t": "TUT_RELIC_TITLE", "d": "Glowing treasure chests grant a relic when you walk over them — watch for the toast!"},
	{"t": "TUT_WIN_TITLE", "d": "Survive 15 minutes for VICTORY. Endless mode (menu checkbox) never ends."},
	{"t": "TUT_ABILITY_TITLE", "d": "Q = Meteor Strike, E = Time Freeze (or tap the big buttons)."},
	{"t": "TUT_DASH_TITLE", "d": "Press F to DASH — a short burst of speed with brief invincibility. Great for dodging a boss slam."},
	{"t": "TUT_LEVEL_TITLE", "d": "On level-up the game pauses — pick ONE of three upgrades. 5 weapon slots max."},
	{"t": "TUT_PAUSE_TITLE", "d": "ESC or P pauses. II button too. You can restart or open settings from pause."},
]
const TOUCH_STEPS := [
	{"t": "TUT_MOVE_TITLE", "d": "Touch & drag ANYWHERE ON THE LEFT HALF — a joystick appears wherever your finger lands."},
	{"t": "TUT_CAMERA_TITLE", "d": "Touch & drag the RIGHT HALF to rotate the camera. It is independent of movement."},
	{"t": "TUT_ZOOM_TITLE", "d": "Use the + and - buttons above the ability buttons (bottom-right)."},
	{"t": "TUT_COMBAT_TITLE", "d": "Weapons fire AUTOMATICALLY at nearby enemies. Just stay close and dodge."},
	{"t": "TUT_XP_TITLE", "d": "Cyan crystals = XP (they fly to you). Hearts heal. Every kill drops gold for UPGRADES."},
	{"t": "TUT_RELIC_TITLE", "d": "Walk over glowing treasure chests to gain relics."},
	{"t": "TUT_WIN_TITLE", "d": "Survive 15 minutes to win. Endless mode keeps going forever."},
	{"t": "TUT_ABILITY_TITLE", "d": "Tap the big Q/E buttons for Meteor Strike and Time Freeze."},
	{"t": "TUT_DASH_TITLE", "d": "Tap the DASH button for a short burst of speed with brief invincibility."},
	{"t": "TUT_LEVEL_TITLE", "d": "On level-up the game pauses — pick ONE of three upgrades. 5 weapon slots max."},
	{"t": "TUT_PAUSE_TITLE", "d": "The II button (top-right) pauses. Restart and settings are there too."},
]

@onready var title_label: Label = $Center/Panel/Layout/Title
@onready var desc_label: Label = $Center/Panel/Layout/Desc
@onready var dots_label: Label = $Center/Panel/Layout/Dots
@onready var next_button: Button = $Center/Panel/Layout/Buttons/NextButton
@onready var skip_button: Button = $Center/Panel/Layout/Buttons/SkipButton

var _steps: Array = []
var _index: int = 0

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Back dismisses the tutorial instead of doing nothing (the tree is paused
	# while it is up, so GameManager would have no live state to fall back to).
	add_to_group("back_handler")
	next_button.pressed.connect(_on_next)
	skip_button.pressed.connect(_on_skip)
	_steps = TOUCH_STEPS if DisplayServer.is_touchscreen_available() else DESKTOP_STEPS

## Returns true if the tutorial was shown (first time), false if already done.
func show_if_needed() -> bool:
	if SaveManager.get_setting(SAVE_KEY, false):
		return false
	# Headless CI/tests have no user to click NEXT — never trap the tree paused
	if DisplayServer.get_name() == "headless" or OS.has_feature("headless"):
		SaveManager.set_setting(SAVE_KEY, true)
		return false
	_index = 0
	visible = true
	get_tree().paused = true  # hold the horde until the player is ready
	_show_step()
	return true

func _show_step() -> void:
	var step: Dictionary = _steps[_index]
	title_label.text = "%d/%d  %s" % [_index + 1, _steps.size(), tr(str(step["t"]))]
	desc_label.text = str(step["d"])
	dots_label.text = "o ".repeat(_index) + "O" + " o".repeat(_steps.size() - _index - 1)
	next_button.text = "START" if _index == _steps.size() - 1 else "NEXT"
	# Persian is right-to-left: mirror the whole overlay.
	layout_direction = Control.LAYOUT_DIRECTION_RTL if Localization.is_rtl() else Control.LAYOUT_DIRECTION_LTR

func _on_next() -> void:
	AudioManager.play_game_sfx("ui_click")
	if _index < _steps.size() - 1:
		_index += 1
		_show_step()
	else:
		_finish()

func _on_skip() -> void:
	AudioManager.play_game_sfx("ui_click")
	_finish()

func _finish() -> void:
	visible = false
	get_tree().paused = false
	_apply_mouse_mode()
	SaveManager.set_setting(SAVE_KEY, true)

## Android back skips the rest of the tutorial (same path as SKIP).
func handle_back_request() -> bool:
	if not visible:
		return false
	_finish()
	return true

func _apply_mouse_mode() -> void:
	if DisplayServer.is_touchscreen_available():
		return
	if GameManager.state == GameManager.State.PLAYING or GameManager.state == GameManager.State.BOSS:
		InputManager.capture_pointer()
	else:
		InputManager.release_pointer()
