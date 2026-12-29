extends SceneTree
## Adds the mountain's terrain texture slots (ids 8-12) to the shared Terrain3D asset list.
## Existing slots 0-7 are not touched, so no other area of the level changes.
## Usage: godot --headless --path . --script res://Models/DrekavacCamp/drekavacmountainritual/scripts/tools/add_terrain_textures.gd
const DIR := "res://Models/DrekavacCamp/drekavacmountainritual/textures/terrain/"
const ASSETS := "res://DrekavacTerrainData/terrain_assets.tres"
# name, file stem, albedo tint, uv_scale, normal depth, displacement scale, detile rot, detile shift
const SLOTS := [
	["Mountain mossy rock", "mtn_mossy_rock", Color(0.62, 0.64, 0.6), 0.32, 1.4, 0.55, 0.30, 0.25],
	["Mountain moss", "mtn_moss", Color(0.55, 0.6, 0.5), 0.55, 1.0, 0.15, 0.45, 0.30],
	["Mountain scree", "mtn_scree", Color(0.62, 0.6, 0.57), 0.45, 1.3, 0.45, 0.40, 0.30],
	["Mountain dead leaves", "mtn_dead_leaves", Color(0.6, 0.55, 0.5), 0.55, 1.0, 0.2, 0.45, 0.30],
	["Mountain ancient paving", "mtn_ancient_paving", Color(0.6, 0.6, 0.58), 0.30, 1.2, 0.35, 0.0, 0.0],
]
func _init() -> void:
	var a: Terrain3DAssets = load(ASSETS)
	var first := 8
	for i in SLOTS.size():
		var s: Array = SLOTS[i]
		var t := Terrain3DTextureAsset.new()
		t.name = s[0]
		t.albedo_texture = load(DIR + s[1] + "_albedo_height.png")
		t.normal_texture = load(DIR + s[1] + "_normal_roughness.png")
		t.albedo_color = s[2]
		t.uv_scale = s[3]
		t.normal_depth = s[4]
		t.roughness = 0.0
		t.displacement_scale = s[5]
		t.detiling_rotation = s[6]
		t.detiling_shift = s[7]
		a.set_texture_asset(first + i, t)
	print("textures now: ", a.get_texture_count())
	for i in a.get_texture_count(): print(i, " ", a.get_texture_asset(i).name)
	var err := ResourceSaver.save(a, ASSETS)
	print("save ", err)
	quit()
