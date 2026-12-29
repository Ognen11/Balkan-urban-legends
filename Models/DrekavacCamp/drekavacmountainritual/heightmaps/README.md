# Heightmaps

World-wide Terrain3D height snapshots of the Drekavac level (1024×1024 vertices, 1.4648 m spacing,
origin x=-750 z=-1125, i.e. pixel (col,row) = world (x=-750+col·1.4648, z=-1125+row·1.4648)).

* `drekavac_world_height_before_16bit.png` — heights before the mountain redesign (old 334 m cone).
* `drekavac_world_height_after_16bit.png` — heights after the redesign (summit 215 m, sanctuary plateau 152 m).
* 16-bit grey value v → height = -20.0 + v/65535 · 360.0 m.
* `drekavac_world_hillshade_*.png` — shaded previews for quick comparison.

The game reads the terrain from `res://DrekavacTerrainData/*.res` (Terrain3D regions), not from these files.
The pipeline that produced the new heights is in `../scripts/terrain_pipeline/` and the Godot tool that writes
them into the regions is `../scripts/tools/apply_terrain.gd`. The untouched original region files are in `../backup/terrain_regions_orig/`.
