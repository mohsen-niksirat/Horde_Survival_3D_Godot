extends Node
## Headless boot/transition benchmark (runs as a scene so autoloads exist).
##   godot --headless --path . res://tools/BenchBoot.tscn
## Times the loads that gate the boot -> menu -> run transitions.

const MENU := "res://scenes/menu/MainMenu.tscn"
const MAIN := "res://scenes/main/Main.tscn"

func _ready() -> void:
	await get_tree().process_frame

	var t0 := Time.get_ticks_usec()
	var menu: PackedScene = load(MENU)
	var menu_load := Time.get_ticks_usec() - t0

	t0 = Time.get_ticks_usec()
	var menu_inst: Node = menu.instantiate()
	var menu_inst_us := Time.get_ticks_usec() - t0
	menu_inst.free()

	t0 = Time.get_ticks_usec()
	var main: PackedScene = load(MAIN)
	var main_load := Time.get_ticks_usec() - t0

	t0 = Time.get_ticks_usec()
	var main_inst: Node = main.instantiate()
	var main_inst_us := Time.get_ticks_usec() - t0
	main_inst.free()

	# Warm repeat: separates first-parse cost from steady-state cost.
	t0 = Time.get_ticks_usec()
	for i in range(10):
		var p: PackedScene = load(MAIN)
		var n: Node = p.instantiate()
		n.free()
	var repeat_us := int((Time.get_ticks_usec() - t0) / 10)

	print("=== BOOT BENCH ===")
	print("menu_load_ms=%.2f" % (menu_load / 1000.0))
	print("menu_instantiate_ms=%.2f" % (menu_inst_us / 1000.0))
	print("main_load_ms=%.2f" % (main_load / 1000.0))
	print("main_instantiate_ms=%.2f" % (main_inst_us / 1000.0))
	print("main_switch_cost_ms=%.2f" % ((main_load + main_inst_us) / 1000.0))
	print("main_warm_repeat_ms=%.2f" % (repeat_us / 1000.0))
	print("=== END BENCH ===")
	get_tree().quit()
