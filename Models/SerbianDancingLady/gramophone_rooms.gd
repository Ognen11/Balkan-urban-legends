extends RefCounted
## Gives every gramophone flat, and the hall that leads to it, a story of its own. The furniture was laid out
## by CityAssets/Interiors/BlenderSource/bake_gramophone_rooms.gd, in the building's own space. Runs after
## BuildingInteriors, whose paint it changes, and before GramophoneClues, which sets a candle by the door.

const LAYER := 1 << 17
const RANGE := 45.0
const ROOMS: Dictionary[StringName, PackedScene] = {
	&"Apartments3Story": preload("res://CityAssets/Interiors/GramophoneRooms/Apartments3Story.tscn"),
	&"Apartments5Story2": preload("res://CityAssets/Interiors/GramophoneRooms/Apartments5Story2.tscn"),
	&"3_Story": preload("res://CityAssets/Interiors/GramophoneRooms/3_Story.tscn"),
	&"Apartments3Story2": preload("res://CityAssets/Interiors/GramophoneRooms/Apartments3Story2.tscn"),
	&"Apartments5Story": preload("res://CityAssets/Interiors/GramophoneRooms/Apartments5Story.tscn"),
	&"2_Story_Double2": preload("res://CityAssets/Interiors/GramophoneRooms/2_Story_Double2.tscn"),
	&"Apartments5Story5": preload("res://CityAssets/Interiors/GramophoneRooms/Apartments5Story5.tscn"),
	&"Apartments3Story3": preload("res://CityAssets/Interiors/GramophoneRooms/Apartments3Story3.tscn"),
	&"2_Story_Double": preload("res://CityAssets/Interiors/GramophoneRooms/2_Story_Double.tscn"),
	&"Apartments5Story4": preload("res://CityAssets/Interiors/GramophoneRooms/Apartments5Story4.tscn"),
	&"CornerApartments": preload("res://CityAssets/Interiors/GramophoneRooms/CornerApartments.tscn"),
	&"Apartments5Story3": preload("res://CityAssets/Interiors/GramophoneRooms/Apartments5Story3.tscn"),
}

var _rooms: Dictionary[StringName, Node3D] = {}


## Takes out what the flats were furnished with before. Runs before the optimizer lists what it draws.
func clear(city: Node3D) -> void:
	for title in ROOMS:
		_rooms[title] = ROOMS[title].instantiate()
		var building: Node3D = city.get_node(NodePath(title))
		if not building.has_node(^"Furnishings"):
			continue
		for thing: Node3D in building.get_node(^"Furnishings").get_children():
			if (_rooms[title].get_meta(&"room") as AABB).has_point(building.to_local(thing.global_position)):
				thing.free()


## paint holds the material that BuildingInteriors gave each building.
func build(city: Node3D, paint: Dictionary[StringName, ShaderMaterial]) -> void:
	var dark: Dictionary[BaseMaterial3D, BaseMaterial3D] = {}
	for title in ROOMS:
		var building: Node3D = city.get_node(NodePath(title))
		var room := _rooms[title]
		room.name = "GramophoneRoom"
		building.add_child(room)
		for part: MeshInstance3D in room.find_children("*", "MeshInstance3D", true, false):
			city._darken_geometry(part, LAYER, dark)
			var size := (part.global_transform * part.get_aabb()).size.length()
			part.visibility_range_end = clampf(size * 60.0, 20.0, RANGE)
			if size < 0.22:
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var look: Dictionary = room.get_meta(&"surface")
		for key: String in look:
			paint[title].set_shader_parameter(key, look[key])
		# A small party's level leaves some of the gramophones out.
		for gramophone: Node3D in building.find_children("GramophoneTable", "StaticBody3D", true, false):
			gramophone.global_transform = building.global_transform * (room.get_meta(&"gramophone") as Transform3D)
