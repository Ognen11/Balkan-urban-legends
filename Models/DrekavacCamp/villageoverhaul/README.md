# Drekavac village overhaul

Everything new lives in this folder and is instanced into the level once, as
`Drekavac.tscn → Campside/VillageOverhaul` (`scenes/VillageOverhaul.tscn`).
To switch the whole overhaul off for comparison, hide that one node.

## Folder layout

- `scenes/VillageOverhaul.tscn` – the overhaul. Children: Architecture, Outbuildings, Yards, Interiors,
  Vegetation (+Ivy), Decorations/Decals, Collisions (Structure, Props), Lighting, ScatterExclusion.
- `models/` – generated meshes (`vo_*.tres`), one ArrayMesh per building/group, shared materials.
- `materials/` – `vo_*.tres`. Stone/timber/roof materials reuse the palace `ruin_surface.gdshader` by reference.
- `textures/`, `decals/` – new textures (all ≤ 1K).
- `scripts/village_overhaul.gd` – distance culling for detail groups.
- `scripts/tools/test_village.gd` – automated checks (see below).
- `licenses/CREDITS.md` – sources and licenses.
- `backup/` – the original versions of every existing file that was changed (`*.orig`).
- `vegetation/` – unused: plants are MultiMeshes of the palace vegetation meshes (no copies).

## Existing files that were changed

| File | Change |
|---|---|
| `Drekavac.tscn` | Adds the `VillageOverhaul` instance under `Campside`; the 8 level-side wall material overrides for the west house and church now point to the new masonry materials; window-frame material made triplanar. Nothing else touched; no furniture, doors, items or spawns changed. |
| `Models/DrekavacCamp/Ruins/west_house_ruin.tscn`, `east_house_ruin.tscn` | Wall material → `vo_house_wall_rubble`; window-frame wood triplanar. East: 7 roof planks (and their collision faces) removed where the new collapsed roof section is. |
| `Models/DrekavacCamp/Ruins/restored_church.tscn`, `church_rear_wall.tscn` | Wall material → `vo_church_wall_ashlar`. |
| `DrekavacTerrainData/short_grass.gd` | Grass now grows up to the house walls (oriented footprints instead of a blanket camp exclusion), keeps the fire-pit clearing and the lanes clear. |
| `DrekavacTerrainData/terrain3d_00-01.res` | Control map repainted inside the camp only: grassy yards, worn lanes with soft edges. |

To undo everything: delete `Campside/VillageOverhaul` and copy the `backup/*.orig` files back over the originals (drop the `.orig`).

## Testing

From the project folder:

    godot --path . --script res://Models/DrekavacCamp/villageoverhaul/scripts/tools/test_village.gd -- --shots

It loads the level, checks that all 74 original Campside furniture/interactive nodes are still there with
their original transforms, that every overhaul mesh has a material, that the doors are reachable,
measures frame time with/without the overhaul, and saves screenshots to `user://village_shots/`.
