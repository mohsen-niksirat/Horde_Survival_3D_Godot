extends Node
## Global game-state machine and scene flow orchestration.
## Also owns pointer capture policy: lock only while PLAYING/BOSS.

enum State {
	BOOT,
	MAIN_MENU,
	CHARACTER_SELECT,
	GAME_START,
	PLAYING,
	LEVEL_UP,
	BOSS,
	PAUSED,
	GAME_OVER,
	RESULTS,
}

const MAIN_SCENE := "res://scenes/main/Main.tscn"
const MENU_SCENE := "res://scenes/menu/MainMenu.tscn"

var state: int = State.BOOT
var selected_character_id: String = "mage"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	EventBus.game_state_changed.connect(_on_game_state_changed)
	SaveManager.save_loaded.connect(_restore_selected_character)
	_restore_selected_character()

func _restore_selected_character() -> void:
	# Preserve an explicit choice made before save loading completes.
	if selected_character_id != "mage":
		return
	# GameManager is registered before SaveManager; restore after loading.
	# Unlock state is victories-driven (character_select.UNLOCK_WINS), not
	# the legacy unlocked_characters array (which is never updated).
	if SaveManager.get_meta_data("selected_character", null) != null and state == State.BOOT:
		var saved: String = str(SaveManager.get_meta_data("selected_character"))
		var wins: int = int(SaveManager.get_meta_data("victories", 0))
		var need: int = CharacterData.unlock_requirement(saved)
		var bought := StoreManager != null and StoreManager.purchased_characters().has(saved)
		if (CharacterData.UNLOCK_WINS.has(saved) and wins >= need) or bought:
			selected_character_id = saved

func change_state(new_state: int) -> void:
	if new_state == state:
		return
	var old := state
	state = new_state
	EventBus.game_state_changed.emit(new_state, old)
	_sync_pointer(new_state)

func _sync_pointer(s: int) -> void:
	match s:
		State.PLAYING, State.BOSS:
			if not DisplayServer.is_touchscreen_available() and not OS.has_feature("mobile"):
				InputManager.capture_pointer()
		_:
			# Menus, pause, level-up, game over — always free the browser cursor
			InputManager.release_pointer()

func start_game() -> void:
	change_state(State.GAME_START)
	get_tree().paused = false
	InputManager.release_pointer()
	# Streamed load: the run scene parses on a worker thread behind a
	# progress overlay instead of freezing the frame loop (~3.9 s cold).
	SceneLoader.goto_scene(MAIN_SCENE)

func goto_menu() -> void:
	change_state(State.MAIN_MENU)
	get_tree().paused = false
	InputManager.release_pointer()
	SceneLoader.goto_scene(MENU_SCENE)

func pause_game() -> void:
	if state == State.PLAYING or state == State.BOSS:
		get_tree().paused = true
		change_state(State.PAUSED)

func resume_game() -> void:
	if state == State.PAUSED:
		get_tree().paused = false
		if RunManager.is_boss_active():
			change_state(State.BOSS)
		else:
			change_state(State.PLAYING)

func open_level_up() -> void:
	if state == State.PLAYING or state == State.BOSS:
		get_tree().paused = true
		change_state(State.LEVEL_UP)

func close_level_up() -> void:
	if state == State.LEVEL_UP:
		get_tree().paused = false
		if RunManager.is_boss_active():
			change_state(State.BOSS)
		else:
			change_state(State.PLAYING)

func game_over(victory: bool) -> void:
	# Multiple simultaneous lethal/win events must not award twice.
	if state == State.GAME_OVER or state == State.RESULTS:
		return
	RunManager.is_running = false
	get_tree().paused = false
	# Deliver the result before the overlay commits rewards on GAME_OVER.
	EventBus.run_ended.emit(victory)
	_record_analytics(victory)
	change_state(State.GAME_OVER)
	InputManager.release_pointer()

## Opt-in local analytics: one line of run data, stored on the device only.
func _record_analytics(victory: bool) -> void:
	if Analytics == null or not Analytics.enabled:
		return
	var player: Node = null
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("get_enemy_manager"):
		player = scene.get("player")
	var level := 0
	var kills := 0
	var weapons: Array = []
	if player != null and is_instance_valid(player):
		# XP component owns the level; StatBlock has no "level" stat.
		var xp: Node = player.get("experience")
		if xp != null and is_instance_valid(xp):
			level = int(xp.get("level"))
		var wc: Node = player.get("weapon_controller")
		if wc != null and is_instance_valid(wc):
			for w in wc.get("weapons"):
				var d: WeaponData = w.get("data")
				if d != null:
					weapons.append(d.id)
	if RunManager != null:
		# RunManager tracks kills as `kills` (there is no total_kills property).
		kills = int(RunManager.get("kills"))
	Analytics.record_run(victory, RunManager.elapsed_time if RunManager != null else 0.0, level, kills, weapons)

func _on_game_state_changed(_new_state: int, _old: int) -> void:
	pass

## Android hardware/gesture back button.
## - Any visible overlay tag (settings during a pause, the tutorial, an exit
##   prompt) consumes the press first, because the state machine alone would
##   resume gameplay underneath a panel that is still on screen.
## - In a run (PLAYING/BOSS): pause the game.
## - In pause / level-up: return to the previous state.
## - In the main menu: let the menu close its topmost panel; if nothing is
##   open, ask for exit confirmation.
## Returns true when the event was consumed.
func handle_back_request() -> bool:
	if _forward_back_to_ui():
		return true
	match state:
		State.PLAYING, State.BOSS:
			pause_game()
			return true
		State.PAUSED:
			resume_game()
			return true
		State.LEVEL_UP:
			close_level_up()
			return true
		State.GAME_OVER, State.RESULTS:
			goto_menu()
			return true
		State.MAIN_MENU:
			# Let the menu close an open panel (character select, codex, …)
			# before we offer to quit the app.
			var scene := get_tree().current_scene
			if scene != null and scene.has_method("handle_back_request"):
				if bool(scene.call("handle_back_request")):
					return true
			EventBus.exit_confirm_requested.emit()
			return true
		_:
			return false

## Give the topmost visible overlay in the "back_handler" group a chance to
## consume the press. Nodes register themselves when they behave like a modal
## sheet (settings, tutorial, confirmation prompt) so the hardware back button
## can never close something the player cannot see.
func _forward_back_to_ui() -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	var handlers: Array = tree.get_nodes_in_group("back_handler")
	# Later siblings sit on top of earlier ones; walk the list backwards.
	for i in range(handlers.size() - 1, -1, -1):
		var node = handlers[i]
		if node == null or not is_instance_valid(node):
			continue
		if not node.has_method("handle_back_request"):
			continue
		if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():
			continue
		if bool(node.call("handle_back_request")):
			return true
	return false
