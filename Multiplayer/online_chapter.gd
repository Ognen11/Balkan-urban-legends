extends Node

const PlayerScene := preload("res://player.tscn")
const Voice := preload("res://Multiplayer/proximity_voice.gd")
const PhoneCalls := preload("res://Multiplayer/phone_calls.gd")
const Probe := preload("res://Items/interaction_probe.gd")

var scene: Node3D
var local: CharacterBody3D
var monster: Node3D
var replicas: Dictionary = {}
var seen_at: Dictionary = {}
var voice: Node
var calls: PhoneCalls
var status: Label
var _timer := 0.0
var _world_pose := Transform3D.IDENTITY
var _has_world_pose := false
var _received_pause := false
var _photo_parts: Dictionary = {}
## Items given to this player while the bag was full: [id, name, key, message].
var _waiting_items: Array[Array] = []
## A friend's photo of Baba Roga, until there is room for it in the inventory.
var _waiting_photo: Texture2D
var _door_states: Dictionary = {}
var _quest_states: Dictionary = {}
var _hold_after: Dictionary = {}
## member: [pose to reach, seconds left]
var _poses: Dictionary = {}
const POSE_INTERVAL := 0.05
var _gear_claims := {&"headlamp": {}, &"sledgehammer": {}}


func _ready() -> void:
	scene = get_parent()
	var player_path: String = ["CharacterBody3D", "CharacterBody3D", "Player", "CharacterBody3D2"][Party.chapter]
	local = scene.get_node_or_null(player_path) as CharacterBody3D
	match Party.chapter:
		0:
			monster = get_tree().get_first_node_in_group(&"baba_roga")
		1:
			monster = scene.get_node_or_null("DrekavacCreature")
		2:
			monster = get_tree().get_first_node_in_group(&"karakundzula")
		3:
			monster = scene.get_node_or_null("CharacterBody3D")
	if not local:
		return
	local.camera.make_current()
	local.caretaker.action_played.connect(func(action: StringName): Party.send_game("observe", str(action)))
	if not Party.is_leader():
		local.whistled.connect(func(_origin: Vector3, _radius: float): Party.share_progress("whistle"))
	var party_index := Party.members.find(Party.player_id())
	var offset := local.global_transform.basis.x * 0.85 * float(party_index)
	var spawn: Vector3 = local.global_position + offset
	local.global_position = spawn
	local.reset_physics_interpolation()
	if not Party.is_leader() and monster:
		monster.set_physics_process(false)
		var timer := monster.get_node_or_null("ActivityTimer") as Timer
		if timer:
			timer.stop()
	voice = Voice.new()
	add_child(voice)
	calls = PhoneCalls.new()
	calls.name = "PhoneCalls"
	add_child(calls)
	calls.setup(self, local)
	Party.game_packet.connect(_receive)
	Party.lobby_changed.connect(_remove_departed)
	if Party.is_leader():
		AdventureInventory.item_added.connect(_share_quest_item)
		if scene.is_in_group(&"city_level"):
			for gramophone: Node3D in get_tree().get_nodes_in_group(&"gramophone"):
				var path := str(scene.get_path_to(gramophone))
				gramophone.instrument_broken.connect(func(): Party.send_game("shared", ["gramophone", path]))
	if not InputMap.has_action(&"push_to_talk"):
		var key := InputEventKey.new()
		key.physical_keycode = KEY_V
		InputMap.add_action(&"push_to_talk")
		InputMap.action_add_event(&"push_to_talk", key)
	var layer := CanvasLayer.new()
	layer.layer = 12
	add_child(layer)
	status = Label.new()
	# Top centre: the objective card already stands in the top left corner.
	status.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	status.offset_top = 6.0
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.add_theme_color_override("font_color", Color(0.90, 0.85, 0.76, 0.75))
	status.add_theme_color_override("font_shadow_color", Color.BLACK)
	status.add_theme_constant_override("shadow_offset_x", 1)
	status.add_theme_constant_override("shadow_offset_y", 2)
	status.add_theme_font_size_override("font_size", 15)
	layer.add_child(status)


func _physics_process(delta: float) -> void:
	if not local:
		return
	var transmitting: bool = local.health > 0 and Input.is_action_pressed(&"push_to_talk") and get_window().has_focus()
	voice.sample(transmitting)
	if not Party.is_leader() and is_instance_valid(local.captor) and not local.scripted_capture:
		local.update_struggle(delta)
	status.text = "Microphone live · monsters can hear you" if transmitting else "Hold %s to talk" % Controller.binding_label(&"push_to_talk", "V")
	if calls.phase == PhoneCalls.Phase.TALKING:
		status.text = "On a call with %s · %s" % [calls.name_of(calls.other), status.text]
	if local.health == 0:
		status.text = "Spectating · rejoin in the next chapter"
		for member: int in replicas:
			var player: CharacterBody3D = replicas[member]
			if player.health > 0 and player.visible:
				player.camera.make_current()
				break
		if Party.is_leader() and not _received_pause and _everyone_dead():
			_received_pause = true
			Party.retry_chapter()
	if _has_world_pose and is_instance_valid(monster):
		monster.global_transform = monster.global_transform.interpolate_with(_world_pose, 1.0 - exp(-14.0 * delta))
		if monster.has_method("follow_leader"):
			monster.follow_leader(delta)
	_glide_replicas(delta)
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = POSE_INTERVAL
	if _waiting_photo:
		_take_shared_photo()
	while not _waiting_items.is_empty() and AdventureInventory.has_space():
		_receive_item(_waiting_items.pop_front())
	var avatar: Node3D = local.caretaker
	var pose := [_own_pose(), avatar.observed_speed, avatar.observed_sprint,
		avatar.observed_crouch, avatar.hammer_equipped, avatar.headlamp_mode,
		local.head.rotation.x, local.health > 0, local.flashlight.mode,
		local.is_hiding() or is_instance_valid(local.pot_cutscene), local.is_peeking()]
	if local.has_raised_drekavac_cross():
		pose.append(local.DREKAVAC_CROSS)
	elif avatar.held_item != &"":
		pose.append(avatar.held_item)
	Party.send_game("pose", pose, 1)
	if Party.is_leader():
		if is_instance_valid(monster):
			var world := [monster.global_transform, monster.visible, _monster_animation()]
			if monster.has_method(&"party_state"):
				world.append(monster.party_state())
			elif monster.has_method(&"pose_state"):
				world.append_array([monster.voice_state(), monster.pose_state()])
			Party.send_game("world", world, 1)
		for recipient: int in replicas:
			var replica: CharacterBody3D = replicas[recipient]
			if is_instance_valid(replica.captor):
				Party.send_game("drag", [recipient, [replica.global_transform, replica.head.rotation.x]], 1)
		_sync_doors()
		_sync_quest_props()


## Poses arrive 20 times a second. The others glide from one to the next instead of jumping.
func _glide_replicas(delta: float) -> void:
	for member: int in _poses.keys():
		var player := replicas.get(member) as CharacterBody3D
		if not is_instance_valid(player) or is_instance_valid(player.captor):
			_poses.erase(member)
			continue
		var left: float = _poses[member][1]
		player.global_transform = player.global_transform.interpolate_with(_poses[member][0], clampf(delta / maxf(left, 0.001), 0.0, 1.0))
		if left <= delta:
			_poses.erase(member)
		else:
			_poses[member][1] = left - delta


## The wheelbarrow places its passenger on every machine, so there the pose carries where they look.
func _own_pose() -> Transform3D:
	if local.is_on_wheelbarrow() and local.wheelbarrow_role == &"ride":
		return local.global_transform.rotated_local(Vector3.UP, local.head.rotation.y)
	return local.global_transform


func _everyone_dead() -> bool:
	for member: int in Party.members:
		if member != Party.player_id() and (not replicas.has(member) or replicas[member].health > 0):
			return false
	return true


func _monster_animation() -> String:
	var animation := monster.get("animation_player") as AnimationPlayer
	return animation.current_animation if animation else ""


func _receive(command: String, sender: int, payload: Variant) -> void:
	match command:
		"pose":
			_update_replica(sender, payload)
		"observe":
			if replicas.has(sender):
				replicas[sender].caretaker.broadcast_action(StringName(payload))
		"noise":
			if Party.is_leader():
				_alert_monster(payload)
		"alarm":
			if Party.is_leader() and is_instance_valid(monster):
				if monster.has_method(&"hear_call"):
					monster.hear_call(payload)
				elif not monster.chasing:
					monster._hear_whistle(payload, INF)  # the Drekavac goes to a caller the way he goes to a whistle
		"progress":
			_apply_progress(sender, payload)
		"call":
			calls.receive(sender, payload)
		"voice":
			if replicas.has(sender) and not Party.muted_members.has(sender):
				voice.receive(replicas[sender], payload, calls.is_talking_to(sender))
		"world":
			if is_instance_valid(monster):
				_world_pose = payload[0]
				if not _has_world_pose:
					monster.global_transform = _world_pose
					monster.reset_physics_interpolation()
				_has_world_pose = true
				monster.visible = payload[1]
				if payload.size() > 3 and monster.has_method(&"apply_party_state"):
					var carrier: int = payload[3][1]
					monster.apply_party_state(payload[3][0], local if carrier == Party.player_id() else replicas.get(carrier), _world_pose.origin)
				var animation := monster.get("animation_player") as AnimationPlayer
				var clip: String = payload[2]
				if payload.size() > 4 and monster.has_method("echo_pose"):
					monster.echo_pose(clip, payload[4])
				elif animation and not monster.get(&"burial") and not clip.is_empty() and animation.current_animation != clip and animation.has_animation(clip):
					animation.play(clip, 0.15)
				if payload.size() > 3 and monster.has_method("echo_voice"):
					monster.echo_voice(payload[3])
		"interact", "hold":
			if Party.is_leader() and replicas.has(sender) and Time.get_ticks_msec() - int(seen_at[sender]) < 1000:
				_remote_interaction(sender, payload, command == "hold")
		"shared":
			_apply_shared(payload)
		"struggle":
			if Party.is_leader() and replicas.has(sender) and is_instance_valid(replicas[sender].captor):
				replicas[sender]._apply_struggle_direction(payload)
		"drag":
			if is_instance_valid(local.captor):
				local.global_transform = payload[0]
				local.head.rotation.x = payload[1]
		"battle":
			match payload[0]:
				"grab":
					if is_instance_valid(monster):
						local.begin_capture(monster)
				"seize":
					# No struggling out of this one: Drekavac's drag, or the Dancing Lady.
					if is_instance_valid(monster) and Party.chapter == 1:
						local.begin_drekavac_drag(monster)
					elif is_instance_valid(monster):
						local.begin_capture(monster, false)
				"knockdown":
					if is_instance_valid(monster):
						local.hit_by_drekavac_charge(monster, payload.size() < 2 or payload[1])
				"hurt":
					local.take_damage(payload[1])
				"sanity":
					local.change_mental_health(payload[1])
				"sighting":
					if is_instance_valid(monster):
						local.begin_sighting_focus(monster._sighting_focus_position)
				"bite":
					if is_instance_valid(local.captor):
						local.cut_to_bite_impact(false)
				"pot":
					if is_instance_valid(monster) and is_instance_valid(local.captor):
						monster.play_pot_cutscene(local)
				"release":
					local.global_transform = payload[1]
					local.end_capture()
				"death":
					local.end_capture()
					local.take_damage(local.health)


## A friend moved a shared objective along (Party.share_progress).
func _apply_progress(sender: int, data: Array) -> void:
	match data[0]:
		"camp":
			get_tree().call_group(&"shared_objectives", &"on_party_progress", true)
		"palace_flag":
			if data.size() == 2 and data[1] is String and data[1].length() < 64:
				PalaceState.set_flag(data[1])
				get_tree().call_group(&"palace_quest", &"refresh")
		"palace":
			var node := scene.get_node_or_null(NodePath(data[1])) if data.size() == 2 and data[1] is String else null
			if node and node.has_method(&"apply_party_use"):
				node.apply_party_use()
		"hide":
			if data.size() == 3 and data[1] is String and data[2] is int and Party.members.has(sender):
				var spot := scene.get_node_or_null(NodePath(data[1]))
				if spot and spot.is_in_group(&"hiding_spot"):
					spot.seat_friend(sender, data[2])
		"whistle":
			if Party.is_leader() and Party.chapter == 1 and is_instance_valid(monster) and replicas.has(sender):
				monster._hear_whistle(replicas[sender].head.global_position, local.WHISTLE_RADIUS)
		"photo":
			_receive_photo(sender, data)
		"last_dance":
			if scene.is_in_group(&"city_level"):
				scene.finish_last_dance()


func _receive_photo(sender: int, data: Array) -> void:
	if data.size() != 5 or not data[1] is String or not data[2] is int or not data[3] is int or not data[4] is PackedByteArray:
		return
	if data[3] not in range(1, Party.MAX_PHOTO_CHUNKS + 1) or data[2] not in range(data[3]):
		return
	if data[2] == 0:
		_photo_parts[sender] = []
	var parts: Array = _photo_parts.get(sender, [])
	if parts.size() != data[2]:
		return
	parts.append(data[4])
	if parts.size() < data[3]:
		return
	_photo_parts.erase(sender)
	var bytes := PackedByteArray()
	for part: PackedByteArray in parts:
		bytes.append_array(part)
	var image := Image.new()
	if image.load_jpg_from_buffer(bytes) != OK:
		return
	var photo := ImageTexture.create_from_image(image)
	if data[1] == "dance" and scene.is_in_group(&"city_level"):
		scene.receive_dance_photo(photo)
	elif data[1] == "baba_roga" and Party.chapter == 0:
		_waiting_photo = photo


func _take_shared_photo() -> void:
	if AdventureInventory.quest_complete(AdventureInventory.PHOTO_QUEST):
		_waiting_photo = null
	elif AdventureInventory.take(AdventureInventory.PHOTO_QUEST, "Photo of Baba Roga", "", null, _waiting_photo):
		_waiting_photo = null
		local._refresh_inventory()
		local.show_interaction_message("A friend sent you a photo of Baba Roga.")


func _update_replica(sender: int, pose: Array) -> void:
	if not Party.members.has(sender):
		return
	seen_at[sender] = Time.get_ticks_msec()
	var player := replicas.get(sender) as CharacterBody3D
	if not is_instance_valid(player):
		player = PlayerScene.instantiate()
		player.name = "Player_%d" % sender
		player.online_replica = true
		player.party_member_id = sender
		player.uses_headlamp = local.uses_headlamp
		player.flashlight_intensity_scale = local.flashlight_intensity_scale
		player.flashlight_low_range = local.flashlight_low_range
		player.transform = pose[0]
		scene.add_child(player)
		replicas[sender] = player
		player.reset_physics_interpolation()
		if is_instance_valid(local.hiding_spot):
			local.hiding_spot.tell_friends(local)  # they were still loading when this player got in
		if Party.is_leader():
			_door_states.clear()
			_quest_states.clear()
			for entry in AdventureInventory.slots:
				if entry.has("id"):
					_share_quest_item(entry["id"])
	if not is_instance_valid(player.captor):
		if player.is_on_wheelbarrow() and player.wheelbarrow_role == &"ride":
			_poses.erase(sender)  # the wheelbarrow carries its passenger
			player.head.rotation.y = angle_difference(player.global_rotation.y, pose[0].basis.get_euler().y)
		elif player.global_position.distance_squared_to(pose[0].origin) > 9.0:
			player.global_transform = pose[0]
			player.reset_physics_interpolation()
			_poses.erase(sender)
		else:
			_poses[sender] = [pose[0], POSE_INTERVAL * 1.1]
		player.head.rotation.x = clampf(pose[6], -1.49, 1.49)
		player.health = player.MAX_HEALTH if pose[7] else 0
		player.replica_hidden = pose[9]
		player.replica_peeking = pose[9] and pose[10]
		player.caretaker.visible = pose[7] and not pose[9]
	elif not pose[7] and is_instance_valid(player.dragging_captor):
		player.health = 0  # their own game says they died first, so Drekavac lets go
	player.caretaker.update_locomotion(clampf(pose[1], 0.0, 12.0), pose[2], pose[3])
	player.caretaker.hammer_equipped = pose[4]
	if player.uses_headlamp:
		player.caretaker.headlamp_mode = pose[5]
		player.caretaker.headlamp_pitch = player.head.rotation.x
	else:
		player.flashlight._set_mode(pose[8])
		player.caretaker.aim_flashlight(0.0 if pose[8] == 0 else 1.0, player.head.rotation.x)
	var held: StringName = pose[11] if pose.size() > 11 else &""
	player.caretaker.hold_item(held, player.head.rotation.x)
	player.show_replica_cross(held == player.DREKAVAC_CROSS)


func _remove_departed() -> void:
	if is_inside_tree():  # not when this player is the one leaving
		get_tree().call_group(&"hiding_spot", &"forget_departed")
	for member: int in replicas.keys():
		if not Party.members.has(member):
			var player: CharacterBody3D = replicas[member]
			if player.camera.current and is_instance_valid(local):
				local.camera.make_current()
			voice.forget(player)
			player.queue_free()
			replicas.erase(member)
			seen_at.erase(member)


func _alert_monster(origin: Vector3) -> void:
	if is_instance_valid(monster):
		monster.hear_voice(origin, 15.0)


func _remote_interaction(sender: int, path: String, holding: bool) -> void:
	var node := scene.get_node_or_null(NodePath(path))
	var player: CharacterBody3D = replicas[sender]
	if player.health <= 0 or not node:
		return
	if node.is_in_group(&"gramophone"):
		if not holding and _gear_claims[&"sledgehammer"].has(sender) and player.caretaker.hammer_equipped:
			var impact: Dictionary = player._sledgehammer_impact()
			if impact.get("collider") == node:
				node.strike_instrument(impact.shape)
		return
	# Letting go of the wheelbarrow never needs the player to look at it.
	if not holding and node.has_method("is_used_by") and node.is_used_by(player):
		node.interact(player)
		return
	var probe := Probe.new()
	probe.exclude(player.get_rid())
	if probe.target(player.camera, 2.75) != node:
		return
	if holding:
		var now := Time.get_ticks_msec()
		if node.is_in_group(&"party_quest") and node.has_method("hold_interact") and now >= int(_hold_after.get(sender, 0)):
			_hold_after[sender] = now + 92
			node.hold_interact(0.115)
		return
	if node.is_in_group(&"interactable_door"):
		node.interact(player)
	elif node.is_in_group(&"pickup"):
		claim_pickup(node, player, sender)
	elif node.is_in_group(&"party_exit") or node.is_in_group(&"party_quest"):
		node.interact(player)


func claim_pickup(pickup: Node3D, player: CharacterBody3D, recipient: int) -> void:
	if pickup.collected or not pickup.available:
		return
	var item: StringName = pickup.item_id
	var shared: bool = AdventureInventory.is_party_item(item)
	var city_gear := scene.is_in_group(&"city_level") and _gear_claims.has(item)
	if city_gear and _gear_claims[item].has(recipient):
		return
	if shared or recipient == Party.player_id():
		if not pickup.collect(player):
			return
	else:
		pickup._set_collected(true)
	if city_gear:
		_gear_claims[item][recipient] = true
	Party.send_game("shared", ["pickup", str(scene.get_path_to(pickup)), recipient, shared])
	get_tree().call_group(&"shared_objectives", &"on_party_progress")


func _sync_doors() -> void:
	for door: Node3D in get_tree().get_nodes_in_group(&"interactable_door"):
		var path := str(scene.get_path_to(door))
		var state := [door.is_open, door.locked, door.party_open_angle, str(door.party_manner)]
		if _door_states.get(path) != state:
			_door_states[path] = state
			Party.send_game("shared", ["door", path, state])


func _sync_quest_props() -> void:
	for prop: Node3D in get_tree().get_nodes_in_group(&"party_quest"):
		var path := str(scene.get_path_to(prop))
		var state: Array = prop.party_state()
		if _quest_states.get(path) != state:
			_quest_states[path] = state
			Party.send_game("shared", ["prop", path, state])


func _share_quest_item(item: StringName) -> void:
	if item == AdventureInventory.PHOTO_QUEST or not AdventureInventory.is_party_item(item):
		return
	var slot: int = AdventureInventory.find(item)
	if slot >= 0:
		var entry: Dictionary = AdventureInventory.slots[slot]
		Party.send_game("shared", ["quest_item", item, entry["name"], entry["key"]])
		local._refresh_inventory.call_deferred()


## Keeps an item until there is room for it, because it is already gone from the level.
func _receive_item(item: Array) -> void:
	if not AdventureInventory.has_space_for(item[0]) and not AdventureInventory.collected.has(item[2]):
		_waiting_items.append(item)
		local.show_interaction_message("Inventory full. Make room for: %s" % item[1])
	elif local.add_inventory_item(item[0], item[1], null, item[2]) and not item[3].is_empty():
		local.show_interaction_message(item[3])


func _apply_shared(data: Array) -> void:
	if data[0] == "quest_item":
		_receive_item([data[1], data[2], data[3], ""])
		return
	var node := scene.get_node_or_null(NodePath(data[1]))
	if not node:
		return
	match data[0]:
		"door":
			var state: Array = data[2]
			node.locked = state[1]
			if node.is_open != state[0]:
				node._set_open(state[0], false, false, state[2], StringName(state[3]) if state.size() > 3 else &"")
		"pickup":
			if not data[3] and data[2] == Party.player_id():
				_receive_item([node.item_id, node.display_name, AdventureInventory.source_key(node), node.pickup_message])
			if data[2] == Party.player_id() and not node.collected:
				local.take_in_hand(node, node.item_id)
			node._set_collected(true)
			get_tree().call_group(&"shared_objectives", &"on_party_progress")
		"gramophone":
			node.break_apart()
		"prop":
			node.apply_party_state(data[2])
			local._refresh_inventory()
