extends SceneTree
const Teardown = preload("res://tests/_teardown.gd")
## V32A device-test regressions (reported from a real Android phone run):
##  1. stand-still dash (touch Dash button) went BACKWARD — the HUD fallback
##     direction was (-sin(yaw), -cos(yaw)) while the hero heading is
##     (+sin(yaw), +cos(yaw));
##  2. no enemies visible at LOW quality — the far-enemy LOD throttle skipped
##     move_and_slide(), so is_on_floor() never became true, gravity piled up
##     in velocity.y and `global_position += velocity * delta` sank the whole
##     far horde through the floor;
##  3. phone reported 110-120 fps on a 60 Hz setting — no frame cap on touch;
##  4. Ultra on the phone ran ~30 fps and heated up — mobile ULTRA budget
##     (no dynamic lights on touch, far LOD always on, MSAA off, shadows only
##     at ULTRA, clamped enemy cap, render scale below native).

var failures := 0

func _initialize() -> void:
	var main_ps: PackedScene = load("res://scenes/main/Main.tscn")
	var main := main_ps.instantiate()
	root.add_child(main)
	for i in range(4):
		await process_frame
		await physics_frame

	var perf: Node = root.get_node("PerformanceManager")
	var player: CharacterBody3D = main.get_node("World/Player")
	var em: Node = main.get_node("EnemyManager")
	var hud: Control = main.get_node("HUD/Hud")
	var game_manager := root.get_node("GameManager")
	game_manager.state = game_manager.State.PLAYING
	main.get_node("WaveManager").stop()
	em.clear_all()
	player.weapon_controller.weapons.clear()

	# ---------- 1. stand-still dash goes forward ----------
	var dash: Node = player.dash
	if hud._player == null:
		hud._player = player
	dash.dash_time_left = 0.0
	dash.cooldown_left = 0.0
	player._face_yaw = 0.0
	player.rotation.y = 0.0
	hud._on_dash_pressed()
	_check(dash.is_dashing(), "HUD dash starts while idle")
	_check(dash.dash_dir.dot(Vector3(0, 0, 1)) > 0.99, "idle dash goes forward along the heading (dir=%s)" % str(dash.dash_dir))
	dash.dash_time_left = 0.0
	dash.cooldown_left = 0.0
	player._face_yaw = PI * 0.5
	player.rotation.y = PI * 0.5
	hud._on_dash_pressed()
	_check(dash.dash_dir.dot(Vector3(1, 0, 0)) > 0.99, "idle dash follows a rotated heading (dir=%s)" % str(dash.dash_dir))
	dash.dash_time_left = 0.0
	dash.cooldown_left = 0.0
	dash.dash_dir = Vector3.ZERO

	# ---------- 2. mobile frame cap + lighter touch ULTRA budget ----------
	_check(int(perf.MOBILE_MAX_FPS) == 60, "mobile frame cap constant is 60")
	var old_max: int = Engine.max_fps
	var old_touch: bool = perf._touch
	var old_q: int = perf.quality
	perf._touch = true
	perf._apply_frame_cap()
	_check(Engine.max_fps == 60, "touch applies the 60 fps cap (max_fps=%d)" % Engine.max_fps)
	perf.set_quality(perf.Quality.ULTRA, false)
	_check(perf.should_throttle_enemy_ai(), "touch ULTRA keeps the far-enemy LOD")
	_check(not perf.prefer_dynamic_lights(), "touch ULTRA uses no dynamic lights")
	_check(perf.enemy_cap() <= int(perf.TOUCH_ULTRA_ENEMY_CAP_MAX), "touch ULTRA enemy cap clamped (%d)" % perf.enemy_cap())
	_check(perf.enemy_cap() >= 90, "touch ULTRA enemy cap stays generous (%d)" % perf.enemy_cap())
	_check(perf._render_scale() < 1.0, "touch ULTRA renders below native (%0.2f)" % perf._render_scale())
	perf.set_quality(perf.Quality.HIGH, false)
	var suns: Array = perf._get_suns(true)
	_check(suns.is_empty() or not suns[0].shadow_enabled, "touch HIGH keeps shadows off")
	perf.set_quality(perf.Quality.ULTRA, false)
	_check(suns.is_empty() or suns[0].shadow_enabled, "touch ULTRA keeps shadows")
	Engine.max_fps = old_max
	perf._touch = old_touch
	perf.set_quality(old_q, false)

	# ---------- 3. far-enemy LOD keeps enemies on the floor and closing in ----------
	perf.set_quality(perf.Quality.LOW, false)
	_check(perf.should_throttle_enemy_ai(), "desktop LOW enables the far-enemy LOD")
	var drone: EnemyData = load("res://data/enemies/basic_drone.tres")
	em.queue_spawn(drone, player.global_position + Vector3(26, 0, 0), player, 1.0, 1.0, 1.0)
	for i in range(6):
		await process_frame
		await physics_frame
	_check(em.enemy_count() == 1, "far test enemy spawned (%d)" % em.enemy_count())
	var e: CharacterBody3D = em.active_enemies[0] if em.enemy_count() > 0 else null
	if e != null:
		var d0: float = Vector2(e.global_position.x - player.global_position.x, e.global_position.z - player.global_position.z).length()
		_check(d0 > 22.0, "enemy starts in the throttled band (%.1f m)" % d0)
		for i in range(45):
			await physics_frame
		var d1: float = Vector2(e.global_position.x - player.global_position.x, e.global_position.z - player.global_position.z).length()
		_check(e.global_position.y > -0.2, "throttled enemy stays on the floor (y=%.2f)" % e.global_position.y)
		_check(d1 < d0 - 0.05, "throttled enemy drifts toward the player (%.2f -> %.2f m)" % [d0, d1])

	await Teardown.release(self, main)
	if failures == 0:
		print("V32A_DEVICE_FIXES_PASS")
	else:
		print("V32A_DEVICE_FIXES_FAIL failures=", failures)
	quit(0 if failures == 0 else 1)

func _check(cond: bool, label: String) -> void:
	if cond:
		print("OK: ", label)
	else:
		push_error("FAIL: " + label)
		failures += 1
