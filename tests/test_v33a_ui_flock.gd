extends SceneTree
const Teardown = preload("res://tests/_teardown.gd")
## V33A guards — the UI/mobile pass and the bird companions.
##
##  A. Android back never kills the app: quit_on_go_back is off and the
##     notification is consumed by the visible overlay, not by the state machine.
##  B. The rewritten main menu keeps every node path the other UI tests use,
##     lays out in two columns without overlaps at 1280x720, and carries the
##     gold/gems/best chips.
##  C. The settings sheet scrolls (the old one overflowed a 720 px phone) and
##     still exposes QualityOption / LocaleButton / FeedbackButton.
##  D. The flock: five birds, five distinct shot patterns, ascending prices and
##     DPS, models present, shop purchase/equip flow, and the catalog numbers
##     actually reaching the live pet (including a 3-projectile eagle fan).

var failures := 0

func _initialize() -> void:
	await process_frame
	var save: Node = root.get_node("SaveManager")
	save.data = save._default_data()
	var store: Node = root.get_node("StoreManager")
	store.provider = load("res://scripts/store/local_provider.gd").new()
	var gm: Node = root.get_node("GameManager")

	# ---------------------------------------------------------------- A. back
	_check(not bool(ProjectSettings.get_setting("display/window/handheld/quit_on_go_back", true)),
		"quit_on_go_back is disabled (back reaches the game)")
	var settings: Control = load("res://scenes/menu/SettingsMenu.tscn").instantiate()
	root.add_child(settings)
	await process_frame
	settings.open()
	await process_frame
	_check(settings.visible, "settings opens")
	_check(bool(gm.handle_back_request()), "back is consumed while settings is open")
	_check(not settings.visible, "back closes settings instead of quitting/resuming")
	settings.queue_free()
	await process_frame

	var tutorial: Control = load("res://scenes/ui/TutorialOverlay.tscn").instantiate()
	root.add_child(tutorial)
	await process_frame
	tutorial.visible = true
	paused = false
	_check(bool(gm.handle_back_request()), "back is consumed by the tutorial")
	_check(not tutorial.visible, "back dismisses the tutorial")
	tutorial.queue_free()
	await process_frame

	# ---------------------------------------------------------------- B. menu
	var menu: Control = load("res://scenes/menu/MainMenu.tscn").instantiate()
	root.add_child(menu)
	for i in range(4):
		await process_frame
	var layout: Control = menu.get_node("Center/Layout")
	var buttons := [
		"PlayButton", "CharactersButton", "WeaponsButton", "StoreButton",
		"AchievementsButton", "SettingsButton", "UpgradesButton",
		"HowToPlayButton", "QuitButton",
	]
	var vp := Rect2(Vector2.ZERO, menu.get_viewport_rect().size)
	var rects: Array = []
	var missing := 0
	for name in buttons:
		var b: Control = menu.get_node_or_null("Center/Layout/" + name)
		if b == null:
			missing += 1
			continue
		_check(vp.encloses(b.get_global_rect()), "%s is on screen at %s" % [name, str(vp.size)])
		_check(b.get_global_rect().size.y >= 44.0, "%s is a 44 px+ touch target" % name)
		rects.append(b.get_global_rect())
	_check(missing == 0, "every menu card keeps its node path (missing %d)" % missing)
	var overlaps := 0
	for i in range(rects.size()):
		for j in range(i + 1, rects.size()):
			if (rects[i] as Rect2).intersects(rects[j]):
				overlaps += 1
	_check(overlaps == 0, "menu cards never overlap (%d collisions)" % overlaps)
	_check(layout.columns == 2, "menu uses two columns on a landscape screen")
	_check(menu.get_node("TopBar").get_child_count() == 3, "menu shows gold/gems/best chips")
	_check(menu.get_node("Center/Layout/EndlessCheck") is CheckBox, "endless toggle still under Layout")
	menu.queue_free()
	await process_frame

	# ------------------------------------------------------------ C. settings
	var sheet: Control = load("res://scenes/menu/SettingsMenu.tscn").instantiate()
	root.add_child(sheet)
	await process_frame
	sheet.open()
	for i in range(3):
		await process_frame
	var scroll: ScrollContainer = sheet.get_node("Center/Panel")
	# The headless runner is 1280x1280, so assert the property that matters on a
	# phone instead of a specific pixel height: the sheet is height-capped by the
	# viewport and the rows overflow it, so they scroll.
	var rows_height: float = (sheet.get_node("Center/Panel/Layout") as Control).get_combined_minimum_size().y
	_check(scroll.size.y <= sheet.get_viewport_rect().size.y - 20.0,
		"settings sheet is capped to the viewport (%.0f px)" % scroll.size.y)
	_check(rows_height > 700.0,
		"settings rows overflow a 720 px phone screen and must scroll (%.0f px of rows)" % rows_height)
	for path in ["Center/Panel/Layout/QualityRow/QualityOption", "Center/Panel/Layout/LocaleButton",
			"Center/Panel/Layout/FeedbackButton", "Center/Panel/Layout/CloseButton"]:
		_check(sheet.get_node_or_null(path) != null, "settings keeps %s" % path)
	_check(sheet.find_child("CreditsLabel", true, false) != null, "settings carries the art credits line")
	sheet.queue_free()
	await process_frame

	# --------------------------------------------------------------- D. pause
	var pause_overlay: Control = load("res://scenes/ui/PauseOverlay.tscn").instantiate()
	root.add_child(pause_overlay)
	await process_frame
	_check(pause_overlay.get_node_or_null("Center/Panel/Layout/ResumeButton") != null, "pause overlay still has RESUME")
	_check(pause_overlay.get_node_or_null("ExitConfirm") != null, "pause overlay ships an exit confirmation")
	gm.state = gm.State.PLAYING
	gm.pause_game()
	await process_frame
	_check(bool(pause_overlay.call("handle_back_request")), "back on the pause overlay is consumed")
	_check(not paused, "back resumes the paused run")
	pause_overlay.queue_free()
	await process_frame

	# ---------------------------------------------------------- E. flock data
	_check(CompanionCatalog.BIRDS.size() == 5, "five bird companions ship (%d)" % CompanionCatalog.BIRDS.size())
	var ids := {}
	var shots := {}
	var last_price := -1
	var last_dps := -1.0
	var models := 0
	for bird in CompanionCatalog.BIRDS:
		var id := str(bird["id"])
		ids[id] = true
		shots[str(bird["shot"])] = true
		_check(float(bird["price"]) > float(last_price), "%s costs more than the previous bird" % id)
		_check(CompanionCatalog.dps(bird) > last_dps, "%s has more DPS than the previous bird" % id)
		last_price = float(bird["price"])
		last_dps = CompanionCatalog.dps(bird)
		if ResourceLoader.exists(str(bird["model"])):
			models += 1
		else:
			push_error("FAIL: missing model for " + id)
			failures += 1
	_check(ids.size() == 5, "bird ids are unique")
	_check(shots.size() == 5, "every bird fires differently (%d patterns)" % shots.size())
	_check(models == 5, "all five GLBs import (%d/5)" % models)
	_check(int(CompanionCatalog.get_bird(CompanionCatalog.STARTER)["price"]) == 0, "the starter bird is free")

	# ------------------------------------------------------------- F. the shop
	store.add_gems(2000)
	_check(store.owned_companions().has("crow"), "starter bird is owned on a fresh save")
	var catalog = load("res://scripts/store/store_catalog.gd")
	_check(catalog.companion_items().size() == 4, "four birds are purchasable (%d)" % catalog.companion_items().size())
	_check(catalog.all_items().size() == catalog.ITEMS.size() + 4, "store lists supplies + birds")
	_check(store.purchase("companion_owl"), "owl purchase goes through gems")
	_check(store.gems() == 1400, "600 gems were charged (balance %d)" % store.gems())
	_check(store.has_companion("owl"), "owl recorded as owned")
	_check(store.selected_companion() == "owl", "buying a bird equips it")
	_check(not store.purchase("companion_owl"), "re-buying an owned bird is refused")
	_check(not store.select_companion("eagle"), "cannot equip an unowned bird")
	_check(store.select_companion("crow"), "can equip the starter again")

	# ------------------------------------------------------- G. pets in flight
	var player := Node3D.new()
	root.add_child(player)
	var manager := Node.new()
	root.add_child(manager)
	var projectiles := Node3D.new()
	root.add_child(projectiles)
	var pet_scene: PackedScene = load("res://scenes/player/Pet.tscn")
	var seen_damage := {}
	for bird in CompanionCatalog.BIRDS:
		var id := str(bird["id"])
		var pet: Node3D = pet_scene.instantiate()
		root.add_child(pet)
		pet.setup(player, manager, projectiles, 1, id)
		await process_frame
		await process_frame
		_check(str(pet.call("shot_type")) == str(bird["shot"]), "%s keeps its shot pattern" % id)
		_check(is_equal_approx(float(pet.get("damage")), float(bird["damage"])), "%s uses its own damage" % id)
		_check(pet.find_child("BirdRig", true, false) != null, "%s renders its GLB" % id)
		seen_damage[snappedf(float(pet.get("damage")), 0.1)] = true
		pet.queue_free()
		await process_frame
	_check(seen_damage.size() == 5, "damage values are distinct across the flock")

	# Eagle fires a three-projectile fan; the crow fires a single peck.
	var eagle: Node3D = pet_scene.instantiate()
	root.add_child(eagle)
	eagle.setup(player, manager, projectiles, 1, "eagle")
	eagle.set("_fire_timer", 9999.0)
	await process_frame
	await process_frame
	var target := Node3D.new()
	root.add_child(target)
	target.global_position = Vector3(0, 0, 4)
	eagle.set("_target", target)
	var before := projectiles.get_child_count()
	eagle.call("_fire")
	await process_frame
	_check(projectiles.get_child_count() - before == 3,
		"eagle fires a 3-shot fan (%d projectiles)" % (projectiles.get_child_count() - before))
	eagle.queue_free()
	await process_frame

	var crow: Node3D = pet_scene.instantiate()
	root.add_child(crow)
	crow.setup(player, manager, projectiles, 1, "crow")
	crow.set("_fire_timer", 9999.0)
	await process_frame
	await process_frame
	crow.set("_target", target)
	before = projectiles.get_child_count()
	crow.call("_fire")
	await process_frame
	_check(projectiles.get_child_count() - before == 1,
		"crow fires a single peck (%d projectiles)" % (projectiles.get_child_count() - before))

	# Leash still holds for the data-driven bird.
	crow.set("leash_radius", 9.0)
	crow.global_position = Vector3(3.0, 1.0, 3.0)
	player.global_position = Vector3.ZERO
	var worst := 0.0
	for i in range(200):
		crow.call("_process", 0.05)
		worst = maxf(worst, float(crow.call("distance_to_player")))
	_check(worst <= 9.05, "companion stays inside the leash (max %.2f m)" % worst)

	crow.queue_free()
	await process_frame
	Teardown.release(self, null)
	if failures == 0:
		print("V33A_UI_FLOCK_PASS")
	else:
		print("V33A_UI_FLOCK_FAIL failures=", failures)
	quit(0 if failures == 0 else 1)

func _check(cond: bool, label: String) -> void:
	if cond:
		print("OK: ", label)
	else:
		push_error("FAIL: " + label)
		failures += 1
