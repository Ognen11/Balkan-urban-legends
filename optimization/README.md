# res://optimization

Performance work for Balkan Urban Legends. See `reports/OPTIMIZATION_REPORT.md` for results.

| Folder | Contents |
|---|---|
| `graphics/` | `adaptive_resolution.gd` (dynamic resolution), `graphics_autodetect.gd` (first-run preset pick). Used by `UI/game_settings.gd` |
| `visibility/` | `building_hlod.gd`, `building_occluder.gd`, `multimesh_chunker.gd`, `interior_culling.gd`. Instanced under `Drekavac.tscn → Optimization` |
| `tools/` | `performance_overlay.gd` (F3), `scene_audit.gd` (static audit), `render_estimator.gd` (GPU-load estimate) |
| `benchmark/` | `location_benchmark.tscn` + `run_benchmark.bat` |
| `reports/` | Report and benchmark JSON |
| `backup/originals/` | Pre-optimisation copies of every changed file |

## Adding optimisation to a new area
* **Large static building**: add a `MeshInstance3D` with `building_hlod.gd` under `Optimization` and list the building's architecture nodes in `source_paths`. Scripted or moving objects are skipped automatically.
* **Solid walls**: add an `OccluderInstance3D` with `building_occluder.gd` and list the building roots.
* **Big scattered MultiMesh** (plants, rubble): add its parent to `VegetationChunks.targets`.
* **Rooms that cannot be seen from outside**: add the branch to `PalaceInteriorCulling` with a distance.

## Command-line flags
* `--perf-overlay`: allow the F3 overlay in release builds.
* `--no-autodetect`: skip the first-run measurement.
* Benchmark: `--preset=Potato|Low|Medium|High|Ultra --frames=N --warmup=N --shots --only=name1,name2 --out=<folder>`.
