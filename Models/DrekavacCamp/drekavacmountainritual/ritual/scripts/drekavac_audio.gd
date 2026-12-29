extends Node3D
## The creature's throat during the final encounter. Its steps, joints and claws come with its movements
## (Models/Drekavac/drekavac_voice.gd); this only decides when it lets itself be heard while it hunts.

@export var boss_path: NodePath = ^"../../Gameplay/BossEncounterManager"
## Kept so that scenes which set it still load. The steps now follow the movement itself.
@export var step_distance := 1.15

var _growl_left := 9.0
var _boss: Node


func _ready() -> void:
	_boss = get_node_or_null(boss_path)


func _creature() -> CharacterBody3D:
	return _boss.creature if _boss and is_instance_valid(_boss.creature) else null


func growl(gain := 0.0) -> void:
	var c := _creature()
	if not c or c.is_screaming or not c.voice:
		return
	c.voice.growl(gain)
	_growl_left = randf_range(7.0, 14.0)


func breathe() -> void:
	var c := _creature()
	if c and c.voice:
		c.voice.breathe()


func _physics_process(delta: float) -> void:
	var c := _creature()
	if not c or not _boss.creature_audible() or not _boss.is_hunting():
		return
	var player: Node3D = _boss.player
	var distance := player.global_position.distance_to(c.global_position) if player else INF
	if distance > 40.0:
		return
	_growl_left -= delta
	if _growl_left <= 0.0:
		if distance < 7.0:
			breathe()
			_growl_left = randf_range(4.0, 7.0)
		else:
			growl(-2.0)
