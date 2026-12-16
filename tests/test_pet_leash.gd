extends SceneTree
## Companion leash + state-machine guard.
##
## Nodes ARE attached to the tree (Node3D.global_position needs a tree
## parent), but the pet's own processing is disabled so only the explicit
## _process() calls below advance it — results stay deterministic.
##
## Locks the behaviours the rewrite exists for:
##   1. roaming never leaves the leash ring
##   2. the companion reels itself back when the player walks away
##   3. it engages an enemy it can reach (ASSIST)
##   4. it ignores enemies outside the leash
##   5. dead enemies are never targeted
##   6. even a teleported pet is clamped back inside the ring

const PET_SCENE := "res://scenes/player/Pet.tscn"
const LEASH := 9.0
const TOL := 0.05

var failures := 0

class StubEnemy extends Node3D:
	var alive: bool = true

	func is_enemy_alive() -> bool:
		return alive

class StubManager extends Node:
	var enemies: Array = []

	func get_enemies_in_radius(_center: Vector3, _radius: float, _max_count: int = 0) -> Array:
		return enemies

func _initialize() -> void:
	await process_frame

	var player := Node3D.new()
	root.add_child(player)
	player.global_position = Vector3.ZERO

	var manager := StubManager.new()
	root.add_child(manager)
	var projectile_root := Node3D.new()
	root.add_child(projectile_root)

	var packed: PackedScene = load(PET_SCENE)
	if packed == null:
		_fail("Pet.tscn failed to load")
		_finish()
		return

	var pet: Node3D = packed.instantiate()
	root.add_child(pet)
	pet.process_mode = Node.PROCESS_MODE_DISABLED
	pet.setup(player, manager, projectile_root, 1)
	pet.set("leash_radius", LEASH)
	pet.set("attack_range", 14.0)
	pet.set("independence", 1.0)
	pet.global_position = Vector3(1.2, 1.2, 1.2)
	# Park firing: _fire() needs PoolManager, which the harness does not
	# exercise here. Movement/state logic is what this guard covers.
	pet.set("_fire_timer", 99999.0)

	# --- 1. Roaming never escapes the leash ------------------------------
	var worst := 0.0
	for i in range(400):
		pet.call("_process", 0.05)
		worst = maxf(worst, float(pet.call("distance_to_player")))
	_check(worst <= LEASH + TOL, "roaming stays inside leash (max %.2f m)" % worst)
	_check(bool(pet.call("is_within_leash")), "is_within_leash() agrees after roaming")

	# --- 2. Player walks away; companion is reeled back ------------------
	player.global_position = Vector3(120, 0, 0)
	# Sample the mode WHILE it is still far away — after the return
	# completes the pet is back in range and correctly reports ROAM.
	pet.call("_process", 0.05)
	_check(str(pet.call("mode_name")) == "FOLLOW", "mode is FOLLOW while out of range")
	for i in range(600):
		pet.call("_process", 0.05)
	var after := float(pet.call("distance_to_player"))
	_check(after <= LEASH + TOL, "returns after player moves 120 m (%.2f m)" % after)

	# --- 3. A reachable enemy is engaged --------------------------------
	player.global_position = Vector3.ZERO
	pet.global_position = Vector3(1.0, 1.0, 1.0)
	var near_enemy := StubEnemy.new()
	root.add_child(near_enemy)
	near_enemy.global_position = Vector3(5, 0, 0)
	manager.enemies = [near_enemy]
	pet.call("_process", 0.05)
	_check(str(pet.call("mode_name")) == "ASSIST", "reachable enemy triggers ASSIST")

	# --- 4. An enemy beyond the leash is ignored ------------------------
	var far_enemy := StubEnemy.new()
	root.add_child(far_enemy)
	far_enemy.global_position = Vector3(40, 0, 0)
	manager.enemies = [far_enemy]
	pet.call("_process", 0.05)
	var mode := str(pet.call("mode_name"))
	_check(mode != "ASSIST", "enemy outside leash is ignored (mode %s)" % mode)

	# --- 5. Dead enemies are not targeted -------------------------------
	var dead_enemy := StubEnemy.new()
	root.add_child(dead_enemy)
	dead_enemy.global_position = Vector3(4, 0, 0)
	dead_enemy.alive = false
	manager.enemies = [dead_enemy]
	pet.call("_process", 0.05)
	_check(str(pet.call("mode_name")) != "ASSIST", "dead enemy is not targeted")

	# --- 6. Leash holds even when the pet is displaced ------------------
	manager.enemies = []
	pet.global_position = Vector3(500, 0, 0)
	pet.call("_process", 0.05)
	_check(float(pet.call("distance_to_player")) <= LEASH + TOL, "displaced pet is clamped inside leash")

	_finish()

func _check(cond: bool, label: String) -> void:
	if cond:
		print("OK: ", label)
	else:
		_fail(label)

func _fail(label: String) -> void:
	push_error("FAIL: " + label)
	failures += 1

func _finish() -> void:
	if failures == 0:
		print("PET_LEASH_PASS")
	else:
		print("PET_LEASH_FAIL failures=", failures)
	quit(0 if failures == 0 else 1)
