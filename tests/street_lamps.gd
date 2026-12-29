extends SceneTree
## The Dancing Lady's street lamps glow only while lit, some are dead or failing, and light up the fog from Medium up.
## Run: godot --headless --script res://tests/street_lamps.gd --fixed-fps 60

const LADY := "res://SerbianDancingLady.tscn"

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var directory := "user://street_lamps_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	var inventory := root.get_node("AdventureInventory")
	inventory._checkpoint_store.directory = directory
	_check(inventory.open_solo_campaign("", LADY) == OK, "a campaign opens in the Dancing Lady chapter")
	await scene_changed
	for frame in 5:
		await physics_frame
	var poles := current_scene.get_node("Streetlights").get_children()
	var dead := 0
	var failing: Array[Node] = []
	for pole in poles:
		var lamp: SpotLight3D = pole.get_node("WhiteLight")
		if lamp.get("dead"):
			dead += 1
			_check(lamp.light_energy == 0.0 and not _glows(pole), "%s is dead and dark" % pole.name)
		elif lamp.get_script():
			failing.append(pole)
		else:
			_check(_glows(pole), "%s glows" % pole.name)
	_check(dead > 0 and not failing.is_empty(), "the town has dead and failing lamps")
	# Every failing lamp starts its first stutter within 6 seconds.
	var went_out := {}
	for frame in 480:
		await process_frame
		for pole in failing:
			if not _glows(pole):
				went_out[pole] = true
	_check(went_out.size() > failing.size() / 2, "failing lamps go out and stop glowing: %d of %d" % [went_out.size(), failing.size()])
	_check(failing.any(_glows), "failing lamps come back on")
	var settings: CanvasLayer = current_scene.get_node("CharacterBody3D2/SettingsMenu")
	var night: Environment = current_scene.get_node("WorldEnvironment").environment
	# _apply() does not save, so the player's own settings stay as they are.
	for preset in 4:
		settings._apply(settings.defaults.merged(settings.QUALITY_PRESETS[preset], true).merged({"quality_preset": preset}, true), false)
		_check(night.volumetric_fog_enabled == (preset > 1), "lamp fog on preset %d" % preset)
	print("STREET LAMPS %d %s" % [poles.size(), "OK" if _failures == 0 else "%d FAILED" % _failures])
	quit(mini(_failures, 1))



func _glows(pole: Node) -> bool:
	return pole.get_node("Model/WhiteLens").material_override.emission_enabled


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("  FAIL %s" % what)
