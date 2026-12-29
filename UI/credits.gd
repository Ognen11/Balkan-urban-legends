extends RefCounted
## Text of the end credits. Keep in step with CREDITS.md and the licence files in the project.

const DEVELOPER := "Ognen11"

## Each section: a heading, then lines. A line may be "Name|Detail" to show a smaller detail under the name.
const SECTIONS := [
	["A game by", [DEVELOPER]],
	["Design, code, levels and story", [DEVELOPER]],
	["Made with", [
		"Godot Engine|© 2014-present Godot Engine contributors, © 2007-2014 Juan Linietsky, Ariel Manzur · MIT License",
		"Terrain3D|© Cory Petkovsek, Roope Palmroos and contributors · MIT License",
		"Sky3D|© Cory Petkovsek and contributors, © J. Cuéllar · MIT License",
	]],
	["Night sky", [
		"The Milky Way panorama|ESO/S. Brunier · CC BY 4.0 · used in modified form",
		"Star catalogue d3-celestial|© 2015 Olaf Frohn · BSD 3-Clause License",
		"Moon map|© 2019 GPoSM · MIT License",
	]],
	["Characters", [
		"Human Base Meshes bundle v1.4.1|Blender Studio and community contributors · CC0 1.0",
	]],
	["Movement of the Drekavac", [
		"CMU Graphics Lab Motion Capture Database|The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217.",
	]],
	["Voice of the Drekavac · freesound.org · CC0 1.0", [
		"Recordings by|dlovere, scottemoil, sagetyrtle, UncleSigmund, nickrave, caculo, winsx87, PickleJones, Ryding, stijnjobse",
	]],
	["Models and textures from Poly Haven · CC0 1.0", [
		"Asphalt 02", "Asphalt Track", "Brick Pavement", "Brick Pavement 03", "Brown Mud 02", "Clay Roof Tiles 02", "Concrete Layers 02",
		"Concrete Pavement", "Coral Fort Wall 02", "Cracked Concrete", "Damaged Plaster",
		"Distressed Painted Planks", "Dry Branches Medium 01", "Dry River Pebbles", "Farm Soil",
		"Fern 02", "Forest Leaves 02", "Grass Bermuda 01", "Grass Ground", "Gravel Embedded Concrete", "Gray Rocks",
		"Kloppenheim 02 Puresky", "Lantern 01", "Leaf Scattered Gravel",
		"Namaqualand Boulder 02", "Raw Wooden Floor 01", "Rocky Trail 02", "Rusty Metal", "Shrub 02", "Square Concrete Pavers", "Tree Stump 01",
		"Weathered Peeling Timber", "Weathered Planks", "Wine Barrel 01", "Wooden Bucket 01",
	]],
	["Road and sidewalk textures from ambientCG · CC0 1.0", [
		"Road 015 C", "Manhole Cover 008", "Grate 002", "Ground 037",
	]],
	["City models", [
		"Downtown City MegaKit and models|Quaternius · CC0 1.0",
	]],
	["Sound · Pixabay Content License", [
		"Fluorescent Light|SoundReality",
		"Night Village Ambience · Dogs Barking|SoundsForYou",
		"Cemetery Wind|DRAGON-STUDIO",
		"Footsteps Walking Boots Parquet 1|SoundReality",
		"concrete footsteps 1|patchytherat (Freesound)",
		"Walking On a Gravel|kokoreli777",
		"Walking through grass|freesound_community",
		"Running on dirt road|spinopel",
	]],
	["Fonts · SIL Open Font License 1.1", [
		"Newsreader", "Nosifer", "UnifrakturMaguntia", "Kurale", "Marck Script",
	]],
	["Inspired by", [
		"The folk tales of the Balkans|and everyone who still tells them after dark",
	]],
]

const CLOSING := "Thank you for playing."
