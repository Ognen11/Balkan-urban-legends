extends Node
## Objective text for the final chapter, shown on the existing objective tracker
## (CharacterBody3D/HealthHUD/ObjectiveTracker). It takes over from the camp / palace objectives
## once the blood has been taken (or the cross already rests in the altar).

var _tracker: Node
var _player: Node


func _ready() -> void:
	add_to_group(&"ritual_quest")
	_bind.call_deferred()
	var timer := Timer.new()
	timer.wait_time = 3.0
	timer.autostart = true
	timer.timeout.connect(refresh)
	add_child(timer)


func _bind() -> void:
	_player = get_tree().get_first_node_in_group(&"player")
	if _player:
		_tracker = _player.get_node_or_null("HealthHUD/ObjectiveTracker")
	refresh()


func has_objective() -> bool:
	return RitualState.blood_taken() or bool(RitualState.get_flag(RitualState.CROSS_PLACED))


func refresh() -> void:
	if not _tracker or not has_objective():
		return
	var palace := get_tree().get_first_node_in_group(&"palace_quest")
	if palace and bool(palace.get("_inside")) and not RitualState.get_flag(RitualState.SANCTUARY_DISCOVERED):
		return  # the palace quest owns the tracker while the player is in its grounds
	var boss := get_tree().get_first_node_in_group(&"ritual_boss")
	if RitualState.defeated() or RitualState.get_flag(RitualState.TRAPPED):
		_tracker.present("")
		return
	if RitualState.get_flag(RitualState.CIRCLE_ACTIVE):
		_tracker.present("Lure the Drekavac into the binding circle", -1.0, "The circle pulls at it. Keep it chasing you across the centre.")
		return
	if RitualState.get_flag(RitualState.BLOOD_POURED):
		if boss and boss.creature_has_arrived():
			var done := RitualState.pillar_progress()
			var lines := PackedStringArray(["Wake the guardians while it hunts you"])
			var names := ["The Eye, that it may witness", "The Hand, that it may take", "The Heart, that it may remember"]
			for i in 3:
				lines.append("[s]%s[/s]" % names[i] if i < done else names[i])
			_tracker.present_checklist("\n".join(lines))
		else:
			var where: String = ["It answers from across the river.", "It has crossed the river.", "It is climbing the mountain.", "It is here."][clampi(RitualState.lure_stage(), 0, 3)]
			_tracker.present("Something answers the Last Cry", -1.0, where + " The guardians wake only when it is near.")
		return
	if RitualState.get_flag(RitualState.CROSS_PLACED):
		if RitualState.has_blood():
			_tracker.present("Release the Last Cry", -1.0, "Pour the blood into the basin of the altar.")
		else:
			_tracker.present("The altar waits for the blood")
		return
	if RitualState.get_flag(RitualState.SANCTUARY_DISCOVERED):
		if RitualState.has_cross():
			_tracker.present("Place the cross where the stone accepts it")
		else:
			_tracker.present("The altar is incomplete", -1.0, "Something shaped like a small cross belongs in the headstone.")
		return
	if not RitualState.get_flag(RitualState.INSTRUCTIONS_READ):
		_tracker.present("Find out what the blood is for", -1.0, "The alchemist kept his notes close to his specimens.")
		return
	var on_mountain := _player and (_player as Node3D).global_position.x < 20.0
	_tracker.present("Take the blood to the Forgotten Sanctuary", -1.0,
		"Follow the trail on your map up the mountain." if on_mountain else "Cross the river and climb the mountain trail marked on your map.")
