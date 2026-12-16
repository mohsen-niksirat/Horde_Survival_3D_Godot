extends Node
## Verifies SceneLoader streams a scene without blocking the frame loop.
##   godot --headless --path . res://tools/TestSceneLoader.tscn
##
## The verifying logic runs on a driver parented to the tree ROOT. This node
## is the current scene, so change_scene_to_packed() frees it — any coroutine
## awaiting here would die mid-flight and hang the run.

const TARGET := "res://scenes/menu/MainMenu.tscn"

class Driver extends Node:
	const TARGET := "res://scenes/menu/MainMenu.tscn"
	var frames: int = 0
	var counting: bool = false

	func _process(_delta: float) -> void:
		if counting:
			frames += 1

	func run() -> void:
		var root := get_tree().root
		if not root.has_node("SceneLoader"):
			printerr("FAIL: SceneLoader autoload missing")
			get_tree().quit(1)
			return
		var loader := root.get_node("SceneLoader")

		counting = true
		var began := Time.get_ticks_msec()
		loader.call("goto_scene", TARGET)

		var waited := 0.0
		while waited < 30.0:
			await get_tree().process_frame
			waited += get_process_delta_time()
			if not is_instance_valid(loader) or not bool(loader.get("_busy")):
				break
		counting = false
		var elapsed_ms := Time.get_ticks_msec() - began
		await get_tree().process_frame

		var current := get_tree().current_scene
		var path := current.scene_file_path if current != null else "<null>"
		var overlay := loader.get_node_or_null("SceneLoaderOverlay")
		var overlay_hidden := overlay == null or not (overlay as CanvasLayer).visible
		var ok := path == TARGET and frames >= 2 and overlay_hidden

		print("=== TEST SCENE LOADER ===")
		print("transition_ms=%d" % elapsed_ms)
		print("frames_during_load=%d" % frames)
		print("current_scene=%s" % path)
		print("overlay_hidden=%s" % str(overlay_hidden))
		print("RESULT: %s" % ("PASS" if ok else "FAIL"))
		print("=== END TEST ===")
		get_tree().quit(0 if ok else 1)

func _ready() -> void:
	var driver := Driver.new()
	driver.name = "LoaderTestDriver"
	driver.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child.call_deferred(driver)
	driver.run.call_deferred()
