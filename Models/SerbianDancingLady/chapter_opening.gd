extends Node3D
## The first minutes of the Serbian Dancing Lady chapter.
##
## 0. The player's phone brings a video from an unknown number: she dances, turns
##    to whoever is filming and runs them down (Models/Phone/phone_video_cutscene.gd).
## 1. The restaurant is the one lit, readable place in town: a blade sign over
##    the pavement, warm light spilling out of the door and windows, and a road
##    sign at the end of the entry road that names it.
## 2. On the way, her song carries down the side street and she is seen dancing
##    across the intersection. When the player comes closer she stops, stares,
##    and walks off. No chase yet: the player gets time to take it in.
## 3. The hammer explains itself, and the first gramophone the player reaches
##    with it shows the swing.
## She is handed back to her normal AI once the player has the hammer, or after
## a while if they wander off instead.

const PhoneVideoCutscene := preload("res://Models/Phone/phone_video_cutscene.gd")
const OUTDOOR_LIGHT_MASK := ~((1 << 17) | (1 << 18) | (1 << 13))
const SIGN_BROWN := Color(0.30, 0.17, 0.09)
const SIGN_CREAM := Color(0.96, 0.90, 0.78)

## Where she dances for the first glimpse: the crossing of the entry road and
## the residential street, straight ahead of the player at the junction.
const GLIMPSE_POINT := Vector3(-61.6, 0.0, 35.2)
const GLIMPSE_EXIT := Vector3(-47.5, 0.0, 34.6)
const GLIMPSE_STOP_DISTANCE := 17.0
const STARE_TIME := 1.9
const GONE_TIMEOUT := 80.0
const RELEASE_GRACE := 22.0
const ROAD_SIGN_POINT := Vector3(-54.35, 0.27, 57.3)

const HAMMER_MESSAGE := "Sledgehammer. Her song comes from the gramophones. Follow the music and smash them. Equip it from the inventory, then %s to swing."
const HAMMER_HINT_EQUIP := "Equip the sledgehammer from your inventory to smash the gramophone."
const HAMMER_HINT_SWING := "%s to smash the gramophone."

enum Glimpse { OFF, DANCING, STARING, LEAVING, GONE, RELEASED }

var _city: Node3D
var _player: CharacterBody3D
var _lady: CharacterBody3D
var _glimpse := Glimpse.OFF
var _glimpse_time := 0.0
var _phase_time := 0.0
var _hint_shown := false
var _hint_left := 0.0
var _music_reach := 40.0
var _fill: OmniLight3D
var _video: PhoneVideoCutscene

## The campaign or party that has already had the video, so that a retry does not play it again.
static var _video_shown_to := ""


func setup(city: Node3D, player: CharacterBody3D) -> void:
	_city = city
	_player = player
	_lady = city.get_node_or_null(^"CharacterBody3D") as CharacterBody3D
	var restaurant := city.get_node_or_null(^"Restaurant") as Node3D
	if restaurant:
		_light_restaurant(restaurant)
		_explain_hammer(restaurant)
	_add_road_sign()
	_add_crossing_lamp()
	if _should_play_video():
		_play_video()
	if _should_stage_glimpse():
		_start_glimpse()


# ---------------------------------------------------------------- the video message

## Everyone in a party gets the video, on their own phone.
func _should_play_video() -> bool:
	return _nothing_done_yet() and _video_shown_to != _playthrough()


func _playthrough() -> String:
	return "party %s" % Party.code if Party.in_game() else "solo %s" % AdventureInventory._campaign_id


func _play_video() -> void:
	_video_shown_to = _playthrough()
	_video = PhoneVideoCutscene.new()
	_video.name = "PhoneVideoCutscene"
	add_child(_video)
	_video.play(_player)


# ---------------------------------------------------------------- restaurant

func _light_restaurant(restaurant: Node3D) -> void:
	var beacon := Node3D.new()
	beacon.name = "OpeningBeacon"
	restaurant.add_child(beacon)
	_blade_sign(beacon)
	for light: Light3D in beacon.find_children("*", "Light3D", true, false):
		light.light_cull_mask &= OUTDOOR_LIGHT_MASK


## A lit blade sign that sticks out over the pavement, readable along the road
## from both directions. It uses the objective's name: RESTAURANT.
func _blade_sign(parent: Node3D) -> void:
	var sign_root := Node3D.new()
	sign_root.name = "BladeSign"
	sign_root.position = Vector3(5.9, 0.0, 4.4)
	parent.add_child(sign_root)
	var pole := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.07
	tube.bottom_radius = 0.09
	tube.height = 5.6
	tube.material = _metal()
	pole.mesh = tube
	pole.position = Vector3(0, 2.8, 0)
	sign_root.add_child(pole)
	var body := StaticBody3D.new()
	body.name = "PoleCollision"
	body.add_to_group(&"street_obstacle")
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.12
	cylinder.height = 3.0
	shape.shape = cylinder
	shape.position = Vector3(0, 1.5, 0)
	body.add_child(shape)
	sign_root.add_child(body)
	# The box faces east and west, along the road.
	var box := MeshInstance3D.new()
	var cabinet := BoxMesh.new()
	cabinet.size = Vector3(0.32, 0.95, 2.6)
	cabinet.material = _metal()
	box.mesh = cabinet
	box.position = Vector3(0, 4.75, 0)
	sign_root.add_child(box)
	var face_material := StandardMaterial3D.new()
	face_material.albedo_color = Color(0.34, 0.08, 0.06)
	face_material.emission_enabled = true
	face_material.emission = Color(0.6, 0.1, 0.06)
	face_material.emission_energy_multiplier = 1.8
	for side in [-1.0, 1.0]:
		var face := MeshInstance3D.new()
		var panel := QuadMesh.new()
		panel.size = Vector2(2.45, 0.82)
		panel.material = face_material
		face.mesh = panel
		face.position = Vector3(side * 0.165, 4.75, 0)
		face.rotation.y = side * PI * 0.5
		sign_root.add_child(face)
		var label := Label3D.new()
		label.text = "RESTAURANT"
		label.font_size = 96
		label.outline_size = 0
		label.pixel_size = 0.0042
		label.modulate = Color(1.0, 0.9, 0.66) * 1.6
		label.double_sided = false
		label.shaded = false
		label.position = Vector3(side * 0.172, 4.78, 0)
		label.rotation.y = side * PI * 0.5
		sign_root.add_child(label)
	var glow := OmniLight3D.new()
	glow.position = Vector3(0, 4.3, 0)
	glow.light_color = Color(1.0, 0.45, 0.32)
	glow.light_energy = 0.9
	glow.omni_range = 5.0
	sign_root.add_child(glow)


func _explain_hammer(restaurant: Node3D) -> void:
	var hammer := restaurant.get_node_or_null(^"SledgehammerPickup")
	if hammer and "pickup_message" in hammer:
		hammer.pickup_message = HAMMER_MESSAGE % _swing_key()


func _swing_key() -> String:
	var controller := get_node_or_null(^"/root/Controller")
	if controller and controller.has_method(&"pick"):
		return str(controller.pick("left-click", "RT"))
	return "left-click"


# ---------------------------------------------------------------- road sign

## A brown Serbian-style direction sign at the end of the entry road: the first
## thing the player reads, pointing right toward the lit restaurant.
func _add_road_sign() -> void:
	var road_sign := Node3D.new()
	road_sign.name = "RestaurantRoadSign"
	add_child(road_sign)
	road_sign.global_position = _ground(ROAD_SIGN_POINT)
	# Turned to face the player walking up the entry road.
	road_sign.rotation.y = -0.41
	var post := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.035
	tube.bottom_radius = 0.035
	tube.height = 2.6
	tube.material = _metal()
	post.mesh = tube
	post.position = Vector3(0, 1.3, 0)
	road_sign.add_child(post)
	var board := MeshInstance3D.new()
	var plate := BoxMesh.new()
	plate.size = Vector3(1.55, 0.46, 0.03)
	var brown := StandardMaterial3D.new()
	brown.albedo_color = SIGN_BROWN
	brown.roughness = 0.5
	# Road signs are retroreflective: a faint glow keeps the board readable at night.
	brown.emission_enabled = true
	brown.emission = SIGN_BROWN
	brown.emission_energy_multiplier = 0.6
	plate.material = brown
	board.mesh = plate
	board.position = Vector3(0.55, 2.25, 0.05)
	road_sign.add_child(board)
	var cream := StandardMaterial3D.new()
	cream.albedo_color = SIGN_CREAM
	cream.roughness = 0.4
	cream.emission_enabled = true
	cream.emission = SIGN_CREAM
	cream.emission_energy_multiplier = 0.5
	var label := Label3D.new()
	label.text = "RESTAURANT"
	label.font_size = 64
	label.pixel_size = 0.0032
	label.outline_size = 0
	label.modulate = SIGN_CREAM
	label.double_sided = false
	label.position = Vector3(0.36, 2.29, 0.067)
	road_sign.add_child(label)
	var line := Label3D.new()
	line.text = "DOMAĆA KUHINJA  30 m"
	line.font_size = 30
	line.pixel_size = 0.0032
	line.outline_size = 0
	line.modulate = SIGN_CREAM
	line.double_sided = false
	line.position = Vector3(0.36, 2.12, 0.067)
	road_sign.add_child(line)
	# Arrow pointing east, toward the restaurant.
	var shaft := MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(0.18, 0.06, 0.006)
	bar.material = cream
	shaft.mesh = bar
	shaft.position = Vector3(1.0, 2.25, 0.068)
	road_sign.add_child(shaft)
	var head := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(0.2, 0.14, 0.006)
	prism.material = cream
	head.mesh = prism
	head.position = Vector3(1.16, 2.25, 0.068)
	head.rotation.z = -PI * 0.5
	road_sign.add_child(head)


## A lamp hung on a wire over the crossing where she is first seen, so she is
## lit in the middle of the road rather than lost between two streetlights.
func _add_crossing_lamp() -> void:
	var lamp_root := Node3D.new()
	lamp_root.name = "CrossingLamp"
	add_child(lamp_root)
	var center := Vector3(GLIMPSE_POINT.x, 6.6, GLIMPSE_POINT.z)
	lamp_root.global_position = center
	var wire_material := StandardMaterial3D.new()
	wire_material.albedo_color = Color(0.05, 0.05, 0.05)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.22, 0.16, 0.11)
	wood.roughness = 0.9
	# Two old wooden poles on opposite corners carry the wire.
	for corner in [Vector3(-56.0, 0.0, 41.6), Vector3(-67.6, 0.0, 28.6)]:
		var foot := _ground(corner)
		var pole := MeshInstance3D.new()
		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.09
		trunk.bottom_radius = 0.12
		trunk.height = 7.3
		trunk.material = wood
		pole.mesh = trunk
		lamp_root.add_child(pole)
		pole.global_position = foot + Vector3.UP * 3.65
		var body := StaticBody3D.new()
		body.add_to_group(&"street_obstacle")
		var shape := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = 0.13
		cylinder.height = 2.4
		shape.shape = cylinder
		body.add_child(shape)
		lamp_root.add_child(body)
		body.global_position = foot + Vector3.UP * 1.2
		var top := foot + Vector3.UP * 7.1
		var span := top - center
		var wire := MeshInstance3D.new()
		var cable := CylinderMesh.new()
		cable.top_radius = 0.012
		cable.bottom_radius = 0.012
		cable.height = span.length()
		cable.radial_segments = 4
		cable.rings = 0
		cable.material = wire_material
		wire.mesh = cable
		lamp_root.add_child(wire)
		wire.global_position = center + span * 0.5
		# Cylinders run along Y: point Y along the wire.
		var along := span.normalized()
		var side_axis := along.cross(Vector3.UP).normalized()
		wire.global_basis = Basis(side_axis, along, side_axis.cross(along).normalized())
	var shade := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.06
	cone.bottom_radius = 0.26
	cone.height = 0.22
	cone.material = _metal()
	shade.mesh = cone
	lamp_root.add_child(shade)
	var bulb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.08
	sphere.height = 0.16
	var hot := StandardMaterial3D.new()
	hot.albedo_color = Color(1.0, 0.86, 0.66)
	hot.emission_enabled = true
	hot.emission = Color(1.0, 0.86, 0.66)
	hot.emission_energy_multiplier = 4.0
	sphere.material = hot
	bulb.mesh = sphere
	bulb.position = Vector3(0, -0.12, 0)
	lamp_root.add_child(bulb)
	var light := SpotLight3D.new()
	light.position = Vector3(0, -0.15, 0)
	light.rotation.x = -PI * 0.5
	light.light_color = Color(1.0, 0.84, 0.62)
	light.light_energy = 7.0
	light.spot_range = 10.5
	light.spot_angle = 52.0
	light.spot_attenuation = 0.7
	light.shadow_enabled = true
	light.light_cull_mask &= OUTDOOR_LIGHT_MASK
	lamp_root.add_child(light)
	# A faint beam through the rain: whoever stands under it is on a stage.
	var beam := MeshInstance3D.new()
	beam.name = "Beam"
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.12
	beam_mesh.bottom_radius = 2.5
	beam_mesh.height = 6.3
	beam_mesh.cap_top = false
	beam_mesh.cap_bottom = false
	beam_mesh.radial_segments = 24
	var haze := ShaderMaterial.new()
	haze.shader = _beam_shader()
	beam_mesh.material = haze
	beam.mesh = beam_mesh
	beam.position = Vector3(0, -3.3, 0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp_root.add_child(beam)


# ---------------------------------------------------------------- first glimpse

func _should_stage_glimpse() -> bool:
	if not _lady or not _lady.has_method(&"release_to_patrol"):
		return false
	if Party.in_game() and not Party.is_leader():
		return false
	return _nothing_done_yet()


## False after a retry or a reopened save from further into the chapter.
func _nothing_done_yet() -> bool:
	if _player.has_inventory_item(&"sledgehammer"):
		return false
	for gramophone in get_tree().get_nodes_in_group(&"gramophone"):
		if gramophone.broken:
			return false
	return true


func _start_glimpse() -> void:
	_lady.scripted = true
	_lady.velocity = Vector3.ZERO
	_lady.global_position = _ground(GLIMPSE_POINT) + Vector3.UP * 0.05
	_lady.reset_physics_interpolation()
	_lady.rotation.y = atan2(0.0, -1.0)  # facing south, down the entry road
	_lady.animation_player.play(_lady.DANCE, 0.0)
	_lady.animation_player.speed_scale = 1.0
	_lady.animation_player.animation_finished.connect(_on_lady_animation_finished)
	_lady._set_dance_glow(true)
	# A pale key light that only touches her, so her dress reads from the junction
	# while the street around her stays dark.
	_fill = OmniLight3D.new()
	_fill.name = "GlimpseFill"
	_fill.position = Vector3(0.0, 1.7, -1.6)
	_fill.light_color = Color(0.82, 0.88, 1.0)
	_fill.light_energy = 2.8
	_fill.omni_range = 4.0
	_fill.light_cull_mask = _lady.DANCE_UPLIGHT_LAYER
	_fill.light_indirect_energy = 0.0
	_lady.add_child(_fill)
	# Let the song carry a little further down the road than usual.
	_music_reach = _lady.dance_music.max_distance
	_lady.dance_music.max_distance = 58.0
	_lady.dance_music.play()
	_glimpse = Glimpse.DANCING
	_phase_time = 0.0
	AdventureInventory.item_added.connect(_on_item_added)


func _on_lady_animation_finished(animation: StringName) -> void:
	if _glimpse == Glimpse.DANCING and animation == _lady.DANCE:
		_lady.animation_player.play(_lady.DANCE, 0.0)


func _on_item_added(item_id: StringName) -> void:
	if item_id == &"sledgehammer" and _glimpse in [Glimpse.GONE, Glimpse.LEAVING, Glimpse.STARING, Glimpse.DANCING]:
		_release_lady()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	_update_hammer_hint(delta)
	if is_instance_valid(_video):
		return  # she keeps dancing at the crossing until the player can walk there
	if _glimpse == Glimpse.OFF or _glimpse == Glimpse.RELEASED:
		return
	_glimpse_time += delta
	_phase_time += delta
	var feet := _player.global_position - Vector3.UP
	var gap := (feet - _lady.global_position).slide(Vector3.UP)
	match _glimpse:
		Glimpse.DANCING:
			if gap.length() < GLIMPSE_STOP_DISTANCE:
				_begin_stare()
			elif _glimpse_time > 40.0 and not _lady._visible_to_player(_lady.global_position):
				# The player went another way. She quietly leaves the crossing.
				_begin_leaving()
		Glimpse.STARING:
			_lady.gaze_at(_player.global_position, smoothstep(0.0, 0.45, _phase_time))
			if _phase_time >= STARE_TIME or gap.length() < 6.0:
				_begin_leaving()
		Glimpse.LEAVING:
			_walk_away(delta)
		Glimpse.GONE:
			if _phase_time > GONE_TIMEOUT:
				_release_lady()


func _begin_stare() -> void:
	_glimpse = Glimpse.STARING
	_phase_time = 0.0
	# The song stops dead and she holds still, looking straight at the player.
	_lady.dance_music.stop()
	_lady._set_dance_glow(false)
	_lady.animation_player.pause()
	_lady.gaze_at(_player.global_position, 0.0)
	get_tree().call_group("world_audio", "play_effect_at", &"hiss", _lady.global_position + Vector3.UP * 1.5,
		&"Voice/Monster", -16.0, 30.0)


func _begin_leaving() -> void:
	_glimpse = Glimpse.LEAVING
	_phase_time = 0.0
	_lady.dance_music.stop()
	_lady._set_dance_glow(false)
	_lady._end_gaze()
	_lady.animation_player.play(_lady.WALK, 0.35)
	_lady.animation_player.speed_scale = _lady.walk_speed / _lady.WALK_CLIP_SPEED


func _walk_away(delta: float) -> void:
	var target := _ground(GLIMPSE_EXIT)
	var offset := (target - _lady.global_position).slide(Vector3.UP)
	var hidden: bool = not _lady._visible_to_player(_lady.global_position)
	if offset.length() < 0.4 or (hidden and _phase_time > 3.0):
		# Out of sight she is parked far below the town, so nothing of hers
		# (her song, her footsteps) gives her away until she is released.
		_lady.visible = false
		_lady.body_shape.disabled = true
		_remove_fill()
		_lady.global_position = GLIMPSE_EXIT + Vector3.DOWN * 60.0
		_lady.reset_physics_interpolation()
		_glimpse = Glimpse.GONE
		_phase_time = 0.0
		return
	_lady._face(offset, 1.0 - exp(-5.0 * delta))
	var step := offset.normalized() * minf(_lady.walk_speed * delta, offset.length())
	var next := _lady.global_position + step
	next.y = _ground(next).y + 0.05
	_lady.global_position = next


func _release_lady() -> void:
	if _glimpse == Glimpse.RELEASED or _glimpse == Glimpse.OFF:
		return
	_glimpse = Glimpse.RELEASED
	if _lady.animation_player.animation_finished.is_connected(_on_lady_animation_finished):
		_lady.animation_player.animation_finished.disconnect(_on_lady_animation_finished)
	_lady.dance_music.max_distance = _music_reach
	_remove_fill()
	if not _lady.visible:
		_lady.global_position = _hidden_street_point()
		_lady.reset_physics_interpolation()
	_lady.visible = true
	_lady.body_shape.disabled = false
	_lady.release_to_patrol(RELEASE_GRACE)


func _remove_fill() -> void:
	if is_instance_valid(_fill):
		_fill.queue_free()
	_fill = null


## A street point near the player that the player is not looking at.
func _hidden_street_point() -> Vector3:
	var center := Vector2(_player.global_position.x, _player.global_position.z)
	var behind := Vector3(_player.camera.global_basis.z.x, 0.0, _player.camera.global_basis.z.z)
	var direction := Vector2(behind.x, behind.z).normalized() if behind.length() > 0.01 else Vector2.DOWN
	for angle in [0.0, PI * 0.35, -PI * 0.35, PI * 0.7, -PI * 0.7]:
		var candidate: Vector3 = _city.nearby_street_point(center, direction.rotated(angle), 0.1)
		if candidate != Vector3.INF and not _lady._visible_to_player(candidate):
			return _ground(candidate) + Vector3.UP * 0.05
	return _ground(GLIMPSE_EXIT) + Vector3.UP * 0.05


# ---------------------------------------------------------------- first gramophone

func _update_hammer_hint(delta: float) -> void:
	if _hint_shown:
		return
	_hint_left -= delta
	if _hint_left > 0.0:
		return
	_hint_left = 0.25
	if not _player.has_inventory_item(&"sledgehammer"):
		return
	for gramophone: Node3D in get_tree().get_nodes_in_group(&"gramophone"):
		if gramophone.broken:
			_hint_shown = true
			return
	for gramophone: Node3D in get_tree().get_nodes_in_group(&"gramophone"):
		if gramophone.global_position.distance_to(_player.global_position) > 3.4:
			continue
		var equipped := AdventureInventory.item_at(AdventureInventory.equipped_slot) == &"sledgehammer"
		_player.show_interaction_message(HAMMER_HINT_SWING % _swing_key().capitalize() if equipped else HAMMER_HINT_EQUIP)
		if equipped:
			_hint_shown = true
		else:
			_hint_left = 6.0
		return


# ---------------------------------------------------------------- helpers

func _ground(point: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 3.0, point - Vector3.UP * 6.0, 1)
	if _lady:
		ray.exclude = [_lady.get_rid()]
	var hit := space.intersect_ray(ray)
	return hit.position if hit else point


static var _metal_material: StandardMaterial3D
static var _beam: Shader

## Additive haze, brightest where the cone faces the camera so its edges melt
## into the dark; it thins toward the ground.
static func _beam_shader() -> Shader:
	if not _beam:
		_beam = Shader.new()
		_beam.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(1.0, 0.82, 0.55);
uniform float strength = 0.1;
void fragment() {
	float facing = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	float fall = mix(1.0, 0.35, UV.y);
	ALBEDO = tint * strength * facing * fall;
}
"""
	return _beam

static func _metal() -> StandardMaterial3D:
	if not _metal_material:
		_metal_material = StandardMaterial3D.new()
		_metal_material.albedo_color = Color(0.17, 0.18, 0.19)
		_metal_material.metallic = 0.6
		_metal_material.roughness = 0.55
	return _metal_material
