extends SceneTree
## Stress/leak gate: repeated 80-enemy spawn/clear cycles must not grow the
## pool without bound, and every enemy must be gone after the final clear.
## Also asserts the spatial hash agrees with a linear scan under load.

const CYCLES := 5
const PER_CYCLE := 80

var failures := 0

func _initialize() -> void:
	var main_ps: PackedScene = load("res://scenes/main/Main.tscn")
	var main := main_ps.instantiate()
	root.add_child(main)
	for i in range(4):
		await process_frame
		await physics_frame

	var player: CharacterBody3D = main.get_node("World/Player")
	var em: Node = main.get_node("EnemyManager")
	var pool: Node = root.get_node("PoolManager")
	var game_manager = root.get_node("GameManager")
	game_manager.state = game_manager.State.PLAYING
	main.get_node("WaveManager").stop()
	em.clear_all()
	player.weapon_controller.weapons.clear()
	player.experience.xp_to_next = 999999.0
	var drone: EnemyData = load("res://data/enemies/basic_drone.tres")
	var origin := player.global_position

	var created_after_first := 0
	for cycle in range(CYCLES):
		for i in range(PER_CYCLE):
			var ang := TAU * i / float(PER_CYCLE)
			var r := 5.0 + float(i % 7)
			em.queue_spawn(drone, origin + Vector3(cos(ang) * r, 0, sin(ang) * r), player, 1.0, 1.0, 1.0)
		# Let the spawn budget drain the queue over a few frames.
		for i in range(12):
			await process_frame
			await physics_frame
		var stats: Dictionary = pool.get_pool_stats(em.ENEMY_SCENE)
		if cycle == 0:
			created_after_first = int(stats.get("created", 0))
			_check(em.enemy_count() >= PER_CYCLE / 2, "cycle 0 spawned a large pack (%d)" % em.enemy_count())
			# Spatial hash must agree with a linear scan under load.
			var near: Array = em.get_enemies_in_radius(origin, 10.0)
			var linear := 0
			for e in em.active_enemies:
				if is_instance_valid(e) and e.global_position.distance_squared_to(origin) <= 100.0:
					linear += 1
			_check(near.size() == linear, "spatial hash matches linear under load (%d vs %d)" % [near.size(), linear])
		em.clear_all()
		pool.clear_all()
		for i in range(4):
			await process_frame
		_check(em.enemy_count() == 0, "cycle %d cleared all enemies" % cycle)

	# Re-prewarm and confirm the pool does not keep growing forever:
	# after clear_all() the next cycle rebuilds only up to demand, not CYCLES×.
	for i in range(PER_CYCLE):
		em.queue_spawn(drone, origin + Vector3(3, 0, i % 5), player, 1.0, 1.0, 1.0)
	for i in range(12):
		await process_frame
		await physics_frame
	var created_final := int(pool.get_pool_stats(em.ENEMY_SCENE).get("created", 0))
	_check(created_final <= created_after_first + 8,
		"pool does not grow across cycles (first=%d final=%d)" % [created_after_first, created_final])
	em.clear_all()
	pool.clear_all()

	# Teardown: free the whole run and give audio playbacks time to finish so
	# the AudioServer drops the last references before exit. Without this the
	# death/spawn sounds still bound to the mixer leak 2 ObjectDB instances.
	main.queue_free()
	for i in range(10):
		await process_frame
		await physics_frame

	if failures == 0:
		print("STRESS_PASS")
	else:
		print("STRESS_FAIL failures=", failures)
	quit(0 if failures == 0 else 1)

func _check(cond: bool, label: String) -> void:
	if cond:
		print("OK: ", label)
	else:
		push_error("FAIL: " + label)
		failures += 1
