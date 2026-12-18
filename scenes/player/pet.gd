extends Node3D
## Bird companion (V33A rewrite of the old "sphere pet").
##
## One scene, five birds: the behaviour (leash, roam, assist) is shared, while
## the *feel* comes from CompanionCatalog — shot pattern, damage, cooldown,
## projectile speed, hover height and the 3D model. The visual falls back to a
## procedurally built bird (body + head + beak + two flapping wings) whenever a
## GLB is missing, so the companion never disappears from a build.
##
## Modes are chosen automatically from distance + nearby threats:
##   ASSIST — a live enemy is inside `attack_range` and within the leash
##   ROAM   — no threat: drift around an anchor point inside the leash
##   FOLLOW — the player left the leash: close the gap, ignore enemies

enum Mode { FOLLOW, ROAM, ASSIST }

const RETURN_SPEED := 16.0
const ARRIVE_SLACK := 0.35
const PROJECTILE_SCENE := "res://scenes/weapons/MagicMissileProjectile.tscn"
const FLAP_SPEED := 9.0
const SCATTER_SPREAD_DEG := 13.0

## How far from the player the companion may wander before it is pulled back.
@export var leash_radius: float = 9.0
## Enemies beyond this distance are not worth flying to.
@export var attack_range: float = 14.0
## 0.0 = stays at the player's shoulder, 1.0 = uses the whole leash.
@export_range(0.0, 1.0) var independence: float = 0.6

var level: int = 1
var mode: int = Mode.ROAM
## Companion identity + tuned numbers (see CompanionCatalog).
var companion_id: String = CompanionCatalog.STARTER
var data: Dictionary = {}
var damage: float = 8.0
var cooldown: float = 2.0
var projectile_speed: float = 16.0
var projectiles: int = 1
var pierce: int = 0
var homing: bool = true
var status_effect: String = ""
var status_time: float = 0.0
var flight_height: float = 1.5
var move_speed: float = 13.0
var roam_speed: float = 7.0
var tint: Color = Color(1.0, 0.44, 0.26)

var _player: Node3D
var _enemy_manager: Node
var _projectile_root: Node3D
var _target: Node3D = null
var _fire_timer: float = 1.5
var _repath_timer: float = 0.0
var _goal: Vector3 = Vector3.ZERO
var _has_goal: bool = false
var _flap_time: float = 0.0
var _visual: Node3D
var _wing_l: MeshInstance3D
var _wing_r: MeshInstance3D
var _rig: Node3D
var _rig_ap: AnimationPlayer
var _rig_base_rot := Vector3.ZERO
var _visual_built := false

func _ready() -> void:
	_apply_companion(companion_id)
	# The scene ships an empty "Visual" holder; reuse it when present.
	_visual = get_node_or_null("Visual")
	_update_glow()
	# Build after the first deferred frame so a run that calls setup() right
	# after adding the pet does not parse a GLB twice (setup may switch birds).
	call_deferred("_build_visual_if_needed")

func _update_glow() -> void:
	# The halo is decorative: keep it off wherever dynamic lights are off
	# (mobile GLES3 hit that budget hard).
	var glow := get_node_or_null("Glow") as Light3D
	if glow == null:
		return
	glow.visible = PerformanceManager.prefer_dynamic_lights() if PerformanceManager != null else true
	if glow.visible:
		glow.light_color = tint.lightened(0.25)

func _build_visual_if_needed() -> void:
	if _visual_built:
		return
	_build_visual()

## Bind the run systems, then switch to a specific bird.
func setup(p_player: Node3D, p_enemy_manager: Node, p_projectile_root: Node3D, p_level: int = 1, p_companion_id: String = "") -> void:
	_player = p_player
	_enemy_manager = p_enemy_manager
	_projectile_root = p_projectile_root
	level = p_level
	var want := p_companion_id
	if want == "" and StoreManager != null:
		want = StoreManager.selected_companion()
	if want != "" and CompanionCatalog.has_bird(want) and want != companion_id:
		companion_id = want
		_apply_companion(companion_id)
		_update_glow()
		# Rebuild only if the visual already exists; otherwise the deferred
	# build picks up the new bird data.
		if _visual != null and is_instance_valid(_visual):
			_rebuild_visual()
	elif data.is_empty():
		_apply_companion(companion_id)

## Free the current visual and build the one for `data` from scratch.
func _rebuild_visual() -> void:
	if _visual != null and is_instance_valid(_visual):
		_visual.queue_free()
	_visual = null
	_wing_l = null
	_wing_r = null
	_rig = null
	_rig_ap = null
	_visual_built = false
	_build_visual()

## Copy the catalog numbers into the live fields, with level scaling applied.
func _apply_companion(bird_id: String) -> void:
	var b := CompanionCatalog.get_bird(bird_id)
	if b.is_empty():
		b = CompanionCatalog.get_bird(CompanionCatalog.STARTER)
	companion_id = str(b["id"])
	data = b
	var lvl_mult := 1.0 + 0.35 * float(level - 1)
	damage = float(b["damage"]) * lvl_mult
	cooldown = float(b["cooldown"]) / (1.0 + 0.08 * float(level - 1))
	projectile_speed = float(b["speed"])
	projectiles = int(b["count"])
	pierce = int(b["pierce"])
	homing = bool(b["homing"])
	status_effect = str(b["status"])
	status_time = float(b["status_time"])
	flight_height = float(b["height"])
	move_speed = float(b["move_speed"])
	roam_speed = float(b["roam_speed"])
	tint = b.get("tint", tint)
	leash_radius = float(b["leash"])
	attack_range = float(b["range"])

## Swap birds at runtime (used by the shop's "use" action without a reload).
func set_companion(bird_id: String) -> void:
	if not CompanionCatalog.has_bird(bird_id):
		return
	_apply_companion(bird_id)
	_update_glow()
	_rebuild_visual()

func shot_type() -> String:
	return str(data.get("shot", "rapid"))

# ------------------------------------------------------------------- visuals

func _build_visual() -> void:
	if _visual == null or not is_instance_valid(_visual):
		_visual = Node3D.new()
		_visual.name = "Visual"
		add_child(_visual)
	var size := float(data.get("size", 0.5))
	var model_path := str(data.get("model", ""))
	if model_path != "" and ResourceLoader.exists(model_path):
		_rig = _attach_bird_model(model_path, size)
		if _rig != null:
			# Yaw + pitch from the catalog: the standing models (crow, hawk) must
			# lie forward to read as gliding birds instead of perched ones.
			_rig_base_rot = Vector3(deg_to_rad(float(data.get("pitch", 0.0))), deg_to_rad(float(data.get("yaw", 0.0))), 0.0)
			_rig.rotation = _rig_base_rot
			_tint_rig(_rig)
			_rig_ap = RigUtil.animation_player(_rig)
			_play_fly_animation()
			_bob_visual()
			_visual_built = true
			return
	_build_fallback_bird(size)
	_visual_built = true

## Attach a bird GLB scaled by its LARGEST dimension (wingspan, usually) and
## centred on the visual origin.
##
## RigUtil.attach_glb() normalises by height and rests the model's lowest point
## on the floor — right for a two-legged character, wrong for a flyer whose
## wings are part of the bounds. These packs also ship at wildly different
## scales (17 units to 219), so a single rule keeps the flock consistent.
func _attach_bird_model(path: String, target: float) -> Node3D:
	var packed: PackedScene = load(path)
	if packed == null:
		return null
	var inst: Node3D = packed.instantiate()
	inst.name = "BirdRig"
	_visual.add_child(inst)
	var box := _local_bounds(inst)
	var longest: float = maxf(box.size.x, maxf(box.size.y, box.size.z))
	if longest > 0.001:
		var s := target / longest
		inst.scale = Vector3.ONE * s
		# Centre the model so the leash math and the hover bob stay centred.
		inst.position = -box.get_center() * s
	return inst

## Union of the mesh AABBs under `node`, in the node's own space.
##
## Uses GLOBAL transforms on purpose: a skinned mesh (the falcon) reports an
## unusable AABB through its local transform chain — the skeleton carries the
## unit scale — which made a naive local-space measurement 500× too small.
func _local_bounds(node: Node3D) -> AABB:
	var acc := AABB()
	var found := false
	var origin := node.global_transform.affine_inverse()
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := mi as MeshInstance3D
		if mesh_inst.mesh == null:
			continue
		var rel: Transform3D = origin * mesh_inst.global_transform
		var box: AABB = rel * mesh_inst.get_aabb()
		if not found:
			acc = box
			found = true
		else:
			acc = acc.merge(box)
	return acc

## Best-effort "this thing is flying" clip; packs name them differently
## (raven_flyA, owl_flyA, eagle_flyA, metarig|Fly).
func _play_fly_animation() -> void:
	if _rig_ap == null:
		return
	var list: PackedStringArray = _rig_ap.get_animation_list()
	for clip in list:
		var lower := str(clip).to_lower()
		if lower.contains("fly") or lower.contains("flap") or lower.contains("glide"):
			_play_looped(str(clip))
			return
	for fallback in ["Idle", "Float"]:
		if _rig_ap.has_animation(fallback):
			_play_looped(fallback)
			return

func _play_looped(clip: String) -> void:
	if _rig_ap == null or not _rig_ap.has_animation(clip):
		return
	var anim := _rig_ap.get_animation(clip)
	if anim != null and anim.loop_mode == Animation.LOOP_NONE:
		anim.loop_mode = Animation.LOOP_LINEAR
	_rig_ap.play(clip, 0.15)

func _tint_rig(rig: Node3D) -> void:
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := mi as MeshInstance3D
		var mesh := mesh_inst.mesh
		if mesh == null:
			continue
		for s in range(mesh.get_surface_count()):
			var active = mesh_inst.get_active_material(s)
			var mat: StandardMaterial3D
			if active is StandardMaterial3D:
				mat = (active as StandardMaterial3D).duplicate()
			else:
				mat = StandardMaterial3D.new()
			var fmt: int = mesh.surface_get_format(s)
			if fmt & Mesh.ARRAY_FORMAT_COLOR != 0:
				# The Poly Pizza flyers carry their colour in vertex colours only
				# (no UVs, no texture). Without this flag they render pure white.
				mat.vertex_color_use_as_albedo = true
				mat.albedo_color = tint.lerp(Color.WHITE, 0.75)
			else:
				mat.albedo_color = mat.albedo_color.lerp(tint, 0.35)
			mesh_inst.set_surface_override_material(s, mat)

## Primitive bird: reads as a bird from gameplay distance and never fails to
## load. Wings animate in _process (no skeleton needed).
func _build_fallback_bird(size: float) -> void:
	if _visual == null:
		return
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = tint
	body_mat.roughness = 0.85
	var beak_mat := StandardMaterial3D.new()
	beak_mat.albedo_color = Color(0.95, 0.72, 0.25)

	var body := MeshInstance3D.new()
	var body_mesh := SphereMesh.new()
	body_mesh.radius = size * 0.42
	body_mesh.height = size * 0.86
	body.mesh = body_mesh
	body.scale = Vector3(1.0, 0.9, 1.45)
	body.set_surface_override_material(0, body_mat)
	body.name = "Body"
	_visual.add_child(body)

	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = size * 0.24
	head_mesh.height = size * 0.5
	head.mesh = head_mesh
	head.position = Vector3(0, size * 0.2, size * 0.42)
	head.set_surface_override_material(0, body_mat)
	head.name = "Head"
	_visual.add_child(head)

	var beak := MeshInstance3D.new()
	var beak_mesh := CylinderMesh.new()
	beak_mesh.top_radius = 0.0
	beak_mesh.bottom_radius = size * 0.09
	beak_mesh.height = size * 0.28
	beak.mesh = beak_mesh
	beak.position = Vector3(0, size * 0.16, size * 0.62)
	beak.rotation.x = PI * 0.5
	beak.set_surface_override_material(0, beak_mat)
	beak.name = "Beak"
	_visual.add_child(beak)

	var tail := MeshInstance3D.new()
	var tail_mesh := BoxMesh.new()
	tail_mesh.size = Vector3(size * 0.22, size * 0.04, size * 0.34)
	tail.mesh = tail_mesh
	tail.position = Vector3(0, 0, -size * 0.5)
	tail.set_surface_override_material(0, body_mat)
	tail.name = "Tail"
	_visual.add_child(tail)

	_wing_l = _make_wing(-1.0, size, body_mat)
	_wing_r = _make_wing(1.0, size, body_mat)

func _make_wing(side: float, size: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var pivot := MeshInstance3D.new()
	pivot.name = "WingL" if side < 0.0 else "WingR"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size * 0.62, size * 0.05, size * 0.42)
	pivot.mesh = mesh
	pivot.position = Vector3(side * size * 0.34, size * 0.06, 0.0)
	pivot.set_surface_override_material(0, mat)
	_visual.add_child(pivot)
	return pivot

## Gentle hover so a static GLB still feels alive.
func _bob_visual() -> void:
	if _visual == null:
		return
	_visual.position.y = sin(_flap_time * 2.2) * 0.05

# ------------------------------------------------------------------ movement

func _process(delta: float) -> void:
	_flap_time += delta
	_animate_visual(delta)
	if _player == null or not is_instance_valid(_player):
		return

	_update_mode()
	_step_movement(delta)

	_fire_timer -= delta
	if _fire_timer <= 0.0 and _target != null and is_instance_valid(_target):
		_fire_timer = cooldown
		_fire()

func _animate_visual(delta: float) -> void:
	if _visual == null:
		return
	if _rig != null:
		_bob_visual()
		if _rig_ap == null:
			# Static model (the crow): fake flight with a gentle bank + roll.
			_rig.rotation.z = _rig_base_rot.z + sin(_flap_time * 3.1) * 0.14
			_rig.rotation.x = _rig_base_rot.x + sin(_flap_time * 1.7) * 0.07
		return
	if _wing_l != null and is_instance_valid(_wing_l):
		var flap: float = sin(_flap_time * FLAP_SPEED) * 0.55
		_wing_l.rotation.z = flap
		_wing_r.rotation.z = -flap

## Distance from the player, used by the leash and by tests.
func distance_to_player() -> float:
	if _player == null or not is_instance_valid(_player):
		return 0.0
	return global_position.distance_to(_player.global_position)

func is_within_leash() -> bool:
	return distance_to_player() <= leash_radius + 0.01

func mode_name() -> String:
	match mode:
		Mode.ASSIST: return "ASSIST"
		Mode.FOLLOW: return "FOLLOW"
		_: return "ROAM"

func _update_mode() -> void:
	var dist := distance_to_player()

	# Leash has priority: a far-away player reels the companion in even if
	# there is something to shoot.
	if dist > leash_radius:
		mode = Mode.FOLLOW
		_target = null
		return

	_target = _find_target()
	if _target != null:
		mode = Mode.ASSIST
		return

	mode = Mode.ROAM

## Nearest live enemy inside the leash AND inside `attack_range`.
func _find_target() -> Node3D:
	if _enemy_manager == null or not is_instance_valid(_enemy_manager):
		return null
	var radius := minf(attack_range, leash_radius)
	if not _enemy_manager.has_method("get_enemies_in_radius"):
		return null
	var candidates: Array = _enemy_manager.get_enemies_in_radius(global_position, radius, 4)
	var best: Node3D = null
	var best_d := INF
	for e in candidates:
		if not is_instance_valid(e):
			continue
		if e.has_method("is_enemy_alive") and not e.is_enemy_alive():
			continue
		if _player != null and is_instance_valid(_player):
			# Never chase a target that would drag us outside the leash.
			if e.global_position.distance_to(_player.global_position) > leash_radius:
				continue
		var d: float = global_position.distance_squared_to(e.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best

func _step_movement(delta: float) -> void:
	match mode:
		Mode.FOLLOW:
			# Head for the player's shoulder; the leash pulls us back inside.
			var anchor := _player.global_position + Vector3(1.2, flight_height, 1.2)
			_move_toward(anchor, RETURN_SPEED, delta)
		Mode.ASSIST:
			if _target != null and is_instance_valid(_target):
				var to_target := _target.global_position + Vector3(0, 1.0, 0)
				# Hold a firing standoff instead of ramming the enemy.
				if global_position.distance_to(to_target) > 6.0:
					_move_toward(to_target, move_speed, delta)
		_:
			_repath_timer -= delta
			if _repath_timer <= 0.0 or not _has_goal:
				_repath_timer = 1.4 + randf() * 1.2
				_goal = _roam_point()
				_has_goal = true
			_move_toward(_goal, roam_speed * (0.35 + independence), delta)

## A random point inside the leash ring the companion is allowed to visit.
func _roam_point() -> Vector3:
	var reach: float = maxf(leash_radius * (0.25 + 0.7 * independence), 1.0)
	var angle := randf() * TAU
	var r := sqrt(randf()) * reach
	return _player.global_position + Vector3(cos(angle) * r, flight_height, sin(angle) * r)

func _move_toward(goal: Vector3, speed: float, delta: float) -> void:
	var to_goal := goal - global_position
	if to_goal.length() < ARRIVE_SLACK:
		return
	global_position += to_goal.normalized() * speed * delta
	# Hard leash clamp: whatever the steering did, never end up outside the
	# ring (horizontal distance only — vertical separation is fine).
	if _player != null and is_instance_valid(_player):
		var pxz := Vector2(_player.global_position.x, _player.global_position.z)
		var gxz := Vector2(global_position.x, global_position.z)
		var flat := gxz - pxz
		if flat.length() > leash_radius:
			flat = flat.normalized() * leash_radius
			global_position = Vector3(pxz.x + flat.x, global_position.y, pxz.y + flat.y)

# ------------------------------------------------------------------- firing

func _fire() -> void:
	if _target == null or not is_instance_valid(_target) or _projectile_root == null:
		return
	if not is_instance_valid(_projectile_root):
		return
	var might: float = 1.0
	if _player != null and _player.has_method("get_stat"):
		might = _player.get_stat("might")
	var aim := _target.global_position + Vector3(0, 0.5, 0)
	var dir := (aim - global_position).normalized()
	var count := maxi(1, projectiles)
	var weapon_id := "pet_%s" % companion_id
	for i in range(count):
		var shot_dir := dir
		if count > 1:
			# Symmetric fan: -13°, 0°, +13° for three shots.
			var spread := deg_to_rad(SCATTER_SPREAD_DEG) * (float(i) - float(count - 1) * 0.5)
			shot_dir = dir.rotated(Vector3.UP, spread)
		var proj: Node3D = PoolManager.acquire(PROJECTILE_SCENE)
		if proj == null:
			continue
		PoolManager.tag(proj, PROJECTILE_SCENE)
		_projectile_root.add_child(proj)
		var from := global_position + shot_dir * 0.25
		proj.setup_generic(damage * might, projectile_speed, pierce, 0.0, homing,
			status_effect, status_time, from, shot_dir, weapon_id)
		_tint_projectile(proj)

## Tint the pooled projectile so each bird's shots are visually distinct.
func _tint_projectile(proj: Node3D) -> void:
	var mesh := proj.get_node_or_null("Mesh") as MeshInstance3D
	if mesh == null:
		return
	# Pooled projectiles can come back with an empty mesh (or none at all) in
	# headless/very-low runs; setting a surface override on those logs a
	# renderer error.
	if mesh.mesh == null or mesh.mesh.get_surface_count() == 0:
		return
	var mat: StandardMaterial3D = null
	var existing = mesh.get_surface_override_material(0)
	if existing is StandardMaterial3D:
		mat = (existing as StandardMaterial3D).duplicate()
	else:
		mat = StandardMaterial3D.new()
	mat.albedo_color = tint.lightened(0.35)
	mat.emission_enabled = true
	mat.emission = tint.lightened(0.2)
	mat.emission_energy_multiplier = 1.6
	mesh.set_surface_override_material(0, mat)
