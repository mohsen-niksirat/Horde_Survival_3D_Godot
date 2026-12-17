extends Node
## Threaded scene transitions with a progress overlay.
##
## Every transition used to call `change_scene_to_file()`, which parses the
## whole PackedScene (compiled scripts, GLB subresources, imported textures)
## on the main thread. Measured cold-cache cost: menu 1.09 s, run scene
## 3.85 s — long enough to look like the game had hung. Loading on a worker
## thread and polling keeps the frame loop alive, and `prefetch()` lets the
## menu warm the run scene ahead of time so Play is near-instant.

signal load_started(path: String)
signal load_finished(path: String)

const _MIN_OVERLAY_TIME := 0.12

var _overlay: CanvasLayer
var _bar: ProgressBar
var _title: Label
var _busy: bool = false
## path -> true while a threaded request is in flight (or already loaded)
var _requested: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_overlay()

## Web exports here use the single-threaded template, so worker threads are
## not available there; those builds fall back to a direct load. Headless
## runs (the test suite) also use the direct path: a threaded scene load
## finishes on worker threads whose GDScript loader objects are still alive
## when the process exits, which the headless runner reports as leaked
## RefCounted instances. Nothing waits on frame pacing in headless anyway.
func can_thread() -> bool:
	return not OS.has_feature("web") and DisplayServer.get_name() != "headless"

func _build_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.name = "SceneLoaderOverlay"
	_overlay.layer = 128
	_overlay.visible = false
	add_child(_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.101961, 0.109804, 0.14902, 1.0)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)

	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 12)
	center.add_child(panel)

	_title = Label.new()
	_title.text = "Loading…"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 20)
	panel.add_child(_title)

	_bar = ProgressBar.new()
	_bar.min_value = 0.0
	_bar.max_value = 1.0
	_bar.value = 0.0
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(360, 8)
	panel.add_child(_bar)

func _show_overlay(show: bool, ratio: float = 0.0) -> void:
	if _overlay == null:
		return
	_overlay.visible = show
	_bar.value = clampf(ratio, 0.0, 1.0)

## Start loading a scene in the background so a later goto_scene() is instant.
## Safe to call repeatedly; the request is issued once per path.
func prefetch(path: String) -> void:
	if not can_thread() or _requested.has(path):
		return
	if not ResourceLoader.exists(path):
		return
	var err := ResourceLoader.load_threaded_request(path, "PackedScene", true)
	if err == OK:
		_requested[path] = true

## True once a prefetched scene has finished parsing.
func is_ready(path: String) -> bool:
	if not _requested.has(path):
		return false
	return ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED

## Switch to `path`, streaming the load and showing progress meanwhile.
func goto_scene(path: String) -> void:
	if _busy:
		return
	_busy = true
	load_started.emit(path)
	var began := Time.get_ticks_msec()
	_show_overlay(true, 0.0)

	var packed: PackedScene = null
	if can_thread():
		if not _requested.has(path):
			var err := ResourceLoader.load_threaded_request(path, "PackedScene", true)
			if err != OK:
				_requested.erase(path)
		_requested[path] = true
		var progress: Array = []
		while true:
			var status := ResourceLoader.load_threaded_get_status(path, progress)
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				packed = ResourceLoader.load_threaded_get(path) as PackedScene
				break
			if status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				break
			_show_overlay(true, float(progress[0]) if progress.size() > 0 else 0.0)
			await get_tree().process_frame
	_requested.erase(path)

	# Direct load fallback: web build, or a threaded failure.
	if packed == null:
		if ResourceLoader.exists(path):
			packed = load(path) as PackedScene
	if packed == null:
		push_error("SceneLoader: cannot load %s" % path)
		_busy = false
		_show_overlay(false)
		return

	# Let the overlay paint at least one frame so the transition never
	# looks like a freeze, even when the scene was already warm.
	var elapsed := Time.get_ticks_msec() - began
	if elapsed < int(_MIN_OVERLAY_TIME * 1000.0):
		await get_tree().process_frame
	get_tree().change_scene_to_packed(packed)
	await get_tree().process_frame
	_show_overlay(false)
	_busy = false
	load_finished.emit(path)
