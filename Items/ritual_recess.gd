extends Area3D

@export var item_id: StringName
@export var item_label: String

@onready var offering: Node3D = $Offering
@onready var engraving: Label3D = $Engraving
var filled := false


func _ready() -> void:
	add_to_group(&"party_quest")


func interaction_prompt(key_label: String) -> String:
	if filled:
		return "%s in place" % item_label
	if AdventureInventory.find(item_id) < 0:
		return "Find the %s" % item_label.to_lower()
	return "%s  Place %s" % [key_label, item_label]


func interact(player: CharacterBody3D) -> void:
	if filled:
		return
	var slot := AdventureInventory.find(item_id)
	if slot < 0:
		player.show_interaction_message(interaction_prompt(""))
		return
	if item_id == AdventureInventory.PHOTO_QUEST:
		var photo := AdventureInventory.photo_texture()
		if not photo:
			player.show_interaction_message("Bring a photo of Baba Roga stirring her pot.")
			return
		var print_mesh: MeshInstance3D = $Offering/Image
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_texture = photo
		print_mesh.material_override = material
		var print_size := (print_mesh.mesh as QuadMesh).size
		var photo_size := photo.get_size()
		var fit := minf(print_size.x / photo_size.x, print_size.y / photo_size.y)
		print_mesh.scale = Vector3(photo_size.x * fit / print_size.x, photo_size.y * fit / print_size.y, 1.0)
	AdventureInventory.consume(slot)
	filled = true
	offering.show()
	engraving.modulate = Color(0.53, 0.84, 1.0)
	player._refresh_inventory()
	player.show_interaction_message("%s placed." % item_label)


func party_state() -> Array:
	return [filled]


func apply_party_state(state: Array) -> void:
	if state[0] and not filled:
		var slot := AdventureInventory.find(item_id)
		if slot >= 0:
			AdventureInventory.consume(slot)
		filled = true
		offering.show()
		engraving.modulate = Color(0.53, 0.84, 1.0)
