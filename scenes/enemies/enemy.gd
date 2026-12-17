extends CharacterBody3D
## Horde enemy: chase steering, contact damage, death → XP drop.
## Spawned/recycled through PoolManager. Driven by EnemyData resource.

signal died(enemy: Node)

const EnemyVisuals := preload("res://scenes/enemies/enemy_visuals.gd")
const HitStop := preload("res://scripts/combat/hit_stop.gd")

const GRAVITY := 25.0

var data: EnemyData
var health: Node
var status: Node
var elite: Node = null
var hp_scale: float = 1.0
var dmg_scale: float = 1.0
var spd_scale: float = 1.0
var base_spd_scale: float = 1.0
var xp_mult: float = 1.0
var gold_mult: float = 1.0
var dmg_mult: float = 1.0

var _player: Node3D
var _attack_timer: float = 0.0
var _wobble_seed: float = 0.0
var _alive: bool = false
var _mesh: Node3D
var _flash_materials: Array = []
var _ranged_timer: float = 2.0
var _heal_timer: float = 2.0
var _phase_timer: float = 0.0
var _split_done: bool = false
var _active_tweens: Array = []
var _last_phasing: bool = false
var _elite_ring: MeshInstance3D = null
var _spawn_target_scale: Vector3 = Vector3.ONE
## V30A: a single reused flash tween + a 55 ms gate. Dense horde combat used
## to allocate one Tween per material per hit and keep every one of them in
## _active_tweens forever.
const HIT_FLASH_INTERVAL_MS := 55
var _last_hit_flash_ms: int = -1000
var _flash_tween: Tween = null

func _ready() -> void:
	add_to_group("enemies")
	health = $HealthComponent
	health.died.connect(_on_died)
	health.damaged.connect(_on_damaged)
	status = $StatusComponent
	status.setup(self)
	_mesh = $Visual

func _on_damaged(event: DamageEvent) -> void:
	# Apply status from the damage pipeline
	if event.status_effect != "":
		status.apply(event.status_effect, event.status_duration)
	_hit_flash()
	# R3: micro hit-stop on elite/boss crits only (rate-limited, shared helper)
	if event.is_crit and elite != null:
		HitStop.punch(get_tree(), 0.04, 0.7)

func _hit_flash() -> void:
	# Flash all archetype part materials white briefly. Rate-limited because
	# multi-hit weapons + burn DoT could otherwise spawn hundreds of tweens/sec.
	var now := Time.get_ticks_msec()
	if now - _last_hit_flash_ms < HIT_FLASH_INTERVAL_MS:
		return
	_last_hit_flash_ms = now
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = null
	var was_phasing := _is_phasing()
	var tween := create_tween()
	_flash_tween = tween
	var first := true
	for mi in _flash_materials:
		if is_instance_valid(mi):
			mi.albedo_color = Color(3, 3, 3)
			var restore: Color = mi.get_meta("base_color")
			if was_phasing:
				restore.a = 0.35
			if first:
				tween.tween_property(mi, "albedo_color", restore, 0.12)
				first = false
			else:
				tween.parallel().tween_property(mi, "albedo_color", restore, 0.12)

func setup(p_data: EnemyData, p_player: Node3D, p_hp_scale: float, p_dmg_scale: float, p_spd_scale: float) -> void:
	data = p_data
	_player = p_player
	hp_scale = p_hp_scale
	dmg_scale = p_dmg_scale
	spd_scale = p_spd_scale
	base_spd_scale = p_spd_scale
	xp_mult = 1.0
	gold_mult = 1.0
	dmg_mult = 1.0
	_wobble_seed = randf() * TAU

	# Reset pooled state from a previous life
	_kill_tweens()
	_clear_elite_ring()
	elite = null
	var elite_comp := get_node_or_null("EliteComponent")
	if elite_comp != null and elite_comp.has_method("disable"):
		elite_comp.disable()
	health.damage_interceptor = Callable()
	status.clear_all()

	health.set_scaled(data.max_hp, data.armor, hp_scale)
	# Build the archetype-specific model (rebuilds only if archetype changed)
	EnemyVisuals.build(_mesh, data.id)
	_collect_flash_materials()
	var s: float = (1.15 if hp_scale >= 3.0 else 1.0)
	# V11A: fade/scale in — softens spawn pop-in
	var target_scale := Vector3(s, s, s)
	_spawn_target_scale = target_scale
	_mesh.scale = target_scale * 0.25
	var tween := _track_tween(create_tween())
	tween.tween_property(_mesh, "scale", target_scale, 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	_attack_timer = randf_range(0.0, data.attack_cooldown)
	_ranged_timer = randf_range(0.5, minf(2.0, data.ranged_cooldown) if data.ranged_attack else 2.5)
	_heal_timer = data.heal_cooldown
	_phase_timer = data.phase_interval
	_split_done = false
	_alive = true
	_last_phasing = false

## Cache the part materials for hit flashes; elites get a gold tint.
func _collect_flash_materials() -> void:
	_flash_materials.clear()
	EnemyVisuals.collect_flash_materials(_mesh, _flash_materials)
	if elite != null:
		for mat in _flash_materials:
			if is_instance_valid(mat):
				mat.albedo_color = Color(1.0, 0.8, 0.2)
				mat.set_meta("base_color", Color(1.0, 0.8, 0.2))

## Promote this enemy to an elite with the given abilities.
func make_elite(p_abilities: Array) -> void:
	if elite != null:
		return
	_clear_elite_ring()
	health.set_scaled(data.max_hp, data.armor, hp_scale * 3.0)
	dmg_mult = 2.0
	xp_mult = 10.0
	gold_mult = 5.0
	# Elites end 1.3x larger. The spawn-in tween from setup() would otherwise
	# overwrite any scale we set here, so retarget a fresh tween to the
	# elite-scaled final size.
	_kill_tweens()
	_mesh.scale = _spawn_target_scale * 0.25
	var elite_tween := _track_tween(create_tween())
	elite_tween.tween_property(_mesh, "scale", _spawn_target_scale * 1.3, 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# Golden tint for elite identity
	for mi in _flash_materials:
		if is_instance_valid(mi):
			mi.albedo_color = Color(1.0, 0.8, 0.2)
			mi.set_meta("base_color", Color(1.0, 0.8, 0.2))
	# V15A: glowing ground ring so elites read instantly in hordes
	var ring := MeshInstance3D.new()
	ring.name = "EliteRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.05
	ring.mesh = torus
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 0.8, 0.2, 0.85)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(1.0, 0.75, 0.15, 1)
	ring_mat.emission_energy_multiplier = 1.6
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = ring_mat
	ring.position = Vector3(0, 0.06, 0)
	ring.scale = Vector3(1.25, 1.0, 1.25)
	add_child(ring)
	_elite_ring = ring
	elite = $EliteComponent
	var em: Node = get_tree().get_first_node_in_group("enemy_manager") if get_tree() != null else null
	if em == null:
		var scene := get_tree().current_scene if get_tree() != null else null
		if scene != null and scene.has_method("get_enemy_manager"):
			em = scene.get_enemy_manager()
	elite.setup(self, _player, em, p_abilities)
	if EventBus != null:
		EventBus.upgrade_applied.emit("ELITE approaches!")

func _physics_process(delta: float) -> void:
	if not _alive or _player == null or not is_instance_valid(_player):
		return
	var _start := 0
	if PerformanceManager != null and PerformanceManager.telemetry_enabled:
		_start = Time.get_ticks_usec()

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	var to_player := _player.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()

	# Horde LOD: under stress/low quality, far enemies skip full physics ticks
	var throttle := PerformanceManager != null and PerformanceManager.should_throttle_enemy_ai() and dist > 22.0
	if throttle:
		var stagger := int(absf(_wobble_seed) * 97.0) % 3
		# V20A: on skip frames do nothing at all — the previous position
		# persists, so the enemy visually drifts at 1/3 rate without the
		# per-frame transform math.
		if Engine.get_physics_frames() % 3 != stagger:
			return
		# V32A: never integrate gravity here. move_and_slide() does not run on
		# throttled frames, so is_on_floor() stays false, GRAVITY keeps piling
		# into velocity.y and the old `global_position += velocity * delta`
		# added that runaway Y — the whole far horde sank through the floor
		# (invisible enemies at LOW/MEDIUM, where throttling is on). Drift flat.
		velocity.y = 0.0
		if dist > 0.01:
			var face_dir := to_player / dist
			rotation.y = lerp_angle(rotation.y, atan2(face_dir.x, face_dir.z), 4.0 * delta)
			if data.movement_type != "stationary":
				velocity.x = face_dir.x * 2.0
				velocity.z = face_dir.z * 2.0
				global_position.x += velocity.x * delta
				global_position.z += velocity.z * delta
			else:
				velocity.x = 0.0
				velocity.z = 0.0
		if dist < 32.0 and _start > 0:
			PerformanceManager.report_system_time("enemy_ai", Time.get_ticks_usec() - _start)
		return

	if dist > 0.01:
		var dir := to_player / dist
		match data.movement_type:
			"wobble":
				# Horizontal perpendicular of dir — same as UP.cross(dir) for a
				# unit horizontal vector, without the cross + normalize churn.
				var wobble := Vector3(dir.z, 0.0, -dir.x)
				dir = (dir + wobble * sin(Time.get_ticks_msec() / 1000.0 * 8.0 + _wobble_seed) * 0.4).normalized()
			"sine":
				var sway := Vector3(dir.z, 0.0, -dir.x)
				dir = (dir + sway * sin(Time.get_ticks_msec() / 1000.0 * 3.0 + _wobble_seed) * 0.3).normalized()
			"stationary":
				dir = Vector3.ZERO
			"kite":
				if dist < 10.0:
					dir = -dir
				elif dist > 16.0:
					pass
				else:
					var strafe := Vector3(dir.z, 0.0, -dir.x)
					dir = strafe * (1.0 if _wobble_seed > PI else -1.0)

		var speed: float = minf(data.move_speed * spd_scale * status.get_speed_factor(), 5.5)
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		move_and_slide()
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 8.0 * delta)

	_attack_timer -= delta
	# Contact damage ONLY on real touch: player capsule 0.45 m + enemy body 0.55 m = 1.0 m touch distance
	# plus margin (scales with archetype size, elites are bulkier).
	var contact_r := 1.15 + 0.45 * maxf(data.scale - 1.0, 0.0) + (0.5 if elite != null else 0.0)
	if _attack_timer <= 0.0 and dist <= contact_r:
		_attack_timer = data.attack_cooldown
		if _player.has_method("take_contact_damage"):
			_player.take_contact_damage(data.damage * dmg_scale * dmg_mult, global_position)
			if elite != null:
				elite.on_hit_player()

	if data.ranged_attack:
		_ranged_timer -= delta
		if _ranged_timer <= 0.0 and dist < 18.0:
			_ranged_timer = data.ranged_cooldown
			_fire_volley()

	if data.heal_radius > 0.0:
		_heal_timer -= delta
		if _heal_timer <= 0.0:
			_heal_timer = data.heal_cooldown
			_heal_allies()

	if data.phase_interval > 0.0:
		_phase_timer -= delta
		if _phase_timer <= -data.phase_duration:
			_phase_timer = data.phase_interval
		var phasing := _is_phasing()
		if phasing != _last_phasing:
			_last_phasing = phasing
			_set_phasing_alpha(phasing)
	if dist < 32.0 and _start > 0:
		PerformanceManager.report_system_time("enemy_ai", Time.get_ticks_usec() - _start)
	# V20A: procedural micro-motion is the last per-enemy CPU cost in dense
	# hordes — near enemies animate every frame, mid-range every 3rd physics
	# frame (staggered by wobble seed so the crowd never pulses in sync), and
	# far enemies skip it entirely (they are sub-pixel at default zoom).
	if dist < 28.0:
		var t := Time.get_ticks_msec() / 1000.0
		var speed := Vector2(velocity.x, velocity.z).length()
		if dist < 14.0 or Engine.get_physics_frames() % 3 == int(absf(_wobble_seed) * 97.0) % 3:
			EnemyVisuals.animate(_mesh, data.id, t, _wobble_seed, speed)
	_animate_elite_ring()

## Ghost phasing: periodically untargetable.
## V21A: cache the phase state — avoids re-parsing `data.phase_interval`
## every physics frame across ~N enemies.
var _cached_phase_interval: float = 0.0
var _cached_phase_timer: float = 0.0
var _cached_phase_duration: float = 0.0
var _cached_is_phasing: bool = false

func _ensure_phasing_cache() -> void:
	if _cached_phase_interval != data.phase_interval:
		_cached_phase_interval = data.phase_interval
		_cached_phase_duration = data.phase_duration
		_cached_is_phasing = false

## Ghost phasing: periodically untargetable.
## V21A: O(1) cached check instead of recomputing each frame.
func _is_phasing() -> bool:
	_ensure_phasing_cache()
	return _cached_phase_interval > 0.0 and _phase_timer <= 0.0

## Visual shimmer: dial part material alphas while phasing.
func _set_phasing_alpha(phasing: bool) -> void:
	var target_a := 0.35 if phasing else 1.0
	for mi in _flash_materials:
		if is_instance_valid(mi):
			var c: Color = mi.get_meta("base_color")
			c.a = target_a
			mi.albedo_color = c

func _fire_volley() -> void:
	var proj := PoolManager.acquire("res://scenes/weapons/BossProjectile.tscn")
	PoolManager.tag(proj, "res://scenes/weapons/BossProjectile.tscn")
	# Attach under the Projectiles container when available for tidy stats
	var container: Node = get_parent()
	var proj_container: Node3D = get_tree().get_first_node_in_group("projectile_container")
	if proj_container != null:
		proj_container.add_child(proj)
	else:
		container.add_child(proj)
	var dir := (_player.global_position - global_position).normalized()
	proj.setup(global_position + Vector3(0, 1.0, 0), dir, data.ranged_damage * dmg_scale, _player)

func _heal_allies() -> void:
	var em: Node = get_tree().get_first_node_in_group("enemy_manager")
	if em == null:
		return
	var heal_r2 := data.heal_radius * data.heal_radius
	for ally in em.active_enemies:
		if not is_instance_valid(ally) or ally == self:
			continue
		if ally.is_in_group("boss"):
			continue
		if ally.get("health") == null or not ally.health.is_alive():
			continue
		if ally.global_position.distance_squared_to(global_position) <= heal_r2:
			ally.health.heal(ally.health.max_hp * data.heal_pct)

func get_health_ratio() -> float:
	return health.get_ratio()

func is_enemy_alive() -> bool:
	return _alive and health.is_alive()

func _on_died() -> void:
	if not _alive:
		return
	_alive = false
	if elite != null:
		elite.on_death()
		# R3: gold burst so elite deaths read in the horde
		var burst := PoolManager.acquire("res://scenes/vfx/KillBurst.tscn")
		if burst != null:
			PoolManager.tag(burst, "res://scenes/vfx/KillBurst.tscn")
			var burst_host: Node = get_tree().current_scene
			if burst_host == null:
				burst_host = get_parent()
			if burst_host != null:
				burst_host.add_child(burst)
				burst.trigger(global_position, Color(1.0, 0.85, 0.25))
			else:
				PoolManager.release(burst)
	# Splitter behavior: leave copies behind (pooled, once per life)
	if data != null and data.splits_into != "" and not _split_done:
		_split_done = true
		var child_data: EnemyData = load("res://data/enemies/%s.tres" % data.splits_into)
		if child_data != null:
			for i in range(data.split_count):
				var offset := Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
				var em: Node = get_tree().get_first_node_in_group("enemy_manager")
				if em != null:
					em.queue_spawn(child_data, global_position + offset, _player, hp_scale * 0.5, dmg_scale, spd_scale)
	EventBus.enemy_died.emit(self, global_position)
	died.emit(self)
	# Death shrink effect happens while the pooled node leaves the tree
	if _mesh != null:
		var tween := _track_tween(create_tween())
		tween.tween_property(_mesh, "scale", Vector3(0.01, 0.01, 0.01), 0.18)
		tween.tween_callback(func():
			if is_instance_valid(_mesh):
				_mesh.scale = Vector3.ONE)

## Called by the pool manager flow (or spawner) when recycled.
func despawn() -> void:
	_alive = false
	velocity = Vector3.ZERO
	_kill_tweens()
	_clear_elite_ring()
	var elite_comp := get_node_or_null("EliteComponent")
	if elite_comp != null and elite_comp.has_method("disable"):
		elite_comp.disable()
	elite = null

func _track_tween(tween: Tween) -> Tween:
	if tween != null:
		_active_tweens.append(tween)
	return tween

func _kill_tweens() -> void:
	for t in _active_tweens:
		if t != null and t.is_valid():
			t.kill()
	_active_tweens.clear()
	if _flash_tween != null:
		if _flash_tween.is_valid():
			_flash_tween.kill()
		_flash_tween = null
	_last_hit_flash_ms = -1000

func _animate_elite_ring() -> void:
	if _elite_ring == null or not is_instance_valid(_elite_ring):
		return
	# Slow pulse so the ring stays readable without strobing in dense hordes
	var t := Time.get_ticks_msec() / 1000.0
	var pulse := 1.0 + 0.08 * sin(t * 2.4 + _wobble_seed)
	_elite_ring.scale = Vector3(1.25 * pulse, 1.0, 1.25 * pulse)
	var mat := _elite_ring.material_override as StandardMaterial3D
	if mat != null:
		mat.emission_energy_multiplier = 1.4 + 0.5 * (0.5 + 0.5 * sin(t * 2.4 + _wobble_seed))

func _clear_elite_ring() -> void:
	_elite_ring = null
	var ring := get_node_or_null("EliteRing")
	if ring != null:
		ring.queue_free()
