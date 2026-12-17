extends RefCounted
## Shared exit teardown for the SceneTree test scripts.
##
## Tests build real scenes (Main.tscn, the menu, pooled enemies) and then call
## quit(). Anything still alive at that moment stays in ObjectDB and the
## headless runner reports "ObjectDB instances were leaked at exit".
## release() mirrors what the game does when a run ends: free the run scene,
## clear the pooled nodes, silence the audio manager, and pump a few frames
## so the deferred frees and audio playbacks actually run before quit().
##
## Order matters: the scene is freed first, then the pools are cleared. When
## pool nodes are queue_freed in the same frame as their parent scene, the
## dummy renderer logs `Parameter "material" is null` while tearing down the
## pooled mesh instances.
##
## Do not call EnemyManager.clear_all() here: releasing active enemies puts
## them back through the pool, and on a run that never spawned any (e.g. the
## meta-shop test) the dummy renderer logs the same null-material error.
## Enemies left active are children of the freed run scene and go with it.
##
## `main` and the entries of `extra` are untyped on purpose: a test may have
## already queue_freed them before calling release, and a freed instance
## cannot be passed to a parameter typed as Node.

const PUMP_SCENE_FREE := 6
const PUMP_FINAL := 12

## Free a run scene (and any extra root-level nodes), clear the pools and shut
## the audio manager down, then pump frames so deferred frees run. `extra`
## takes nodes added to root outside the run scene, e.g. a menu opened on top
## of it. Freed/null entries are skipped safely.
static func release(tree: SceneTree, main = null, extra: Array = []) -> void:
	var root := tree.root
	var to_free: Array = [main]
	to_free.append_array(extra)
	for n in to_free:
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			n.queue_free()
	for i in range(PUMP_SCENE_FREE):
		await tree.process_frame
		await tree.physics_frame
	var pool = root.get_node_or_null("PoolManager")
	if pool != null and pool.has_method("clear_all"):
		pool.clear_all()
	var am = root.get_node_or_null("AudioManager")
	if am != null and am.has_method("shutdown"):
		am.shutdown()
	for i in range(PUMP_FINAL):
		await tree.process_frame
		await tree.physics_frame
