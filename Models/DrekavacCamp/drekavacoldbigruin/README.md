# Old Big Ruin — the abandoned palace (Drekavac level)

Everything for the palace lives in this folder. It is instanced once in `res://Drekavac.tscn`
as the node `PalaceRuins` (world position 410, 7.342, -375, yaw -30°), north-east of the campsite (about 390 m away on the map).

## Scene layout (`scenes/PalaceRuins.tscn`)
| Node | Contents |
|---|---|
| Architecture | curtain walls, towers, keep shell, interior walls, floors, roofs, window bars |
| Exterior | overgrown path to the gate, rubble mounds blocking the east breach |
| Courtyard | courtyard paving, grand stairs, well, menagerie lean-to, gate passage, portcullis, gate leaves |
| Interior | throne hall (columns, dais, throne, statue pedestal) and chapel |
| Laboratory | chemistry set on the alchemist's desk, spilled glass, shelf bottles |
| UndergroundChamber | the hidden vault (stair, corridors, storage room, cells, specimen chamber) + spoiled bottles |
| Furniture | per-room sub-groups (Throne_Hall, Residential, Guard_Room, Chapel, Laboratory, Vault, Courtyard, Exterior) |
| Vegetation | MultiMesh weeds/nettles/ferns/moss + ivy cards |
| Decorations | rubble MultiMesh, decals (blood, claws, sigils, damp leaks), loose pages, chains |
| Collisions | `Structure` (simplified boxes, cylinders, hulls), `Furniture` boxes, occluders |
| Lighting | room fills, roof/crack light shafts, fog volumes, dust motes |
| Audio | wind / vault tone loops, drip points, `Ambience` (random creaks, thumps, drips) |
| PuzzleMechanisms | Eye / Hand / Heart guardians, `GuardianPuzzle`, `SecretShelf` + `SecretShelfAnimation` |
| InteractableObjects | journal, notes, lab door (`res://door.gd`), decoy compartments |
| QuestItems | `SpecimenCompartment` (broken-circle mark) holding `BloodVial` |
| HorrorEvents | `AfterBloodTaken` event, ceiling dust, cry origin |
| Quest | `PalaceQuest` objectives + Grounds / VaultZone / ExitZone areas |
| AcousticZones, ScatterExclusion | inert boxes read by `world_audio.gd` and the grass/rock scatter scripts |

## Progression
Gate → courtyard → throne hall (Eye, behind the collapsed statue) → study in the east wing
(journal on the desk) → guard room (Hand) → chapel (Heart, front of the altar) → laboratory:
the stone bookshelf grinds back and slides aside → stair to the vault → specimen chamber:
the panel behind the jars on the lowest shelf (broken circle on the post) hides the vial.
Wrong guardian order: low groan, camera tremor, every pressed stone grinds back out.

## State / saves
Flags are stored in `AdventureInventory.world_flags` (prefix `drekavac_palace/`) and travel with
the existing checkpoint save/restore. The vial uses the shared pickup system (`collected` state).

## Rebuilding
- Geometry is generated in Blender from `tmp/palace_ruins_work/blender/bl_palace.py` and `bl_props.py`
  (exports to `models/source/*.glb`), then `scripts/tools/bake_palace_meshes.gd` bakes meshes into `models/meshes/`.
- `scripts/tools/test_palace.gd` runs the automated checks (run windowed).
- `scripts/tools/clear_palace_firs.gd` removed the 146 firs that stood in the footprint and on the path
  (original forest kept at `tmp/palace_ruins_work/backup/fir_forest_original.scn`).

See `licenses/CREDITS.md` for every asset source and licence.
