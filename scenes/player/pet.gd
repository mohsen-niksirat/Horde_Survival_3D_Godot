extends Node3D
## Companion ally. Roams inside a leash radius around the player, picks its own
## fights, and is pulled back when the player walks away from it.
##
## Modes are chosen automatically from distance + nearby threats:
##   ASSIST — a live enemy is inside `attack_range` and within the leash
##   ROAM   — no threat: drift around an anchor point inside the leash
##   FOLLOW — the player left the leash: close the gap, ignore enemies
##
## `independence` blends between a tight follower (0.0) and a free roamer
## (1.0) without changing the leash itself.

enum Mode { FOLLOW, ROAM, ASSIST }

const FIRE_COOLDOWN := 2.0
const RETURN_SPEED := 16.0
const ROAM_SPEED := 7.0
const ASSIST_SPEED := 13.0
const ARRIVE_SLACK := 0.35

## How far from the player the companion may wander before it is pulled back.
@export var leash_radius: float = 9.0
## Enemies beyond this distance are not worth flying to.
@export var attack_range: float = 14.0
## 0.0 = stays at the player's shoulder, 1.0 = uses the whole leash.
@export_range(0.0, 1.0) var independence: float = 0.6
@export var pet_color: Color = Color(1.0, 0.44, 0.26)

var level: int = 1
var mode: int = Mode.ROAM

var _player: Node3D
var _enemy_manager: Node
var _projectile_root: Node3D
var _target: Node3D = null
var _fire_timer: float = 1.5
var _repath_timer: float = 0.0
var _goal: Vector3 = Vector3.ZERO
var _has_goal: bool = false

func setup(p_player: Node3D, p_enemy_manager: Node, p_projectile_root: Node3D, p_level: int = 1) -> void:
	_player = p_player
	_enemy_manager = p_enemy_manager
	_projectile_root = p_projectile_root
	level = p_level

func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return

	_update_mode()
	_step_movement(delta)

	_fire_timer -= delta
	if _fire_timer <= 0.0 and _target != null and is_instance_valid(_target):
		_fire_timer = FIRE_COOLDOWN / maxf(float(level), 1.0)
		_fire()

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
			var anchor := _player.global_position + Vector3(1.2, 1.2, 1.2)
			_move_toward(anchor, RETURN_SPEED, delta)
		Mode.ASSIST:
			if _target != null and is_instance_valid(_target):
				var to_target := _target.global_position + Vector3(0, 1.0, 0)
				# Hold a firing standoff instead of ramming the enemy.
				if global_position.distance_to(to_target) > 6.0:
					_move_toward(to_target, ASSIST_SPEED, delta)
		_:
			_repath_timer -= delta
			if _repath_timer <= 0.0 or not _has_goal:
				_repath_timer = 1.4 + randf() * 1.2
				_goal = _roam_point()
				_has_goal = true
			_move_toward(_goal, ROAM_SPEED * (0.35 + independence), delta)

## A random point inside the leash ring the companion is allowed to visit.
func _roam_point() -> Vector3:
	var reach: float = maxf(leash_radius * (0.25 + 0.7 * independence), 1.0)
	var angle := randf() * TAU
	var r := sqrt(randf()) * reach
	return _player.global_position + Vector3(cos(angle) * r, 1.2, sin(angle) * r)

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

func _fire() -> void:
	if _target == null or not is_instance_valid(_target):
		return
	var might: float = 1.0
	if _player != null and _player.has_method("get_stat"):
		might = _player.get_stat("might")
	var proj_scene := "res://scenes/weapons/MagicMissileProjectile.tscn"
	var proj: Node3D = PoolManager.acquire(proj_scene)
	if proj == null:
		return
	PoolManager.tag(proj, proj_scene)
	_projectile_root.add_child(proj)
	var dir := (_target.global_position + Vector3(0, 0.5, 0) - global_position).normalized()
	proj.setup_generic(8.0 * might * (1.0 + 0.5 * level), 16.0, 0, 0.0, true, "", 0.0, global_position, dir, "pet_dragon")
