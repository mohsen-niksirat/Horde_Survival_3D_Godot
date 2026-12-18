extends Node3D
## Root game orchestrator: owns per-run systems (enemy manager, progression,
## relics, combo, achievements, abilities, pet), global input routing,
## mouse capture, and the debug overlay.

const ENEMY_MANAGER := preload("res://scripts/spawning/enemy_manager.gd")
const WAVE_MANAGER := preload("res://scripts/spawning/wave_manager.gd")
const PROGRESSION := preload("res://scripts/progression/progression_manager.gd")
const RELIC_SYSTEM := preload("res://scripts/items/relic_system.gd")
const COMBO_MANAGER := preload("res://scripts/progression/combo_manager.gd")
const ACHIEVEMENT_SYSTEM := preload("res://scripts/progression/achievement_system.gd")
const STAGE_DIRECTOR := preload("res://scripts/world/stage_director.gd")

@onready var player: CharacterBody3D = $World/Player
@onready var touch_controls: Control = $HUD/TouchControls
@onready var debug_label: Label = $HUD/DebugLabel

var enemy_manager: Node
var wave_manager: Node
var progression: Node
var relic_system: Node
var combo_manager: Node
var ability_controller: Node
var projectile_root: Node3D
var music_director: Node = null
var _debug_enabled: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # Esc/P must reach _unhandled_input while paused
	# Keep the WORLD pausable: children would otherwise inherit ALWAYS and
	# keep running (enemies attacking) while the pause overlay is up.
	$World.process_mode = Node.PROCESS_MODE_PAUSABLE
	$HUD/TutorialOverlay.process_mode = Node.PROCESS_MODE_ALWAYS
	$HUD/PauseOverlay.process_mode = Node.PROCESS_MODE_ALWAYS
	$HUD/LevelUpOverlay.process_mode = Node.PROCESS_MODE_ALWAYS

	RunManager.start_run()
	# Drop stale touch input carried over from a previous run/scene.
	InputManager.clear_touch()
	GameManager.change_state(GameManager.State.PLAYING)
	if PerformanceManager != null:
		PerformanceManager.apply_render_settings()

	enemy_manager = Node.new()
	enemy_manager.set_script(ENEMY_MANAGER)
	enemy_manager.name = "EnemyManager"
	enemy_manager.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(enemy_manager)

	# V9+V13: apply meta upgrades AND selected character stats FIRST
	preload("res://scenes/menu/meta_shop.gd").apply_meta_upgrades(player.stat_block)
	var char_path := "res://data/characters/%s.tres" % GameManager.selected_character_id
	if ResourceLoader.exists(char_path):
		var ch: CharacterData = load(char_path)
		player.stat_block.add_modifier("max_hp", 0.0, ch.max_hp_pct)
		player.stat_block.add_modifier("move_speed", 0.0, ch.move_speed_pct)
		player.stat_block.add_modifier("might", 0.0, ch.might_pct)
		# Character identity: external GLB tint + primitive robe fallback
		var hero: Node3D = player.get_node_or_null("Mesh/HeroModel")
		if hero != null and hero.has_method("set_character_tint"):
			hero.set_character_tint(GameManager.selected_character_id)
		var robe: MeshInstance3D = player.get_node_or_null("Mesh/Root/Robe")
		var hood: MeshInstance3D = player.get_node_or_null("Mesh/Root/Hood")
		if robe != null and robe.visible:
			robe.get_surface_override_material(0).albedo_color = ch.color
		if hood != null and hood.visible:
			hood.get_surface_override_material(0).albedo_color = ch.color.darkened(0.25)
	player.on_stats_changed()
	player.health.setup(player.stat_block.get_stat("max_hp"))

	# Projectile container + weapon binding
	projectile_root = Node3D.new()
	projectile_root.name = "Projectiles"
	projectile_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	projectile_root.add_to_group("projectile_container")
	add_child(projectile_root)
	player.bind_combat(enemy_manager, projectile_root)
	# Audio is baked in the background (menu-time prewarm normally wins the
	# race); calling it here too keeps the first shot of a direct-start run
	# from synthesising PCM mid-combat.
	AudioManager.prewarm_audio()
	_request_rig_preload()

## Kick off threaded GLB loads so the first enemy/hero spawn doesn't pay
## the full parse cost in one hitchy frame.
## V21A: also add the hero GLB variants so character switching never hitches.
## V31A: the loads start two frames in — queuing ten parses in the same frame
## as the arena decor GLBs made the slowest machines slower at load, and the
## requests are non-blocking anyway so the systems below still come up now.
func _request_rig_preload() -> void:
	var rig_paths := [
		"res://assets/models/kaykit/heroes/adventurer_mage.glb",
		"res://assets/models/kaykit/heroes/adventurer_knight.glb",
		"res://assets/models/kaykit/heroes/adventurer_rogue.glb",
		"res://assets/models/kaykit/monsters/skeleton_warrior.glb",
		"res://assets/models/kaykit/env/floor_tile_large.glb",
		"res://assets/models/kaykit/env/wall.glb",
		"res://assets/models/xp_shard.glb",
		# Hero GLB variants for character identity (V16)
		"res://assets/models/heroes/hero_mage.glb",
		"res://assets/models/heroes/hero_paladin.glb",
		"res://assets/models/heroes/hero_rogue.glb",
	]
	# Single-thread Web and dummy headless renderers must not construct
	# GLB subresources on worker threads. Only native graphical runs preload.
	_start_rig_preload(rig_paths)

	# Horde spawning
	wave_manager = Node.new()
	wave_manager.set_script(WAVE_MANAGER)
	wave_manager.name = "WaveManager"
	wave_manager.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(wave_manager)
	wave_manager.setup($World, player, enemy_manager)

	# Progression + level-up UI
	progression = Node.new()
	progression.set_script(PROGRESSION)
	progression.name = "ProgressionManager"
	progression.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(progression)
	progression.setup(player)
	if RunManager.mission != null and str(RunManager.mission.map_id) in ["storm_ruins", "hollow_grove"]:
		var director := Node3D.new()
		director.set_script(STAGE_DIRECTOR)
		director.name = "StageDirector"
		$World.add_child(director)
		director.setup(player, str(RunManager.mission.map_id))
	player.progression = progression
	$HUD/LevelUpOverlay.bind_progression(progression)

	# Combo (drives XP multiplier)
	combo_manager = Node.new()
	combo_manager.set_script(COMBO_MANAGER)
	combo_manager.name = "ComboManager"
	combo_manager.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(combo_manager)
	player.combo = combo_manager

	# Achievements
	var achievements := Node.new()
	achievements.set_script(ACHIEVEMENT_SYSTEM)
	achievements.name = "AchievementSystem"
	achievements.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(achievements)

	# Relics
	relic_system = Node.new()
	relic_system.set_script(RELIC_SYSTEM)
	relic_system.name = "RelicSystem"
	relic_system.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(relic_system)
	relic_system.setup(player, $World, projectile_root)

	# Abilities
	ability_controller = Node.new()
	ability_controller.set_script(preload("res://scripts/abilities/ability_controller.gd"))
	ability_controller.name = "AbilityController"
	ability_controller.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(ability_controller)
	ability_controller.setup(player, enemy_manager, projectile_root)
	player.ability_controller = ability_controller

	# Pet (Dragon Welp) — defer so first frame is faster on weak browsers
	call_deferred("_spawn_pet")

## Queue the rig preloads after the scene has settled. Native only: Web is
## single-threaded and the dummy headless renderer must not build GLB
## subresources on worker threads.
func _start_rig_preload(rig_paths: Array) -> void:
	if OS.has_feature("web") or DisplayServer.get_name() == "headless":
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	for p in rig_paths:
		if ResourceLoader.exists(p):
			ResourceLoader.load_threaded_request(p, "PackedScene", false)

func _spawn_pet() -> void:
	if not is_inside_tree():
		return
	var pet_scene: PackedScene = load("res://scenes/player/Pet.tscn")
	var pet := pet_scene.instantiate()
	pet.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(pet)
	# V33A: the flock is data-driven — the shop's selected bird is what flies.
	var bird_id := StoreManager.selected_companion() if StoreManager != null else ""
	pet.setup(player, enemy_manager, projectile_root, 1, bird_id)

	# UI bindings
	$HUD/Hud.bind_player(player)
	$HUD/Hud.bind_abilities(ability_controller)
	$HUD/ScreenFeedback.bind_player(player)

	# SFX event binding (autoload-style per-run listener)
	var sfx_binder := Node.new()
	sfx_binder.set_script(preload("res://scripts/audio/sfx_binder.gd"))
	sfx_binder.name = "SfxBinder"
	add_child(sfx_binder)
	AudioManager.apply_saved_volumes()

	# Combat juice: 3D damage numbers, kill bursts, level-up ring (V5)
	var juice := Node.new()
	juice.set_script(preload("res://scripts/combat/juice_manager.gd"))
	juice.name = "JuiceManager"
	add_child(juice)
	juice.setup(player)

	# Juice/pet/projectile VFX belong to the pausable world too
	juice.process_mode = Node.PROCESS_MODE_PAUSABLE

	# V8 procedural music — build WAVs after first frame (heavy PCM gen)
	call_deferred("_build_music")

func _build_music() -> void:
	if not is_inside_tree():
		return
	# V31B: the menu pad takes over — stop AudioManager's menu music so the
	# two sources don't overlap while MusicDirector cross-fades in.
	AudioManager.stop_music()
	var music := Node.new()
	music.set_script(preload("res://scripts/audio/music_director.gd"))
	music.name = "MusicDirector"
	add_child(music)
	music.build_music()
	music.set_intensity(0)  # calm
	# Bound method connection: a lambda here would capture the MusicDirector
	# node and keep it (and its connection) alive across scene changes.
	EventBus.game_state_changed.connect(_on_game_state_changed_for_music)
	music_director = music

	# Boss death → back to PLAYING state
	EventBus.boss_died.connect(_on_boss_died)

	if DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		touch_controls.visible = true
	else:
		touch_controls.visible = false
	# Show fullscreen toggle next to zoom (especially useful on mobile)
	var fs_btn: Button = $HUD/Hud.get_node_or_null("Abilities/Fullscreen")
	if fs_btn != null:
		fs_btn.text = "Win" if InputManager.is_fullscreen() else "FS"
	_apply_mouse_mode(GameManager.state)
	# Release/capture the cursor as game states change (menus/level-up need
	# a visible cursor; gameplay locks it for unbounded camera rotation).
	EventBus.game_state_changed.connect(_on_game_state_changed_for_mouse)
	# Perf logger: a natural run end (game over / back to menu) dumps the
	# captured trace even if the player forgot to press F4 again.
	EventBus.game_state_changed.connect(_on_game_state_changed_for_perf)

	debug_label.visible = false

	# First-run tutorial: step-by-step controls before the action starts
	$HUD/TutorialOverlay.show_if_needed()
	# Headless tests: never leave the tree paused by tutorial/UI
	if DisplayServer.get_name() == "headless" or OS.has_feature("headless"):
		get_tree().paused = false

func _on_game_state_changed_for_music(new_state: int, _old: int) -> void:
	if music_director == null or not is_instance_valid(music_director):
		return
	if new_state == GameManager.State.BOSS:
		music_director.set_intensity(2)
	elif new_state == GameManager.State.PLAYING:
		music_director.set_intensity(0 if RunManager.elapsed_time < 300.0 else 1)

func _on_game_state_changed_for_mouse(new_state: int, _old: int) -> void:
	_apply_mouse_mode(new_state)

func _on_game_state_changed_for_perf(new_state: int, _old: int) -> void:
	# Run ended (game over or player backed out to menu): flush the trace.
	if not PerformanceManager.perf_logging:
		return
	if new_state == GameManager.State.GAME_OVER or new_state == GameManager.State.MAIN_MENU:
		PerformanceManager.stop_perf_logging()

func _apply_mouse_mode(state: int) -> void:
	if DisplayServer.is_touchscreen_available():
		return
	match state:
		GameManager.State.PLAYING, GameManager.State.BOSS:
			InputManager.capture_pointer()
		_:
			InputManager.release_pointer()

func get_enemy_manager() -> Node:
	return enemy_manager

func _on_boss_died() -> void:
	RunManager.set_boss_active(false)
	if GameManager.state == GameManager.State.BOSS:
		GameManager.change_state(GameManager.State.PLAYING)

func _unhandled_input(event: InputEvent) -> void:
	if InputManager.is_pause_just_pressed():
		_toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F3:
			_debug_enabled = not _debug_enabled
			debug_label.visible = _debug_enabled
			PerformanceManager.set_telemetry_enabled(_debug_enabled)
			get_viewport().set_input_as_handled()
			return
		# F4: session perf logger for the release-readiness QA pass.
		if event.physical_keycode == KEY_F4:
			PerformanceManager.toggle_perf_logging()
			get_viewport().set_input_as_handled()
			return
	# Pointer-lock camera look: a click into the game view (unconsumed by UI,
	# so it reaches _unhandled_input) while playing captures the cursor —
	# plain mouse motion then orbits the camera. Esc / pause / menus release.
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
			if (GameManager.state == GameManager.State.PLAYING or GameManager.state == GameManager.State.BOSS) \
					and not InputManager.is_pointer_captured():
				InputManager.capture_pointer()

func _toggle_pause() -> void:
	if GameManager.state == GameManager.State.PLAYING or GameManager.state == GameManager.State.BOSS:
		GameManager.pause_game()
	elif GameManager.state == GameManager.State.PAUSED:
		GameManager.resume_game()

func _process(_delta: float) -> void:
	# Self-heal: if we are not in gameplay, Pointer Lock must never stick
	# (browser shows "press Esc for mouse" at the top of the window).
	if GameManager.state != GameManager.State.PLAYING and GameManager.state != GameManager.State.BOSS:
		if InputManager.is_pointer_captured():
			InputManager.release_pointer()
	if _debug_enabled:
		debug_label.text = PerformanceManager.get_debug_info()
		debug_label.size.y = 0

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, \
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_GO_BACK_REQUEST:
			InputManager.release_pointer()
		NOTIFICATION_EXIT_TREE, NOTIFICATION_PREDELETE:
			InputManager.release_pointer()
		NOTIFICATION_VISIBILITY_CHANGED:
			# Main is a Node3D — only release when the run scene goes away
			if not is_inside_tree():
				InputManager.release_pointer()

