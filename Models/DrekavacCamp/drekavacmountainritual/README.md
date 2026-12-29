# Drekavac Mountain Ritual (final chapter location)

Scene: `scenes/DrekavacMountainRitual.tscn`, instanced in `res://Drekavac.tscn` as `DrekavacMountainRitual`.

| Folder | Contents |
|---|---|
| terrain/ | route.json (path centre line + heights), rocks.json / veg.json (placements), mountain_heights_world.f32 |
| heightmaps/ | before/after 16-bit height snapshots and hillshades (reference only) |
| textures/ | terrain/ (5 new Terrain3D slots, 1K) and generated/ (signs, notes, noise) |
| models/ | source/ (Blender GLB + meta json), meshes/ (baked .res), collision/ (merged trimesh shapes) |
| materials/, shaders/ | mr_* materials (own copies — shared palace/forest materials untouched) |
| scenes/parts/ | reusable sub-scenes: CentralAltar, RitualPillar_Eye/Hand/Heart, BindingCircle, SanctuaryArchitecture, HermitShelter, ForbiddenEntrance |
| scripts/ | mountain_ritual.gd, mountain_ambience.gd; tools/ (Godot regeneration tools); blender/ and terrain_pipeline/ (generators) |
| audio/ | synthesised ambience (CC0-safe, own work) |
| licenses/ | CREDITS.md |
| backup/ | untouched copies of every shared file that was changed (terrain regions, terrain_assets.tres, fir_forest.scn, Drekavac.tscn, world map) |

Architecture, ritual pieces, vegetation, particles and decals live inside the scene / sub-scenes above
(MultiMesh chunks, GPUParticles3D and Decal nodes) rather than as separate files, so the
`architecture/ ritual/ vegetation/ particles/ decals/` folders only hold a pointer README.

## Regenerating
Run in the editor (Script editor → File → Run) or headless:
`godot --headless --path . --script res://Models/DrekavacCamp/drekavacmountainritual/scripts/tools/build_mountain_scene.gd`
It rebuilds meshes, collision, MultiMesh chunks, navmeshes and the main scene from the json files; hand edits
to sub-scenes in scenes/parts are overwritten, so edit those through the generators or stop regenerating.

## Texture stretching fixes (Dec 14)
* **Steep terrain** — `scripts/tools/build_cliff_skin.gd` builds `Terrain/CliffSkin`: rock mesh tiles that follow the
  terrain wherever it is steeper than ~40° (mountain cliffs, the narrow passage, steep river banks). They are shaded
  with `materials/mr_cliff_skin.tres` (world-space triplanar rock, `shaders/mr_cliff_rock.gdshader`), rise ~0.3 m out of
  the terrain on cliffs and sink below it where the slope eases, so terrain texture can no longer stretch there.
  Collision stays on the terrain. **Re-run it after any terrain height edit** in those areas, then build_mountain_scene.gd.
* **Stretched UVs on meshes** — `scripts/tools/uv_stretch_fix.gd` re-fits UV islands whose U/V scale disagree
  (stone blocks squeezed into square trim-sheet cells, 45° bevel faces). It runs automatically in
  build_mountain_scene.gd and in the palace's bake_palace_meshes.gd. `scripts/tools/fix_stretched_uvs.gd` applied it
  once to the existing palace (PR_*.res), village (vo_*.tres) and Ruins/*.tscn meshes; untouched copies of every file
  it changed are in `backup/uv_fix_orig/` (same relative paths).
* **Vegetation** — gentle mountain slopes are painted as meadow (grass_ground with rock patches) so the level's
  ShortGrass and ForestVegetation grow there; `Vegetation/GrassClumps`, `Vegetation/Shrubs` and more `Ferns` carry it
  further out; 650 young firs were added to the shared FirForest by `scripts/tools/add_mountain_firs.gd`
  (inputs: `terrain/new_firs.json`; the forest before that step is `backup/fir_forest_before_firs.scn.orig`, rename to .scn to use).

## MultiMesh data (Dec 14 fix)
Headless runs of Godot drop `MultiMesh.set_instance_transform()`, so the first build of this scene saved
no placement data for any scattered rock or plant. `build_mountain_scene.gd` now writes
`MultiMesh.buffer` directly and places each chunk node at its chunk centre (visibility ranges measure from it).

## Final chapter
The ritual, the boss encounter and the ending (cross, Last Cry, Eye/Hand/Heart, binding, death, dawn) are in
`ritual/` and instanced as `ForgottenSanctuary/RitualSystems` (see `ritual/README.md`). They use the anchors under
ForgottenSanctuary, GameplayAnchors, Navigation, MountainPaths and CinematicAnchors; regenerating keeps the instance.

## Grounding pass (Dec 24)
Rocks, moss, roots, candles and sanctuary plants were moved onto the ground directly in `scenes/DrekavacMountainRitual.tscn`
(plus `models/collision/`), loose rails and the arch stones in `mr_railings.res` / `mr_sanctuary_colonnade.res`, and
6,605 mountain firs in `DrekavacTerrainData/fir_forest.scn`. The json layouts and GLB sources were NOT changed, so
**running build_mountain_scene.gd again brings the floating objects back.** Originals:
`Backups/mountain_grounding_2026-12-24/originals.zip`.
