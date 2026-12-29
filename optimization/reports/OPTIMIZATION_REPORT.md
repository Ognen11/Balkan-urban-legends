# Performance optimisation report — Balkan Urban Legends (Drekavac level)

Date: 2026-12-12 · Engine: Godot 4.7.2-stable (same build as `Play Drekavac.lnk`) · Renderer: Forward+ (D3D12 on Windows)

## Read this first: what was measured and what was estimated

I could not run the game on your PC. That session had no shell on your computer, and Godot isn't installed as an app that computer control can open. So **no FPS figures for your hardware are given in this report**. Everything below comes from one of these three sources, and each is labelled:

| Label | Source | Trust it for |
|---|---|---|
| **Measured (CPU)** | Godot 4.7.2 running the real level headless on a 2-core cloud VM (no GPU) | Script/streaming hitches, load-time costs, error-free runs |
| **Estimated (GPU load)** | `optimization/tools/render_estimator.gd`. For each benchmark camera it applies frustum culling, visibility ranges, Godot's own mesh-LOD rule and shadow casters to the live scene, then counts draw calls and triangles | Relative before/after comparison of rendering work. It does **not** model occlusion culling, so interior numbers are upper bounds |
| **Not measured** | FPS, 1 % lows, frame-time percentiles, GPU ms and VRAM on real hardware | Run `optimization/benchmark/run_benchmark.bat` (one double-click) to measure these on your PC |

I also tried a software GPU (lavapipe). The full level used more than 6 GB of RAM and crashed the driver, so I dropped that route.

## Baseline findings (Pass 1)

* **Draw calls**: 2,739 separate distant-fir MultiMeshes (913 groves × 3 variants). The palace's interior and underground props (vault, laboratory, guardian puzzle) were drawn from anywhere in the forest. Up to 380 draws came from the palace alone when it was 150 m or more away.
* **Triangles**: whole-village and whole-palace weed, nettle and fern MultiMeshes were always drawn complete and at LOD 0, up to 0.9 M triangles per plant type. Godot picks frustum visibility and LOD per MultiMesh, not per plant. Near firs are 31–71 k triangles each at LOD 0. Grass is 0.7–1.9 M triangles in view.
* **Occlusion culling was switched off** in Project Settings, so the palace's 38 hand-placed box occluders did nothing.
* **Streaming hitches**: each 8 m grass chunk was built in one frame (about 7 ms on the VM), which gave 11–20 ms arrival spikes after fast movement (measured).
* **Shadows**: at night the moon's directional shadow and the flashlight's spot shadow re-render near firs at LOD 0. This is the largest remaining cost (see "Remaining bottlenecks").
* **CPU scripts**: no per-frame scene-tree searches were found in gameplay scripts. AI, audio and doors were already staggered or event-driven. Steady-state script time was small; the hitches came from streaming.
* **Textures**: all 240 file textures used by the level are already VRAM-compressed (BC1/BC3/BC5) **with mipmaps**. Normal maps are BC5. Nothing needed recompressing. Over the 1K standard (already there, left unchanged): the Drekavac creature skin (2K, described as 2K in your README), the log bridge bark (2K) and the Caretaker player model (2K).

## Results — High preset (looks identical to before), estimated rendering work

| Location | Draw calls before → after | Triangles before → after (M) | Shadow draw calls | Shadow triangles (M) | Arrival hitch (ms) |
|---|---|---|---|---|---|
| forest_dense | 643 → 220 (-66%) | 5.52 → 5.09 (-8%) | 132 → 132 | 10.64 → 10.64 | 19.7 → 9.2 |
| forest_river_start | 828 → 467 (-44%) | 1.52 → 1.56 (+3%) | 164 → 164 | 4.88 → 4.88 | 14.4 → 8.5 |
| grass_meadow | 478 → 401 (-16%) | 4.01 → 3.40 (-15%) | 381 → 397 | 9.57 → 9.83 | 12.6 → 9.9 |
| village_overview | 888 → 536 (-40%) | 6.38 → 4.93 (-23%) | 628 → 658 | 12.04 → 11.30 | 12.6 → 9.3 |
| drekavac_camp_firepit | 755 → 340 (-55%) | 5.06 → 3.22 (-36%) | 982 → 1039 | 6.27 → 5.97 | 11.1 → 14.8 |
| village_interior_west_house | 358 → 273 (-24%) | 5.75 → 4.05 (-30%) | 924 → 980 | 6.09 → 6.08 | 12.7 → 9.2 |
| church_interior | 668 → 276 (-59%) | 6.12 → 4.36 (-29%) | 919 → 975 | 7.69 → 7.68 | 14.9 → 8.2 |
| palace_approach | 799 → 666 (-17%) | 8.03 → 4.63 (-42%) | 747 → 633 | 9.34 → 9.34 | 12.2 → 8.7 |
| palace_courtyard | 527 → 455 (-14%) | 3.27 → 0.97 (-70%) | 2022 → 2022 | 2.70 → 2.70 | 11.5 → 10.2 |
| palace_throne_hall | 372 → 274 (-26%) | 2.82 → 1.39 (-51%) | 2511 → 2511 | 1.79 → 1.79 | 16.6 → 9.7 |
| palace_vault | 474 → 371 (-22%) | 4.39 → 3.09 (-30%) | 2301 → 2301 | 4.24 → 4.24 | 19.2 → 8.0 |
| palace_from_forest | 629 → 198 (-69%) | 5.14 → 4.64 (-10%) | 460 → 139 | 9.19 → 9.16 | 13.8 → 39.5 |
| **All 12 locations** | 7419 → 4477 (-40%) | 58.0 → 41.3 (-29%) | | | |

Arrival hitch is **measured (CPU)** and noisy. The median across locations went from **13.3 ms to 9.3 ms**. The VM's frame floor is 6.7 ms, so the remaining spikes are close to zero. One outlier (39.5 ms at `palace_from_forest`) did not repeat on reruns.

Shadow work is unchanged on High by design. The trees, flashlight and moon shadows are untouched.

## All presets after optimisation (estimated draw calls / triangles)

| Location | Potato | Low | Medium | High | Ultra |
|---|---|---|---|---|---|
| forest_dense | 130 / 1.42M | 158 / 1.85M | 209 / 3.17M | 220 / 5.09M | 228 / 10.65M |
| forest_river_start | 384 / 0.93M | 416 / 1.21M | 455 / 1.31M | 467 / 1.56M | 508 / 4.01M |
| grass_meadow | 270 / 1.11M | 303 / 1.36M | 402 / 2.34M | 401 / 3.40M | 593 / 9.72M |
| village_overview | 376 / 1.60M | 407 / 2.24M | 535 / 3.80M | 536 / 4.93M | 665 / 6.12M |
| drekavac_camp_firepit | 301 / 1.65M | 313 / 1.91M | 322 / 2.24M | 340 / 3.22M | 365 / 6.31M |
| village_interior_west_house | 202 / 1.87M | 232 / 2.19M | 254 / 2.56M | 273 / 4.05M | 286 / 7.49M |
| church_interior | 184 / 1.77M | 211 / 2.07M | 245 / 2.45M | 276 / 4.36M | 305 / 7.67M |
| palace_approach | 446 / 1.75M | 475 / 2.35M | 661 / 3.12M | 666 / 4.63M | 1100 / 8.21M |
| palace_courtyard | 374 / 0.46M | 397 / 0.55M | 451 / 0.73M | 455 / 0.97M | 491 / 1.32M |
| palace_throne_hall | 219 / 0.58M | 243 / 0.73M | 256 / 0.79M | 274 / 1.39M | 324 / 3.52M |
| palace_vault | 301 / 1.08M | 327 / 1.22M | 346 / 1.48M | 371 / 3.09M | 395 / 7.27M |
| palace_from_forest | 110 / 1.60M | 137 / 2.02M | 184 / 2.40M | 198 / 4.64M | 541 / 10.37M |


Ultra was sampled with a 150 m shadow distance; it has since been set to 120 m.

## Optimisation systems implemented

| System | Where | What it does | Visual effect on High |
|---|---|---|---|
| Occlusion culling | `project.godot` | Turns on the palace's 38 existing occluders and the new village occluders | None. Occluders follow real walls |
| Village wall occluders | `optimization/visibility/building_occluder.gd` (node `Optimization/VillageOccluders`) | Builds an occluder at load from the church and house wall meshes: 2,439 triangles, windows and doors stay open, glass excluded | None |
| Building HLOD | `optimization/visibility/building_hlod.gd` (`PalaceHLOD` 130 m, `VillageHLOD` 100 m) | Merges static opaque architecture into one mesh per material, using the LOD Godot itself would pick at that distance. Godot's HLOD (`visibility_parent`) swaps it in as one unit. Scripted, moving and transparent objects stay separate | None at those distances |
| Distant-fir HLOD | `DrekavacTerrainData/fir_forest_detail.gd` | Beyond 160 m the impostor MultiMeshes of each 200 m cell (around 16 groves) are drawn as one per variant. Same meshes, same transforms. Built over the first seconds of play, 3 ms per frame | None. Cut-off at the existing view distance now dissolves instead of popping |
| MultiMesh spatial chunking | `optimization/visibility/multimesh_chunker.gd` | Splits palace and village weeds, nettles, ferns, moss, rubble and clutter into 14 m cells (394 cells), so frustum culling and existing mesh LODs work per cell | None. Same plants, same places, Godot's 1 px LOD rule |
| Interior culling | `optimization/visibility/interior_culling.gd` | Render cut-off for the vault (50 m), laboratory, puzzle and readables (70–80 m) and hall interior (90 m). Logic, collision and quests untouched | None. Not visible from that far |
| Grass streaming | `DrekavacTerrainData/short_grass.gd` | Chunk generation is resumable (1.5 ms budget per frame, same RNG order, so the grass is identical). Chunks whose nearest point is more than 17 m away use the far tuft, whose extra blades the shader had already faded out | None |
| Forest robustness | `fir_forest_detail.gd` | Tree transforms are read with one bulk buffer read instead of one renderer query per tree. Grove bounds still work when a renderer reports no MultiMesh AABB | None |
| Graphics presets | `UI/game_settings.gd` | Potato, Low, Medium, High, Ultra (details below). Old `settings.cfg` files are migrated (version 4 → 5) | High = previous High |
| Individual options | same | Upscaling (Bilinear/FSR 1.0/FSR 2.2), dynamic resolution and target FPS, TAA, anisotropic filtering, mesh LOD, tree detail distance, view distance, tree shadows, grass quality (Off–Ultra), terrain detail (tessellation), shadow resolution (positional and directional atlas), shadow filtering, shadow distance (moon cascades), SSIL, reflections (Off/Low/High). Existing options kept | — |
| Dynamic resolution | `optimization/graphics/adaptive_resolution.gd` | Smoothed GPU/CPU timings, 5 % steps, cool-down and dead band. Only lowers resolution when GPU-bound. HUD stays full resolution | Off by default |
| Auto-detect | `optimization/graphics/graphics_autodetect.gd` | On first launch (no `settings.cfg`) or via the Auto-detect button: about 3 s in-game measurement at High, then picks a preset. Falls back to frame time if the driver reports no GPU timings. Player can override everything | — |
| Performance overlay | `optimization/tools/performance_overlay.gd` | **F3**: FPS, average, 1 % low, frame/CPU/GPU ms, process/physics ms, draw calls, objects, primitives, RAM, VRAM, preset, 3D scale, upscaler, grass chunks, fir groves and HLOD cells. Debug runs only, or `--perf-overlay` | Off by default |
| Benchmark | `optimization/benchmark/location_benchmark.tscn` + `run_benchmark.bat` | 12 fixed cameras (forest, river, meadow, village, camp, two interiors, palace ×5). Records avg FPS, 1 % low, p50/p95/p99 frame time, CPU/GPU render ms, draw calls, primitives, VRAM, RAM, screenshots | — |
| Texture repair | `Textures/leaf_scattered_withHeight.png.import`, `Textures/forest_ground_texture_withHeight.png.import` | Your `terrain_texture_report.txt` showed these two terrain albedos loading as 16×16 RGBA8 placeholders (Terrain3D "invalid format"). The source files are fine and import correctly as 1024² BC3. A harmless setting change forces Godot to re-import them from your stale cache | Fixes the two terrain layers |

## Graphics presets

| Setting | Potato | Low | Medium | High (= original High) | Ultra |
|---|---|---|---|---|---|
| 3D render scale / upscaler | 70 % FSR 1 | 85 % FSR 1 | 100 % | 100 % | 100 % |
| Anti-aliasing | FXAA | FXAA | MSAA 2× | MSAA 2× | MSAA 4× |
| Textures | full 1K | full 1K | full 1K | full 1K | full 1K |
| Anisotropic | 2× | 4× | 8× | 16× | 16× |
| Mesh LOD threshold | 8 px | 4 px | 2 px | 1 px | 1 px |
| Detailed firs within | 14 m | 18 m | 22 m | 28 m | 48 m |
| View distance (fir impostors) | 200 m | 250 m | 350 m | 450 m | 600 m |
| Fir shadows | off | on | on | on | on |
| Grass | Low (19², 26 m) | Medium (19², 32 m) | Medium | High (25², 42 m) | Ultra (25², 50 m) |
| Terrain tessellation | 0 | 1 | 1 | 2 (authored) | 2 |
| Shadow atlas (spot/omni / moon) | 1024 / 2048 | 1024 / 2048 | 2048 / 4096 | 2048 / 4096 | 4096 / 4096 |
| Shadow filter / moon distance / splits | very low / 40 m / 1 | very low / 60 m / 2 | very low / 80 m / 2 | low / 100 m / 4 | medium / 120 m / 4 |
| SSAO / SSIL / SDFGI / SSR | – / – / – / – | – / – / – / – | – / – / – / – | ✓ / – / – / – | ✓ / – / ✓ / High |
| Volumetric fog | – | – | – | – | ✓ |
| Particles / small details | low / short | low / short | medium / normal | high / normal | high / far |

Nothing in any preset lowers texture resolution, removes objects or changes the authored scene.

## Modified project settings
* `rendering/occlusion_culling/use_occlusion_culling = true` (was off)
* `rendering/anti_aliasing/quality/msaa_3d = 1` (was 3 = 8×). This only applies before the settings menu loads; the presets set MSAA at runtime.

## New / changed files
New: everything under `res://optimization/` (graphics, visibility, tools, benchmark, docs, reports, backup).
Changed: `Drekavac.tscn` (added one `Optimization` node with HLOD, occluder, chunker and interior culling children; nothing else touched), `UI/game_settings.gd`, `DrekavacTerrainData/short_grass.gd`, `DrekavacTerrainData/fir_forest_detail.gd`, `project.godot`, and the two terrain `.import` files above.
Originals of every changed file: `res://optimization/backup/originals/` and `C:\Games\Balkan_Urban_Legends\Backups\optimization_2026-12-12\`.

## Remaining bottlenecks (estimated)
1. **Near firs at LOD 0** (3.6 M triangles at High in dense forest, 7.5 M+ in moon and flashlight shadow passes). The firs' own LOD chain is coarse: Godot rates the first twig LOD as accurate only beyond about 265 m. Using it nearer would visibly change the trees, so High and Ultra keep LOD 0. Lower presets reduce the detail radius instead. A lighter shadow-only mesh made in Blender for the firs would be the biggest further win.
2. **Palace interior shadow draw calls** (about 2,000–2,500 in moon and lantern shadow passes from many small props). Merging the static furniture into per-room meshes in Blender would cut this.
3. Grass is still about 1.3 M triangles near the camera on High (authored density, kept).

## Not implemented or not tested, and why
* **Real FPS, 1 % lows, GPU ms and VRAM** on your PC: not measured (no remote shell; Godot not available to computer control). Run `run_benchmark.bat`.
* **Before/after screenshots**: the cloud VM has no GPU, so nothing could be rendered. The benchmark saves screenshots per preset with `--shots`.
* **Native texture streaming**: Godot 4.7.2 has none. Mipmaps don't free VRAM. A custom streamer was not built because VRAM couldn't be measured to justify it.
* **Renderer switch (Mobile/Compatibility)**: evaluated but not exposed. Terrain3D tessellation, SDFGI, volumetric fog and some custom shaders depend on Forward+, so Forward+ stays.
* **Baked lighting/LightmapGI**: not applied. Your lights flicker (candles, lanterns), Sky3D time of day moves the moon, and baking needs the editor with a GPU.
* **New fir LODs**: tried meshoptimizer on the trunk surfaces, which have no LOD chain. The meshes cannot be simplified as stored, so the result was discarded.
* **Baba Roga level**: gets the new settings, presets, overlay and occlusion culling, but none of the scene-specific HLOD or chunking work.

## How to verify on your PC
1. Open the project in Godot 4.7.2 and let it re-import (the two terrain textures re-import automatically).
2. Play `Drekavac.tscn`, press **F3** for the overlay, and compare presets in Settings → Graphics.
3. Double-click `optimization/benchmark/run_benchmark.bat` for measured numbers per preset. Results go to `optimization/reports/benchmarks/`.
4. To undo everything: copy the files from `Backups/optimization_2026-12-12/` back over the project and delete the `optimization` folder.
