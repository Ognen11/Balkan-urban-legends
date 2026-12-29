# Stretched textures fix and forest vegetation (2026-12-13)

## 1. Stretched textures

**How they were found.** `optimization/tools/uv_stretch_audit.gd` measured how stretched the texture is on every triangle of every mesh in Drekavac, Baba Roga and the city. It flags a triangle when its texture is stretched more than 3 times in one direction than the other, or when the texture is squashed into a line. Results are weighted by area for each surface.

| Where | What was wrong | Fix |
|---|---|---|
| Palace ruins: Towers, KeepShell, Courtyard, Curtain, Vault, Hall, Chapel, SecretShelf, MechFrame | Trim and stair faces had smeared stone. About 1,000 m² was stretched, the Towers alone 484 m². | `optimization/fixes/uv_repair.gd` re-projected only the stretched triangles, using a box projection at the surface's own texel density, and moved them onto the fort-wall stone material. Every other triangle is unchanged. Tangents were rebuilt, and LODs too where the mesh already had them. |
| Village: Churchyard, DryStoneWalls, ChurchDetails, West/EastHouseDetails, Shed, Garden, Well, BellFrame | Streaky walls, copings and well stones. | Same repair, keeping each surface's own material. |
| Fir trees (detailed trees near the player) | Branch bark was streaked along the branches. | At runtime `fir_forest_detail.gd` gives the branch bark the same triplanar mapping the trunk bark already uses. |
| Baba Roga level | CSG walls, floors and props stretch their textures on any long box. | The 16 CSG materials were made triplanar (object space, scale 0.6). |
| Mountain eye socket | Pedestal stones were stretched. | The WeatheredStone and DarkStone materials only were made triplanar (scale 0.4). |
| Restored church | The altar stone was stretched. | A new material, `optimization/fixes/materials/church_ashlar_triplanar.tres` (a triplanar copy of the church ashlar), is applied as an override on that node. |
| City: hospital, restaurant, liquor store, motel, 3- and 5-storey apartments | Interior brick walls are unit cubes scaled up to 6×, so the brick was smeared. | The brick material uses world-space triplanar (scale 0.5), so brick size is the same on every wall. |

**Re-audit after the fixes (measured):** the palace and village surfaces listed above have 0 m² of stretched area.

**Left alone on purpose.** These were not changed:
- Hand-painted or unique-UV assets: Drekavac skin, Baba Roga hair, beds, cauldron.
- Untextured materials such as glass and plaster.
- The river's world-space ripple shader.
- The small brick course trims.
- The city park trees.
- The terrain, which already uses projection.

No texture files were changed or resized. The 1K limit is kept.

**Originals:** `optimization/backup/originals/<same path>.orig`, plus the dated folder under `C:\Games\Balkan_Urban_Legends\Backups\`.

## 2. Forest vegetation

`DrekavacTerrainData/forest_vegetation.gd` runs on the new `ForestVegetation` node in `Drekavac.tscn`. It scatters the same CC0 plants that dress the campsite across the whole forest:
- weeds a–d
- nettles (small, medium, tall a/b)
- ferns a/b/c
- moss patches
- Polyhaven shrubs b/d

How it places plants:
- **Patches, not an even spread.** Noise decides where plants grow, and neighbouring plants tend to be the same species.
- **Shade.** Ferns and moss gather around fir trunks. Weeds and nettles prefer open forest floor.
- **Where plants never go:** trails, steep slopes, rock and non-forest ground textures, water, the camp (it is already dressed), houses, palace exclusion boxes, and fir trunks.
- **Same every time.** Each chunk is seeded by its coordinates, so the same plants appear in the same places on every run.
- **Streaming.** Plants appear in 24 m chunks around the player. Each species is one MultiMesh per chunk, and a chunk is built over several frames with a 1.5 ms budget per frame.
- **Cheap to draw.** No shadows, no collision and no GI. Plants fade out at the draw distance.

Settings: **Graphics > "Grass & forest plants"** (the old Grass quality option) and **"Small detail distance"**.

| Level | Density | Draw distance |
|---|---|---|
| Off | none | none |
| Low | 45% | 28 m |
| Medium | 70% | 36 m |
| High | 100% | 45 m (the same as the camp plants) |
| Ultra | 120% | 60 m |

Cost at **High**: these are estimates from `render_estimator`, not GPU timings.

| Location | Plant draw calls | Plant triangles | Level total |
|---|---|---|---|
| forest_dense | 41 | 0.43 M | 265 draws / 5.5 M tris |
| grass_meadow | 52 | 0.41 M | 453 / 3.8 M |
| palace_approach | 43 | 0.42 M | 597 / 5.0 M |
| village_overview | 39 | 0.30 M | 578 / 5.2 M |
| forest_river_start | 34 | 0.18 M | 505 / 1.7 M |

The time to build one chunk was measured on the cloud test machine (CPU, headless). The longest frame was 8–12 ms while a whole ring of chunks loaded at once on arrival. While walking, only one chunk builds at a time.
