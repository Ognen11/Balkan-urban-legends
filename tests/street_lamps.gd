extends SceneTree
## The Dancing Lady's street lamps glow, stop glowing when they go out, and light up the fog from Medium up.
## Run: godot --headless --script res://tests/street_lamps.gd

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
	var atmosphere := current_scene.get_node("TownAtmosphere")
	var poles := current_scene.get_node("Streetlights").get_children()
	for pole in poles:
		_check(_glows(pole), "%s glows" % pole.name)
	var lamp: SpotLight3D = poles[0].get_node("WhiteLight")
	lamp.light_energy = 0.0
	atmosphere._show_lens(lamp)
	_check(not _glows(poles[0]), "a lamp that goes out stops glowing")
	_check(_glows(poles[1]), "the lamp beside it still glows")
	var settings: CanvasLayer = current_scene.get_node("CharacterBody3D2/SettingsMenu")
	var night: Environment = current_scene.get_node("WorldEnvironment").environment
	# _apply() does not save, so the player's own settings stay as they are.
	for preset in 3:
		settings._apply(settings.defaults.merged(settings.QUALITY_PRESETS[preset], true).merged({"quality_preset": preset}, true), false)
		_check(night.volumetric_fog_enabled == (preset > 0), "lamp fog on preset %d" % preset)
	print("STREET LAMPS %d %s" % [poles.size(), "OK" if _failures == 0 else "%d FAILED" % _failures])
	quit(mini(_failures, 1))



func _glows(pole: Node) -> bool:
	return pole.get_node("Model/WhiteLens").material_override.emission_enabled


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		print("  FAIL %s" % what)
