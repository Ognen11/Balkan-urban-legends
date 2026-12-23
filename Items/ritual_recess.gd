extends Area3D

signal placed

const HeldItems := preload("res://Models/Player/held_items.gd")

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
		_show_photo(photo)
	AdventureInventory.consume(slot)
	restore()
	player._refresh_inventory()
	player.show_interaction_message("%s placed." % item_label)
	placed.emit()


## The offering is in the stone, as after a retry from a checkpoint.
func restore(photo: Texture2D = null) -> void:
	filled = true
	offering.show()
	engraving.modulate = Color(0.53, 0.84, 1.0)
	if photo:
		_show_photo(photo)


func placed_photo() -> Texture2D:
	var paper := offering.find_child("Image", true, false) as MeshInstance3D
	var material := paper.material_override as StandardMaterial3D if paper else null
	return material.albedo_texture if material else null


func _show_photo(photo: Texture2D) -> void:
	HeldItems.show_picture(offering.find_child("Image", true, false), photo, 0.8)


func party_state() -> Array:
	return [filled]


func apply_party_state(state: Array) -> void:
	if state[0] and not filled:
		var slot := AdventureInventory.find(item_id)
		if slot >= 0:
			AdventureInventory.consume(slot)
		restore()
