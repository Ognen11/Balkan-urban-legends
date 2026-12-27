extends Node3D
## The Christmas table: make it look like the photo above it, and the one who is missing comes home.
## A thing at the right place lights its candle. With all three lit the fourth chair slides out and the monster sits
## down. It stays while a candle burns, and they go out one by one, until the bell stands at its plate.
## In co-op the leader's table decides and the others follow party_state(). The monster listens to the signals.

signal wrong_place(at: Vector3)
signal table_ready
signal candles_out
signal bell_placed
signal finished
signal goal_changed

enum Stage { SEARCH, READY, OUT, BELL, DONE }

const THINGS: Array[StringName] = [&"family_pipe", &"red_scarf", &"wooden_horse", &"church_bell"]
const NAMES := ["Pipe", "Red scarf", "Wooden horse", "Bell"]
const FOURTH := 3
## Seconds until each of the three candles goes out, counted from when the monster sits down.
const BURN := [65.0, 90.0, 115.0]
const RELIT := 70.0
## The door opens again after this long even if nobody says that the monster is dead.
const LONGEST_DEATH := 45.0
const EMPTY_AT := 12.0
const SOUNDS := "res://KarakundzulaVillage/Sounds/%s.wav"
const PHOTO := "res://KarakundzulaVillage/Photo/family_%d.jpg"

@export var door: Node3D
@export var chair: Node3D
## How far the fourth chair moves, in the table's own directions.
@export var chair_out := Vector3(0, 0, 0.3)

@onready var seat: Marker3D = $Seat
@onready var bell: Node3D = $Bell
@onready var candle: Node3D = $Candle3
@onready var _picture: MeshInstance3D = $Picture

var stage := Stage.SEARCH
var placed := [false, false, false]
var lit := [false, false, false]
var _left := [0.0, 0.0, 0.0]
var _wrongs := [0, 0]  # how many so far, and where the last one was
var _death_time := 0.0
var _print := 0
var _next_print := 0
var _print_wait := 0.0
var _bell_rung := false
var _found := false
var _chair_home: Vector3
var _players: Array[AudioStreamPlayer3D] = []


func _ready() -> void:
	add_to_group(&"christmas_table")
	add_to_group(&"party_quest")
	for i in 4:
		get_node("Place%d" % i).seat = i
		_flame(i).hide()
		if i < FOURTH:
			get_node("Thing%d" % i).hide()
	bell.hide()
	_chair_home = chair.position


# ---------- what players do ----------
func prompt(place: int, key: String) -> String:
	if place == FOURTH:
		if stage == Stage.READY and AdventureInventory.find(THINGS[FOURTH]) >= 0:
			return "%s  Place Bell" % key
		return "Something belongs here" if stage == Stage.READY else "Nobody sits here"
	if stage >= Stage.BELL:
		return ""
	if placed[place]:
		return "" if lit[place] else "%s  Light the candle" % key
	var thing := _thing_of(_local_player())
	if thing >= 0:
		return "%s  Place %s here" % [key, NAMES[thing]]
	return "Choose something in your hand" if _carried() > 0 else "Someone's place. Look at the photo"


func use(place: int, player: CharacterBody3D) -> void:
	if not _deciding() or stage >= Stage.BELL:
		return
	if place == FOURTH:
		if stage == Stage.READY and AdventureInventory.find(THINGS[FOURTH]) >= 0:
			_spend(FOURTH)
			_enter(Stage.BELL)
		return
	if placed[place]:
		if lit[place]:
			return
		lit[place] = true
		_left[place] = RELIT
		_sound("candle_light", place)
	else:
		var thing := _thing_of(player)
		if thing < 0:
			return
		if thing != place:
			_wrongs = [_wrongs[0] + 1, place]
			_blow_out(place)
			return
		_spend(thing)
		placed[place] = true
		lit[place] = true
		_sound("candle_light", place)
	_show_places()
	goal_changed.emit()
	if stage != Stage.READY and not lit.has(false):
		_enter(Stage.READY)


## The monster calls this on the leader's game when its head hits the plate.
func monster_burned() -> void:
	if _deciding() and stage == Stage.BELL:
		_enter(Stage.DONE)


func is_burning() -> bool:
	return stage == Stage.READY


## What the player should do now: text, progress and hint for set_objective_text().
func goal() -> Array:
	match stage:
		Stage.SEARCH:
			if not _found:
				return ["Find the family's Christmas table", -1.0, "Look in the houses with lit windows"]
			var count := placed.count(true)
			return ["Set the table like the photo: %d/3" % count, count / 3.0, "Their things are in other houses with lit windows"]
		Stage.READY:
			return ["Bring the bell to the fourth place", -1.0, "It is by the church door. Keep a candle burning"]
		Stage.OUT:
			return ["Light the three candles again", lit.count(true) / 3.0, "It gets up when they are all out"]
	return ["Stay away from the fire", -1.0, ""]


# ---------- the evening ----------
func _enter(next: Stage) -> void:
	stage = next
	match stage:
		Stage.READY:
			_left = BURN.duplicate()
			_flame(FOURTH).show()
			_slide_chair()
			_change_print(1)
			table_ready.emit()
		Stage.OUT:
			_flame(FOURTH).hide()
			candles_out.emit()
		Stage.BELL:
			bell.show()
			_sound("bell", FOURTH)
			_death_time = 0.0
			if _deciding() and door:
				if door.is_open:
					door._set_open(false, false, true)
				door.locked = true
			bell_placed.emit()
		Stage.DONE:
			lit = [false, false, false]
			for i in 4:
				_flame(i).hide()
			_change_print(2)
			_sound("rooster", FOURTH, 6.0, 90.0)
			if _deciding() and door:
				door.locked = false
			finished.emit()
	_show_places()
	goal_changed.emit()


func _process(delta: float) -> void:
	var player := _local_player()
	if not player:
		return
	if stage == Stage.READY:
		for i in FOURTH:
			if lit[i]:
				_left[i] -= delta
				# A candle about to go out burns low, so there is time to see it.
				_flame(i).scale = Vector3.ONE * clampf(_left[i] / 12.0, 0.35, 1.0)
				if _left[i] <= 0.0 and _deciding():
					lit[i] = false
					_sound("candle_out", i)
					_show_places()
					goal_changed.emit()
		if _deciding() and not lit.has(true):
			_enter(Stage.OUT)
	elif stage == Stage.BELL and _deciding():
		_death_time += delta
		if _death_time > LONGEST_DEATH:
			_enter(Stage.DONE)
	var apart := player.global_position.distance_to(seat.global_position)
	if not _found and apart < 5.5:
		_found = true
		goal_changed.emit()
	if stage == Stage.DONE and not _bell_rung and apart > EMPTY_AT:
		_bell_rung = true
		_sound("bell", FOURTH, 4.0, 60.0)
	if _next_print != _print:
		# It changes while nobody looks at it, or after a while if they keep looking.
		_print_wait += delta
		var camera := get_viewport().get_camera_3d()
		var looking := camera and -camera.global_basis.z.dot(camera.global_position.direction_to(_picture.global_position)) > 0.55
		if not looking or _print_wait > 7.0:
			_print = _next_print
			var paper: StandardMaterial3D = _picture.get_active_material(0).duplicate()
			paper.albedo_texture = load(PHOTO % _print)
			paper.emission_texture = paper.albedo_texture
			_picture.material_override = paper


func _blow_out(place: int) -> void:
	var flame := _flame(place)
	flame.scale = Vector3.ONE
	flame.show()
	_sound("candle_light", place)
	wrong_place.emit(get_node("Place%d" % place).global_position)
	await get_tree().create_timer(0.7, false).timeout
	if not lit[place]:
		flame.hide()
		_sound("candle_out", place)


func _slide_chair() -> void:
	if chair.position.is_equal_approx(_chair_home + chair_out):
		return
	_sound("chair", FOURTH)
	create_tween().tween_property(chair, "position", _chair_home + chair_out, 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _change_print(which: int) -> void:
	_next_print = which
	_print_wait = 0.0


func _show_places() -> void:
	for i in FOURTH:
		get_node("Thing%d" % i).visible = placed[i]
		_flame(i).visible = lit[i]
		if stage != Stage.READY:
			_flame(i).scale = Vector3.ONE


func _flame(place: int) -> Node3D:
	return get_node("Candle%d/Flame" % place)


func _sound(clip: String, place: int, volume := -4.0, distance := 22.0) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = load(SOUNDS % clip)
	player.bus = &"SFX"
	player.volume_db = volume
	player.unit_size = 4.0
	player.max_distance = distance
	add_child(player)
	player.global_position = get_node("Place%d" % place).global_position
	player.finished.connect(player.queue_free)
	player.play()


# ---------- things and players ----------
func _local_player() -> CharacterBody3D:
	for player: CharacterBody3D in get_tree().get_nodes_in_group(&"player"):
		if not player.online_replica:
			return player
	return null


## The thing in this player's hand, or the only one they can carry in. -1 when they have to choose.
func _thing_of(player: CharacterBody3D) -> int:
	if not player:
		return -1
	var held := THINGS.find(player.caretaker.held_item)
	if held >= 0 and held != FOURTH and AdventureInventory.find(THINGS[held]) >= 0:
		return held
	if _carried() == 1:
		for i in FOURTH:
			if AdventureInventory.find(THINGS[i]) >= 0:
				return i
	return -1


func _carried() -> int:
	var count := 0
	for i in FOURTH:
		count += int(AdventureInventory.find(THINGS[i]) >= 0)
	return count


func _spend(thing: int) -> void:
	var slot := AdventureInventory.find(THINGS[thing])
	if slot >= 0:
		AdventureInventory.consume(slot)
	var player := _local_player()
	if player:
		player._refresh_inventory()


func _deciding() -> bool:
	return Party.members.is_empty() or Party.is_leader()


# ---------- co-op ----------
func party_state() -> Array:
	return [stage, placed.duplicate(), lit.duplicate(), _wrongs.duplicate()]


func apply_party_state(state: Array) -> void:
	for i in FOURTH:
		if state[1][i] and not placed[i]:
			_spend(i)
		if state[2][i] and not lit[i]:
			_left[i] = RELIT
			_sound("candle_light", i)
		elif lit[i] and not state[2][i]:
			_sound("candle_out", i)
	placed = state[1].duplicate()
	lit = state[2].duplicate()
	if state[3][0] != _wrongs[0]:
		_wrongs = state[3].duplicate()
		_blow_out(_wrongs[1])
	_show_places()
	goal_changed.emit()
	if state[0] != stage:
		if state[0] == Stage.BELL:
			_spend(FOURTH)
		_enter(state[0])
