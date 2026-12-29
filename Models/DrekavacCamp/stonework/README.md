# Stonework and timber (texture repair, Dec 27 2026)

Shared materials for single stone blocks and beams in the palace, on the mountain and in the village yards.

| File | Used for |
|---|---|
| `dressed_stone.gdshader`, `dressed_stone_palace.tres`, `dressed_stone_mountain.tres` | steps, arch stones, lintels, kerbs, jambs. Sampled in object space, so it needs no UVs. UV2 holds a random pair per block, so neighbouring blocks differ. Vertex colour: R moss, G damp, B occlusion. |
| `timber_palace.tres`, `timber_mountain.tres` | beams and posts, grain along the beam |
| `candle_wick.tres` | wicks of `mr_candle_stubs` |
| `aged_cabinet.tres` | the painted cabinets in the palace (the original was pure white under the flashlight) |
| `flat_triplanar.gdshader`, `flat_church_wall.tres`, `flat_house_wall.tres`, `flat_dressed.tres` | arches and altar in the village (Dec 28). Projects by the real surface direction, because the stored normals of those meshes are wrong. |
| `candle_holder*.tres`, `candle_holder.gdshader` | brass and wax for the palace candleholders, which came in pure white (Dec 28) |
| `textures/dressed_stone_*_1k.jpg` | made from the joint-free band of Poly Haven's `modular_fort_01` trim sheet (CC0) |

## Why
The blocks and beams used a wall trim sheet and a door-plank sheet, stretched or cut in the wrong place.
The meshes were repaired directly, so running `bake_palace_meshes.gd`, `build_mountain_scene.gd` or the Blender
exports again brings the old look back, and `build_mountain_scene.gd` also puts the altar back at its old height.

## Altar height
`CentralAltar` stands at y 0.53 in the sanctuary (it was 0.95) and its body is lower, so the slab is 0.6 m lower than
before. `RitualSystems/AltarRitual` moved down by the same 0.595 m (now y 0.355). Move both together.

Originals: `C:\Games\Balkan_Urban_Legends\Backups\broken_textures_2026-12-27\`.

## Whole-map pass (Dec 28)
- `../drekavacmountainritual/scenes/parts/SlopePatches.tscn` (node `Terrain/SlopePatches`) lies 3 cm above the terrain where Terrain3D
  stretches its texture on ledges and in the rock passage. Visual only, no collision. **If the mountain's terrain heights change, delete or rebuild it.**
- The cabinet, shelf, jug, vase, wall-slate and plaster pictures were darkened or cleaned in place, so `aged_cabinet.tres` has a light tint now.
- Originals: `C:\Games\Balkan_Urban_Legends\Backups\washed_textures_2026-12-28\`.
