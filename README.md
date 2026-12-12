# Balkan Urban Legends

A Godot 4.7 horror game with two levels. Open `baba_roga.tscn` or `Drekavac.tscn` in Godot and press **F6** to play that level. Both instance `player.tscn`. Edit that scene to update the player and flashlight across both levels.

## Baba Roga level

Open the summit chest for the flashlight and scroll. Hold **E** at the well to raise the key, then use it to unlock the house. Collect the salt in the basement, the lighter from the campsite crate, and the birthday card from the cake in the upstairs bedroom. Photograph Baba Roga while she stirs her pot. Equip the scroll and look down to read the checklist. After all four objectives are complete, the scroll shows the map. Follow its red X to the glowing hollow on the western mountain. Aim at each labeled recess and press **E** to place the lighter, salt, birthday card, and photo. Then press **E** at the center to enter Drekavac.

Baba Roga patrols the rock trail, searches around the campsite, and visits the ritual site. She senses when you enter the house and can open the house door while it is locked to you. Every minute she heads for the basement to stir the pot, where she focuses on cooking. Photograph her and the pot while she's stirring to unlock the use of Blinding Despair. You can shoot from anywhere with a clear view or hide in the basement crate, hold **RMB** to peek, and press **C** to use the camcorder. When she grabs you, alternate **A** and **D** or the left and right arrows to break free. Each capture makes the struggle harder, including after a checkpoint retry. The flashlight's high beam can also help you survive.

Two trash cans sit in front of the house, one at the campsite, and one along the trail. Each has one seat. The house wardrobe has two seats. Hold the right mouse button to peek while hiding. Baba Roga can spot you peeking at close range.

Sanity below 20 increases blur and head bob. At zero sanity, you begin losing health. Drag items between slots to reorganize the monochrome inventory and hotbar. Spatial audio includes screams during capture and whispers as you approach the ritual. The settings menu has independent volume controls for Master, SFX, Ambience, Music, and Voice/Monster.

### Editing the house and grounds

- In `baba_roga.tscn`, expand **BabaRogasHouse → YardDressing** for exterior props, vegetation, lighting, and decals. Open **WallDetails** inside that branch for chipped plaster, exposed masonry, stone door and window trim, and damp stains.
- Open **BabaRogasHouse → HouseDread** for interior props, including the refuge screen, rocking chair, table settings, and family photos. The scenery is saved as editable nodes. At runtime, compatible static props and vegetation are batched and Terrain3D trunk collision is streamed around the player.
- Select **Terrain3D** to edit the painted forest. The tree asset uses three distance-based levels of detail. Trunk collision uses the painted instances.
- The scroll uses Newsreader with a red Nosifer warning. To replace the portrait, swap the texture at `Items/baba_roga_portrait_placeholder.svg` or assign a new one to the portrait slot in `Items/adventure_menu.gd`.
- Select **WorldEnvironment** and open its **Environment** resource to edit fog and background lighting. The outdoor depth-of-field settings are in `Models/BabaRoga/baba_roga_exterior.gd` and take effect with **Graphics → Volumetric fog** enabled.
- Shared materials live in `materials/`. The front door and the stone beside it have editable height maps that activate within 11 metres. The plaster, wood, roof, and stone use normal maps for surface detail. See [CREDITS.md](CREDITS.md) for the Poly Haven assets.

## Drekavac campsite

The forest campsite has a restored stone church and two ruined houses. The buildings use weathered plank floors. The houses have glazed windows with dark wood frames, and their doors and furniture have collision. The west house entrance has a splintered door leaf and a second leaf folded against the wall. Inside the church, 14 candle flames flicker independently.

### Latest Drekavac updates

- The camp scream leads into objectives to investigate the campsite, collect the map, and find the altar cross. The map and pickups highlight when aimed at.
- Drekavac roams near the village, investigates whistles, crosses the log bridge, and breaks off a chase when the player gets away. The cross can repel him while equipped. An enraged charge can knock it out of the player's hand for recovery.
- Press **Left Ctrl** to crouch and **H** to whistle. The whistle plays at a consistent level for the player while Drekavac can hear it from farther away than he can see.
- Updated the forest floor and vegetation, added matching normal maps, and improved candle, lantern, and flashlight lighting. Ultra keeps full resolution textures with lighter fog and shadow processing.
- An abandoned palace stands in the forest north-east of the campsite, reached by an overgrown path. Solve the guardian puzzle inside to reach the hidden vault and the **Blood of a Dead Drekavac**. See [Drekavac palace ruins](#drekavac-palace-ruins--2026-12-12) below.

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
| Left Ctrl | Crouch |
| H | Whistle |
| G | Hold your breath underwater |
| M | Open or close the world map once you have it |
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

Every key in this table except Tab, 1–5, F1–F2, and Escape can be rebound in **Settings → Controls**.

The flashlight has a dedicated top-right slot. Using a cigarette slot starts the smoking animation and consumes one cigarette immediately. Using a battery slot consumes the battery and fully recharges the flashlight when its charge is below 100%.

## Gameplay history — 2026-11-27

- Rebuilt the shared player with the caretaker model, a connected rigged left hand, and reference-guided thumbs-up, middle-finger, and two-hand cigarette-lighting animations. Added a separate flashlight model with an arm that raises and lowers as its mode changes.
- Added a white health bar starting at 100, a mental-health bar starting at 50/100, a dot crosshair, and five inventory slots with item icons, number-key labels, and remaining counts.
- Looking directly at Baba Roga with an unobstructed crosshair drains 2 mental health per second. Finishing a cigarette restores 20 mental health, capped at 100.
- Added a red-and-white cigarette pack to the first-floor coffee table. Aiming within 2.5 metres shows white “press E” text. Picking up the box removes it from the table and adds 20 cigarettes to inventory. Starting a smoke uses one cigarette. Emptying the box removes its inventory entry and restores a fresh box at the same table position.
- The flashlight starts in slot 1 with 100% battery. Close range drains 0.3 percentage points per second, far range drains 5, and an empty flashlight switches off. Added three consumable spare batteries on the second-floor shelving unit, with accessible shelf collisions.
- Added the detailed Baba Roga model, rig, face/hair/teeth/clothing textures, and staff attacks. Her current detection radius is 10 metres with a clear line of sight. A direct hit from the flashlight in far-range mode interrupts her attack and makes her flee for 5 seconds after the last hit, followed by searching and a 1-second detection delay.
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

## Drekavac level update — 2026-11-30

- Added a rotating night sky with a visible moon and stars while keeping the forest fog. Adjusted the fallen log's position and the distance at which nearby firs use their detailed meshes.
- Used the same flowing ripples on both sides of the river surface. The surface stays see-through from underwater, with a blue-green tint and fog.
- Added a 100-point oxygen meter under Health and Sanity that appears while submerged. Hold **G** to slow oxygen loss. The breath timer counts down from 14 seconds and warns when to release. Holding through the timer causes drowning, and running out of oxygen makes the health bar drain.
- Added the Drekavac creature to the level with random dry-ground spawns near the player's starting point. It roams on all fours, sometimes sprints or jumps between firs, and stands on two legs to scream before it gives chase. It gives up when the player escapes into the river, gets far enough away, or stays out of sight.
- The creature can cross the fallen log while roaming or chasing, with foot placement that follows the terrain and the log. The player starts the level with an unlimited-battery flashlight. Press **F** to cycle its modes.

## Drekavac palace ruins — 2026-12-12

- Added a large abandoned medieval palace to the Drekavac forest, north-east of the campsite (`PalaceRuins` in `Drekavac.tscn`, at 410, 7.34, −375). An overgrown path leads from the forest to the only usable entrance, a damaged gatehouse with a half-raised portcullis. The rest of the outer wall, its broken towers, and the rubble-filled east breach cannot be crossed.
- Explore the ruined courtyard, the throne hall, the residential east wing (study and bedroom), the guard room, the chapel, and the alchemist's laboratory. Notes and the journal on the study desk tell the story.
- Press three stone guardians in the order the journal gives: the Eye behind the collapsed statue in the throne hall, the Hand in the guard room, and the Heart at the chapel altar. A wrong order grinds every stone back out with a low groan and a tremor. The right order slides the laboratory's stone bookshelf aside and opens the stairs to the hidden vault.
- The vault has a storage room of spoiled bottles, cells, and a specimen chamber. The final note and the broken-circle mark lead to the hidden compartment that holds the **Blood of a Dead Drekavac**. Taking it starts a short horror event, and the objective then asks you to leave through the main gate. The puzzle, vault, and vial state are saved with checkpoints.
- Everything for the palace is in `Models/DrekavacCamp/drekavacoldbigruin/`: scenes, models, baked meshes, 1K textures, materials, shaders, scripts, audio, particles, animations, the quest item, and `licenses/CREDITS.md` (all downloaded assets are CC0 from Poly Haven and ambientCG). Its own `README.md` describes the scene layout and how to rebuild it.
- Trees that overlap the palace footprint or its path are not removed in this commit (the forest data file was left untouched so no one else's changes are overwritten). Run `scripts/tools/clear_palace_firs.gd` from the palace folder in the Godot editor to remove them.
- The world map shows the palace, its clearing, and the path, with an "Abandoned palace" label.
- The metal cross is now held in the Caretaker's own textured hand, the same as the flashlight: the left hand while the flashlight is raised, the right hand otherwise.
- **Settings → Controls** can now rebind Crouch, World Map, Whistle, and Hold Breath. **Graphics → Small detail distance** sets how far props, plants, rubble, and stains stay visible. **Accessibility → Camera shake** turns off the puzzle and horror-event tremors.
- Added `Models/DrekavacCamp/drekavacoldbigruin/scripts/tools/test_palace.gd` (puzzle, vault, pickup, persistence, and collision checks) and `test_hands.gd` (held items, map, and settings captures). Run them in a windowed Godot with `--script`.

<!-- game-changes -->

<details><summary>Publish complete Drekavac level and asset updates</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/d3587798f12f8ee17a1cc57fb34111632944e745)

<pre>Modified  CREDITS.md
Modified  Drekavac.tscn
Modified  DrekavacModel.tscn
Added  DrekavacTerrainData/forest_understory.tscn
Added  DrekavacTerrainData/pale_rocky_scree.res
Modified  DrekavacTerrainData/terrain3d-01-01.res
Modified  DrekavacTerrainData/terrain3d-01-02.res
Modified  DrekavacTerrainData/terrain3d-01-03.res
Modified  DrekavacTerrainData/terrain3d-01_00.res
Modified  DrekavacTerrainData/terrain3d-02-02.res
Modified  DrekavacTerrainData/terrain3d-02-03.res
Modified  DrekavacTerrainData/terrain3d_00-01.res
Modified  DrekavacTerrainData/terrain3d_00-02.res
Modified  DrekavacTerrainData/terrain3d_00-03.res
Modified  DrekavacTerrainData/terrain3d_00_00.res
Modified  DrekavacTerrainData/terrain3d_01-01.res
Modified  DrekavacTerrainData/terrain3d_01-02.res
Modified  DrekavacTerrainData/terrain3d_01-03.res
Modified  DrekavacTerrainData/terrain3d_01_00.res
Added  DrekavacTerrainData/understory_fern.res
Modified  Items/adventure_menu.gd
Added  Items/cross_center_wood.gdshader
Added  Items/cross_center_wood.gdshader.uid
Added  Items/drekavac_world_map.gd
Added  Items/drekavac_world_map.gd.uid
Added  Items/drekavac_world_map.png
Added  Items/drekavac_world_map.png.import
Added  Items/drekavac_world_map_pickup.tscn
Added  Items/metal_cross.tscn
Added  Items/metal_cross_icon.svg
Added  Items/metal_cross_icon.svg.import
Added  Items/metal_cross_pickup.tscn
Modified  Items/pickup.gd
Added  Items/pickup_outline.gdshader
Added  Items/pickup_outline.gdshader.uid
Added  Items/shelf_cigarettes.tscn
Modified  Models/Drekavac/BlenderSource/build_drekavac.py
Added  Models/Drekavac/Textures/drekavac_skin_color.png
Added  Models/Drekavac/Textures/drekavac_skin_color.png.import
Added  Models/Drekavac/Textures/drekavac_skin_normal.png
Added  Models/Drekavac/Textures/drekavac_skin_normal.png.import
Added  Models/Drekavac/Textures/drekavac_skin_roughness.png
Added  Models/Drekavac/Textures/drekavac_skin_roughness.png.import
Modified  Models/Drekavac/drekavac_ai.gd
Modified  Models/Drekavac/drekavac_foot_placement.gd
Modified  Models/Drekavac/drekavac_model.gd
Added  Models/Drekavac/drekavac_reference.glb
Added  Models/Drekavac/drekavac_reference.glb.import
Added  Models/Drekavac/drekavac_reference_drekavac_skin_color.png
Added  Models/Drekavac/drekavac_reference_drekavac_skin_color.png.import
Added  Models/Drekavac/drekavac_reference_drekavac_skin_normal.png
Added  Models/Drekavac/drekavac_reference_drekavac_skin_normal.png.import
Added  Models/Drekavac/drekavac_reference_drekavac_skin_roughness.png
Added  Models/Drekavac/drekavac_reference_drekavac_skin_roughness.png.import
Added  Models/Drekavac/drekavac_scream.wav
Added  Models/Drekavac/drekavac_scream.wav.import
Added  Models/DrekavacCamp/Ruins/bench_collision.res
Added  Models/DrekavacCamp/Sounds/freesound_community-whisle-86357.mp3
Added  Models/DrekavacCamp/Sounds/freesound_community-whisle-86357.mp3.import
Added  Models/DrekavacCamp/Sounds/girlCamp-scream-horror-sfx-490908.mp3
Added  Models/DrekavacCamp/Sounds/girlCamp-scream-horror-sfx-490908.mp3.import
Added  Models/DrekavacCamp/Sounds/player_whistle_clean.wav
Added  Models/DrekavacCamp/Sounds/player_whistle_clean.wav.import
Added  Models/DrekavacCamp/brass_diya_lantern_1k.glb
Added  Models/DrekavacCamp/brass_diya_lantern_1k.glb.import
Added  Models/DrekavacCamp/brass_diya_lantern_1k_brass_diya_lantern_diff-brass_diya_lantern_opacity.png
Added  Models/DrekavacCamp/brass_diya_lantern_1k_brass_diya_lantern_diff-brass_diya_lantern_opacity.png.import
Added  Models/DrekavacCamp/brass_diya_lantern_1k_brass_diya_lantern_diff.jpg
Added  Models/DrekavacCamp/brass_diya_lantern_1k_brass_diya_lantern_diff.jpg.import
Added  Models/DrekavacCamp/brass_diya_lantern_1k_brass_diya_lantern_metal-brass_diya_lantern_rough.png
Added  Models/DrekavacCamp/brass_diya_lantern_1k_brass_diya_lantern_metal-brass_diya_lantern_rough.png.import
Added  Models/DrekavacCamp/brass_diya_lantern_1k_brass_diya_lantern_nor_gl.png
Added  Models/DrekavacCamp/brass_diya_lantern_1k_brass_diya_lantern_nor_gl.png.import
Added  Models/DrekavacCamp/camp_objectives.gd
Added  Models/DrekavacCamp/camp_objectives.gd.uid
Added  Models/DrekavacCamp/cross_from_the_collection_of_patriotic_jewelry.glb
Added  Models/DrekavacCamp/cross_from_the_collection_of_patriotic_jewelry.glb.import
Added  Models/DrekavacCamp/cross_from_the_collection_of_patriotic_jewelry_0.jpg
Added  Models/DrekavacCamp/cross_from_the_collection_of_patriotic_jewelry_0.jpg.import
Added  Models/DrekavacCamp/crucified_christ_from_st._jadwigas_hospital.glb
Added  Models/DrekavacCamp/crucified_christ_from_st._jadwigas_hospital.glb.import
Added  Models/DrekavacCamp/crucified_christ_from_st_0.jpg
Added  Models/DrekavacCamp/crucified_christ_from_st_0.jpg.import
Added  Models/DrekavacCamp/crucified_christ_from_st_1.png
Added  Models/DrekavacCamp/crucified_christ_from_st_1.png.import
Added  Models/DrekavacCamp/crucified_christ_from_st_2.png
Added  Models/DrekavacCamp/crucified_christ_from_st_2.png.import
Added  Models/DrekavacCamp/crucified_christ_from_st_3.jpg
Added  Models/DrekavacCamp/crucified_christ_from_st_3.jpg.import
Added  Models/DrekavacCamp/crucified_christ_from_st_4.png
Added  Models/DrekavacCamp/crucified_christ_from_st_4.png.import
Added  Models/DrekavacCamp/crucified_christ_from_st_5.jpg
Added  Models/DrekavacCamp/crucified_christ_from_st_5.jpg.import
Added  Models/DrekavacCamp/crucified_christ_from_st_6.png
Added  Models/DrekavacCamp/crucified_christ_from_st_6.png.import
Added  Models/DrekavacCamp/painted_wooden_sofa_1k.glb
Added  Models/DrekavacCamp/painted_wooden_sofa_1k.glb.import
Added  Models/DrekavacCamp/painted_wooden_sofa_1k_painted_wooden_sofa_diff.jpg
Added  Models/DrekavacCamp/painted_wooden_sofa_1k_painted_wooden_sofa_diff.jpg.import
Added  Models/DrekavacCamp/painted_wooden_sofa_1k_painted_wooden_sofa_nor_gl.png
Added  Models/DrekavacCamp/painted_wooden_sofa_1k_painted_wooden_sofa_nor_gl.png.import
Added  Models/DrekavacCamp/painted_wooden_sofa_1k_painted_wooden_sofa_rough.png
Added  Models/DrekavacCamp/painted_wooden_sofa_1k_painted_wooden_sofa_rough.png.import
Added  Models/DrekavacCamp/patriotic_jewelry_cross_plain.glb
Added  Models/DrekavacCamp/patriotic_jewelry_cross_plain.glb.import
Added  Models/DrekavacCamp/patriotic_jewelry_cross_plain_0.jpg
Added  Models/DrekavacCamp/patriotic_jewelry_cross_plain_0.jpg.import
Added  Models/DrekavacCamp/small_brass_candle.tscn
Added  Models/Vegetation/norway_spruce.glb
Added  Models/Vegetation/norway_spruce.glb.import
Added  Models/Vegetation/norway_spruce_288114a52021f7c2.png
Added  Models/Vegetation/norway_spruce_288114a52021f7c2.png.import
Added  Models/Vegetation/norway_spruce_7cdc9ab55844e91a.png
Added  Models/Vegetation/norway_spruce_7cdc9ab55844e91a.png.import
Added  Models/polyhaven/moss_01/moss_patch.glb
Added  Models/polyhaven/moss_01/moss_patch.glb.import
Added  Models/polyhaven/moss_01/moss_patch_moss_01_nor_gl_1k.jpg
Added  Models/polyhaven/moss_01/moss_patch_moss_01_nor_gl_1k.jpg.import
Added  Models/polyhaven/moss_01/moss_patch_moss_albedo.png
Added  Models/polyhaven/moss_01/moss_patch_moss_albedo.png.import
Added  Models/polyhaven/shrub_02/shrub_b.res
Added  Models/polyhaven/shrub_02/shrub_d.res
Added  Models/polyhaven/shrub_02/shrub_material.tres
Added  Models/polyhaven/shrub_02/textures/shrub_02_arm_1k.jpg
Added  Models/polyhaven/shrub_02/textures/shrub_02_arm_1k.jpg.import
Added  Models/polyhaven/shrub_02/textures/shrub_02_diff_1k.jpg
Added  Models/polyhaven/shrub_02/textures/shrub_02_diff_1k.jpg.import
Added  Models/polyhaven/shrub_02/textures/shrub_02_nor_gl_1k.jpg
Added  Models/polyhaven/shrub_02/textures/shrub_02_nor_gl_1k.jpg.import
Added  SFX/DrekavacSFX/MosterScreamInPlace.mp3
Added  SFX/DrekavacSFX/MosterScreamInPlace.mp3.import
Added  SFX/DrekavacSFX/dffdv-monster-warrior-roar-195877.mp3
Added  SFX/DrekavacSFX/dffdv-monster-warrior-roar-195877.mp3.import
Added  SFX/DrekavacSFX/drekavac_scream_sustained.wav
Added  SFX/DrekavacSFX/drekavac_scream_sustained.wav.import
Modified  SFX/world_audio.gd
Added  Textures/ground/dark_rock_1k.glb
Added  Textures/ground/dark_rock_1k.glb.import
Added  Textures/ground/dark_rock_1k_dark_rock_diff.jpg
Added  Textures/ground/dark_rock_1k_dark_rock_diff.jpg.import
Added  Textures/ground/dark_rock_1k_dark_rock_nor_gl.png
Added  Textures/ground/dark_rock_1k_dark_rock_nor_gl.png.import
Added  Textures/ground/dark_rock_1k_dark_rock_rough.png
Added  Textures/ground/dark_rock_1k_dark_rock_rough.png.import
Added  Textures/ground/drekavac_rocky_trail_normal_roughness.res
Added  Textures/ground/rocky_trail_02_1k.glb
Added  Textures/ground/rocky_trail_02_1k.glb.import
Added  Textures/ground/rocky_trail_02_1k_Image.png
Added  Textures/ground/rocky_trail_02_1k_Image.png.import
Added  Textures/ground/rocky_trail_02_diff_1k.jpg
Added  Textures/ground/rocky_trail_02_diff_1k.jpg.import
Modified  Textures/ground/terrain_default_normal_roughness.res
Added  Textures/moss_01_1k.blend
Modified  UI/objective_tracker.gd
Modified  UI/objective_tracker.tscn
Modified  project.godot</pre>
</details>

<details><summary>Improve Drekavac lighting and player presentation</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/f4b81c88cf8ef22de206938d7fc1983b7c45e0bd)

<pre>Modified  Drekavac.tscn
Modified  DrekavacTerrainData/terrain_assets.tres
Modified  Models/DrekavacCamp/candle_flame.tscn
Modified  Models/Flashlight/flashlight.gd
Modified  Models/Player/caretaker.tscn
Modified  Models/Player/player_appearance.gd
Added  Textures/ground/drekavac_ground037_normal_roughness.res
Modified  UI/game_settings.gd
Modified  character_body_3d.gd
Modified  player.tscn</pre>
</details>

<details><summary>Build and dress the Drekavac forest campsite</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/c64f4ed5719a0a401492b58c22e9ee528c5dacfd)

<pre>Modified  Drekavac.tscn
Modified  DrekavacTerrainData/fir_forest.scn
Added  Models/DrekavacCamp/Ruins/WeatheredPlanks/church_plank_floor.tscn
Added  Models/DrekavacCamp/Ruins/WeatheredPlanks/plank_floor.tres
Added  Models/DrekavacCamp/Ruins/WeatheredPlanks/planks_albedo.jpg
Added  Models/DrekavacCamp/Ruins/WeatheredPlanks/planks_albedo.jpg.import
Added  Models/DrekavacCamp/Ruins/WeatheredPlanks/planks_normal.png
Added  Models/DrekavacCamp/Ruins/WeatheredPlanks/planks_normal.png.import
Added  Models/DrekavacCamp/Ruins/WeatheredPlanks/planks_roughness.png
Added  Models/DrekavacCamp/Ruins/WeatheredPlanks/planks_roughness.png.import
Added  Models/DrekavacCamp/Ruins/bed_frame_collision.res
Added  Models/DrekavacCamp/Ruins/cabinet_collision.res
Added  Models/DrekavacCamp/Ruins/castle_door_collision.res
Added  Models/DrekavacCamp/Ruins/church_iron_gate.bin
Added  Models/DrekavacCamp/Ruins/church_iron_gate.gltf
Added  Models/DrekavacCamp/Ruins/church_iron_gate.gltf.import
Added  Models/DrekavacCamp/Ruins/church_plank_roof.tscn
Added  Models/DrekavacCamp/Ruins/church_rear_wall.tscn
Added  Models/DrekavacCamp/Ruins/east_house_ruin.tscn
Added  Models/DrekavacCamp/Ruins/large_iron_gate_diff_1k.jpg
Added  Models/DrekavacCamp/Ruins/large_iron_gate_diff_1k.jpg.import
Added  Models/DrekavacCamp/Ruins/large_iron_gate_metal_rough.png
Added  Models/DrekavacCamp/Ruins/large_iron_gate_metal_rough.png.import
Added  Models/DrekavacCamp/Ruins/large_iron_gate_normal.png
Added  Models/DrekavacCamp/Ruins/large_iron_gate_normal.png.import
Added  Models/DrekavacCamp/Ruins/mirror_collision.res
Added  Models/DrekavacCamp/Ruins/modular_fort_01_plaster_diff_1k.png
Added  Models/DrekavacCamp/Ruins/modular_fort_01_plaster_diff_1k.png.import
Added  Models/DrekavacCamp/Ruins/modular_fort_01_plaster_nor_gl_1k.png
Added  Models/DrekavacCamp/Ruins/modular_fort_01_plaster_nor_gl_1k.png.import
Added  Models/DrekavacCamp/Ruins/modular_fort_01_plaster_rough_1k.png
Added  Models/DrekavacCamp/Ruins/modular_fort_01_plaster_rough_1k.png.import
Added  Models/DrekavacCamp/Ruins/modular_fort_01_trim_diff_1k.png
Added  Models/DrekavacCamp/Ruins/modular_fort_01_trim_diff_1k.png.import
Added  Models/DrekavacCamp/Ruins/modular_fort_01_trim_nor_gl_1k.png
Added  Models/DrekavacCamp/Ruins/modular_fort_01_trim_nor_gl_1k.png.import
Added  Models/DrekavacCamp/Ruins/modular_fort_01_trim_rough_1k.png
Added  Models/DrekavacCamp/Ruins/modular_fort_01_trim_rough_1k.png.import
Added  Models/DrekavacCamp/Ruins/modular_fort_01_unique_mask_1k.png
Added  Models/DrekavacCamp/Ruins/modular_fort_01_unique_mask_1k.png.import
Added  Models/DrekavacCamp/Ruins/modular_fort_01_wall_diff_1k.png
Added  Models/DrekavacCamp/Ruins/modular_fort_01_wall_diff_1k.png.import
Added  Models/DrekavacCamp/Ruins/modular_fort_01_wall_nor_gl_1k.png
Added  Models/DrekavacCamp/Ruins/modular_fort_01_wall_nor_gl_1k.png.import
Added  Models/DrekavacCamp/Ruins/modular_fort_01_wall_rough_1k.png
Added  Models/DrekavacCamp/Ruins/modular_fort_01_wall_rough_1k.png.import
Added  Models/DrekavacCamp/Ruins/restored_church.tscn
Added  Models/DrekavacCamp/Ruins/ruined_church.bin
Added  Models/DrekavacCamp/Ruins/ruined_church.gltf
Added  Models/DrekavacCamp/Ruins/ruined_church.gltf.import
Added  Models/DrekavacCamp/Ruins/shelf_collision.res
Added  Models/DrekavacCamp/Ruins/west_house_door.tscn
Added  Models/DrekavacCamp/Ruins/west_house_ruin.tscn
Added  Models/DrekavacCamp/Shelf_01_1k.glb
Added  Models/DrekavacCamp/Shelf_01_1k.glb.import
Added  Models/DrekavacCamp/Shelf_01_1k_Shelf_01_diff.png.jpg
Added  Models/DrekavacCamp/Shelf_01_1k_Shelf_01_diff.png.jpg.import
Added  Models/DrekavacCamp/Shelf_01_1k_Shelf_01_metallic.png.png
Added  Models/DrekavacCamp/Shelf_01_1k_Shelf_01_metallic.png.png.import
Added  Models/DrekavacCamp/Shelf_01_1k_Shelf_01_nor_gl.png.png
Added  Models/DrekavacCamp/Shelf_01_1k_Shelf_01_nor_gl.png.png.import
Added  Models/DrekavacCamp/brass_candleholders_1k.glb
Added  Models/DrekavacCamp/brass_candleholders_1k.glb.import
Added  Models/DrekavacCamp/brass_candleholders_1k_Image.png
Added  Models/DrekavacCamp/brass_candleholders_1k_Image.png.import
Added  Models/DrekavacCamp/candle_flame.gd
Added  Models/DrekavacCamp/candle_flame.gd.uid
Added  Models/DrekavacCamp/candle_flame.gdshader
Added  Models/DrekavacCamp/candle_flame.gdshader.uid
Added  Models/DrekavacCamp/candle_flame.tscn
Added  Models/DrekavacCamp/large_castle_door_1k.glb
Added  Models/DrekavacCamp/large_castle_door_1k.glb.import
Added  Models/DrekavacCamp/large_castle_door_1k_large_castle_door_diff.jpg
Added  Models/DrekavacCamp/large_castle_door_1k_large_castle_door_diff.jpg.import
Added  Models/DrekavacCamp/large_castle_door_1k_large_castle_door_metal-large_castle_door_rough.png
Added  Models/DrekavacCamp/large_castle_door_1k_large_castle_door_metal-large_castle_door_rough.png.import
Added  Models/DrekavacCamp/large_castle_door_1k_large_castle_door_nor_gl.png
Added  Models/DrekavacCamp/large_castle_door_1k_large_castle_door_nor_gl.png.import
Added  Models/DrekavacCamp/old_bed_frame_1k.glb
Added  Models/DrekavacCamp/old_bed_frame_1k.glb.import
Added  Models/DrekavacCamp/old_bed_frame_1k_old_bed_frame_diff.jpg
Added  Models/DrekavacCamp/old_bed_frame_1k_old_bed_frame_diff.jpg.import
Added  Models/DrekavacCamp/old_bed_frame_1k_old_bed_frame_metal-old_bed_frame_rough.png
Added  Models/DrekavacCamp/old_bed_frame_1k_old_bed_frame_metal-old_bed_frame_rough.png.import
Added  Models/DrekavacCamp/old_bed_frame_1k_old_bed_frame_nor_gl.png
Added  Models/DrekavacCamp/old_bed_frame_1k_old_bed_frame_nor_gl.png.import
Added  Models/DrekavacCamp/ornate_mirror_01_1k.glb
Added  Models/DrekavacCamp/ornate_mirror_01_1k.glb.import
Added  Models/DrekavacCamp/ornate_mirror_01_1k_ornate_mirror_01_diff.jpg
Added  Models/DrekavacCamp/ornate_mirror_01_1k_ornate_mirror_01_diff.jpg.import
Added  Models/DrekavacCamp/ornate_mirror_01_1k_ornate_mirror_01_metallic-ornate_mirror_01_roughness.png
Added  Models/DrekavacCamp/ornate_mirror_01_1k_ornate_mirror_01_metallic-ornate_mirror_01_roughness.png.import
Added  Models/DrekavacCamp/ornate_mirror_01_1k_ornate_mirror_01_nor_gl.png
Added  Models/DrekavacCamp/ornate_mirror_01_1k_ornate_mirror_01_nor_gl.png.import
Added  Models/DrekavacCamp/painted_wooden_cabinet_1k.glb
Added  Models/DrekavacCamp/painted_wooden_cabinet_1k.glb.import
Added  Models/DrekavacCamp/painted_wooden_cabinet_1k_painted_wooden_cabinet_diff.jpg
Added  Models/DrekavacCamp/painted_wooden_cabinet_1k_painted_wooden_cabinet_diff.jpg.import
Added  Models/DrekavacCamp/painted_wooden_cabinet_1k_painted_wooden_cabinet_metal-painted_wooden_cabinet_rough.png
Added  Models/DrekavacCamp/painted_wooden_cabinet_1k_painted_wooden_cabinet_metal-painted_wooden_cabinet_rough.png.import
Added  Models/DrekavacCamp/painted_wooden_cabinet_1k_painted_wooden_cabinet_nor_gl.png
Added  Models/DrekavacCamp/painted_wooden_cabinet_1k_painted_wooden_cabinet_nor_gl.png.import
Added  Models/DrekavacCamp/stone_fire_pit_1k.glb
Added  Models/DrekavacCamp/stone_fire_pit_1k.glb.import
Added  Models/DrekavacCamp/stone_fire_pit_1k_stone_fire_pit_diff.jpg
Added  Models/DrekavacCamp/stone_fire_pit_1k_stone_fire_pit_diff.jpg.import
Added  Models/DrekavacCamp/stone_fire_pit_1k_stone_fire_pit_nor_gl.png
Added  Models/DrekavacCamp/stone_fire_pit_1k_stone_fire_pit_nor_gl.png.import
Added  Models/DrekavacCamp/stone_fire_pit_1k_stone_fire_pit_rough.png
Added  Models/DrekavacCamp/stone_fire_pit_1k_stone_fire_pit_rough.png.import</pre>
</details>

<details><summary>Expand Serbian Dancing Lady city and update Baba Roga</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/00f4bbe858dd71b5c7cab15d441b1b4dae1a4fa7)

<pre>Modified  BabaRogaTerrainData/terrain_assets.tres
Modified  CityAssets/Buildings/2_story.tscn
Modified  CityAssets/Buildings/2_story_double.tscn
Modified  CityAssets/Buildings/3_story.tscn
Modified  CityAssets/Buildings/3_story_double.tscn
Modified  CityAssets/Buildings/4_story.tscn
Added  CityAssets/Buildings/Components/DancingLadyCarving.tscn
Modified  CityAssets/Buildings/Components/ResidentialDoor.tscn
Added  CityAssets/Buildings/Components/dancing_lady_carving.svg
Added  CityAssets/Buildings/Components/dancing_lady_carving.svg.import
Modified  CityAssets/DowntownCity/Buildings/apartments_3_story.tscn
Modified  CityAssets/DowntownCity/Buildings/apartments_5_story.tscn
Removed  CityAssets/DowntownCity/Buildings/hospital.tscn
Removed  CityAssets/DowntownCity/Buildings/liquor_store.tscn
Modified  CityAssets/DowntownCity/Buildings/motel.tscn
Removed  CityAssets/DowntownCity/Buildings/restaurant.tscn
Modified  CityAssets/DowntownCity/Components/DowntownDoor.tscn
Modified  CityAssets/DowntownCity/Components/DowntownGlassDoor.tscn
Added  CityAssets/Props/city_streetlights.tscn
Added  CityAssets/Props/dancing_lady_caution_poster.png
Added  CityAssets/Props/dancing_lady_caution_poster.png.import
Added  CityAssets/Props/electrical_warning_box.tscn
Added  CityAssets/Props/gramophone.gd
Added  CityAssets/Props/gramophone.gd.uid
Added  CityAssets/Props/gramophone_horn.res
Added  CityAssets/Props/gramophone_table.tscn
Added  CityAssets/Props/hatchback.tscn
Added  CityAssets/Props/motel_upload_station.gd
Added  CityAssets/Props/motel_upload_station.gd.uid
Added  CityAssets/Props/motel_upload_station.tscn
Added  CityAssets/Props/sedan.tscn
Added  CityAssets/Props/sledgehammer.tscn
Added  CityAssets/Props/sledgehammer_icon.svg
Added  CityAssets/Props/sledgehammer_icon.svg.import
Added  CityAssets/Props/sledgehammer_pickup.tscn
Added  CityAssets/Props/streetlight.tscn
Added  CityAssets/Props/truck.tscn
Modified  Drekavac.tscn
Modified  Items/adventure_inventory.gd
Modified  Items/adventure_menu.gd
Added  Items/city_trail_exit.gd
Added  Items/city_trail_exit.gd.uid
Added  Items/city_trail_exit.tscn
Modified  Models/BabaRoga/BabaRoga.glb
Modified  Models/BabaRoga/BabaRoga.tscn
Modified  Models/BabaRoga/BlenderSource/BabaRoga_Hunched.blend
Modified  Models/BabaRoga/baba_roga.gd
Modified  Models/BabaRoga/baba_roga_appearance.gd
Modified  Models/BabaRoga/cauldron.gd
Added  Models/Buildings/ApartmentProps/ceiling_fan.glb
Added  Models/Buildings/ApartmentProps/ceiling_fan.glb.import
Added  Models/Buildings/ApartmentProps/ceiling_fan_ceiling_fan_diff.png
Added  Models/Buildings/ApartmentProps/ceiling_fan_ceiling_fan_diff.png.import
Added  Models/Buildings/ApartmentProps/ceiling_fan_ceiling_fan_emissive.png
Added  Models/Buildings/ApartmentProps/ceiling_fan_ceiling_fan_emissive.png.import
Added  Models/Buildings/ApartmentProps/ceiling_fan_ceiling_fan_metal-ceiling_fan_rough.png
Added  Models/Buildings/ApartmentProps/ceiling_fan_ceiling_fan_metal-ceiling_fan_rough.png.import
Added  Models/Buildings/ApartmentProps/ceiling_fan_ceiling_fan_nor_gl.png
Added  Models/Buildings/ApartmentProps/ceiling_fan_ceiling_fan_nor_gl.png.import
Added  Models/Buildings/ApartmentProps/ceiling_fan_ceiling_fan_spec.png
Added  Models/Buildings/ApartmentProps/ceiling_fan_ceiling_fan_spec.png.import
Added  Models/Buildings/ApartmentProps/chess_set.glb
Added  Models/Buildings/ApartmentProps/chess_set.glb.import
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_board_diff.png
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_board_diff.png.import
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_board_nor_gl.png
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_board_nor_gl.png.import
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_board_rough.png
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_board_rough.png.import
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_pieces_black_diff.png
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_pieces_black_diff.png.import
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_pieces_black_nor_gl.png
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_pieces_black_nor_gl.png.import
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_pieces_black_rough.png
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_pieces_black_rough.png.import
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_pieces_white_diff.png
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_pieces_white_diff.png.import
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_pieces_white_nor_gl.png
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_pieces_white_nor_gl.png.import
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_pieces_white_rough.png
Added  Models/Buildings/ApartmentProps/chess_set_chess_set_pieces_white_rough.png.import
Added  Models/Buildings/ApartmentProps/mid_century_lounge_chair.glb
Added  Models/Buildings/ApartmentProps/mid_century_lounge_chair.glb.import
Added  Models/Buildings/ApartmentProps/mid_century_lounge_chair_mid_century_lounge_chair_diff.png
Added  Models/Buildings/ApartmentProps/mid_century_lounge_chair_mid_century_lounge_chair_diff.png.import
Added  Models/Buildings/ApartmentProps/mid_century_lounge_chair_mid_century_lounge_chair_metal-mid_century_lounge_chair_rough.png
Added  Models/Buildings/ApartmentProps/mid_century_lounge_chair_mid_century_lounge_chair_metal-mid_century_lounge_chair_rough.png.import
Added  Models/Buildings/ApartmentProps/mid_century_lounge_chair_mid_century_lounge_chair_nor_gl.png
Added  Models/Buildings/ApartmentProps/mid_century_lounge_chair_mid_century_lounge_chair_nor_gl.png.import
Added  Models/Buildings/ApartmentProps/modern_wooden_cabinet.glb
Added  Models/Buildings/ApartmentProps/modern_wooden_cabinet.glb.import
Added  Models/Buildings/ApartmentProps/modern_wooden_cabinet_modern_wooden_cabinet_diff.png
Added  Models/Buildings/ApartmentProps/modern_wooden_cabinet_modern_wooden_cabinet_diff.png.import
Added  Models/Buildings/ApartmentProps/modern_wooden_cabinet_modern_wooden_cabinet_nor_gl.png
Added  Models/Buildings/ApartmentProps/modern_wooden_cabinet_modern_wooden_cabinet_nor_gl.png.import
Added  Models/Buildings/ApartmentProps/modern_wooden_cabinet_modern_wooden_cabinet_rough.png
Added  Models/Buildings/ApartmentProps/modern_wooden_cabinet_modern_wooden_cabinet_rough.png.import
Added  Models/Buildings/ApartmentProps/rubber_duck_toy.glb
Added  Models/Buildings/ApartmentProps/rubber_duck_toy.glb.import
Added  Models/Buildings/ApartmentProps/rubber_duck_toy_rubber_duck_toy_diff.png
Added  Models/Buildings/ApartmentProps/rubber_duck_toy_rubber_duck_toy_diff.png.import
Added  Models/Buildings/ApartmentProps/rubber_duck_toy_rubber_duck_toy_metal-rubber_duck_toy_rough.png
Added  Models/Buildings/ApartmentProps/rubber_duck_toy_rubber_duck_toy_metal-rubber_duck_toy_rough.png.import
Added  Models/Buildings/ApartmentProps/rubber_duck_toy_rubber_duck_toy_nor_gl.png
Added  Models/Buildings/ApartmentProps/rubber_duck_toy_rubber_duck_toy_nor_gl.png.import
Added  Models/Buildings/ApartmentProps/television_01.glb
Added  Models/Buildings/ApartmentProps/television_01.glb.import
Added  Models/Buildings/ApartmentProps/television_01_Television_01_diff.png
Added  Models/Buildings/ApartmentProps/television_01_Television_01_diff.png.import
Added  Models/Buildings/ApartmentProps/television_01_Television_01_metallic-Television_01_roughness.png
Added  Models/Buildings/ApartmentProps/television_01_Television_01_metallic-Television_01_roughness.png.import
Added  Models/Buildings/ApartmentProps/television_01_Television_01_nor_gl.png
Added  Models/Buildings/ApartmentProps/television_01_Television_01_nor_gl.png.import
Added  Models/Buildings/ApartmentProps/vintage_day_bed.glb
Added  Models/Buildings/ApartmentProps/vintage_day_bed.glb.import
Added  Models/Buildings/ApartmentProps/vintage_day_bed_vintage_day_bed_diff.png
Added  Models/Buildings/ApartmentProps/vintage_day_bed_vintage_day_bed_diff.png.import
Added  Models/Buildings/ApartmentProps/vintage_day_bed_vintage_day_bed_metal-vintage_day_bed_rough.png
Added  Models/Buildings/ApartmentProps/vintage_day_bed_vintage_day_bed_metal-vintage_day_bed_rough.png.import
Added  Models/Buildings/ApartmentProps/vintage_day_bed_vintage_day_bed_nor_gl.png
Added  Models/Buildings/ApartmentProps/vintage_day_bed_vintage_day_bed_nor_gl.png.import
Added  Models/Buildings/Hospital/bathroom_mirror.gd
Added  Models/Buildings/Hospital/bathroom_mirror.gd.uid
Added  Models/Buildings/Hospital/bathroom_mirror.gdshader
Added  Models/Buildings/Hospital/bathroom_mirror.gdshader.uid
Added  Models/Buildings/Hospital/bedside_supplies.tscn
Added  Models/Buildings/Hospital/hospital.tscn
Added  Models/Buildings/Hospital/hospital_bathroom.tscn
Added  Models/Buildings/Hospital/patient_list.tscn
Added  Models/Buildings/Hospital/ward_bed.tscn
Added  Models/Buildings/Hospital/ward_finish.gdshaderinc
Added  Models/Buildings/Hospital/ward_finish.gdshaderinc.uid
Added  Models/Buildings/Hospital/ward_surface.gdshader
Added  Models/Buildings/Hospital/ward_surface.gdshader.uid
Added  Models/Buildings/LiquorStore/counter.tscn
Added  Models/Buildings/LiquorStore/liquor_store.tscn
Added  Models/Buildings/LiquorStore/rakija.tscn
Added  Models/Buildings/LiquorStore/stock_shelf.tscn
Added  Models/Buildings/Restaurant/restaurant.tscn
Modified  Models/SerbianDancingLady/BlenderSource/SerbianDancingLady_Dance.blend
Modified  Models/SerbianDancingLady/BlenderSource/animate_serbian_dancing_lady.py
Added  Models/SerbianDancingLady/city_greenery.gd
Added  Models/SerbianDancingLady/city_greenery.gd.uid
Added  Models/SerbianDancingLady/city_level.gd
Added  Models/SerbianDancingLady/city_level.gd.uid
Added  Models/SerbianDancingLady/roof_grin.gd
Added  Models/SerbianDancingLady/roof_grin.gd.uid
Modified  Models/SerbianDancingLady/serbian_dancing_lady_animated.glb
Modified  Models/SerbianDancingLady/serbian_dancing_lady_dance.gd
Added  SFX/BabaRogaSFX/baba_roga_cackle.mp3
Added  SFX/BabaRogaSFX/baba_roga_cackle.mp3.import
Added  SFX/SerbianDancingLadySFX/DancingMusic.mp3
Added  SFX/SerbianDancingLadySFX/DancingMusic.mp3.import
Added  SFX/SerbianDancingLadySFX/Jumpscare.mp3
Added  SFX/SerbianDancingLadySFX/Jumpscare.mp3.import
Modified  SerbianDancingLady.tscn
Modified  SerbianDancingLady3DModel.tscn
Modified  SerbianDancingLadyTerrainData/terrain_assets.tres
Modified  Textures/ground/terrain_default_normal_roughness.res
Modified  UI/camcorder.gd
Modified  UI/game_settings.gd
Added  UI/last_dance_ending.gd
Added  UI/last_dance_ending.gd.uid
Added  UI/last_dance_ending.tscn
Modified  UI/mental_health_blur.gdshader
Added  UI/objective_tracker.gd
Added  UI/objective_tracker.gd.uid
Added  UI/objective_tracker.tscn
Modified  character_body_3d.gd
Modified  door.gd
Modified  player.tscn
Modified  project.godot</pre>
</details>

<details><summary>Add Serbian Dancing Lady city and encounter</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/c4dcadefd8d5ce69f64472a1f93a2835299d16cf)

<pre>Added  BabaRogaTerrainData/terrain3d-01-01.res
Added  BabaRogaTerrainData/terrain3d-01_00.res
Added  BabaRogaTerrainData/terrain3d_00-01.res
Added  BabaRogaTerrainData/terrain3d_00_00.res
Added  BabaRogaTerrainData/terrain_assets.tres
Added  CityAssets/Base/base_corner_large_01.glb
Added  CityAssets/Base/base_corner_large_01.glb.import
Added  CityAssets/Base/base_corner_large_02.glb
Added  CityAssets/Base/base_corner_large_02.glb.import
Added  CityAssets/Base/base_corner_small_01.glb
Added  CityAssets/Base/base_corner_small_01.glb.import
Added  CityAssets/Base/base_corner_small_02.glb
Added  CityAssets/Base/base_corner_small_02.glb.import
Added  CityAssets/Base/base_end_01.glb
Added  CityAssets/Base/base_end_01.glb.import
Added  CityAssets/Base/base_end_02.glb
Added  CityAssets/Base/base_end_02.glb.import
Added  CityAssets/Base/base_straight_01.glb
Added  CityAssets/Base/base_straight_01.glb.import
Added  CityAssets/Buildings/2_story.tscn
Added  CityAssets/Buildings/2_story_double.tscn
Added  CityAssets/Buildings/3_story.tscn
Added  CityAssets/Buildings/3_story_double.tscn
Added  CityAssets/Buildings/4_story.tscn
Added  CityAssets/Buildings/Components/ResidentialDoor.tscn
Added  CityAssets/CentralPark.tscn
Added  CityAssets/CentralParkingLot.tscn
Added  CityAssets/CityFencePerimeter.tscn
Added  CityAssets/CitySidewalkLayout.tscn
Added  CityAssets/Cornices/cornice_01_corner_large_01.glb
Added  CityAssets/Cornices/cornice_01_corner_large_01.glb.import
Added  CityAssets/Cornices/cornice_01_corner_large_02.glb
Added  CityAssets/Cornices/cornice_01_corner_large_02.glb.import
Added  CityAssets/Cornices/cornice_01_corner_small_01.glb
Added  CityAssets/Cornices/cornice_01_corner_small_01.glb.import
Added  CityAssets/Cornices/cornice_01_corner_small_02.glb
Added  CityAssets/Cornices/cornice_01_corner_small_02.glb.import
Added  CityAssets/Cornices/cornice_01_end_01.glb
Added  CityAssets/Cornices/cornice_01_end_01.glb.import
Added  CityAssets/Cornices/cornice_01_end_02.glb
Added  CityAssets/Cornices/cornice_01_end_02.glb.import
Added  CityAssets/Cornices/cornice_01_pier_corner_01.glb
Added  CityAssets/Cornices/cornice_01_pier_corner_01.glb.import
Added  CityAssets/Cornices/cornice_01_pier_corner_02.glb
Added  CityAssets/Cornices/cornice_01_pier_corner_02.glb.import
Added  CityAssets/Cornices/cornice_01_pier_standard_01.glb
Added  CityAssets/Cornices/cornice_01_pier_standard_01.glb.import
Added  CityAssets/Cornices/cornice_01_straight_01.glb
Added  CityAssets/Cornices/cornice_01_straight_01.glb.import
Added  CityAssets/Cornices/cornice_02_corner_large_01.glb
Added  CityAssets/Cornices/cornice_02_corner_large_01.glb.import
Added  CityAssets/Cornices/cornice_02_corner_large_02.glb
Added  CityAssets/Cornices/cornice_02_corner_large_02.glb.import
Added  CityAssets/Cornices/cornice_02_corner_small_01.glb
Added  CityAssets/Cornices/cornice_02_corner_small_01.glb.import
Added  CityAssets/Cornices/cornice_02_corner_small_02.glb
Added  CityAssets/Cornices/cornice_02_corner_small_02.glb.import
Added  CityAssets/Cornices/cornice_02_end_01.glb
Added  CityAssets/Cornices/cornice_02_end_01.glb.import
Added  CityAssets/Cornices/cornice_02_end_02.glb
Added  CityAssets/Cornices/cornice_02_end_02.glb.import
Added  CityAssets/Cornices/cornice_02_pier_corner_01.glb
Added  CityAssets/Cornices/cornice_02_pier_corner_01.glb.import
Added  CityAssets/Cornices/cornice_02_pier_corner_02.glb
Added  CityAssets/Cornices/cornice_02_pier_corner_02.glb.import
Added  CityAssets/Cornices/cornice_02_pier_standard_01.glb
Added  CityAssets/Cornices/cornice_02_pier_standard_01.glb.import
Added  CityAssets/Cornices/cornice_02_straight_01.glb
Added  CityAssets/Cornices/cornice_02_straight_01.glb.import
Added  CityAssets/Cornices/cornice_03_corner_large_01.glb
Added  CityAssets/Cornices/cornice_03_corner_large_01.glb.import
Added  CityAssets/Cornices/cornice_03_corner_large_02.glb
Added  CityAssets/Cornices/cornice_03_corner_large_02.glb.import
Added  CityAssets/Cornices/cornice_03_corner_small_01.glb
Added  CityAssets/Cornices/cornice_03_corner_small_01.glb.import
Added  CityAssets/Cornices/cornice_03_corner_small_02.glb
Added  CityAssets/Cornices/cornice_03_corner_small_02.glb.import
Added  CityAssets/Cornices/cornice_03_straight_01.glb
Added  CityAssets/Cornices/cornice_03_straight_01.glb.import
Added  CityAssets/Crown/crown_corner_large_01.glb
Added  CityAssets/Crown/crown_corner_large_01.glb.import
Added  CityAssets/Crown/crown_corner_large_02.glb
Added  CityAssets/Crown/crown_corner_large_02.glb.import
Added  CityAssets/Crown/crown_corner_small_01.glb
Added  CityAssets/Crown/crown_corner_small_01.glb.import
Added  CityAssets/Crown/crown_corner_small_02.glb
Added  CityAssets/Crown/crown_corner_small_02.glb.import
Added  CityAssets/Crown/crown_end_01.glb
Added  CityAssets/Crown/crown_end_01.glb.import
Added  CityAssets/Crown/crown_end_02.glb
Added  CityAssets/Crown/crown_end_02.glb.import
Added  CityAssets/Crown/crown_pier_corner_01.glb
Added  CityAssets/Crown/crown_pier_corner_01.glb.import
Added  CityAssets/Crown/crown_pier_corner_02.glb
Added  CityAssets/Crown/crown_pier_corner_02.glb.import
Added  CityAssets/Crown/crown_pier_pedestal_01.glb
Added  CityAssets/Crown/crown_pier_pedestal_01.glb.import
Added  CityAssets/Crown/crown_straight_01.glb
Added  CityAssets/Crown/crown_straight_01.glb.import
Added  CityAssets/Dado/dado_corner_large_01.glb
Added  CityAssets/Dado/dado_corner_large_01.glb.import
Added  CityAssets/Dado/dado_corner_large_02.glb
Added  CityAssets/Dado/dado_corner_large_02.glb.import
Added  CityAssets/Dado/dado_corner_small_01.glb
Added  CityAssets/Dado/dado_corner_small_01.glb.import
Added  CityAssets/Dado/dado_corner_small_02.glb
Added  CityAssets/Dado/dado_corner_small_02.glb.import
Added  CityAssets/Dado/dado_door_centered_large_01.glb
Added  CityAssets/Dado/dado_door_centered_large_01.glb.import
Added  CityAssets/Dado/dado_door_centered_small_01.glb
Added  CityAssets/Dado/dado_door_centered_small_01.glb.import
Added  CityAssets/Dado/dado_door_recessed_large_01.glb
Added  CityAssets/Dado/dado_door_recessed_large_01.glb.import
Added  CityAssets/Dado/dado_door_recessed_small_01.glb
Added  CityAssets/Dado/dado_door_recessed_small_01.glb.import
Added  CityAssets/Dado/dado_end_01.glb
Added  CityAssets/Dado/dado_end_01.glb.import
Added  CityAssets/Dado/dado_end_02.glb
Added  CityAssets/Dado/dado_end_02.glb.import
Added  CityAssets/Dado/dado_garage_01.glb
Added  CityAssets/Dado/dado_garage_01.glb.import
Added  CityAssets/Dado/dado_garage_02.glb
Added  CityAssets/Dado/dado_garage_02.glb.import
Added  CityAssets/Dado/dado_garage_centered_01.glb
Added  CityAssets/Dado/dado_garage_centered_01.glb.import
Added  CityAssets/Dado/dado_garage_double_01.glb
Added  CityAssets/Dado/dado_garage_double_01.glb.import
Added  CityAssets/Dado/dado_pier_corner_01.glb
Added  CityAssets/Dado/dado_pier_corner_01.glb.import
Added  CityAssets/Dado/dado_pier_corner_02.glb
Added  CityAssets/Dado/dado_pier_corner_02.glb.import
Added  CityAssets/Dado/dado_pier_pedestal_01.glb
Added  CityAssets/Dado/dado_pier_pedestal_01.glb.import
Added  CityAssets/Dado/dado_straight_01.glb
Added  CityAssets/Dado/dado_straight_01.glb.import
Added  CityAssets/Doors/door_centered_large_01.glb
Added  CityAssets/Doors/door_centered_large_01.glb.import
Added  CityAssets/Doors/door_centered_small_01.glb
Added  CityAssets/Doors/door_centered_small_01.glb.import
Added  CityAssets/Doors/door_centered_small_02.glb
Added  CityAssets/Doors/door_centered_small_02.glb.import
Added  CityAssets/Doors/door_garage_01.glb
Added  CityAssets/Doors/door_garage_01.glb.import
Added  CityAssets/Doors/door_garage_02.glb
Added  CityAssets/Doors/door_garage_02.glb.import
Added  CityAssets/Doors/door_garage_centered_01.glb
Added  CityAssets/Doors/door_garage_centered_01.glb.import
Added  CityAssets/Doors/door_garage_double_01.glb
Added  CityAssets/Doors/door_garage_double_01.glb.import
Added  CityAssets/Doors/door_recessed_large_01.glb
Added  CityAssets/Doors/door_recessed_large_01.glb.import
Added  CityAssets/Doors/door_recessed_small_01.glb
Added  CityAssets/Doors/door_recessed_small_01.glb.import
Added  CityAssets/Doors/door_recessed_small_02.glb
Added  CityAssets/Doors/door_recessed_small_02.glb.import
Added  CityAssets/Doors/door_window_small_01.glb
Added  CityAssets/Doors/door_window_small_01.glb.import
Added  CityAssets/Doors/door_window_small_02.glb
Added  CityAssets/Doors/door_window_small_02.glb.import
Added  CityAssets/Doors/door_window_small_03.glb
Added  CityAssets/Doors/door_window_small_03.glb.import
Added  CityAssets/Doors/door_window_small_04.glb
Added  CityAssets/Doors/door_window_small_04.glb.import
Added  CityAssets/Doors/door_window_small_05.glb
Added  CityAssets/Doors/door_window_small_05.glb.import
Added  CityAssets/Doors/door_window_small_06.glb
Added  CityAssets/Doors/door_window_small_06.glb.import
Added  CityAssets/Doors/door_window_small_07.glb
Added  CityAssets/Doors/door_window_small_07.glb.import
Added  CityAssets/Doors/door_window_small_08.glb
Added  CityAssets/Doors/door_window_small_08.glb.import
Added  CityAssets/DowntownCity/Buildings/apartments_3_story.tscn
Added  CityAssets/DowntownCity/Buildings/apartments_5_story.tscn
Added  CityAssets/DowntownCity/Buildings/hospital.tscn
Added  CityAssets/DowntownCity/Buildings/liquor_store.tscn
Added  CityAssets/DowntownCity/Buildings/motel.tscn
Added  CityAssets/DowntownCity/Buildings/restaurant.tscn
Added  CityAssets/DowntownCity/Components/DowntownDoor.tscn
Added  CityAssets/DowntownCity/Components/DowntownGlassDoor.tscn
Added  CityAssets/DowntownCity/Components/FacadeWeathering.gdshader
Added  CityAssets/DowntownCity/Components/FacadeWeathering.gdshader.uid
Added  CityAssets/DowntownCity/License_Standard.txt
Added  CityAssets/DowntownCity/Modules/Brick_InteriorWall_3.bin
Added  CityAssets/DowntownCity/Modules/Brick_InteriorWall_3.gltf
Added  CityAssets/DowntownCity/Modules/Brick_InteriorWall_3.gltf.import
Added  CityAssets/DowntownCity/Modules/Brick_Ornament_Horizontal.bin
Added  CityAssets/DowntownCity/Modules/Brick_Ornament_Horizontal.gltf
Added  CityAssets/DowntownCity/Modules/Brick_Ornament_Horizontal.gltf.import
Added  CityAssets/DowntownCity/Modules/Brick_Plain_3.bin
Added  CityAssets/DowntownCity/Modules/Brick_Plain_3.gltf
Added  CityAssets/DowntownCity/Modules/Brick_Plain_3.gltf.import
Added  CityAssets/DowntownCity/Modules/Brick_RedWhite_DoubleWindow.bin
Added  CityAssets/DowntownCity/Modules/Brick_RedWhite_DoubleWindow.gltf
Added  CityAssets/DowntownCity/Modules/Brick_RedWhite_DoubleWindow.gltf.import
Added  CityAssets/DowntownCity/Modules/Brick_TopTrim.bin
Added  CityAssets/DowntownCity/Modules/Brick_TopTrim.gltf
Added  CityAssets/DowntownCity/Modules/Brick_TopTrim.gltf.import
Added  CityAssets/DowntownCity/Modules/Brick_Window_CurvedDouble.bin
Added  CityAssets/DowntownCity/Modules/Brick_Window_CurvedDouble.gltf
Added  CityAssets/DowntownCity/Modules/Brick_Window_CurvedDouble.gltf.import
Added  CityAssets/DowntownCity/Modules/Brick_Window_Trim.bin
Added  CityAssets/DowntownCity/Modules/Brick_Window_Trim.gltf
Added  CityAssets/DowntownCity/Modules/Brick_Window_Trim.gltf.import
Added  CityAssets/DowntownCity/Modules/Cornice_Brick_Center.bin
Added  CityAssets/DowntownCity/Modules/Cornice_Brick_Center.gltf
Added  CityAssets/DowntownCity/Modules/Cornice_Brick_Center.gltf.import
Added  CityAssets/DowntownCity/Modules/Cornice_Metal_Center.bin
Added  CityAssets/DowntownCity/Modules/Cornice_Metal_Center.gltf
Added  CityAssets/DowntownCity/Modules/Cornice_Metal_Center.gltf.import
Added  CityAssets/DowntownCity/Modules/DoorFrame_Trim.bin
Added  CityAssets/DowntownCity/Modules/DoorFrame_Trim.gltf
Added  CityAssets/DowntownCity/Modules/DoorFrame_Trim.gltf.import
Added  CityAssets/DowntownCity/Modules/Door_1.bin
Added  CityAssets/DowntownCity/Modules/Door_1.gltf
Added  CityAssets/DowntownCity/Modules/Door_1.gltf.import
Added  CityAssets/DowntownCity/Modules/Door_2.bin
Added  CityAssets/DowntownCity/Modules/Door_2.gltf
Added  CityAssets/DowntownCity/Modules/Door_2.gltf.import
Added  CityAssets/DowntownCity/Modules/Floor_4x4.bin
Added  CityAssets/DowntownCity/Modules/Floor_4x4.gltf
Added  CityAssets/DowntownCity/Modules/Floor_4x4.gltf.import
Added  CityAssets/DowntownCity/Modules/Metal_FirstFloor_Wall.bin
Added  CityAssets/DowntownCity/Modules/Metal_FirstFloor_Wall.gltf
Added  CityAssets/DowntownCity/Modules/Metal_FirstFloor_Wall.gltf.import
Added  CityAssets/DowntownCity/Modules/Metal_FirstFloor_Window.bin
Added  CityAssets/DowntownCity/Modules/Metal_FirstFloor_Window.gltf
Added  CityAssets/DowntownCity/Modules/Metal_FirstFloor_Window.gltf.import
Added  CityAssets/DowntownCity/Modules/Metal_Plain_3.bin
Added  CityAssets/DowntownCity/Modules/Metal_Plain_3.gltf
Added  CityAssets/DowntownCity/Modules/Metal_Plain_3.gltf.import
Added  CityAssets/DowntownCity/Modules/Roof_4x4.bin
Added  CityAssets/DowntownCity/Modules/Roof_4x4.gltf
Added  CityAssets/DowntownCity/Modules/Roof_4x4.gltf.import
Added  CityAssets/DowntownCity/Modules/Trim_FirstFloor_Wall.bin
Added  CityAssets/DowntownCity/Modules/Trim_FirstFloor_Wall.gltf
Added  CityAssets/DowntownCity/Modules/Trim_FirstFloor_Wall.gltf.import
Added  CityAssets/DowntownCity/Modules/Trim_FirstFloor_Window_001.bin
Added  CityAssets/DowntownCity/Modules/Trim_FirstFloor_Window_001.gltf
Added  CityAssets/DowntownCity/Modules/Trim_FirstFloor_Window_001.gltf.import
Added  CityAssets/DowntownCity/Modules/Trim_Plain_3.bin
Added  CityAssets/DowntownCity/Modules/Trim_Plain_3.gltf
Added  CityAssets/DowntownCity/Modules/Trim_Plain_3.gltf.import
Added  CityAssets/DowntownCity/Modules/Trim_Wall_Guard.bin
Added  CityAssets/DowntownCity/Modules/Trim_Wall_Guard.gltf
Added  CityAssets/DowntownCity/Modules/Trim_Wall_Guard.gltf.import
Added  CityAssets/DowntownCity/Textures/T_Concrete_Asphalt_BaseColor.png
Added  CityAssets/DowntownCity/Textures/T_Concrete_Asphalt_BaseColor.png.import
Added  CityAssets/DowntownCity/Textures/T_Concrete_BaseColor.png
Added  CityAssets/DowntownCity/Textures/T_Concrete_BaseColor.png.import
Added  CityAssets/DowntownCity/Textures/T_Concrete_Normal.png
Added  CityAssets/DowntownCity/Textures/T_Concrete_Normal.png.import
Added  CityAssets/DowntownCity/Textures/T_Concrete_ORM.png
Added  CityAssets/DowntownCity/Textures/T_Concrete_ORM.png.import
Added  CityAssets/DowntownCity/Textures/T_Dirt_BaseColor.png
Added  CityAssets/DowntownCity/Textures/T_Dirt_BaseColor.png.import
Added  CityAssets/DowntownCity/Textures/T_MarbleFloor_BaseColor.png
Added  CityAssets/DowntownCity/Textures/T_MarbleFloor_BaseColor.png.import
Added  CityAssets/DowntownCity/Textures/T_MarbleFloor_Normal.png
Added  CityAssets/DowntownCity/Textures/T_MarbleFloor_Normal.png.import
Added  CityAssets/DowntownCity/Textures/T_MarbleFloor_ORM.png
Added  CityAssets/DowntownCity/Textures/T_MarbleFloor_ORM.png.import
Added  CityAssets/DowntownCity/Textures/T_MetalConcrete_BaseColor.png
Added  CityAssets/DowntownCity/Textures/T_MetalConcrete_BaseColor.png.import
Added  CityAssets/DowntownCity/Textures/T_MetalConcrete_Normal.png
Added  CityAssets/DowntownCity/Textures/T_MetalConcrete_Normal.png.import
Added  CityAssets/DowntownCity/Textures/T_MetalConcrete_ORM.png
Added  CityAssets/DowntownCity/Textures/T_MetalConcrete_ORM.png.import
Added  CityAssets/DowntownCity/Textures/T_Noise_Drips.png
Added  CityAssets/DowntownCity/Textures/T_Noise_Drips.png.import
Added  CityAssets/DowntownCity/Textures/T_RedBrick_BaseColor.png
Added  CityAssets/DowntownCity/Textures/T_RedBrick_BaseColor.png.import
Added  CityAssets/DowntownCity/Textures/T_RedBrick_Normal.png
Added  CityAssets/DowntownCity/Textures/T_RedBrick_Normal.png.import
Added  CityAssets/DowntownCity/Textures/T_RedBrick_ORM.png
Added  CityAssets/DowntownCity/Textures/T_RedBrick_ORM.png.import
Added  CityAssets/DowntownCity/Textures/T_Trim_BaseColor.png
Added  CityAssets/DowntownCity/Textures/T_Trim_BaseColor.png.import
Added  CityAssets/DowntownCity/Textures/T_Trim_Normal.png
Added  CityAssets/DowntownCity/Textures/T_Trim_Normal.png.import
Added  CityAssets/DowntownCity/Textures/T_Trim_ORM.png
Added  CityAssets/DowntownCity/Textures/T_Trim_ORM.png.import
Added  CityAssets/FENCE.glb
Added  CityAssets/FENCE.glb.import
Added  CityAssets/ParkBench.tscn
Added  CityAssets/ParkTree.tscn
Added  CityAssets/SIDEWALK.glb
Added  CityAssets/SIDEWALK.glb.import
Added  CityAssets/Textures/modular_factory_facade_brick_diff_2k.png
Added  CityAssets/Textures/modular_factory_facade_brick_diff_2k.png.import
Added  CityAssets/Textures/modular_factory_facade_brick_diff_4k.png
Added  CityAssets/Textures/modular_factory_facade_brick_diff_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_brick_disp_4k.png
Added  CityAssets/Textures/modular_factory_facade_brick_disp_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_brick_nor_gl_2k.png
Added  CityAssets/Textures/modular_factory_facade_brick_nor_gl_2k.png.import
Added  CityAssets/Textures/modular_factory_facade_brick_nor_gl_4k.png
Added  CityAssets/Textures/modular_factory_facade_brick_nor_gl_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_brick_rough_2k.png
Added  CityAssets/Textures/modular_factory_facade_brick_rough_2k.png.import
Added  CityAssets/Textures/modular_factory_facade_brick_rough_4k.png
Added  CityAssets/Textures/modular_factory_facade_brick_rough_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_doors_diff_2k.png
Added  CityAssets/Textures/modular_factory_facade_doors_diff_2k.png.import
Added  CityAssets/Textures/modular_factory_facade_doors_diff_4k.png
Added  CityAssets/Textures/modular_factory_facade_doors_diff_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_doors_metal-modular_factory_facade_doors_rough.png
Added  CityAssets/Textures/modular_factory_facade_doors_metal-modular_factory_facade_doors_rough.png.import
Added  CityAssets/Textures/modular_factory_facade_doors_metal_4k.png
Added  CityAssets/Textures/modular_factory_facade_doors_metal_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_doors_nor_gl_2k.png
Added  CityAssets/Textures/modular_factory_facade_doors_nor_gl_2k.png.import
Added  CityAssets/Textures/modular_factory_facade_doors_nor_gl_4k.png
Added  CityAssets/Textures/modular_factory_facade_doors_nor_gl_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_doors_rough_4k.png
Added  CityAssets/Textures/modular_factory_facade_doors_rough_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_garage_diff_2k.png
Added  CityAssets/Textures/modular_factory_facade_garage_diff_2k.png.import
Added  CityAssets/Textures/modular_factory_facade_garage_diff_4k.png
Added  CityAssets/Textures/modular_factory_facade_garage_diff_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_garage_metal-modular_factory_facade_garage_rough.png
Added  CityAssets/Textures/modular_factory_facade_garage_metal-modular_factory_facade_garage_rough.png.import
Added  CityAssets/Textures/modular_factory_facade_garage_metal_4k.png
Added  CityAssets/Textures/modular_factory_facade_garage_metal_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_garage_nor_gl_2k.png
Added  CityAssets/Textures/modular_factory_facade_garage_nor_gl_2k.png.import
Added  CityAssets/Textures/modular_factory_facade_garage_nor_gl_4k.png
Added  CityAssets/Textures/modular_factory_facade_garage_nor_gl_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_garage_rough_4k.png
Added  CityAssets/Textures/modular_factory_facade_garage_rough_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_trim_01_diff_2k.png
Added  CityAssets/Textures/modular_factory_facade_trim_01_diff_2k.png.import
Added  CityAssets/Textures/modular_factory_facade_trim_01_diff_4k.png
Added  CityAssets/Textures/modular_factory_facade_trim_01_diff_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_trim_01_nor_gl_2k.png
Added  CityAssets/Textures/modular_factory_facade_trim_01_nor_gl_2k.png.import
Added  CityAssets/Textures/modular_factory_facade_trim_01_nor_gl_4k.png
Added  CityAssets/Textures/modular_factory_facade_trim_01_nor_gl_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_trim_01_rough_2k.png
Added  CityAssets/Textures/modular_factory_facade_trim_01_rough_2k.png.import
Added  CityAssets/Textures/modular_factory_facade_trim_01_rough_4k.png
Added  CityAssets/Textures/modular_factory_facade_trim_01_rough_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_windows_alpha_4k.png
Added  CityAssets/Textures/modular_factory_facade_windows_alpha_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_windows_diff-modular_factory_facade_windows_alpha.png
Added  CityAssets/Textures/modular_factory_facade_windows_diff-modular_factory_facade_windows_alpha.png.import
Added  CityAssets/Textures/modular_factory_facade_windows_diff_2k.png
Added  CityAssets/Textures/modular_factory_facade_windows_diff_2k.png.import
Added  CityAssets/Textures/modular_factory_facade_windows_diff_4k.png
Added  CityAssets/Textures/modular_factory_facade_windows_diff_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_windows_nor_gl_2k.png
Added  CityAssets/Textures/modular_factory_facade_windows_nor_gl_2k.png.import
Added  CityAssets/Textures/modular_factory_facade_windows_nor_gl_4k.png
Added  CityAssets/Textures/modular_factory_facade_windows_nor_gl_4k.png.import
Added  CityAssets/Textures/modular_factory_facade_windows_rough_2k.png
Added  CityAssets/Textures/modular_factory_facade_windows_rough_2k.png.import
Added  CityAssets/Textures/modular_factory_facade_windows_rough_4k.png
Added  CityAssets/Textures/modular_factory_facade_windows_rough_4k.png.import
Added  CityAssets/Textures/sidewalk_concrete_color.png
Added  CityAssets/Textures/sidewalk_concrete_color.png.import
Added  CityAssets/Textures/sidewalk_concrete_normal.png
Added  CityAssets/Textures/sidewalk_concrete_normal.png.import
Added  CityAssets/Walls/wall_corner_large_01.glb
Added  CityAssets/Walls/wall_corner_large_01.glb.import
Added  CityAssets/Walls/wall_corner_large_02.glb
Added  CityAssets/Walls/wall_corner_large_02.glb.import
Added  CityAssets/Walls/wall_corner_small_01.glb
Added  CityAssets/Walls/wall_corner_small_01.glb.import
Added  CityAssets/Walls/wall_corner_small_02.glb
Added  CityAssets/Walls/wall_corner_small_02.glb.import
Added  CityAssets/Walls/wall_door_centered_large_01.glb
Added  CityAssets/Walls/wall_door_centered_large_01.glb.import
Added  CityAssets/Walls/wall_door_centered_small_01.glb
Added  CityAssets/Walls/wall_door_centered_small_01.glb.import
Added  CityAssets/Walls/wall_door_centered_small_02.glb
Added  CityAssets/Walls/wall_door_centered_small_02.glb.import
Added  CityAssets/Walls/wall_door_garage_01.glb
Added  CityAssets/Walls/wall_door_garage_01.glb.import
Added  CityAssets/Walls/wall_door_garage_02.glb
Added  CityAssets/Walls/wall_door_garage_02.glb.import
Added  CityAssets/Walls/wall_door_garage_centered_01.glb
Added  CityAssets/Walls/wall_door_garage_centered_01.glb.import
Added  CityAssets/Walls/wall_door_garage_double_01.glb
Added  CityAssets/Walls/wall_door_garage_double_01.glb.import
Added  CityAssets/Walls/wall_door_recessed_large_01.glb
Added  CityAssets/Walls/wall_door_recessed_large_01.glb.import
Added  CityAssets/Walls/wall_door_recessed_small_01.glb
Added  CityAssets/Walls/wall_door_recessed_small_01.glb.import
Added  CityAssets/Walls/wall_door_recessed_small_02.glb
Added  CityAssets/Walls/wall_door_recessed_small_02.glb.import
Added  CityAssets/Walls/wall_door_window_small_01.glb
Added  CityAssets/Walls/wall_door_window_small_01.glb.import
Added  CityAssets/Walls/wall_door_window_small_02.glb
Added  CityAssets/Walls/wall_door_window_small_02.glb.import
Added  CityAssets/Walls/wall_door_window_small_03.glb
Added  CityAssets/Walls/wall_door_window_small_03.glb.import
Added  CityAssets/Walls/wall_door_window_small_04.glb
Added  CityAssets/Walls/wall_door_window_small_04.glb.import
Added  CityAssets/Walls/wall_door_window_small_05.glb
Added  CityAssets/Walls/wall_door_window_small_05.glb.import
Added  CityAssets/Walls/wall_door_window_small_06.glb
Added  CityAssets/Walls/wall_door_window_small_06.glb.import
Added  CityAssets/Walls/wall_door_window_small_07.glb
Added  CityAssets/Walls/wall_door_window_small_07.glb.import
Added  CityAssets/Walls/wall_door_window_small_08.glb
Added  CityAssets/Walls/wall_door_window_small_08.glb.import
Added  CityAssets/Walls/wall_pier_corner_01.glb
Added  CityAssets/Walls/wall_pier_corner_01.glb.import
Added  CityAssets/Walls/wall_pier_corner_02.glb
Added  CityAssets/Walls/wall_pier_corner_02.glb.import
Added  CityAssets/Walls/wall_pier_standard_01.glb
Added  CityAssets/Walls/wall_pier_standard_01.glb.import
Added  CityAssets/Walls/wall_plain_01.glb
Added  CityAssets/Walls/wall_plain_01.glb.import
Added  CityAssets/Walls/wall_window_centered_double_01.glb
Added  CityAssets/Walls/wall_window_centered_double_01.glb.import
Added  CityAssets/Walls/wall_window_centered_double_02.glb
Added  CityAssets/Walls/wall_window_centered_double_02.glb.import
Added  CityAssets/Walls/wall_window_centered_double_03.glb
Added  CityAssets/Walls/wall_window_centered_double_03.glb.import
Added  CityAssets/Walls/wall_window_centered_double_04.glb
Added  CityAssets/Walls/wall_window_centered_double_04.glb.import
Added  CityAssets/Walls/wall_window_centered_large_01.glb
Added  CityAssets/Walls/wall_window_centered_large_01.glb.import
Added  CityAssets/Walls/wall_window_centered_large_02.glb
Added  CityAssets/Walls/wall_window_centered_large_02.glb.import
Added  CityAssets/Walls/wall_window_centered_large_03.glb
Added  CityAssets/Walls/wall_window_centered_large_03.glb.import
Added  CityAssets/Walls/wall_window_centered_large_04.glb
Added  CityAssets/Walls/wall_window_centered_large_04.glb.import
Added  CityAssets/Walls/wall_window_centered_large_05.glb
Added  CityAssets/Walls/wall_window_centered_large_05.glb.import
Added  CityAssets/Walls/wall_window_centered_large_06.glb
Added  CityAssets/Walls/wall_window_centered_large_06.glb.import
Added  CityAssets/Walls/wall_window_centered_medium_01.glb
Added  CityAssets/Walls/wall_window_centered_medium_01.glb.import
Added  CityAssets/Walls/wall_window_centered_medium_02.glb
Added  CityAssets/Walls/wall_window_centered_medium_02.glb.import
Added  CityAssets/Walls/wall_window_centered_medium_03.glb
Added  CityAssets/Walls/wall_window_centered_medium_03.glb.import
Added  CityAssets/Walls/wall_window_centered_medium_04.glb
Added  CityAssets/Walls/wall_window_centered_medium_04.glb.import
Added  CityAssets/Walls/wall_window_centered_medium_05.glb
Added  CityAssets/Walls/wall_window_centered_medium_05.glb.import
Added  CityAssets/Walls/wall_window_centered_medium_06.glb
Added  CityAssets/Walls/wall_window_centered_medium_06.glb.import
Added  CityAssets/Walls/wall_window_centered_small_01.glb
Added  CityAssets/Walls/wall_window_centered_small_01.glb.import
Added  CityAssets/Walls/wall_window_centered_small_02.glb
Added  CityAssets/Walls/wall_window_centered_small_02.glb.import
Added  CityAssets/Walls/wall_window_centered_small_03.glb
Added  CityAssets/Walls/wall_window_centered_small_03.glb.import
Added  CityAssets/Walls/wall_window_centered_small_04.glb
Added  CityAssets/Walls/wall_window_centered_small_04.glb.import
Added  CityAssets/Walls/wall_window_offset_small_01.glb
Added  CityAssets/Walls/wall_window_offset_small_01.glb.import
Added  CityAssets/Walls/wall_window_offset_small_02.glb
Added  CityAssets/Walls/wall_window_offset_small_02.glb.import
Added  CityAssets/Walls/wall_window_offset_small_03.glb
Added  CityAssets/Walls/wall_window_offset_small_03.glb.import
Added  CityAssets/Walls/wall_window_offset_small_04.glb
Added  CityAssets/Walls/wall_window_offset_small_04.glb.import
Added  CityAssets/Walls/wall_window_offset_small_05.glb
Added  CityAssets/Walls/wall_window_offset_small_05.glb.import
Added  CityAssets/Walls/wall_window_offset_small_06.glb
Added  CityAssets/Walls/wall_window_offset_small_06.glb.import
Added  CityAssets/Walls/wall_window_offset_small_07.glb
Added  CityAssets/Walls/wall_window_offset_small_07.glb.import
Added  CityAssets/Walls/wall_window_offset_small_08.glb
Added  CityAssets/Walls/wall_window_offset_small_08.glb.import
Added  CityAssets/Walls/wall_window_tall_large_01.glb
Added  CityAssets/Walls/wall_window_tall_large_01.glb.import
Added  CityAssets/Walls/wall_window_tall_large_02.glb
Added  CityAssets/Walls/wall_window_tall_large_02.glb.import
Added  CityAssets/Walls/wall_window_tall_large_03.glb
Added  CityAssets/Walls/wall_window_tall_large_03.glb.import
Added  CityAssets/Walls/wall_window_tall_large_04.glb
Added  CityAssets/Walls/wall_window_tall_large_04.glb.import
Added  CityAssets/Walls/wall_window_tall_large_05.glb
Added  CityAssets/Walls/wall_window_tall_large_05.glb.import
Added  CityAssets/Walls/wall_window_tall_large_06.glb
Added  CityAssets/Walls/wall_window_tall_large_06.glb.import
Added  CityAssets/Walls/wall_window_tall_large_07.glb
Added  CityAssets/Walls/wall_window_tall_large_07.glb.import
Added  CityAssets/Walls/wall_window_tall_large_08.glb
Added  CityAssets/Walls/wall_window_tall_large_08.glb.import
Added  CityAssets/Walls/wall_window_tall_large_09.glb
Added  CityAssets/Walls/wall_window_tall_large_09.glb.import
Added  CityAssets/Walls/wall_window_tall_large_10.glb
Added  CityAssets/Walls/wall_window_tall_large_10.glb.import
Added  CityAssets/Walls/wall_window_tall_small_01.glb
Added  CityAssets/Walls/wall_window_tall_small_01.glb.import
Added  CityAssets/Walls/wall_window_tall_small_02.glb
Added  CityAssets/Walls/wall_window_tall_small_02.glb.import
Added  CityAssets/Walls/wall_window_tall_small_03.glb
Added  CityAssets/Walls/wall_window_tall_small_03.glb.import
Added  CityAssets/Walls/wall_window_tall_small_04.glb
Added  CityAssets/Walls/wall_window_tall_small_04.glb.import
Added  CityAssets/Walls/wall_window_tall_small_05.glb
Added  CityAssets/Walls/wall_window_tall_small_05.glb.import
Added  CityAssets/Walls/wall_window_tall_small_06.glb
Added  CityAssets/Walls/wall_window_tall_small_06.glb.import
Added  CityAssets/Walls/wall_window_tall_small_07.glb
Added  CityAssets/Walls/wall_window_tall_small_07.glb.import
Added  CityAssets/Walls/wall_window_tall_small_08.glb
Added  CityAssets/Walls/wall_window_tall_small_08.glb.import
Added  CityAssets/Walls/wall_window_tall_small_09.glb
Added  CityAssets/Walls/wall_window_tall_small_09.glb.import
Added  CityAssets/Walls/wall_window_tall_small_10.glb
Added  CityAssets/Walls/wall_window_tall_small_10.glb.import
Added  CityAssets/Windows/window_centered_double_01.glb
Added  CityAssets/Windows/window_centered_double_01.glb.import
Added  CityAssets/Windows/window_centered_double_02.glb
Added  CityAssets/Windows/window_centered_double_02.glb.import
Added  CityAssets/Windows/window_centered_double_03.glb
Added  CityAssets/Windows/window_centered_double_03.glb.import
Added  CityAssets/Windows/window_centered_double_04.glb
Added  CityAssets/Windows/window_centered_double_04.glb.import
Added  CityAssets/Windows/window_centered_large_01.glb
Added  CityAssets/Windows/window_centered_large_01.glb.import
Added  CityAssets/Windows/window_centered_large_02.glb
Added  CityAssets/Windows/window_centered_large_02.glb.import
Added  CityAssets/Windows/window_centered_large_03.glb
Added  CityAssets/Windows/window_centered_large_03.glb.import
Added  CityAssets/Windows/window_centered_large_04.glb
Added  CityAssets/Windows/window_centered_large_04.glb.import
Added  CityAssets/Windows/window_centered_medium_01.glb
Added  CityAssets/Windows/window_centered_medium_01.glb.import
Added  CityAssets/Windows/window_centered_medium_02.glb
Added  CityAssets/Windows/window_centered_medium_02.glb.import
Added  CityAssets/Windows/window_centered_medium_03.glb
Added  CityAssets/Windows/window_centered_medium_03.glb.import
Added  CityAssets/Windows/window_centered_medium_04.glb
Added  CityAssets/Windows/window_centered_medium_04.glb.import
Added  CityAssets/Windows/window_centered_small_01.glb
Added  CityAssets/Windows/window_centered_small_01.glb.import
Added  CityAssets/Windows/window_centered_small_02.glb
Added  CityAssets/Windows/window_centered_small_02.glb.import
Added  CityAssets/Windows/window_centered_small_03.glb
Added  CityAssets/Windows/window_centered_small_03.glb.import
Added  CityAssets/Windows/window_centered_small_04.glb
Added  CityAssets/Windows/window_centered_small_04.glb.import
Added  CityAssets/Windows/window_offset_small_01.glb
Added  CityAssets/Windows/window_offset_small_01.glb.import
Added  CityAssets/Windows/window_offset_small_02.glb
Added  CityAssets/Windows/window_offset_small_02.glb.import
Added  CityAssets/Windows/window_offset_small_03.glb
Added  CityAssets/Windows/window_offset_small_03.glb.import
Added  CityAssets/Windows/window_offset_small_04.glb
Added  CityAssets/Windows/window_offset_small_04.glb.import
Added  CityAssets/Windows/window_offset_small_05.glb
Added  CityAssets/Windows/window_offset_small_05.glb.import
Added  CityAssets/Windows/window_offset_small_06.glb
Added  CityAssets/Windows/window_offset_small_06.glb.import
Added  CityAssets/Windows/window_offset_small_07.glb
Added  CityAssets/Windows/window_offset_small_07.glb.import
Added  CityAssets/Windows/window_offset_small_08.glb
Added  CityAssets/Windows/window_offset_small_08.glb.import
Added  CityAssets/Windows/window_tall_large_01.glb
Added  CityAssets/Windows/window_tall_large_01.glb.import
Added  CityAssets/Windows/window_tall_large_02.glb
Added  CityAssets/Windows/window_tall_large_02.glb.import
Added  CityAssets/Windows/window_tall_large_03.glb
Added  CityAssets/Windows/window_tall_large_03.glb.import
Added  CityAssets/Windows/window_tall_large_04.glb
Added  CityAssets/Windows/window_tall_large_04.glb.import
Added  CityAssets/Windows/window_tall_large_05.glb
Added  CityAssets/Windows/window_tall_large_05.glb.import
Added  CityAssets/Windows/window_tall_large_06.glb
Added  CityAssets/Windows/window_tall_large_06.glb.import
Added  CityAssets/Windows/window_tall_large_08.glb
Added  CityAssets/Windows/window_tall_large_08.glb.import
Added  CityAssets/Windows/window_tall_large_10.glb
Added  CityAssets/Windows/window_tall_large_10.glb.import
Added  CityAssets/Windows/window_tall_small_01.glb
Added  CityAssets/Windows/window_tall_small_01.glb.import
Added  CityAssets/Windows/window_tall_small_02.glb
Added  CityAssets/Windows/window_tall_small_02.glb.import
Added  CityAssets/Windows/window_tall_small_03.glb
Added  CityAssets/Windows/window_tall_small_03.glb.import
Added  CityAssets/Windows/window_tall_small_04.glb
Added  CityAssets/Windows/window_tall_small_04.glb.import
Added  CityAssets/Windows/window_tall_small_05.glb
Added  CityAssets/Windows/window_tall_small_05.glb.import
Added  CityAssets/Windows/window_tall_small_06.glb
Added  CityAssets/Windows/window_tall_small_06.glb.import
Added  CityAssets/Windows/window_tall_small_08.glb
Added  CityAssets/Windows/window_tall_small_08.glb.import
Added  CityAssets/Windows/window_tall_small_10.glb
Added  CityAssets/Windows/window_tall_small_10.glb.import
Modified  DrekavacTerrainData/terrain_assets.tres
Added  Models/BabaRoga/grass_ground_1k.blend
Added  Models/BabaRoga/grass_ground_1k.blend.import
Added  Models/SerbianDancingLady/BlenderSource/.gdignore
Added  Models/SerbianDancingLady/BlenderSource/SerbianDancingLady.blend
Added  Models/SerbianDancingLady/BlenderSource/SerbianDancingLady_Dance.blend
Added  Models/SerbianDancingLady/BlenderSource/animate_serbian_dancing_lady.py
Added  Models/SerbianDancingLady/BlenderSource/build_serbian_dancing_lady.py
Added  Models/SerbianDancingLady/BlenderSource/export_serbian_dancing_lady.py
Added  Models/SerbianDancingLady/city_sight_lines.gd
Added  Models/SerbianDancingLady/city_sight_lines.gd.uid
Added  Models/SerbianDancingLady/serbian_dancing_lady.glb
Added  Models/SerbianDancingLady/serbian_dancing_lady.glb.import
Added  Models/SerbianDancingLady/serbian_dancing_lady_Dress and sash color.png
Added  Models/SerbianDancingLady/serbian_dancing_lady_Dress and sash color.png.import
Added  Models/SerbianDancingLady/serbian_dancing_lady_Dress and sash tangent normal.png
Added  Models/SerbianDancingLady/serbian_dancing_lady_Dress and sash tangent normal.png.import
Added  Models/SerbianDancingLady/serbian_dancing_lady_Eyes color.png
Added  Models/SerbianDancingLady/serbian_dancing_lady_Eyes color.png.import
Added  Models/SerbianDancingLady/serbian_dancing_lady_Face and neck color.png
Added  Models/SerbianDancingLady/serbian_dancing_lady_Face and neck color.png.import
Added  Models/SerbianDancingLady/serbian_dancing_lady_Face and neck tangent normal.png
Added  Models/SerbianDancingLady/serbian_dancing_lady_Face and neck tangent normal.png.import
Added  Models/SerbianDancingLady/serbian_dancing_lady_Hands and feet color.png
Added  Models/SerbianDancingLady/serbian_dancing_lady_Hands and feet color.png.import
Added  Models/SerbianDancingLady/serbian_dancing_lady_Hands and feet tangent normal.png
Added  Models/SerbianDancingLady/serbian_dancing_lady_Hands and feet tangent normal.png.import
Added  Models/SerbianDancingLady/serbian_dancing_lady_animated.glb
Added  Models/SerbianDancingLady/serbian_dancing_lady_animated.glb.import
Added  Models/SerbianDancingLady/serbian_dancing_lady_animated_Dress and sash color.png
Added  Models/SerbianDancingLady/serbian_dancing_lady_animated_Dress and sash color.png.import
Added  Models/SerbianDancingLady/serbian_dancing_lady_animated_Dress and sash tangent normal.png
Added  Models/SerbianDancingLady/serbian_dancing_lady_animated_Dress and sash tangent normal.png.import
Added  Models/SerbianDancingLady/serbian_dancing_lady_animated_Eyes color.png
Added  Models/SerbianDancingLady/serbian_dancing_lady_animated_Eyes color.png.import
Added  Models/SerbianDancingLady/serbian_dancing_lady_animated_Face and neck color.png
Added  Models/SerbianDancingLady/serbian_dancing_lady_animated_Face and neck color.png.import
Added  Models/SerbianDancingLady/serbian_dancing_lady_animated_Face and neck tangent normal.png
Added  Models/SerbianDancingLady/serbian_dancing_lady_animated_Face and neck tangent normal.png.import
Added  Models/SerbianDancingLady/serbian_dancing_lady_animated_Hands and feet color.png
Added  Models/SerbianDancingLady/serbian_dancing_lady_animated_Hands and feet color.png.import
Added  Models/SerbianDancingLady/serbian_dancing_lady_animated_Hands and feet tangent normal.png
Added  Models/SerbianDancingLady/serbian_dancing_lady_animated_Hands and feet tangent normal.png.import
Added  Models/SerbianDancingLady/serbian_dancing_lady_dance.gd
Added  Models/SerbianDancingLady/serbian_dancing_lady_dance.gd.uid
Added  SerbianDancingLady.tscn
Added  SerbianDancingLady3DModel.tscn
Added  SerbianDancingLadyTerrainData/terrain3d-01-01.res
Added  SerbianDancingLadyTerrainData/terrain3d-01_00.res
Added  SerbianDancingLadyTerrainData/terrain3d_00-01.res
Added  SerbianDancingLadyTerrainData/terrain3d_00_00.res
Added  SerbianDancingLadyTerrainData/terrain_assets.tres
Removed  TerrainData/terrain3d-01-01.res
Removed  TerrainData/terrain3d-01_00.res
Removed  TerrainData/terrain3d_00-01.res
Removed  TerrainData/terrain3d_00_00.res
Modified  Textures/Ground037_1K-JPG_Color.jpg.import
Added  Textures/concrete_layers_02_diff_1k.jpg
Added  Textures/concrete_layers_02_diff_1k.jpg.import
Modified  Textures/grass_ground_diff_1k.jpg.import
Modified  Textures/gray_rocks_diff_1k.jpg.import
Added  Textures/ground/asphalt_track_diff_1k.jpg
Added  Textures/ground/asphalt_track_diff_1k.jpg.import
Added  Textures/ground/concrete_layers_02_diff_1k.jpg
Added  Textures/ground/concrete_layers_02_diff_1k.jpg.import
Added  Textures/ground/grass_medium_02_4k.blend
Added  Textures/ground/grass_medium_02_4k.blend.import
Added  Textures/ground/terrain_default_normal_roughness.res
Modified  Textures/leaf_scattered_gravel_diff_1k.jpg.import
Modified  Textures/rock_face_04_diff_1k.jpg.import
Modified  baba_roga.tscn
Added  materials/baba_roga_night_environment.tres
Added  serbian_dancing_lady_animated.tscn</pre>
</details>

<details><summary>Update Baba Roga pursuit, ritual, and player HUD</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/f30c3e0fe1c3bd98a08cec647317f2f6f8e03fd5)

<pre>Modified  Items/adventure_inventory.gd
Modified  Items/adventure_menu.gd
Modified  Items/basement_cake_table.tscn
Added  Items/held_field_scroll.gd
Added  Items/held_field_scroll.gd.uid
Modified  Items/hiding_spot.gd
Modified  Items/mountain_eye_socket.gd
Modified  Items/mountain_eye_socket.tscn
Added  Items/ritual_recess.gd
Added  Items/ritual_recess.gd.uid
Modified  Items/summit_chest.gd
Modified  Models/BabaRoga/BabaRoga.tscn
Modified  Models/BabaRoga/baba_roga.gd
Modified  Models/BabaRoga/baba_roga_level.gd
Modified  Models/Flashlight/flashlight.gd
Added  Models/Hiding/photo_crate.tscn
Added  Models/Player/Emotes/first_person_arm.gd
Added  Models/Player/Emotes/first_person_arm.gd.uid
Modified  Models/Player/Emotes/first_person_hand.tscn
Modified  Models/Player/Emotes/player_emotes.gd
Added  Models/polyhaven/grass_bermuda_01/bermuda_albedo.png
Added  Models/polyhaven/grass_bermuda_01/bermuda_albedo.png.import
Added  Models/polyhaven/grass_bermuda_01/bermuda_dry.glb
Added  Models/polyhaven/grass_bermuda_01/bermuda_dry.glb.import
Added  Models/polyhaven/grass_bermuda_01/bermuda_grass_material.tres
Added  Models/polyhaven/grass_bermuda_01/bermuda_mixed.glb
Added  Models/polyhaven/grass_bermuda_01/bermuda_mixed.glb.import
Added  Models/polyhaven/grass_bermuda_01/bermuda_normal.png
Added  Models/polyhaven/grass_bermuda_01/bermuda_normal.png.import
Added  Models/polyhaven/grass_bermuda_01/bermuda_roughness.png
Added  Models/polyhaven/grass_bermuda_01/bermuda_roughness.png.import
Added  Models/polyhaven/grass_bermuda_01/bermuda_seedheads.glb
Added  Models/polyhaven/grass_bermuda_01/bermuda_seedheads.glb.import
Added  Models/polyhaven/grass_bermuda_01/bermuda_short.glb
Added  Models/polyhaven/grass_bermuda_01/bermuda_short.glb.import
Added  SFX/BabaRogaSFX/randomscream.mp3
Added  SFX/BabaRogaSFX/randomscream.mp3.import
Modified  SFX/world_audio.gd
Modified  TerrainData/terrain3d-01-01.res
Modified  TerrainData/terrain3d-01_00.res
Modified  TerrainData/terrain3d_00-01.res
Modified  TerrainData/terrain3d_00_00.res
Modified  UI/baba_roga_atmosphere.gdshader
Modified  UI/camcorder.gd
Modified  UI/game_settings.gd
Modified  UI/vital_meters.gd
Modified  baba_roga.tscn
Modified  character_body_3d.gd
Modified  door.gd
Modified  player.tscn</pre>
</details>

<details><summary>Add Drekavac pursuit and underwater gameplay</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/6842b53df0db4e59d2ebe6b415776e0275290203)

<pre>Modified  Drekavac.tscn
Modified  DrekavacTerrainData/fir_forest_detail.gd
Added  DrekavacTerrainData/night_sky.gdshader
Added  DrekavacTerrainData/night_sky.gdshader.uid
Modified  DrekavacTerrainData/river_underwater.gd
Modified  Items/adventure_menu.gd
Added  Models/Drekavac/drekavac_ai.gd
Added  Models/Drekavac/drekavac_ai.gd.uid
Added  Models/Drekavac/drekavac_bridge_route.gd
Added  Models/Drekavac/drekavac_bridge_route.gd.uid
Added  Models/Drekavac/drekavac_foot_placement.gd
Added  Models/Drekavac/drekavac_foot_placement.gd.uid
Modified  Models/Drekavac/drekavac_model.gd
Modified  Models/Flashlight/flashlight.gd
Modified  UI/vital_meters.gd
Modified  character_body_3d.gd
Modified  player.tscn
Modified  waterShader.gdshader
Added  world_environment.gd
Added  world_environment.gd.uid</pre>
</details>

<details><summary>Expand Baba Roga quests, hiding, and forest performance</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/77eafc378b0d080bbff930a9b73b880f5a9ea53e)

<pre>Modified  Items/adventure_inventory.gd
Modified  Items/adventure_menu.gd
Modified  Items/baba_roga_eye.tscn
Added  Items/baba_roga_portrait_placeholder.svg
Added  Items/baba_roga_portrait_placeholder.svg.import
Added  Items/basement_cake_table.tscn
Added  Items/cake_note_icon.svg
Added  Items/cake_note_icon.svg.import
Added  Items/campsite_crate.gd
Added  Items/campsite_crate.gd.uid
Added  Items/hiding_spot.gd
Added  Items/hiding_spot.gd.uid
Added  Items/house_key.tscn
Added  Items/house_key_icon.svg
Added  Items/house_key_icon.svg.import
Added  Items/lighter_icon.svg
Added  Items/lighter_icon.svg.import
Modified  Items/mountain_eye_socket.gd
Modified  Items/mountain_eye_socket.tscn
Modified  Items/pickup.gd
Added  Items/salt_jar.tscn
Added  Items/salt_jar_icon.svg
Added  Items/salt_jar_icon.svg.import
Added  Items/scroll_terrain_map.gd
Added  Items/scroll_terrain_map.gd.uid
Added  Items/well_key_winch.gd
Added  Items/well_key_winch.gd.uid
Modified  Models/BabaRoga/BabaRoga.tscn
Modified  Models/BabaRoga/baba_roga.gd
Added  Models/BabaRoga/baba_roga_tree.scn
Modified  Models/BabaRoga/potion_shelf.tscn
Modified  Models/BabaRoga/woods_navigation.res
Added  Models/Campsite/FoldingWoodenStool.glb
Added  Models/Campsite/FoldingWoodenStool.glb.import
Added  Models/Campsite/StoneFirePit.glb
Added  Models/Campsite/StoneFirePit.glb.import
Added  Models/Campsite/WoodenCrate.glb
Added  Models/Campsite/WoodenCrate.glb.import
Added  Models/Campsite/WoodenPicnicTable.glb
Added  Models/Campsite/WoodenPicnicTable.glb.import
Added  Models/Campsite/campsite.tscn
Modified  Models/Flashlight/flashlight.gd
Added  Models/Hiding/Trashcan.glb
Added  Models/Hiding/Trashcan.glb.import
Added  Models/Hiding/clothing_cabinet.tscn
Added  Models/Hiding/trashcan_hiding_spot.tscn
Added  SFX/BabaRogaSFX/camcorder_shutter.wav
Added  SFX/BabaRogaSFX/camcorder_shutter.wav.import
Added  SFX/BabaRogaSFX/creepyswhispers.mp3
Added  SFX/BabaRogaSFX/creepyswhispers.mp3.import
Added  SFX/BabaRogaSFX/demonicscream.mp3
Added  SFX/BabaRogaSFX/demonicscream.mp3.import
Modified  TerrainData/terrain3d-01-01.res
Modified  TerrainData/terrain3d-01_00.res
Modified  TerrainData/terrain3d_00-01.res
Modified  TerrainData/terrain3d_00_00.res
Added  UI/Fonts/Newsreader-OFL.txt
Added  UI/Fonts/Newsreader.ttf
Added  UI/Fonts/Newsreader.ttf.import
Added  UI/Fonts/Nosifer-OFL.txt
Added  UI/Fonts/Nosifer-Regular.ttf
Added  UI/Fonts/Nosifer-Regular.ttf.import
Added  UI/Fonts/UnifrakturMaguntia-Book.ttf
Added  UI/Fonts/UnifrakturMaguntia-Book.ttf.import
Added  UI/Fonts/UnifrakturMaguntia-OFL.txt
Added  UI/camcorder.gd
Added  UI/camcorder.gd.uid
Added  UI/camcorder.gdshader
Added  UI/camcorder.gdshader.uid
Added  UI/camcorder.tscn
Modified  UI/game_settings.gd
Added  UI/mental_health_blur.gdshader
Added  UI/mental_health_blur.gdshader.uid
Added  UI/vital_meters.gd
Added  UI/vital_meters.gd.uid
Modified  baba_roga.tscn
Modified  character_body_3d.gd
Modified  door.gd
Modified  player.tscn</pre>
</details>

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
