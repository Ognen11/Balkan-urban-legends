extends Area3D

const OUTLINE := preload("res://Items/pickup_outline.gdshader")

@export var item_id: StringName = &"cigarette_box"
@export var display_name := "Cigarettes"
@export var pickup_message := ""
@export var available := true
## The smallest party this one is there for. Bigger parties find more.
@export var party_size := 1
@export var show_while_unavailable := false
@export var outline_model: Node3D
@export var outline_width := 0.006
var collected := false
var outline_material: ShaderMaterial
var outlined_meshes: Array[Node] = []

@onready var focus_highlight := get_node_or_null("FocusHighlight") as Node3D


func _ready() -> void:
	if outline_model:
		outlined_meshes = outline_model.find_children("*", "MeshInstance3D", true, false)
		outline_material = ShaderMaterial.new()
		outline_material.shader = OUTLINE
		outline_material.set_shader_parameter("width", outline_width)
	_set_collected(AdventureInventory.collected.has(AdventureInventory.source_key(self)))


func collect(player: CharacterBody3D) -> bool:
	if collected or not available or not player.add_inventory_item(item_id, display_name, self):
		return false
	_set_collected(true)
	if not pickup_message.is_empty():
		player.show_interaction_message(pickup_message)
	return true


func respawn() -> void:
	_set_collected(false)


func set_available(value: bool) -> void:
	available = value
	_set_collected(collected)


func set_pickup_focus(focused: bool) -> void:
	var highlight := focused and available and not collected
	if focus_highlight:
		focus_highlight.visible = highlight
	for mesh: MeshInstance3D in outlined_meshes:
		mesh.material_overlay = outline_material if highlight else null


func _set_collected(value: bool) -> void:
	collected = value
	set_pickup_focus(false)
	var here := not collected and maxi(Party.chapter_player_count, 1) >= party_size
	collision_layer = 128 if here and available else 0
	visible = here and (available or show_while_unavailable)
