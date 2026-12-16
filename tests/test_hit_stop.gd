extends SceneTree
## HitStop guard: applies once, restores time, never stacks, respects reduced VFX.

const HitStop := preload("res://scripts/combat/hit_stop.gd")

var failures := 0

func _initialize() -> void:
	await process_frame
	var save: Node = root.get_node("SaveManager")
	save.set_setting("reduced_vfx", false)
	Engine.time_scale = 1.0

	# --- applies and restores -------------------------------------------
	_check(HitStop.punch(self, 0.05, 0.6), "hit-stop applies at full speed")
	_check(absf(Engine.time_scale - 0.6) < 0.001, "time slowed to 0.6 (got %.2f)" % Engine.time_scale)
	_check(not HitStop.punch(self, 0.05, 0.6), "a second punch does not stack")
	await create_timer(0.25, true, false, true).timeout
	_check(absf(Engine.time_scale - 1.0) < 0.001, "time restored after duration (got %.2f)" % Engine.time_scale)

	# --- duration is clamped to a sane window ----------------------------
	HitStop.punch(self, 999.0, 0.5)
	_check(Engine.time_scale < 1.0, "extreme duration still applies (clamped)")
	Engine.time_scale = 1.0

	# --- reduced VFX refuses ---------------------------------------------
	save.set_setting("reduced_vfx", true)
	_check(not HitStop.punch(self, 0.05, 0.6), "reduced VFX refuses hit-stop")
	_check(absf(Engine.time_scale - 1.0) < 0.001, "time unchanged when refused (got %.2f)" % Engine.time_scale)
	save.set_setting("reduced_vfx", false)

	if failures == 0:
		print("HITSTOP_PASS")
	else:
		print("HITSTOP_FAIL failures=", failures)
	quit(0 if failures == 0 else 1)

func _check(cond: bool, label: String) -> void:
	if cond:
		print("OK: ", label)
	else:
		push_error("FAIL: " + label)
		failures += 1
