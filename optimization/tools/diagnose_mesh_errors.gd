@tool
extends EditorScript
## Diagnostic: instances a scene into a throw-away viewport and adds its top-level children
## one at a time, printing a marker before each, so an engine error in the Output panel can be
## traced to the node that causes it. Changes nothing on disk.

const SCENE := "res://Drekavac.tscn"

func _run() -> void:
	var holder := SubViewport.new()
	EditorInterface.get_base_control().add_child(holder)
	print("[diag] load ", SCENE)
	var packed := ResourceLoader.load(SCENE, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	print("[diag] instance ", SCENE)
	var root := packed.instantiate()
	var children := root.get_children()
	for child in children:
		root.remove_child(child)
	print("[diag] add root")
	holder.add_child(root)
	for child in children:
		print("[diag] add ", child.name)
		root.add_child(child)
	print("[diag] freeing")
	holder.remove_child(root)
	root.free()
	holder.queue_free()
	print("[diag] done")
