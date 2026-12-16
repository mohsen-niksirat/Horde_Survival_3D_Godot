class_name HitStop
extends RefCounted
## Shared, rate-safe hit-stop: briefly slows time for impact weight.
## Never stacks on an in-flight stop (checks Engine.time_scale >= 1) and
## respects the reduced-VFX setting so accessibility players keep full speed.

const MIN_DURATION := 0.02
const MAX_DURATION := 0.12

## Slow time to `scale` for `duration` real seconds, then restore.
## Returns true when the stop was actually applied.
static func punch(tree: SceneTree, duration: float = 0.05, scale: float = 0.7) -> bool:
	if tree == null or tree.root == null or Engine.time_scale < 1.0:
		return false
	# Resolve settings through the tree so this works both in the running game
	# and in headless tests (autoload globals are not always in compile scope).
	var save: Node = tree.root.get_node_or_null("SaveManager")
	if save != null and bool(save.call("get_setting", "reduced_vfx", false)):
		return false
	Engine.time_scale = clampf(scale, 0.05, 1.0)
	# ignore_time_scale so the timer itself runs in real time.
	tree.create_timer(clampf(duration, MIN_DURATION, MAX_DURATION), true, false, true).timeout.connect(
		func(): Engine.time_scale = 1.0)
	return true
