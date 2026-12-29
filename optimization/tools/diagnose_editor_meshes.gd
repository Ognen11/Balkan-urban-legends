@tool
extends EditorScript
## Diagnostic (read-only): re-runs the editor-side mesh builders for the open scene one group at
## a time (Terrain3D thumbnails, then 3D gizmos per node type), printing a marker before each, so
## an engine error in the Output panel can be traced to its source. Changes nothing on disk.

const STEPPER := """@tool
extends Node
var steps: Array = []
var wait := 0
func _process(_d):
	if wait > 0:
		wait -= 1
		return
	if steps.is_empty():
		print('[diag] done')
		queue_free()
		return
	var s = steps.pop_front()
	print('[diag] ', s[0])
	s[1].call()
	wait = 3
"""

func _run() -> void:
	var root := EditorInterface.get_edited_scene_root()
	print("[diag] edited scene: ", root.scene_file_path)
	var script := GDScript.new()
	script.source_code = STEPPER
	script.reload()
	var stepper: Node = script.new()
	var steps: Array = []
	var terrain := root.find_child("Terrain3D", false, false)
	if terrain and terrain.get("assets"):
		steps.append(["terrain thumbnails", func(): terrain.assets.create_mesh_thumbnails()])
	var by_type := {}
	for n in root.find_children("*", "Node3D", true, false):
		by_type.get_or_add(n.get_class(), []).append(n)
	for t in by_type:
		var nodes: Array = by_type[t]
		steps.append(["gizmos %s (%d)" % [t, nodes.size()], func():
			for n in nodes:
				if is_instance_valid(n):
					n.update_gizmos()])
	stepper.steps = steps
	EditorInterface.get_base_control().add_child(stepper)
