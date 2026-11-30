# Balkan Urban Legends

A Godot 4.7 horror game with two levels. Open `baba_roga.tscn` or `Drekavac.tscn` in Godot and press **F6** to play that level. Both instance `player.tscn`. Edit that scene to update the player and flashlight across both levels.

## Baba Roga level

Open the summit chest for the flashlight and scroll. Hold **E** at the well to raise the key, then use it to unlock the house. Collect the salt and birthday note in the basement, take the lighter from the campsite crate, and photograph Baba Roga with the VHS-style camcorder. A successful photo needs a clear, unobstructed view of her within range. After all four quests are complete, **check the scroll** appears on screen. Open the scroll to see the map and follow its red X to the ritual at the glowing hollow on the western mountain. The ritual opens the way to Drekavac.

Baba Roga patrols the rock trail, searches around the campsite, and visits the ritual site. She can track the player's position and sneak in for an ambush. She can also open the house door while it is locked to the player. When she grabs you, alternate **A** and **D** or the left and right arrows to break free. Each capture makes the struggle harder, including after a checkpoint retry. Blinding Despair and the flashlight's high beam can help you survive.

Two trash cans sit in front of the house, one at the campsite, and one along the trail. Each has one seat. The house wardrobe has two seats. Hold the right mouse button to peek while hiding. Baba Roga can spot you peeking at close range.

Sanity below 20 increases blur and head bob. At zero sanity, you begin losing health. Drag items between slots to reorganize the monochrome inventory and hotbar. Spatial audio includes screams during capture and whispers as you approach the ritual. The settings menu has independent volume controls for Master, SFX, Ambience, Music, and Voice/Monster.

### Editing the house and grounds

- In `baba_roga.tscn`, expand **BabaRogasHouse → YardDressing** for exterior props, vegetation, lighting, and decals. Open **WallDetails** inside that branch for chipped plaster, exposed masonry, stone door and window trim, and damp stains.
- Open **BabaRogasHouse → HouseDread** for interior props, including the refuge screen, rocking chair, table settings, and family photos. The scenery is saved as editable nodes. At runtime, compatible static props and vegetation are batched and Terrain3D trunk collision is streamed around the player.
- Select **Terrain3D** to edit the painted forest. The tree asset uses three distance-based levels of detail. Trunk collision uses the painted instances.
- The scroll uses Newsreader with a red Nosifer warning. To replace the portrait, swap the texture at `Items/baba_roga_portrait_placeholder.svg` or assign a new one to the portrait slot in `Items/adventure_menu.gd`.
- Select **WorldEnvironment** and open its **Environment** resource to edit fog and background lighting. The outdoor depth-of-field settings are in `Models/BabaRoga/baba_roga_exterior.gd` and take effect with **Graphics → Volumetric fog** enabled.
- Shared materials live in `materials/`. The front door and the stone beside it have editable height maps that activate within 11 metres. The plaster, wood, roof, and stone use normal maps for surface detail. See [CREDITS.md](CREDITS.md) for the Poly Haven assets.

## Working on different levels

Clone the repository once and use that same folder for future updates. Before starting work, save your scenes and run `git pull --ff-only origin main` on your local `main`. Git applies the differences since your last update, including added or deleted assets. Godot imports changed assets when it opens the project.

Commit each level edit together with its dependencies. Include new textures, models, scripts, Godot UID and import settings files, and any changed terrain region files. Baba Roga uses `TerrainData/` and Drekavac uses `DrekavacTerrainData/`. The generated `.godot/` cache stays local.

For example, a Baba Roga update can change `baba_roga.tscn` and a texture it references. Pulling that commit brings in both files. If both players edit separate levels, their scene files can be merged independently. Coordinate edits to shared files such as `player.tscn`. If Git reports overlapping edits or diverging branches, save local work on a branch and merge the changes before pushing.

## Recent game changes

GitHub Actions refreshes the list below after pushes to main. Each entry links to the full diff, including changes to nodes and resource references inside scene files.

## Current controls

| Key | Action |
| --- | --- |
| W / A / S / D | Move |
| Shift | Sprint while moving forward |
| Space | Jump |
| Mouse | Look |
| E | Interact with the aimed item or door, or enter or leave a hiding spot |
| C | Toggle the camcorder |
| Left mouse button in camcorder mode | Photograph the subject in the frame |
| Right mouse button | Leave camcorder mode, or hold to peek from a hiding spot |
| Tab | Open or close the 15-slot inventory |
| Drag and drop in inventory | Move or swap items between slots |
| 1–5 | Use or equip the item in that hotbar slot |
| Left mouse button | Hold to preview and release to throw the equipped potion |
| A / D or ← / → | Alternate directions to break free when grabbed |
| F | Cycle the flashlight through close range, far range, and off |
| F1 | Thumbs-up gesture, restores 0.1 sanity on completion |
| F2 | Middle-finger gesture, removes 0.1 sanity on completion |
| Escape | Open the pause menu or close the inventory |

Using the flashlight's inventory slot also cycles its modes. Using a cigarette slot starts the smoking animation and consumes one cigarette immediately. Using a battery slot consumes the battery and fully recharges the flashlight when its charge is below 100%.

## Gameplay history — 2026-11-27

- Rebuilt the shared player with the caretaker model, a connected rigged left hand, and reference-guided thumbs-up, middle-finger, and two-hand cigarette-lighting animations. Added a separate flashlight model with an arm that raises and lowers as its mode changes.
- Added a white health bar starting at 100, a mental-health bar starting at 50/100, a dot crosshair, and five inventory slots with item icons, number-key labels, and remaining counts.
- Looking directly at Baba Roga with an unobstructed crosshair drains 2 mental health per second. Finishing a cigarette restores 20 mental health, capped at 100.
- Added a red-and-white cigarette pack to the first-floor coffee table. Aiming within 2.5 metres shows white “press E” text. Picking up the box removes it from the table and adds 20 cigarettes to inventory. Starting a smoke uses one cigarette. Emptying the box removes its inventory entry and restores a fresh box at the same table position.
- The flashlight starts in slot 1 with 100% battery. Close range drains 0.3 percentage points per second, far range drains 5, and an empty flashlight switches off. Added three consumable spare batteries on the second-floor shelving unit, with accessible shelf collisions.
- Added the detailed Baba Roga model, rig, face/hair/teeth/clothing textures, and staff attacks. Her current detection radius is 10 metres with a clear line of sight. A direct flashlight hit interrupts her attack and makes her flee for 5 seconds after the last hit, followed by searching and a 1-second detection delay.
- Baba Roga roams independently, descends to the first floor, opens nearby unlocked doors, and leaves the house to choose random reachable destinations in the woods. Added woodland navigation, connected it to the house through the front-door link, corrected stair waypoint stalling and overlapping navigation edges, and added recovery when stuck. Full terrain collision supports roaming away from the player. Woodland navigation covers the area from approximately −128 to +128 metres on both horizontal axes.
- Chase speeds increase as mental health falls. The five bands are 80–100 at 3 m/s, 60–under 80 at 4 m/s, 40–under 60 at 5 m/s, over 20–under 40 at 6 m/s, and 0–20 at 8 m/s. Staff hits deal 50 health damage at 50 or more mental health and kill the player below 50 mental health.
- Added chase, damage-taken, door-opening, and door-closing sound effects. Doors show “press E to open” or “press E to close” when aimed at within interaction range.
- Added the death screen with “Game Over!”, “you died...”, and a retry button.
- Marked house window glass as transparent to flashlight detection.
- Included the new scenes, scripts, models, textures, icons, sound files, navigation resources, and Godot import/UID files needed by these features.

Validation included Godot scene imports, inventory pickups and consumption, flashlight drain and recharge, door interaction, enemy state transitions and damage thresholds, plus several three-minute autonomous roaming simulations through the house and woods.

## Local UI and Drekavac update - 2026-11-29

- Restyled the Escape pause menu and settings to match the supplied dark reference design, with serif headings, muted labels, red accents, a blurred backdrop, and padded settings rows. Kept all existing settings and their order and omitted the right-hand vitals box.
- Removed category numbers from settings and moved the FPS counter above the health and sanity bars.
- Enabled physics interpolation with jitter fix set to zero. Excluded the stationary fir forest from interpolation to prevent reused MultiMesh detail slots from blending unrelated tree positions, and based detail selection on the interpolated camera position.
- Saved the Drekavac scene and river ripple resource, including water material values and resource UID references.
- Verified pause/settings behavior, saved preferences, rebinding, display rollback, and compatibility with the new Tab inventory in both levels. Checked all 55,214 tree positions through detail changes with interpolation enabled.

## Drekavac creature and river update — 2026-11-29

- Added the rigged creature in `DrekavacModel.tscn` with weathered 2K skin, defined muscles and tendons, torn wings, claws, and a jointed tail. It walks on all fours with its jaw closed, then rises, spreads its wings, and opens its jaw to scream. Open the model scene and press **F6** to preview it, **Space** to scream, or **W** to switch between walking and idle.
- Added a walkable fallen trunk bridge spanning both riverbanks, with repeating bark textures and matching collision. Moved the Drekavac player start near the crossing.
- Updated the water shader so ripples follow the river’s bends, with transparent water, softer shoreline blending, and refraction that fades near the banks.
- Smoothed the riverbed and both banks, including the small grass peaks along the left bank. Repositioned nearby firs and their collisions to follow the new slopes.

<!-- game-changes -->

<details><summary>Add Drekavac creature and improve river crossing</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/23550f93ca6f2d4df0240935ef0b2b48969ebbe3)

<pre>Modified  Drekavac.tscn
Added  DrekavacModel.tscn
Modified  DrekavacTerrainData/drekavac_river.res
Modified  DrekavacTerrainData/fir_forest.scn
Modified  DrekavacTerrainData/terrain3d-01-01.res
Modified  DrekavacTerrainData/terrain3d_00-01.res
Modified  DrekavacTerrainData/terrain3d_00-02.res
Modified  DrekavacTerrainData/terrain3d_00-03.res
Modified  DrekavacTerrainData/terrain3d_00_00.res
Added  Models/Drekavac/BlenderSource/.gdignore
Added  Models/Drekavac/BlenderSource/build_drekavac.py
Added  Models/Drekavac/BlenderSource/drekavac.blend
Added  Models/Drekavac/build_manifest.json
Added  Models/Drekavac/drekavac.glb
Added  Models/Drekavac/drekavac.glb.import
Added  Models/Drekavac/drekavac_drekavac_skin_color.png
Added  Models/Drekavac/drekavac_drekavac_skin_color.png.import
Added  Models/Drekavac/drekavac_drekavac_skin_normal.png
Added  Models/Drekavac/drekavac_drekavac_skin_normal.png.import
Added  Models/Drekavac/drekavac_drekavac_skin_roughness.png
Added  Models/Drekavac/drekavac_drekavac_skin_roughness.png.import
Added  Models/Drekavac/drekavac_model.gd
Added  Models/Drekavac/drekavac_model.gd.uid
Added  Models/Vegetation/DeadTreeTrunk/BridgeBark/SOURCE.txt
Added  Models/Vegetation/DeadTreeTrunk/BridgeBark/diff.jpg
Added  Models/Vegetation/DeadTreeTrunk/BridgeBark/diff.jpg.import
Added  Models/Vegetation/DeadTreeTrunk/BridgeBark/nor_gl.jpg
Added  Models/Vegetation/DeadTreeTrunk/BridgeBark/nor_gl.jpg.import
Added  Models/Vegetation/DeadTreeTrunk/BridgeBark/rough.jpg
Added  Models/Vegetation/DeadTreeTrunk/BridgeBark/rough.jpg.import
Added  Models/Vegetation/DeadTreeTrunk/SOURCE.txt
Added  Models/Vegetation/DeadTreeTrunk/bridge_bark.tres
Added  Models/Vegetation/DeadTreeTrunk/bridge_broken_wood.tres
Added  Models/Vegetation/DeadTreeTrunk/dead_tree_collision.res
Added  Models/Vegetation/DeadTreeTrunk/dead_tree_trunk.bin
Added  Models/Vegetation/DeadTreeTrunk/dead_tree_trunk.tscn
Added  Models/Vegetation/DeadTreeTrunk/dead_tree_trunk_1k.gltf
Added  Models/Vegetation/DeadTreeTrunk/dead_tree_trunk_1k.gltf.import
Added  Models/Vegetation/DeadTreeTrunk/log_bridge.tscn
Added  Models/Vegetation/DeadTreeTrunk/log_bridge_collision.res
Added  Models/Vegetation/DeadTreeTrunk/log_bridge_mesh.res
Added  Models/Vegetation/DeadTreeTrunk/textures/dead_tree_trunk_arm_1k.jpg
Added  Models/Vegetation/DeadTreeTrunk/textures/dead_tree_trunk_arm_1k.jpg.import
Added  Models/Vegetation/DeadTreeTrunk/textures/dead_tree_trunk_diff_1k.jpg
Added  Models/Vegetation/DeadTreeTrunk/textures/dead_tree_trunk_diff_1k.jpg.import
Added  Models/Vegetation/DeadTreeTrunk/textures/dead_tree_trunk_nor_gl_1k.jpg
Added  Models/Vegetation/DeadTreeTrunk/textures/dead_tree_trunk_nor_gl_1k.jpg.import
Added  SFX/DrekavacSFX/audiopapkin-monster-roar-ps-o23-326996.mp3
Added  SFX/DrekavacSFX/audiopapkin-monster-roar-ps-o23-326996.mp3.import
Added  waterShader.gdshader
Added  waterShader.gdshader.uid</pre>
</details>

<details><summary>Rework Baba Roga gameplay and house atmosphere</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/16293287b899a4cf22ccd7f1187f8567061670e6)

<pre>Added  CREDITS.md
Modified  Items/adventure_inventory.gd
Modified  Items/blinding_despair_projectile.gd
Modified  Items/blinding_despair_projectile.tscn
Modified  Models/BabaRoga/BabaRoga.tscn
Added  Models/BabaRoga/YardMeshes/FallenWood01.res
Added  Models/BabaRoga/YardMeshes/FallenWood02.res
Added  Models/BabaRoga/YardMeshes/FallenWood03.res
Added  Models/BabaRoga/YardMeshes/FernBanks01.res
Added  Models/BabaRoga/YardMeshes/FernBanks02.res
Added  Models/BabaRoga/YardMeshes/FernBanks03.res
Added  Models/BabaRoga/YardMeshes/FernBanks04.res
Added  Models/BabaRoga/YardMeshes/YardRocks01.res
Modified  Models/BabaRoga/baba_roga.gd
Added  Models/BabaRoga/baba_roga_appearance.gd
Added  Models/BabaRoga/baba_roga_appearance.gd.uid
Added  Models/BabaRoga/baba_roga_exterior.gd
Added  Models/BabaRoga/baba_roga_exterior.gd.uid
Added  Models/BabaRoga/baba_roga_level.gd
Added  Models/BabaRoga/baba_roga_level.gd.uid
Added  Models/BabaRoga/baba_roga_locomotion.gd
Added  Models/BabaRoga/baba_roga_locomotion.gd.uid
Added  Models/BabaRoga/house_dread.gd
Added  Models/BabaRoga/house_dread.gd.uid
Added  Models/BabaRoga/interior_lamp.tscn
Added  Models/BabaRoga/shelf_drawers.gd
Added  Models/BabaRoga/shelf_drawers.gd.uid
Added  Models/BabaRoga/terrain_tree_collision.gd
Added  Models/BabaRoga/terrain_tree_collision.gd.uid
Modified  Models/Flashlight/flashlight.gd
Modified  Models/Player/Emotes/player_emotes.gd
Added  Models/polyhaven/Lantern_01/Lantern_01.bin
Added  Models/polyhaven/Lantern_01/Lantern_01_1k.gltf
Added  Models/polyhaven/Lantern_01/Lantern_01_1k.gltf.import
Added  Models/polyhaven/Lantern_01/textures/Lantern_01_brass_arm_1k.jpg
Added  Models/polyhaven/Lantern_01/textures/Lantern_01_brass_arm_1k.jpg.import
Added  Models/polyhaven/Lantern_01/textures/Lantern_01_brass_diff_1k.jpg
Added  Models/polyhaven/Lantern_01/textures/Lantern_01_brass_diff_1k.jpg.import
Added  Models/polyhaven/Lantern_01/textures/Lantern_01_brass_nor_gl_1k.jpg
Added  Models/polyhaven/Lantern_01/textures/Lantern_01_brass_nor_gl_1k.jpg.import
Added  Models/polyhaven/dry_branches_medium_01/dry_branches_medium_01.bin
Added  Models/polyhaven/dry_branches_medium_01/dry_branches_medium_01_1k.gltf
Added  Models/polyhaven/dry_branches_medium_01/dry_branches_medium_01_1k.gltf.import
Added  Models/polyhaven/dry_branches_medium_01/textures/dry_branches_medium_01_arm_1k.jpg
Added  Models/polyhaven/dry_branches_medium_01/textures/dry_branches_medium_01_arm_1k.jpg.import
Added  Models/polyhaven/dry_branches_medium_01/textures/dry_branches_medium_01_diff_1k.jpg
Added  Models/polyhaven/dry_branches_medium_01/textures/dry_branches_medium_01_diff_1k.jpg.import
Added  Models/polyhaven/dry_branches_medium_01/textures/dry_branches_medium_01_nor_gl_1k.jpg
Added  Models/polyhaven/dry_branches_medium_01/textures/dry_branches_medium_01_nor_gl_1k.jpg.import
Added  Models/polyhaven/fern_02/fern_02.bin
Added  Models/polyhaven/fern_02/fern_02_1k.gltf
Added  Models/polyhaven/fern_02/fern_02_1k.gltf.import
Added  Models/polyhaven/fern_02/textures/fern_02_arm_1k.jpg
Added  Models/polyhaven/fern_02/textures/fern_02_arm_1k.jpg.import
Added  Models/polyhaven/fern_02/textures/fern_02_diff_1k.jpg
Added  Models/polyhaven/fern_02/textures/fern_02_diff_1k.jpg.import
Added  Models/polyhaven/fern_02/textures/fern_02_nor_gl_1k.jpg
Added  Models/polyhaven/fern_02/textures/fern_02_nor_gl_1k.jpg.import
Added  Models/polyhaven/namaqualand_boulder_02/namaqualand_boulder_02.bin
Added  Models/polyhaven/namaqualand_boulder_02/namaqualand_boulder_02_1k.gltf
Added  Models/polyhaven/namaqualand_boulder_02/namaqualand_boulder_02_1k.gltf.import
Added  Models/polyhaven/namaqualand_boulder_02/textures/namaqualand_boulder_02_arm_1k.jpg
Added  Models/polyhaven/namaqualand_boulder_02/textures/namaqualand_boulder_02_arm_1k.jpg.import
Added  Models/polyhaven/namaqualand_boulder_02/textures/namaqualand_boulder_02_diff_1k.jpg
Added  Models/polyhaven/namaqualand_boulder_02/textures/namaqualand_boulder_02_diff_1k.jpg.import
Added  Models/polyhaven/namaqualand_boulder_02/textures/namaqualand_boulder_02_nor_gl_1k.jpg
Added  Models/polyhaven/namaqualand_boulder_02/textures/namaqualand_boulder_02_nor_gl_1k.jpg.import
Added  Models/polyhaven/tree_stump_01/textures/tree_stump_01_arm_1k.jpg
Added  Models/polyhaven/tree_stump_01/textures/tree_stump_01_arm_1k.jpg.import
Added  Models/polyhaven/tree_stump_01/textures/tree_stump_01_diff_1k.jpg
Added  Models/polyhaven/tree_stump_01/textures/tree_stump_01_diff_1k.jpg.import
Added  Models/polyhaven/tree_stump_01/textures/tree_stump_01_nor_gl_1k.jpg
Added  Models/polyhaven/tree_stump_01/textures/tree_stump_01_nor_gl_1k.jpg.import
Added  Models/polyhaven/tree_stump_01/tree_stump_01.bin
Added  Models/polyhaven/tree_stump_01/tree_stump_01_1k.gltf
Added  Models/polyhaven/tree_stump_01/tree_stump_01_1k.gltf.import
Added  Models/polyhaven/wine_barrel_01/textures/wine_barrel_01_arm_1k.jpg
Added  Models/polyhaven/wine_barrel_01/textures/wine_barrel_01_arm_1k.jpg.import
Added  Models/polyhaven/wine_barrel_01/textures/wine_barrel_01_diff_1k.jpg
Added  Models/polyhaven/wine_barrel_01/textures/wine_barrel_01_diff_1k.jpg.import
Added  Models/polyhaven/wine_barrel_01/textures/wine_barrel_01_nor_gl_1k.jpg
Added  Models/polyhaven/wine_barrel_01/textures/wine_barrel_01_nor_gl_1k.jpg.import
Added  Models/polyhaven/wine_barrel_01/wine_barrel_01.bin
Added  Models/polyhaven/wine_barrel_01/wine_barrel_01_1k.gltf
Added  Models/polyhaven/wine_barrel_01/wine_barrel_01_1k.gltf.import
Added  Models/polyhaven/wooden_bucket_01/textures/wooden_bucket_01_arm_1k.jpg
Added  Models/polyhaven/wooden_bucket_01/textures/wooden_bucket_01_arm_1k.jpg.import
Added  Models/polyhaven/wooden_bucket_01/textures/wooden_bucket_01_diff_1k.jpg
Added  Models/polyhaven/wooden_bucket_01/textures/wooden_bucket_01_diff_1k.jpg.import
Added  Models/polyhaven/wooden_bucket_01/textures/wooden_bucket_01_nor_gl_1k.jpg
Added  Models/polyhaven/wooden_bucket_01/textures/wooden_bucket_01_nor_gl_1k.jpg.import
Added  Models/polyhaven/wooden_bucket_01/wooden_bucket_01.bin
Added  Models/polyhaven/wooden_bucket_01/wooden_bucket_01_1k.gltf
Added  Models/polyhaven/wooden_bucket_01/wooden_bucket_01_1k.gltf.import
Added  SFX/BabaRogaSFX/breathing.mp3
Added  SFX/BabaRogaSFX/breathing.mp3.import
Added  SFX/BabaRogaSFX/footsteps_outside.mp3
Added  SFX/BabaRogaSFX/footsteps_outside.mp3.import
Added  SFX/BabaRogaSFX/footsteps_wood.mp3
Added  SFX/BabaRogaSFX/footsteps_wood.mp3.import
Added  SFX/BabaRogaSFX/potion_glass.mp3
Added  SFX/BabaRogaSFX/potion_glass.mp3.import
Added  SFX/BabaRogaSFX/whispers.mp3
Added  SFX/BabaRogaSFX/whispers.mp3.import
Added  SFX/BabaRogaSFX/wooden_latch.mp3
Added  SFX/BabaRogaSFX/wooden_latch.mp3.import
Added  SFX/world_audio.gd
Added  SFX/world_audio.gd.uid
Added  Textures/ground/brown_mud_02_arm_2k.jpg
Added  Textures/ground/brown_mud_02_arm_2k.jpg.import
Added  Textures/ground/brown_mud_02_diff_2k.jpg
Added  Textures/ground/brown_mud_02_diff_2k.jpg.import
Added  Textures/ground/brown_mud_02_disp_2k.jpg
Added  Textures/ground/brown_mud_02_disp_2k.jpg.import
Added  Textures/ground/brown_mud_02_nor_gl_2k.jpg
Added  Textures/ground/brown_mud_02_nor_gl_2k.jpg.import
Added  Textures/ground/dry_river_pebbles_arm_1k.jpg
Added  Textures/ground/dry_river_pebbles_arm_1k.jpg.import
Added  Textures/ground/dry_river_pebbles_diff_1k.jpg
Added  Textures/ground/dry_river_pebbles_diff_1k.jpg.import
Added  Textures/ground/dry_river_pebbles_disp_1k.jpg
Added  Textures/ground/dry_river_pebbles_disp_1k.jpg.import
Added  Textures/ground/dry_river_pebbles_nor_gl_1k.jpg
Added  Textures/ground/dry_river_pebbles_nor_gl_1k.jpg.import
Added  Textures/ground/farm_soil_arm_1k.jpg
Added  Textures/ground/farm_soil_arm_1k.jpg.import
Added  Textures/ground/farm_soil_diff_1k.jpg
Added  Textures/ground/farm_soil_diff_1k.jpg.import
Added  Textures/ground/farm_soil_disp_1k.jpg
Added  Textures/ground/farm_soil_disp_1k.jpg.import
Added  Textures/ground/farm_soil_nor_gl_1k.jpg
Added  Textures/ground/farm_soil_nor_gl_1k.jpg.import
Added  Textures/ground/forest_leaves_02_arm_1k.jpg
Added  Textures/ground/forest_leaves_02_arm_1k.jpg.import
Added  Textures/ground/forest_leaves_02_diff_1k.jpg
Added  Textures/ground/forest_leaves_02_diff_1k.jpg.import
Added  Textures/ground/forest_leaves_02_disp_1k.jpg
Added  Textures/ground/forest_leaves_02_disp_1k.jpg.import
Added  Textures/ground/forest_leaves_02_nor_gl_1k.jpg
Added  Textures/ground/forest_leaves_02_nor_gl_1k.jpg.import
Added  Textures/props/rusty_metal_arm_1k.jpg
Added  Textures/props/rusty_metal_arm_1k.jpg.import
Added  Textures/props/rusty_metal_diff_1k.jpg
Added  Textures/props/rusty_metal_diff_1k.jpg.import
Added  Textures/props/rusty_metal_disp_1k.jpg
Added  Textures/props/rusty_metal_disp_1k.jpg.import
Added  Textures/props/rusty_metal_nor_gl_1k.jpg
Added  Textures/props/rusty_metal_nor_gl_1k.jpg.import
Added  Textures/roof/clay_roof_tiles_02_arm_2k.jpg
Added  Textures/roof/clay_roof_tiles_02_arm_2k.jpg.import
Added  Textures/roof/clay_roof_tiles_02_diff_2k.jpg
Added  Textures/roof/clay_roof_tiles_02_diff_2k.jpg.import
Added  Textures/roof/clay_roof_tiles_02_disp_2k.jpg
Added  Textures/roof/clay_roof_tiles_02_disp_2k.jpg.import
Added  Textures/roof/clay_roof_tiles_02_nor_gl_2k.jpg
Added  Textures/roof/clay_roof_tiles_02_nor_gl_2k.jpg.import
Added  Textures/sky/kloppenheim_02_puresky_1k.hdr
Added  Textures/sky/kloppenheim_02_puresky_1k.hdr.import
Added  Textures/walls/coral_fort_wall_02_arm_1k.jpg
Added  Textures/walls/coral_fort_wall_02_arm_1k.jpg.import
Added  Textures/walls/coral_fort_wall_02_diff_1k.jpg
Added  Textures/walls/coral_fort_wall_02_diff_1k.jpg.import
Added  Textures/walls/coral_fort_wall_02_disp_1k.jpg
Added  Textures/walls/coral_fort_wall_02_disp_1k.jpg.import
Added  Textures/walls/coral_fort_wall_02_nor_gl_1k.jpg
Added  Textures/walls/coral_fort_wall_02_nor_gl_1k.jpg.import
Added  Textures/walls/damaged_plaster_arm_2k.jpg
Added  Textures/walls/damaged_plaster_arm_2k.jpg.import
Added  Textures/walls/damaged_plaster_diff_2k.jpg
Added  Textures/walls/damaged_plaster_diff_2k.jpg.import
Added  Textures/walls/damaged_plaster_disp_2k.jpg
Added  Textures/walls/damaged_plaster_disp_2k.jpg.import
Added  Textures/walls/damaged_plaster_nor_gl_2k.jpg
Added  Textures/walls/damaged_plaster_nor_gl_2k.jpg.import
Added  Textures/wood/distressed_painted_planks_arm_2k.jpg
Added  Textures/wood/distressed_painted_planks_arm_2k.jpg.import
Added  Textures/wood/distressed_painted_planks_diff_2k.jpg
Added  Textures/wood/distressed_painted_planks_diff_2k.jpg.import
Added  Textures/wood/distressed_painted_planks_disp_2k.jpg
Added  Textures/wood/distressed_painted_planks_disp_2k.jpg.import
Added  Textures/wood/distressed_painted_planks_nor_gl_2k.jpg
Added  Textures/wood/distressed_painted_planks_nor_gl_2k.jpg.import
Added  Textures/wood/raw_wooden_floor_01_arm_1k.jpg
Added  Textures/wood/raw_wooden_floor_01_arm_1k.jpg.import
Added  Textures/wood/raw_wooden_floor_01_diff_1k.jpg
Added  Textures/wood/raw_wooden_floor_01_diff_1k.jpg.import
Added  Textures/wood/raw_wooden_floor_01_disp_1k.jpg
Added  Textures/wood/raw_wooden_floor_01_disp_1k.jpg.import
Added  Textures/wood/raw_wooden_floor_01_nor_gl_1k.jpg
Added  Textures/wood/raw_wooden_floor_01_nor_gl_1k.jpg.import
Added  Textures/wood/weathered_peeling_timber_arm_1k.jpg
Added  Textures/wood/weathered_peeling_timber_arm_1k.jpg.import
Added  Textures/wood/weathered_peeling_timber_diff_1k.jpg
Added  Textures/wood/weathered_peeling_timber_diff_1k.jpg.import
Added  Textures/wood/weathered_peeling_timber_disp_1k.jpg
Added  Textures/wood/weathered_peeling_timber_disp_1k.jpg.import
Added  Textures/wood/weathered_peeling_timber_nor_gl_1k.jpg
Added  Textures/wood/weathered_peeling_timber_nor_gl_1k.jpg.import
Added  Textures/wood/weathered_planks_arm_1k.jpg
Added  Textures/wood/weathered_planks_arm_1k.jpg.import
Added  Textures/wood/weathered_planks_diff_1k.jpg
Added  Textures/wood/weathered_planks_diff_1k.jpg.import
Added  Textures/wood/weathered_planks_disp_1k.jpg
Added  Textures/wood/weathered_planks_disp_1k.jpg.import
Added  Textures/wood/weathered_planks_nor_gl_1k.jpg
Added  Textures/wood/weathered_planks_nor_gl_1k.jpg.import
Added  UI/baba_roga_atmosphere.gdshader
Added  UI/baba_roga_atmosphere.gdshader.uid
Modified  UI/game_settings.gd
Modified  baba_roga.tscn
Modified  character_body_3d.gd
Modified  door.gd
Added  materials/brown_mud_02.tres
Added  materials/clay_roof_tiles_02.tres
Added  materials/coral_fort_wall_02.tres
Added  materials/damaged_plaster.tres
Added  materials/distressed_painted_planks.tres
Added  materials/dry_river_pebbles.tres
Added  materials/entrance_stone_parallax.tres
Added  materials/farm_soil.tres
Added  materials/forest_leaves_02.tres
Added  materials/plaster_grain_normal.tres
Added  materials/plaster_macro_noise.tres
Added  materials/raw_wooden_floor_01.tres
Added  materials/rusty_metal.tres
Added  materials/weathered_peeling_timber.tres
Added  materials/weathered_planks.tres
Added  materials/weathered_wall_stone.tres
Added  materials/yard_ground.gdshader
Added  materials/yard_ground.gdshader.uid
Added  materials/yard_ground_fog.gdshader
Added  materials/yard_ground_fog.gdshader.uid
Added  materials/yard_moon.gdshader
Added  materials/yard_moon.gdshader.uid
Added  materials/yard_wind.gdshader
Added  materials/yard_wind.gdshader.uid
Modified  player.tscn</pre>
</details>

<details><summary>Restyle pause and settings menus and fix forest interpolation</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/b6501c09afcffbba5e8cb6401a8c1e1537b07acd)

<pre>Modified  Drekavac.tscn
Modified  DrekavacTerrainData/fir_forest_detail.gd
Modified  DrekavacTerrainData/river_ripples.tres
Modified  UI/game_settings.gd
Added  UI/menu_backdrop.gdshader
Added  UI/menu_backdrop.gdshader.uid
Added  UI/slider_dot.svg
Added  UI/slider_dot.svg.import
Added  UI/toggle_off.svg
Added  UI/toggle_off.svg.import
Added  UI/toggle_on.svg
Added  UI/toggle_on.svg.import
Modified  project.godot</pre>
</details>

<details><summary>Use WorldEnvironment for Baba Roga fog</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/ef95f3e3dbceaa9f27bf596412077311c9ded38a)

<pre>Modified  baba_roga.tscn</pre>
</details>

<details><summary>Add Baba Roga quest, cauldron routine, and eye throw</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/c606b58f79bfb8f9d8a0c6573efd4418ea52fb38)

<pre>Added  Items/adventure_inventory.gd
Added  Items/adventure_inventory.gd.uid
Added  Items/adventure_menu.gd
Added  Items/adventure_menu.gd.uid
Added  Items/baba_roga_eye.gdshader
Added  Items/baba_roga_eye.gdshader.uid
Added  Items/baba_roga_eye.tscn
Added  Items/baba_roga_eye_icon.png
Added  Items/baba_roga_eye_icon.png.import
Added  Items/baba_roga_eye_model.tscn
Added  Items/baba_roga_scroll_portrait.png
Added  Items/baba_roga_scroll_portrait.png.import
Added  Items/blinding_despair.tscn
Added  Items/blinding_despair_bottle.tscn
Added  Items/blinding_despair_icon.png
Added  Items/blinding_despair_icon.png.import
Added  Items/blinding_despair_projectile.gd
Added  Items/blinding_despair_projectile.gd.uid
Added  Items/blinding_despair_projectile.tscn
Added  Items/field_scroll_icon.png
Added  Items/field_scroll_icon.png.import
Added  Items/mountain_eye_glow.gdshader
Added  Items/mountain_eye_glow.gdshader.uid
Added  Items/mountain_eye_socket.gd
Added  Items/mountain_eye_socket.gd.uid
Added  Items/mountain_eye_socket.tscn
Added  Items/parchment.gdshader
Added  Items/parchment.gdshader.uid
Modified  Items/pickup.gd
Added  Items/summit_chest.gd
Added  Items/summit_chest.gd.uid
Added  Items/summit_chest.tscn
Modified  Models/BabaRoga/baba_roga.gd
Modified  Models/BabaRoga/cauldron.gd
Modified  Models/BabaRoga/cauldron.tscn
Modified  Models/BabaRoga/cauldron_broth.gdshader
Added  Models/BabaRoga/potion_shelf.tscn
Modified  Models/Flashlight/flashlight.gd
Modified  Models/Player/Emotes/player_emotes.gd
Modified  Textures/gray_rocks_diff_1k.jpg.import
Modified  UI/game_settings.gd
Modified  baba_roga.tscn
Modified  character_body_3d.gd
Modified  player.tscn
Modified  project.godot</pre>
</details>

<details><summary>Merge latest main while preserving Drekavac settings and river updates</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/6c0962f7820c5dc0225e1eb10b687347240f3841)

<pre>Modified  Models/BabaRoga/BabaRoga.glb
Added  Models/BabaRoga/BlenderSource/.gdignore
Added  Models/BabaRoga/BlenderSource/BabaRoga_Hunched.blend
Added  Models/BabaRoga/Cauldron.glb
Added  Models/BabaRoga/Cauldron.glb.import
Modified  Models/BabaRoga/baba_roga.gd
Added  Models/BabaRoga/cauldron.gd
Added  Models/BabaRoga/cauldron.gd.uid
Added  Models/BabaRoga/cauldron.tscn
Added  Models/BabaRoga/cauldron_broth.gdshader
Added  Models/BabaRoga/cauldron_broth.gdshader.uid
Added  Models/BabaRoga/cauldron_flame.gdshader
Added  Models/BabaRoga/cauldron_flame.gdshader.uid
Modified  Models/BabaRoga/house_navigation.tres
Modified  Models/Flashlight/flashlight.gd
Added  Models/Player/BlenderSource/.gdignore
Added  Models/Player/BlenderSource/PlayableCharacter.blend
Added  Models/Player/Caretaker.glb
Added  Models/Player/Caretaker.glb.import
Modified  Models/Player/Emotes/first_person_hand.tscn
Modified  Models/Player/Emotes/player_emotes.gd
Modified  Models/Player/caretaker.tscn
Modified  Models/Player/player_appearance.gd
Modified  TerrainData/terrain3d-01-01.res
Modified  baba_roga.tscn
Modified  character_body_3d.gd
Modified  player.tscn</pre>
</details>

<details><summary>Improve Drekavac river, forest performance and in-game settings</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/8bf1788ad06f5444f2a7aaddd05d051b51fb46e9)

<pre>Modified  Drekavac.tscn
Modified  DrekavacTerrainData/drekavac_river.res
Modified  DrekavacTerrainData/fir_forest.scn
Added  DrekavacTerrainData/fir_forest_detail.gd
Added  DrekavacTerrainData/fir_forest_detail.gd.uid
Added  DrekavacTerrainData/river_ripples.tres
Added  DrekavacTerrainData/river_underside.gdshader
Added  DrekavacTerrainData/river_underside.gdshader.uid
Added  DrekavacTerrainData/river_underwater.gd
Added  DrekavacTerrainData/river_underwater.gd.uid
Modified  DrekavacTerrainData/river_water.gdshader
Modified  DrekavacTerrainData/riverbed_rocks.tscn
Modified  DrekavacTerrainData/terrain3d-01-01.res
Modified  DrekavacTerrainData/terrain3d_00-01.res
Modified  DrekavacTerrainData/terrain3d_00-02.res
Modified  DrekavacTerrainData/terrain3d_00-03.res
Modified  DrekavacTerrainData/terrain3d_00_00.res
Modified  Models/Flashlight/flashlight.gd
Modified  Models/Vegetation/FirTree01/fir_a_distant.png
Modified  Models/Vegetation/FirTree01/fir_a_wide.res
Modified  Models/Vegetation/FirTree01/fir_b_distant.png
Modified  Models/Vegetation/FirTree01/fir_b_wide.res
Modified  Models/Vegetation/FirTree01/fir_c_distant.png
Modified  Models/Vegetation/FirTree01/fir_c_wide.res
Added  Models/Vegetation/FirTree01/fir_trunk_bark.tres
Modified  Textures/Ground037_1K-JPG_Color.jpg.import
Modified  Textures/grass_ground_diff_1k.jpg.import
Modified  Textures/gray_rocks_diff_1k.jpg.import
Modified  Textures/leaf_scattered_gravel_diff_1k.jpg.import
Modified  Textures/rock_face_04_diff_1k.jpg.import
Added  UI/game_settings.gd
Added  UI/game_settings.gd.uid
Modified  baba_roga.tscn
Modified  character_body_3d.gd
Modified  player.tscn
Modified  project.godot</pre>
</details>

<details><summary>Merge remote-tracking branch 'origin/main'</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/cc86a106d62b9f671afc69f848d47ac44bac7e26)

<pre>Modified  Drekavac.tscn
Added  DrekavacTerrainData/drekavac_river.res
Added  DrekavacTerrainData/fir_forest.scn
Added  DrekavacTerrainData/river_water.gdshader
Added  DrekavacTerrainData/river_water.gdshader.uid
Added  DrekavacTerrainData/riverbed_rocks.tscn
Modified  DrekavacTerrainData/terrain3d-01-01.res
Added  DrekavacTerrainData/terrain3d-01-02.res
Added  DrekavacTerrainData/terrain3d-01-03.res
Modified  DrekavacTerrainData/terrain3d-01_00.res
Added  DrekavacTerrainData/terrain3d-02-01.res
Added  DrekavacTerrainData/terrain3d-02-02.res
Added  DrekavacTerrainData/terrain3d-02-03.res
Added  DrekavacTerrainData/terrain3d-02_00.res
Modified  DrekavacTerrainData/terrain3d_00-01.res
Added  DrekavacTerrainData/terrain3d_00-02.res
Added  DrekavacTerrainData/terrain3d_00-03.res
Modified  DrekavacTerrainData/terrain3d_00_00.res
Added  DrekavacTerrainData/terrain3d_01-01.res
Added  DrekavacTerrainData/terrain3d_01-02.res
Added  DrekavacTerrainData/terrain3d_01-03.res
Added  DrekavacTerrainData/terrain3d_01_00.res
Added  DrekavacTerrainData/terrain_assets.tres
Added  Models/Vegetation/FirTree01/BlenderSource/.gdignore
Added  Models/Vegetation/FirTree01/BlenderSource/fir_tree_01_1k.blend
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_bark_diff_1k.png
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_bark_disp_1k.png
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_bark_nor_gl_1k.png
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_bark_rough_1k.png
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_trunk_a_diff_1k.png
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_trunk_a_nor_gl_1k.png
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_trunk_a_rough_1k.png
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_trunk_b_diff_1k.png
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_trunk_b_nor_gl_1k.png
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_trunk_b_rough_1k.png
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_trunk_c_diff_1k.png
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_trunk_c_nor_gl_1k.png
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_trunk_c_rough_1k.png
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_twig_alpha_1k.png
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_twig_diff_1k.png
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_twig_mask_1k.png
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_twig_nor_gl_1k.png
Added  Models/Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_twig_rough_1k.png
Added  Models/Vegetation/FirTree01/fir_a_distant.png
Added  Models/Vegetation/FirTree01/fir_a_distant.png.import
Added  Models/Vegetation/FirTree01/fir_a_wide.res
Added  Models/Vegetation/FirTree01/fir_b_distant.png
Added  Models/Vegetation/FirTree01/fir_b_distant.png.import
Added  Models/Vegetation/FirTree01/fir_b_wide.res
Added  Models/Vegetation/FirTree01/fir_c_distant.png
Added  Models/Vegetation/FirTree01/fir_c_distant.png.import
Added  Models/Vegetation/FirTree01/fir_c_wide.res
Added  Models/Vegetation/FirTree01/fir_trees.glb
Added  Models/Vegetation/FirTree01/fir_trees.glb.import
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_bark_diff.png
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_bark_diff.png.import
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_bark_nor_gl.png
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_bark_nor_gl.png.import
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_trunk_a_diff.png
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_trunk_a_diff.png.import
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_trunk_a_nor_gl.png
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_trunk_a_nor_gl.png.import
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_trunk_b_diff.png
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_trunk_b_diff.png.import
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_trunk_b_nor_gl.png
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_trunk_b_nor_gl.png.import
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_trunk_c_diff.png
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_trunk_c_diff.png.import
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_trunk_c_nor_gl.png
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_trunk_c_nor_gl.png.import
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_twig_diff-fir_tree_01_twig_alpha.png
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_twig_diff-fir_tree_01_twig_alpha.png.import
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_twig_nor_gl.png
Added  Models/Vegetation/FirTree01/fir_trees_fir_tree_01_twig_nor_gl.png.import
Added  Textures/leaf_scattered_gravel_diff_1k.jpg
Added  Textures/leaf_scattered_gravel_diff_1k.jpg.import
Added  addons/terrain_3d/csharp/.gdignore
Modified  addons/terrain_3d/src/double_slider.gd
Added  demo/csharp/.gdignore
Modified  project.godot</pre>
</details>

<details><summary>Add inventory, mental health, battery-powered flashlight and roaming Baba Roga</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/09253b4425a49c7b485df2093f28f1e78e2227dc)

<pre>Added  Items/battery.tscn
Added  Items/battery_icon.png
Added  Items/battery_icon.png.import
Added  Items/cigarette_box.tscn
Added  Items/cigarette_box_icon.png
Added  Items/cigarette_box_icon.png.import
Added  Items/flashlight_icon.png
Added  Items/flashlight_icon.png.import
Added  Items/pickup.gd
Added  Items/pickup.gd.uid
Added  Models/BabaRoga/BabaRoga.glb
Added  Models/BabaRoga/BabaRoga.glb.import
Added  Models/BabaRoga/BabaRoga.tscn
Added  Models/BabaRoga/BabaRoga_AmberIris.png
Added  Models/BabaRoga/BabaRoga_AmberIris.png.import
Added  Models/BabaRoga/BabaRoga_AshHair.png
Added  Models/BabaRoga/BabaRoga_AshHair.png.import
Added  Models/BabaRoga/BabaRoga_Blackthorn.png
Added  Models/BabaRoga/BabaRoga_Blackthorn.png.import
Added  Models/BabaRoga/BabaRoga_CloudedEye.png
Added  Models/BabaRoga/BabaRoga_CloudedEye.png.import
Added  Models/BabaRoga/BabaRoga_CreasesAndLips.png
Added  Models/BabaRoga/BabaRoga_CreasesAndLips.png.import
Added  Models/BabaRoga/BabaRoga_DeepShadow.png
Added  Models/BabaRoga/BabaRoga_DeepShadow.png.import
Added  Models/BabaRoga/BabaRoga_DriedLinen.png
Added  Models/BabaRoga/BabaRoga_DriedLinen.png.import
Added  Models/BabaRoga/BabaRoga_HairUnderlayer.png
Added  Models/BabaRoga/BabaRoga_HairUnderlayer.png.import
Added  Models/BabaRoga/BabaRoga_PeatWool.png
Added  Models/BabaRoga/BabaRoga_PeatWool.png.import
Added  Models/BabaRoga/BabaRoga_StainedIvory.png
Added  Models/BabaRoga/BabaRoga_StainedIvory.png.import
Added  Models/BabaRoga/BabaRoga_WeatheredSkin.png
Added  Models/BabaRoga/BabaRoga_WeatheredSkin.png.import
Added  Models/BabaRoga/baba_roga.gd
Added  Models/BabaRoga/baba_roga.gd.uid
Added  Models/BabaRoga/house_navigation.tres
Added  Models/BabaRoga/woods_navigation.res
Modified  Models/Flashlight/flashlight.gd
Added  Models/Flashlight/torch.tscn
Modified  Models/House/window_glass.tscn
Added  Models/Player/Emotes/cigarette_pack.glb
Added  Models/Player/Emotes/cigarette_pack.glb.import
Added  Models/Player/Emotes/cigarette_pack_cigarette_pack_diff.png
Added  Models/Player/Emotes/cigarette_pack_cigarette_pack_diff.png.import
Added  Models/Player/Emotes/cigarette_pack_cigarette_pack_metal-cigarette_pack_rough.png
Added  Models/Player/Emotes/cigarette_pack_cigarette_pack_metal-cigarette_pack_rough.png.import
Added  Models/Player/Emotes/cigarette_pack_cigarette_pack_nor_gl.png
Added  Models/Player/Emotes/cigarette_pack_cigarette_pack_nor_gl.png.import
Added  Models/Player/Emotes/exhale_smoke.tscn
Added  Models/Player/Emotes/first_person_hand.tscn
Added  Models/Player/Emotes/left_hand.glb
Added  Models/Player/Emotes/left_hand.glb.import
Added  Models/Player/Emotes/player_emotes.gd
Added  Models/Player/Emotes/player_emotes.gd.uid
Added  Models/Player/Emotes/smoke_puff.png
Added  Models/Player/Emotes/smoke_puff.png.import
Added  Models/Player/caretaker.tscn
Added  SFX/BabaRogaSFX/damage_taken.mp3
Added  SFX/BabaRogaSFX/damage_taken.mp3.import
Added  SFX/BabaRogaSFX/door_close.wav
Added  SFX/BabaRogaSFX/door_close.wav.import
Added  SFX/BabaRogaSFX/door_open.wav
Added  SFX/BabaRogaSFX/door_open.wav.import
Added  SFX/BabaRogaSFX/dooropening.mp3
Added  SFX/BabaRogaSFX/dooropening.mp3.import
Added  SFX/BabaRogaSFX/universfield-eerie-sudden-shock-454675.mp3
Added  SFX/BabaRogaSFX/universfield-eerie-sudden-shock-454675.mp3.import
Modified  baba_roga.tscn
Modified  character_body_3d.gd
Modified  door.gd
Modified  player.tscn
Modified  project.godot</pre>
</details>

<details><summary>Improve shared player flashlight and decorate Baba Roga house</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/200e6f6bb780972e333c08529f2bca2d61db38cb)

<pre>Modified  Models/Flashlight/hand_flashlight.glb
Added  Models/House/GothicBed_01.glb
Added  Models/House/GothicBed_01.glb.import
Added  Models/House/GothicBed_01_GothicBed_01_diff_4k.png
Added  Models/House/GothicBed_01_GothicBed_01_diff_4k.png.import
Added  Models/House/GothicBed_01_GothicBed_01_metallic-GothicBed_01_roughness.png
Added  Models/House/GothicBed_01_GothicBed_01_metallic-GothicBed_01_roughness.png.import
Added  Models/House/GothicBed_01_GothicBed_01_nor_gl_4k.png
Added  Models/House/GothicBed_01_GothicBed_01_nor_gl_4k.png.import
Added  Models/House/gallinera_chair.glb
Added  Models/House/gallinera_chair.glb.import
Added  Models/House/gallinera_chair_gallinera_chair_diff_4k.png
Added  Models/House/gallinera_chair_gallinera_chair_diff_4k.png.import
Added  Models/House/gallinera_chair_gallinera_chair_nor_gl_4k.png
Added  Models/House/gallinera_chair_gallinera_chair_nor_gl_4k.png.import
Added  Models/House/gallinera_chair_gallinera_chair_rough_4k.png
Added  Models/House/gallinera_chair_gallinera_chair_rough_4k.png.import
Added  Models/House/gothic_coffee_table.glb
Added  Models/House/gothic_coffee_table.glb.import
Added  Models/House/gothic_coffee_table_gothic_coffee_table_diff_4k.png
Added  Models/House/gothic_coffee_table_gothic_coffee_table_diff_4k.png.import
Added  Models/House/gothic_coffee_table_gothic_coffee_table_nor_gl_4k.png
Added  Models/House/gothic_coffee_table_gothic_coffee_table_nor_gl_4k.png.import
Added  Models/House/gothic_coffee_table_gothic_coffee_table_rough_4k.png
Added  Models/House/gothic_coffee_table_gothic_coffee_table_rough_4k.png.import
Added  Models/House/industrial_storage_cart.glb
Added  Models/House/industrial_storage_cart.glb.import
Added  Models/House/industrial_storage_cart_industrial_storage_cart_diff_4k.png
Added  Models/House/industrial_storage_cart_industrial_storage_cart_diff_4k.png.import
Added  Models/House/industrial_storage_cart_industrial_storage_cart_metal-industrial_storage_cart_rough.png
Added  Models/House/industrial_storage_cart_industrial_storage_cart_metal-industrial_storage_cart_rough.png.import
Added  Models/House/industrial_storage_cart_industrial_storage_cart_nor_gl_4k.png
Added  Models/House/industrial_storage_cart_industrial_storage_cart_nor_gl_4k.png.import
Added  Models/House/sofa_03.glb
Added  Models/House/sofa_03.glb.import
Added  Models/House/sofa_03_sofa_03_diff.png.png
Added  Models/House/sofa_03_sofa_03_diff.png.png.import
Added  Models/House/sofa_03_sofa_03_diff_4k.png
Added  Models/House/sofa_03_sofa_03_diff_4k.png.import
Added  Models/House/sofa_03_sofa_03_nor_gl_4k.png
Added  Models/House/sofa_03_sofa_03_nor_gl_4k.png.import
Added  Models/House/sofa_03_sofa_03_rough_4k.png
Added  Models/House/sofa_03_sofa_03_rough_4k.png.import
Added  Models/House/steel_frame_shelves_03.glb
Added  Models/House/steel_frame_shelves_03.glb.import
Added  Models/House/steel_frame_shelves_03_steel_frame_shelves_03_diff_4k.png
Added  Models/House/steel_frame_shelves_03_steel_frame_shelves_03_diff_4k.png.import
Added  Models/House/steel_frame_shelves_03_steel_frame_shelves_03_drawers_diff_4k.png
Added  Models/House/steel_frame_shelves_03_steel_frame_shelves_03_drawers_diff_4k.png.import
Added  Models/House/steel_frame_shelves_03_steel_frame_shelves_03_drawers_nor_gl_4k.png
Added  Models/House/steel_frame_shelves_03_steel_frame_shelves_03_drawers_nor_gl_4k.png.import
Added  Models/House/steel_frame_shelves_03_steel_frame_shelves_03_drawers_rough_4k.png
Added  Models/House/steel_frame_shelves_03_steel_frame_shelves_03_drawers_rough_4k.png.import
Added  Models/House/steel_frame_shelves_03_steel_frame_shelves_03_metal-steel_frame_shelves_03_rough.png
Added  Models/House/steel_frame_shelves_03_steel_frame_shelves_03_metal-steel_frame_shelves_03_rough.png.import
Added  Models/House/steel_frame_shelves_03_steel_frame_shelves_03_nor_gl_4k.png
Added  Models/House/steel_frame_shelves_03_steel_frame_shelves_03_nor_gl_4k.png.import
Added  Models/House/window_glass.tscn
Added  Models/House/wooden_stool_02.glb
Added  Models/House/wooden_stool_02.glb.import
Added  Models/House/wooden_stool_02_wooden_stool_02_diff_4k.png
Added  Models/House/wooden_stool_02_wooden_stool_02_diff_4k.png.import
Added  Models/House/wooden_stool_02_wooden_stool_02_nor_gl_4k.png
Added  Models/House/wooden_stool_02_wooden_stool_02_nor_gl_4k.png.import
Added  Models/House/wooden_stool_02_wooden_stool_02_rough_4k.png
Added  Models/House/wooden_stool_02_wooden_stool_02_rough_4k.png.import
Added  Models/Player/holding_arm.glb
Added  Models/Player/holding_arm.glb.import
Added  Models/Player/player_appearance.gd
Added  Models/Player/player_appearance.gd.uid
Added  Models/Player/villager.glb
Added  Models/Player/villager.glb.import
Modified  baba_roga.tscn
Modified  player.tscn</pre>
</details>
