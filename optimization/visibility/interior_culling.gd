extends Node
## Room-based distance culling for interiors and underground spaces. Geometry inside the palace
## rooms, laboratory, guardian puzzle and vault cannot be seen from far outside, yet it was drawn
## from anywhere in the forest. Each listed branch gets a render cut-off (visibility range) measured
## from the object; gameplay, collision, scripts and quest state are untouched, only drawing stops.
## Objects that already have their own range keep it.

@export var branches: Array[NodePath] = []
@export var distances: PackedFloat32Array = []

func _ready() -> void:
	_apply.call_deferred()

func _apply() -> void:
	for i in branches.size():
		var root := get_node_or_null(branches[i])
		if root == null:
			continue
		var distance: float = distances[i] if i < distances.size() else 60.0
		for node in root.find_children("*", "GeometryInstance3D", true, false):
			var g := node as GeometryInstance3D
			if g.visibility_range_end <= 0.0 and g.visibility_parent.is_empty():
				g.visibility_range_end = distance
				g.visibility_range_end_margin = distance * 0.1
