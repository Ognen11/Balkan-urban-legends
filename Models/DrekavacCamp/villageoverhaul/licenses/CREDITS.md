# Village overhaul – asset credits and licenses

No new files were downloaded for this overhaul: Poly Haven and ambientCG could not be reached
from the machine the work was done on. Everything below is either an asset that was
already in this project (all CC0) or a texture generated procedurally for this overhaul.

## Reused from the project (referenced in place, not duplicated)

| Asset | Source | License | Used for |
|---|---|---|---|
| mossy_rock | Poly Haven – https://polyhaven.com/a/mossy_rock | CC0 | rubble stone (foundations, dry-stone walls, well, chimneys) |
| broken_wall | Poly Haven – https://polyhaven.com/a/broken_wall | CC0 | repaired house wall material |
| castle_wall_slates | Poly Haven – https://polyhaven.com/a/castle_wall_slates | CC0 | repaired church wall material |
| coral_fort_wall_02 | Poly Haven – https://polyhaven.com/a/coral_fort_wall_02 | CC0 | dressed stone (quoins, sills, crosses, cornice) |
| dark_rock | Poly Haven – https://polyhaven.com/a/dark_rock | CC0 | slate roof (east house) |
| old_planks_02 | Poly Haven – https://polyhaven.com/a/old_planks_02 | CC0 | structural timber |
| weathered_planks | Poly Haven – https://polyhaven.com/a/weathered_planks | CC0 | boards, shed, shingles |
| weathered_peeling_timber | Poly Haven – https://polyhaven.com/a/weathered_peeling_timber | CC0 | painted shutters |
| modular_fort_01 (plaster) | Poly Haven – https://polyhaven.com/a/modular_fort_01 | CC0 | cracked plaster skin |
| farm_soil | Poly Haven – https://polyhaven.com/a/farm_soil | CC0 | garden beds, graves |
| rusty_metal | Poly Haven – https://polyhaven.com/a/rusty_metal | CC0 | iron hardware |
| dry_branches_medium_01 | Poly Haven – https://polyhaven.com/a/dry_branches_medium_01 | CC0 | bark on fences, poles, vines |
| clay_roof_tiles_02 | Poly Haven – https://polyhaven.com/a/clay_roof_tiles_02 | CC0 | west house roof (see derived files below) |
| Moss002, Leaking009 | ambientCG – https://ambientcg.com/view?id=Moss002 , https://ambientcg.com/view?id=Leaking009 | CC0 | via the palace ruin shader / damp decals |
| Props: wooden_barrels_01, wine_barrel_01, wooden_bucket_01, wooden_crate_01, wicker_basket_02, hatchet, metal_jug, ceramic_pot, ceramic_vase_01/03, wooden_bowl_02, wooden_candlestick, vintage_oil_lamp, wooden_stool_01, painted_wooden_chair_02, WoodenTable_03, tree_stump_01, namaqualand_boulder_02, shrub_02 | Poly Haven – https://polyhaven.com/models | CC0 | yard, shed and interior props |
| Palace vegetation meshes (ph_fern_02, ph_nettle_plant, ph_weed_plant_02, ph_mosspatch, ph_rock_moss_set_02, PR_Ivy*, PR_Chunk_*, PR_Cart, PR_CartWheel) | `drekavacoldbigruin` (built from Poly Haven CC0 sources) | CC0 | vegetation MultiMeshes, ivy, rubble, cart |
| ruin_surface.gdshader | `drekavacoldbigruin/shaders` (project) | project | shared shader – used by reference, not modified |

## Derived / generated for this overhaul

| File | How it was made | License |
|---|---|---|
| textures/clay_roof_tiles_02_{diff,nor_gl,arm}_1k.jpg | Downscaled 2K → 1K (area filter) from `res://Textures/roof/clay_roof_tiles_02_*_2k.jpg` (Poly Haven CC0) | CC0 |
| textures/straw_strands_albedo.png, hay_body_albedo.jpg, burlap_albedo.jpg, burlap_normal.png, cobweb_albedo.png | Procedurally generated | CC0 (project-owned) |
| decals/*.png (mud, puddle, leaf litter, wheel ruts, floor dirt, soot) | Procedurally generated | CC0 (project-owned) |
| models/vo_*.tres | Procedurally generated architecture meshes | project-owned |

All textures in `villageoverhaul/` are 1024 × 1024 or smaller.
