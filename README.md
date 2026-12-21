# Balkan Urban Legends

A Godot 4.7 horror game. Open `baba_roga.tscn`, `Drekavac.tscn`, or `SerbianDancingLady.tscn` and press **F6** to play that chapter. All three use `player.tscn`. Hold **Ctrl** to crouch. **F1** gives a thumbs-up and **F2** gives the middle-finger gesture.

## Playing co-op

Open the Windows build from `build/windows/Balkan Urban Legends.exe`. Keep its `.pck` and Terrain3D `.dll` in the same folder. In the editor, press **F5** for the same menu.

Choose **Play Solo** to start a new local campaign or load a save. The game saves at each chapter entrance. **Save Checkpoint & Exit** in the pause menu returns to the main menu after saving that checkpoint.

Choose **Create Game** and share the six-digit code. Other players choose **Join Game** and enter it. The party holds up to four players. Before choosing **Start Game**, the leader can select **New Game** or one of the local saves listed by chapter. Starting a party from a solo or earlier checkpoint creates a separate co-op save on the leader's PC. Selecting an existing co-op save continues that co-op campaign.

Hold **V** to talk. Voices fade with distance, and speaking can draw a nearby monster. The pause menu has per-player mute controls and Settings has a separate Player Voice slider.

The campaign runs **Baba Roga → Drekavac → Karakundzula → Serbian Dancing Lady**. Entering the ritual hollow with every offering placed plays a short cutscene of Baba Roga at her pot, then opens Drekavac. In solo, **Enter** skips it. Its movement and cameras come from `tools/blender/last_look_cutscene.py`. The forest trail sign in Drekavac leads to Karakundzula. Its empty level scene displays a temporary Continue button for testing the handoff to the city.

### Testing room codes

With the default configuration, run two copies on the same PC. The first copy that chooses Create Game opens a loopback relay on UDP port 24842.

For friends on different networks, install Tailscale on each PC and share the host PC with your friends. Once they accept, run this from the project folder in PowerShell 7.

```powershell
pwsh -File .\scripts\Start-FriendsPlaytest.ps1
```

For a same-Wi-Fi playtest, use the same script with `-Address` followed by your host PC's Wi-Fi IPv4 address. The script starts the relay on that address, launches the game, and prints the path to `Friends-Playtest.zip`. Send the ZIP to the other players, have them extract it and launch the executable, then give them the room code. Keep the hosting terminal open through the playtest.

If Windows Firewall blocks the connection, allow incoming UDP 24842 on the host for the selected network interface. The ZIP includes the game, its connection settings, and the public certificate. It is ready to share privately with the testers.

### Hosting room codes on a cloud server

The Linux relay package contains only the headless room and voice service. Build it from PowerShell 7 with `pwsh -File .\scripts\Build-CloudRelay.ps1`.

On an x86-64 Ubuntu server with a public IPv4 address, allow UDP 24842, extract `build/cloud-relay/balkan-cloud-relay.tar.gz`, and run `sudo bash Install-CloudRelay.sh PUBLIC_IPV4`. The installer starts the relay as a systemd service and writes the public trust certificate to `relay-ca.pem` beside the installer.

Copy that public certificate to the Windows build machine and run `pwsh -File .\scripts\Package-HostedPlaytest.ps1 -Address PUBLIC_IPV4 -Certificate .\relay-ca.pem`. Share the resulting `build/hosted-playtest/Friends-Playtest.zip` with the players. The game reads the relay address and public certificate from files included in that ZIP.

### Running a relay manually

For players on different machines, point each copy at the same reachable relay. Use the current build on the relay and on each player's PC. Run the Windows build on the relay machine with a certificate valid for the relay hostname and the matching private key.

```powershell
& '.\Balkan Urban Legends.exe' --headless -- --relay --bind=0.0.0.0 --cert=relay-fullchain.pem --key=relay-key.pem
```

Allow UDP 24842 on the relay machine. Put a `party_relay.cfg` beside each player’s executable, or in the project root for editor builds.

```ini
[relay]
address="play.example.com"
port=24842
```

When the relay uses a private certificate authority, set `ca="relay-ca.pem"` and place the CA certificate beside the configuration file. The game checks the relay hostname against the certificate.

Run the save flow and smoke checks with `godot --headless --script res://tests/campaign_saves.gd`, `godot --headless --script res://tests/party_smoke.gd`, and `godot --headless --fixed-fps 60 --script res://tests/gameplay_smoke.gd`.

## Baba Roga level

Open the summit chest for the flashlight. Hold **E** at the well to raise the key, then use it to unlock the house. Collect the salt in the basement, the lighter from the campsite crate, and the birthday card from the cake in the upstairs bedroom. Photograph Baba Roga while she stirs her pot. The objectives are on the phone (**T**). After all four are complete, go to the glowing hollow on the western mountain. Aim at each labeled recess and press **E** to place the lighter, salt, birthday card, and photo. Then press **E** at the center to enter the city and start Serbian Dancing Lady.

Baba Roga patrols the rock trail, searches around the campsite, and visits the ritual site. She senses when you enter the house and can open the house door while it is locked to you. Every minute she heads for the basement to stir the pot, where she focuses on cooking. Photograph her and the pot while she's stirring to unlock the use of Blinding Despair. You can shoot from anywhere with a clear view or hide in the basement crate, hold **RMB** to peek, and press **C** to use the camcorder. When she grabs you, alternate **A** and **D** or the left and right arrows to break free. Each capture makes the struggle harder, including after a checkpoint retry. The flashlight's high beam can also help you survive.

Two trash cans sit in front of the house, one at the campsite, and one along the trail. Each has one seat. The house wardrobe has two seats. Hold the right mouse button to peek while hiding. Baba Roga can spot you peeking at close range.

Sanity below 20 increases blur and head bob. At zero sanity, you begin losing health. Drag items between slots to reorganize the monochrome inventory and hotbar. Spatial audio includes screams during capture and whispers as you approach the ritual. The settings menu has independent volume controls for Master, SFX, Ambience, Music, and Voice/Monster.

### Editing the house and grounds

- In `baba_roga.tscn`, expand **BabaRogasHouse → YardDressing** for exterior props, vegetation, lighting, and decals. Open **WallDetails** inside that branch for chipped plaster, exposed masonry, stone door and window trim, and damp stains.
- Open **BabaRogasHouse → HouseDread** for interior props, including the refuge screen, rocking chair, table settings, and family photos. The scenery is saved as editable nodes. At runtime, compatible static props and vegetation are batched and Terrain3D trunk collision is streamed around the player.
- Select **Terrain3D** to edit the painted forest. The tree asset uses three distance-based levels of detail. Trunk collision uses the painted instances.
- The player holds one thing at a time: the flashlight, the camcorder, the phone or an equipped hotbar item. Raising one puts the others away (`free_hands_for()` in `character_body_3d.gd`).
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

## Flip phone

Objectives live on the phone instead of in a corner of the screen. **Tasks** shows the current task and everything finished. In co-op, what one player finds or solves moves the tasks on for everyone.

**Calls** connects two players at any distance, with the voice at full volume. A call needs at least 50 sanity and costs the caller 30, and the chapter's monster sets off for the spot the caller dialed from. Hold push to talk to speak. Folding the phone hangs up.

Calls and shared tasks pass through the party relay, so a hosted relay must run the same version as the players. The model is built by `Models/Phone/BlenderSource/build_flip_phone.py`, and the sounds by `make_sounds.py` beside it.

## Working on different levels

Clone the repository once and use that same folder for future updates. Before starting work, save your scenes and run `git pull --ff-only origin main` on your local `main`. Git applies the differences since your last update, including added or deleted assets. Godot imports changed assets when it opens the project.

Commit each level edit together with its dependencies. Include new textures, models, scripts, Godot UID and import settings files, and any changed terrain region files. Baba Roga uses `BabaRogaTerrainData/` and Drekavac uses `DrekavacTerrainData/`. The generated `.godot/` cache stays local.

Each chapter records its entry inventory and completed objectives locally. Retry still restarts at the chapter entrance. A fresh launch restores the entry checkpoint for the chapter opened, and an interrupted write falls back to the previous valid checkpoint.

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
| T | Take out or fold the flip phone. Look down, or slowly to the left, to read it, then move the mouse and click. On a controller, tap push to talk |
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

### Drekavac level scene update — 2026-12-12

- `Drekavac.tscn` was replaced with the latest version of the Drekavac level from the game's author. It includes the palace ruins and all of the author's other Drekavac level edits (sky and lighting values, camp and ruin placement, and scene settings).
- This replaces the earlier `Drekavac.tscn` in the repo. In particular, the old scene's `CityTrailExit` node (`Items/city_trail_exit.tscn`) is no longer part of the level; the file itself is still in the repo, so it can be added back in the editor if it is still wanted.
- The Baba Roga and Serbian Dancing Lady levels were not changed.

### Drekavac level files synced — 2026-12-12

- Updated the files from the game author's latest local project that had changed: the forest data (`fir_forest.scn`, with the trees around the palace removed), the Drekavac terrain data (`terrain3d_00-01.res`, `terrain3d_00_00.res`, `terrain_assets.tres`), `SFX/world_audio.gd` (village and palace room sound), `player.tscn`, `Items/metal_cross.tscn`, the candle scenes, and the church and house ruin scenes with their materials and import settings.
- Files that were not edited were left as they were. The Baba Roga and Serbian Dancing Lady levels were not changed.

<!-- game-changes -->

<details><summary>Sync the author's edited Drekavac level files</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/f7c3379989378344d9d6fbf277210b0c3e4e0494)

<pre>Modified  DrekavacTerrainData/fir_forest.scn
Modified  DrekavacTerrainData/terrain3d_00-01.res
Modified  DrekavacTerrainData/terrain3d_00_00.res
Modified  DrekavacTerrainData/terrain_assets.tres
Modified  Items/metal_cross.tscn
Modified  Models/DrekavacCamp/Ruins/WeatheredPlanks/plank_floor.tres
Modified  Models/DrekavacCamp/Ruins/church_rear_wall.tscn
Modified  Models/DrekavacCamp/Ruins/east_house_ruin.tscn
Modified  Models/DrekavacCamp/Ruins/modular_fort_01_plaster_diff_1k.png.import
Modified  Models/DrekavacCamp/Ruins/modular_fort_01_plaster_nor_gl_1k.png.import
Modified  Models/DrekavacCamp/Ruins/modular_fort_01_plaster_rough_1k.png.import
Modified  Models/DrekavacCamp/Ruins/restored_church.tscn
Modified  Models/DrekavacCamp/Ruins/west_house_ruin.tscn
Modified  Models/DrekavacCamp/candle_flame.tscn
Modified  Models/DrekavacCamp/small_brass_candle.tscn
Modified  SFX/world_audio.gd
Modified  player.tscn</pre>
</details>

<details><summary>Update Drekavac.tscn to the author's latest level scene</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/02f39988b94c251864b344f890f24ae38809a3f8)

<pre>Modified  Drekavac.tscn</pre>
</details>

<details><summary>Add grass and rock scatter scripts with palace exclusion zones</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/127843ee9086ef6fb9893bc80033f66baa9a99d3)

<pre>Added  DrekavacTerrainData/rock_scatter.gd
Added  DrekavacTerrainData/short_grass.gd</pre>
</details>

<details><summary>Add Drekavac palace ruins, cross hand, map and settings updates</summary>

[View commit](https://github.com/Ognen11/Balkan-urban-legends/commit/70dba889142423ceb1499dfb31b884957f39a399)

<pre>Modified  Drekavac.tscn
Modified  Items/adventure_inventory.gd
Modified  Items/adventure_menu.gd
Modified  Items/drekavac_world_map.gd
Modified  Items/drekavac_world_map.png
Modified  Items/drekavac_world_map_pickup.tscn
Added  Models/DrekavacCamp/drekavacoldbigruin/README.md
Added  Models/DrekavacCamp/drekavacoldbigruin/animations/pr_secret_shelf_open.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_creak_1.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_creak_1.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_creak_2.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_creak_2.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_creak_3.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_creak_3.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_creature_cry_distant.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_creature_cry_distant.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_debris_trickle.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_debris_trickle.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_distant_thump.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_distant_thump.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_drip_1.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_drip_1.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_drip_2.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_drip_2.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_drip_3.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_drip_3.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_glass_clink.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_glass_clink.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_heavy_impact.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_heavy_impact.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_mechanism_unlocked.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_mechanism_unlocked.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_paper.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_paper.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_scrape_distant.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_scrape_distant.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_shelf_grind.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_shelf_grind.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_stone_press.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_stone_press.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_stone_return.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_stone_return.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_vault_tone_loop.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_vault_tone_loop.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_wind_loop.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_wind_loop.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_wood_slide.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_wood_slide.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_wrong_order.wav
Added  Models/DrekavacCamp/drekavacoldbigruin/audio/pr_wrong_order.wav.import
Added  Models/DrekavacCamp/drekavacoldbigruin/licenses/CREDITS.md
Added  Models/DrekavacCamp/drekavacoldbigruin/licenses/_download_log.json
Added  Models/DrekavacCamp/drekavacoldbigruin/licenses/_texture_sizes.json
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_beam.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_broken_wall.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_dirt.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_door_planks.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_drekavac_blood.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_dungeon_brick.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_floor_stone.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_fog_hall.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_fog_vault.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_fort_trim.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_fort_wall.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_glass.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_glass_vial.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_ivy.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_leather.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_moss_rock.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_murky_liquid.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_paper_a.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_paper_b.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_paper_c.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_paper_journal.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_paving.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_planks.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_plaster.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_rusty_iron.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_slates.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_specimen_flesh.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_spoiled_black.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_spoiled_brown.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_spoiled_green.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_sym_eye.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_sym_hand.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/materials/pr_sym_heart.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/models/bake_report.txt
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Brazier.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_CageLarge.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_CageMedium.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_CageSmall.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Cart.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_CartWheel.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_ChainLong.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_ChainShort.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Chapel.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Chunk_0.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Chunk_1.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Chunk_2.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Chunk_3.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Chunk_4.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Chunk_5.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_CompartmentPanel.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Courtyard.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Curtain.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_DissectionTable.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_DoorLeaf.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_GateLeafFallen.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_GateLeafHanging.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_GatePassageFloor.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Hall.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_HallDoorFallen.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_IvySmall.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_IvyTall.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_IvyWide.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Journal.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_KeepFloors.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_KeepInterior.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_KeepShell.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_MechFrame.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_MechPanel_Eye.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_MechPanel_Hand.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_MechPanel_Heart.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Menagerie.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_NicheBox.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_NichePlug.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_NoteA.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_NoteB.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_NoteC.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Path.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Portcullis.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Roofs.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_RubbleMounds.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_SecretShelf.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_SpearFallen.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_SpecimenJar.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_SpecimenShelf.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_TowerFill_101.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_TowerFill_102.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_TowerFill_103.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_TowerFill_104.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Towers.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_Vault.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_WallRing.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_WeaponRack.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_WellGrate.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/PR_WindowBars.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_beaker_large.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_beaker_med.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_beaker_small.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_clear_a.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_clear_b.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_clear_b_cork.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_clear_c.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_clear_c_lid.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_clear_d.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_clear_d_cork.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_clear_e.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_clear_e_dropper.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_clear_lid.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_content_a.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_content_b.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_content_c.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_content_d.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_content_e.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_content_f.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_dark_a.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_dark_a_lid.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_dark_b.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_dark_b_cork.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_dark_c.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_dark_c_lid.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_dark_d.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_dark_d_cork.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_dark_e.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_dark_e_dropper.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_label_a.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_label_b.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_label_c.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_label_d.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_label_e.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_label_f.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_label_g.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bunsen_burner.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_clamp.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_clamp_stand.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_clamp_tool.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_test_tube_a.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_test_tube_b.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_test_tube_content_a.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_test_tube_content_b.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_test_tube_content_c.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_test_tube_content_d.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_test_tube_content_e.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_test_tube_content_f.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_test_tube_stand_a.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_test_tube_stand_b.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_fern_02_a.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_fern_02_b.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_fern_02_c.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_fern_02_d.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_mosspatch.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_nettle_plant_medium_a_lod0.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_nettle_plant_medium_b_lod0.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_nettle_plant_small_a_lod0.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_nettle_plant_small_b_lod0.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_nettle_plant_tall_a_lod0.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_nettle_plant_tall_b_lod0.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_rock_moss_set_01_rock01.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_rock_moss_set_01_rock02.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_rock_moss_set_01_rock03.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_rock_moss_set_01_rock04.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_rock_moss_set_01_rock05.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_rock_moss_set_01_rock06.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_rock_moss_set_02_rock07.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_rock_moss_set_02_rock08.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_rock_moss_set_02_rock09.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_rock_moss_set_02_rock10.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_rock_moss_set_02_rock11.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_rock_moss_set_02_rock12.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_rock_moss_set_02_rock13.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_weed_plant_02_a_lod0.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_weed_plant_02_b_lod0.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_weed_plant_02_c_lod0.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_weed_plant_02_d_lod0.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/meshes/ph_weed_plant_02_e_lod0.res
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_01/WoodenTable_01.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_01/WoodenTable_01_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_01/WoodenTable_01_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_01/textures/WoodenTable_01_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_01/textures/WoodenTable_01_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_01/textures/WoodenTable_01_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_01/textures/WoodenTable_01_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_01/textures/WoodenTable_01_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_01/textures/WoodenTable_01_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_03/WoodenTable_03.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_03/WoodenTable_03_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_03/WoodenTable_03_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_03/textures/WoodenTable_03_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_03/textures/WoodenTable_03_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_03/textures/WoodenTable_03_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_03/textures/WoodenTable_03_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_03/textures/WoodenTable_03_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/WoodenTable_03/textures/WoodenTable_03_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/book_encyclopedia_set_01/book_encyclopedia_set_01.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/book_encyclopedia_set_01/book_encyclopedia_set_01_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/book_encyclopedia_set_01/book_encyclopedia_set_01_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/book_encyclopedia_set_01/textures/book_encyclopedia_set_01_cover_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/book_encyclopedia_set_01/textures/book_encyclopedia_set_01_cover_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/book_encyclopedia_set_01/textures/book_encyclopedia_set_01_cover_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/book_encyclopedia_set_01/textures/book_encyclopedia_set_01_cover_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/book_encyclopedia_set_01/textures/book_encyclopedia_set_01_cover_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/book_encyclopedia_set_01/textures/book_encyclopedia_set_01_cover_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/book_encyclopedia_set_01/textures/book_encyclopedia_set_01_paper_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/book_encyclopedia_set_01/textures/book_encyclopedia_set_01_paper_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/book_encyclopedia_set_01/textures/book_encyclopedia_set_01_paper_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/book_encyclopedia_set_01/textures/book_encyclopedia_set_01_paper_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/book_encyclopedia_set_01/textures/book_encyclopedia_set_01_paper_roughness_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/book_encyclopedia_set_01/textures/book_encyclopedia_set_01_paper_roughness_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_pot/ceramic_pot.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_pot/ceramic_pot_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_pot/ceramic_pot_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_pot/textures/ceramic_pot_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_pot/textures/ceramic_pot_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_pot/textures/ceramic_pot_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_pot/textures/ceramic_pot_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_pot/textures/ceramic_pot_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_pot/textures/ceramic_pot_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_01/ceramic_vase_01.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_01/ceramic_vase_01_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_01/ceramic_vase_01_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_01/textures/ceramic_vase_01_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_01/textures/ceramic_vase_01_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_01/textures/ceramic_vase_01_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_01/textures/ceramic_vase_01_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_01/textures/ceramic_vase_01_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_01/textures/ceramic_vase_01_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_03/ceramic_vase_03.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_03/ceramic_vase_03_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_03/ceramic_vase_03_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_03/textures/ceramic_vase_03_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_03/textures/ceramic_vase_03_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_03/textures/ceramic_vase_03_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_03/textures/ceramic_vase_03_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_03/textures/ceramic_vase_03_rough_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/ceramic_vase_03/textures/ceramic_vase_03_rough_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/gothic_statue/gothic_statue.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/gothic_statue/gothic_statue_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/gothic_statue/gothic_statue_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/gothic_statue/textures/gothic_statue_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/gothic_statue/textures/gothic_statue_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/gothic_statue/textures/gothic_statue_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/gothic_statue/textures/gothic_statue_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/gothic_statue/textures/gothic_statue_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/gothic_statue/textures/gothic_statue_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/hatchet/hatchet.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/hatchet/hatchet_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/hatchet/hatchet_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/hatchet/textures/hatchet_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/hatchet/textures/hatchet_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/hatchet/textures/hatchet_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/hatchet/textures/hatchet_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/hatchet/textures/hatchet_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/hatchet/textures/hatchet_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/metal_jug/metal_jug.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/metal_jug/metal_jug_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/metal_jug/metal_jug_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/metal_jug/textures/metal_jug_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/metal_jug/textures/metal_jug_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/metal_jug/textures/metal_jug_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/metal_jug/textures/metal_jug_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/metal_jug/textures/metal_jug_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/metal_jug/textures/metal_jug_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/nettle_plant/nettle_plant.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/nettle_plant/nettle_plant_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/nettle_plant/nettle_plant_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/nettle_plant/textures/nettle_plant_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/nettle_plant/textures/nettle_plant_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/nettle_plant/textures/nettle_plant_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/nettle_plant/textures/nettle_plant_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/nettle_plant/textures/nettle_plant_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/nettle_plant/textures/nettle_plant_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/painted_wooden_chair_02/painted_wooden_chair_02.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/painted_wooden_chair_02/painted_wooden_chair_02_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/painted_wooden_chair_02/painted_wooden_chair_02_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/painted_wooden_chair_02/textures/painted_wooden_chair_02_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/painted_wooden_chair_02/textures/painted_wooden_chair_02_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/painted_wooden_chair_02/textures/painted_wooden_chair_02_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/painted_wooden_chair_02/textures/painted_wooden_chair_02_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/painted_wooden_chair_02/textures/painted_wooden_chair_02_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/painted_wooden_chair_02/textures/painted_wooden_chair_02_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_07/rock_07.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_07/rock_07_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_07/rock_07_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_07/textures/rock_07_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_07/textures/rock_07_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_07/textures/rock_07_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_07/textures/rock_07_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_07/textures/rock_07_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_07/textures/rock_07_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_01/rock_moss_set_01.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_01/rock_moss_set_01_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_01/rock_moss_set_01_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_01/textures/rock_moss_set_01_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_01/textures/rock_moss_set_01_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_01/textures/rock_moss_set_01_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_01/textures/rock_moss_set_01_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_01/textures/rock_moss_set_01_rough_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_01/textures/rock_moss_set_01_rough_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_02/rock_moss_set_02.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_02/rock_moss_set_02_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_02/rock_moss_set_02_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_02/textures/rock_moss_set_02_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_02/textures/rock_moss_set_02_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_02/textures/rock_moss_set_02_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_02/textures/rock_moss_set_02_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_02/textures/rock_moss_set_02_rough_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/rock_moss_set_02/textures/rock_moss_set_02_rough_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/stone_01/stone_01.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/stone_01/stone_01_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/stone_01/stone_01_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/stone_01/textures/stone_01_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/stone_01/textures/stone_01_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/stone_01/textures/stone_01_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/stone_01/textures/stone_01_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/stone_01/textures/stone_01_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/stone_01/textures/stone_01_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/vintage_oil_lamp/textures/vintage_oil_lamp_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/vintage_oil_lamp/textures/vintage_oil_lamp_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/vintage_oil_lamp/textures/vintage_oil_lamp_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/vintage_oil_lamp/textures/vintage_oil_lamp_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/vintage_oil_lamp/textures/vintage_oil_lamp_flame_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/vintage_oil_lamp/textures/vintage_oil_lamp_flame_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/vintage_oil_lamp/textures/vintage_oil_lamp_glass_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/vintage_oil_lamp/textures/vintage_oil_lamp_glass_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/vintage_oil_lamp/textures/vintage_oil_lamp_glass_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/vintage_oil_lamp/textures/vintage_oil_lamp_glass_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/vintage_oil_lamp/textures/vintage_oil_lamp_glass_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/vintage_oil_lamp/textures/vintage_oil_lamp_glass_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/vintage_oil_lamp/textures/vintage_oil_lamp_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/vintage_oil_lamp/textures/vintage_oil_lamp_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/vintage_oil_lamp/vintage_oil_lamp.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/vintage_oil_lamp/vintage_oil_lamp_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/vintage_oil_lamp/vintage_oil_lamp_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/weed_plant_02/textures/weed_plant_02_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/weed_plant_02/textures/weed_plant_02_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/weed_plant_02/textures/weed_plant_02_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/weed_plant_02/textures/weed_plant_02_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/weed_plant_02/textures/weed_plant_02_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/weed_plant_02/textures/weed_plant_02_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/weed_plant_02/weed_plant_02.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/weed_plant_02/weed_plant_02_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/weed_plant_02/weed_plant_02_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wicker_basket_02/textures/wicker_basket_02_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wicker_basket_02/textures/wicker_basket_02_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wicker_basket_02/textures/wicker_basket_02_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wicker_basket_02/textures/wicker_basket_02_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wicker_basket_02/textures/wicker_basket_02_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wicker_basket_02/textures/wicker_basket_02_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wicker_basket_02/wicker_basket_02.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wicker_basket_02/wicker_basket_02_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wicker_basket_02/wicker_basket_02_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_barrel01_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_barrel01_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_barrel01_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_barrel01_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_barrel01_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_barrel01_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_barrel02_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_barrel02_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_barrel02_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_barrel02_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_barrel02_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_barrel02_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_pieces_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_pieces_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_pieces_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_pieces_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_pieces_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/textures/wooden_barrels_01_pieces_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/wooden_barrels_01.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/wooden_barrels_01_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_barrels_01/wooden_barrels_01_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bookshelf_worn/textures/wooden_bookshelf_worn_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bookshelf_worn/textures/wooden_bookshelf_worn_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bookshelf_worn/textures/wooden_bookshelf_worn_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bookshelf_worn/textures/wooden_bookshelf_worn_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bookshelf_worn/textures/wooden_bookshelf_worn_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bookshelf_worn/textures/wooden_bookshelf_worn_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bookshelf_worn/wooden_bookshelf_worn.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bookshelf_worn/wooden_bookshelf_worn_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bookshelf_worn/wooden_bookshelf_worn_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bowl_02/textures/wooden_bowl_02_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bowl_02/textures/wooden_bowl_02_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bowl_02/textures/wooden_bowl_02_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bowl_02/textures/wooden_bowl_02_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bowl_02/textures/wooden_bowl_02_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bowl_02/textures/wooden_bowl_02_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bowl_02/wooden_bowl_02.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bowl_02/wooden_bowl_02_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bowl_02/wooden_bowl_02_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_candlestick/textures/wooden_candlestick_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_candlestick/textures/wooden_candlestick_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_candlestick/textures/wooden_candlestick_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_candlestick/textures/wooden_candlestick_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_candlestick/textures/wooden_candlestick_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_candlestick/textures/wooden_candlestick_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_candlestick/wooden_candlestick.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_candlestick/wooden_candlestick_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_candlestick/wooden_candlestick_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_crate_01/textures/wooden_crate_01_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_crate_01/textures/wooden_crate_01_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_crate_01/textures/wooden_crate_01_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_crate_01/textures/wooden_crate_01_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_crate_01/textures/wooden_crate_01_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_crate_01/textures/wooden_crate_01_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_crate_01/wooden_crate_01.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_crate_01/wooden_crate_01_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_crate_01/wooden_crate_01_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_stool_01/textures/wooden_stool_01_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_stool_01/textures/wooden_stool_01_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_stool_01/textures/wooden_stool_01_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_stool_01/textures/wooden_stool_01_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_stool_01/textures/wooden_stool_01_rough_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_stool_01/textures/wooden_stool_01_rough_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_stool_01/wooden_stool_01.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_stool_01/wooden_stool_01_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_stool_01/wooden_stool_01_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/pr_collision.json
Added  Models/DrekavacCamp/drekavacoldbigruin/models/pr_layout.json
Added  Models/DrekavacCamp/drekavacoldbigruin/models/source/pr_architecture.glb
Added  Models/DrekavacCamp/drekavacoldbigruin/models/source/pr_architecture.glb.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/source/pr_props.glb
Added  Models/DrekavacCamp/drekavacoldbigruin/models/source/pr_props.glb.import
Added  Models/DrekavacCamp/drekavacoldbigruin/models/source/pr_rubble_chunks.glb
Added  Models/DrekavacCamp/drekavacoldbigruin/models/source/pr_rubble_chunks.glb.import
Added  Models/DrekavacCamp/drekavacoldbigruin/particles/pr_dust_burst.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/particles/pr_dust_ceiling.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/particles/pr_dust_motes.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/particles/pr_dust_motes_vault.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/particles/pr_dust_quad.tres
Added  Models/DrekavacCamp/drekavacoldbigruin/quest_items/chemistry_set/chemistry_set.bin
Added  Models/DrekavacCamp/drekavacoldbigruin/quest_items/chemistry_set/chemistry_set_1k.gltf
Added  Models/DrekavacCamp/drekavacoldbigruin/quest_items/chemistry_set/chemistry_set_1k.gltf.import
Added  Models/DrekavacCamp/drekavacoldbigruin/quest_items/chemistry_set/textures/chemistry_set_arm_1k.png
Added  Models/DrekavacCamp/drekavacoldbigruin/quest_items/chemistry_set/textures/chemistry_set_arm_1k.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/quest_items/chemistry_set/textures/chemistry_set_diff_1k.png
Added  Models/DrekavacCamp/drekavacoldbigruin/quest_items/chemistry_set/textures/chemistry_set_diff_1k.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/quest_items/chemistry_set/textures/chemistry_set_nor_gl_1k.png
Added  Models/DrekavacCamp/drekavacoldbigruin/quest_items/chemistry_set/textures/chemistry_set_nor_gl_1k.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/quest_items/drekavac_blood_icon.png
Added  Models/DrekavacCamp/drekavacoldbigruin/quest_items/drekavac_blood_icon.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/quest_items/drekavac_blood_vial.tscn
Added  Models/DrekavacCamp/drekavacoldbigruin/scenes/PalaceRuins.tscn
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_ambience.gd
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_ambience.gd.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_blood_pickup.gd
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_blood_pickup.gd.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_compartment.gd
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_compartment.gd.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_guardian.gd
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_guardian.gd.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_guardian_puzzle.gd
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_guardian_puzzle.gd.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_horror_event.gd
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_horror_event.gd.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_quest.gd
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_quest.gd.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_readable.gd
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_readable.gd.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_ruins.gd
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_ruins.gd.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_secret_shelf.gd
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_secret_shelf.gd.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_state.gd
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_state.gd.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/tools/bake_palace_meshes.gd
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/tools/bake_palace_meshes.gd.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/tools/clear_palace_firs.gd
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/tools/clear_palace_firs.gd.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/tools/test_hands.gd
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/tools/test_hands.gd.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/tools/test_palace.gd
Added  Models/DrekavacCamp/drekavacoldbigruin/scripts/tools/test_palace.gd.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/shaders/carved_symbol.gdshader
Added  Models/DrekavacCamp/drekavacoldbigruin/shaders/carved_symbol.gdshader.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/shaders/drekavac_blood.gdshader
Added  Models/DrekavacCamp/drekavacoldbigruin/shaders/drekavac_blood.gdshader.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/shaders/dusty_glass.gdshader
Added  Models/DrekavacCamp/drekavacoldbigruin/shaders/dusty_glass.gdshader.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/shaders/ruin_surface.gdshader
Added  Models/DrekavacCamp/drekavacoldbigruin/shaders/ruin_surface.gdshader.uid
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Foliage003/Foliage003_1K-PNG_Color.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Foliage003/Foliage003_1K-PNG_Color.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Foliage003/Foliage003_1K-PNG_NormalGL.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Foliage003/Foliage003_1K-PNG_NormalGL.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Foliage003/Foliage003_1K-PNG_Opacity.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Foliage003/Foliage003_1K-PNG_Opacity.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Foliage003/Foliage003_1K-PNG_Roughness.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Foliage003/Foliage003_1K-PNG_Roughness.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/LeafSet017/LeafSet017_1K-PNG_Color.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/LeafSet017/LeafSet017_1K-PNG_Color.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/LeafSet017/LeafSet017_1K-PNG_NormalGL.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/LeafSet017/LeafSet017_1K-PNG_NormalGL.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/LeafSet017/LeafSet017_1K-PNG_Opacity.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/LeafSet017/LeafSet017_1K-PNG_Opacity.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/LeafSet017/LeafSet017_1K-PNG_Roughness.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/LeafSet017/LeafSet017_1K-PNG_Roughness.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Leaking008/Leaking008_1K-PNG_Color.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Leaking008/Leaking008_1K-PNG_Color.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Leaking008/Leaking008_1K-PNG_NormalGL.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Leaking008/Leaking008_1K-PNG_NormalGL.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Leaking008/Leaking008_1K-PNG_Opacity.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Leaking008/Leaking008_1K-PNG_Opacity.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Leaking008/Leaking008_1K-PNG_Roughness.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Leaking008/Leaking008_1K-PNG_Roughness.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Leaking009/Leaking009_1K-PNG_Color.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Leaking009/Leaking009_1K-PNG_Color.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Leaking009/Leaking009_1K-PNG_NormalGL.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Leaking009/Leaking009_1K-PNG_NormalGL.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Leaking009/Leaking009_1K-PNG_Opacity.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Leaking009/Leaking009_1K-PNG_Opacity.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Leaking009/Leaking009_1K-PNG_Roughness.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Leaking009/Leaking009_1K-PNG_Roughness.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Moss002/Moss002_1K-JPG_AmbientOcclusion.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Moss002/Moss002_1K-JPG_AmbientOcclusion.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Moss002/Moss002_1K-JPG_Color.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Moss002/Moss002_1K-JPG_Color.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Moss002/Moss002_1K-JPG_NormalGL.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Moss002/Moss002_1K-JPG_NormalGL.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Moss002/Moss002_1K-JPG_Roughness.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/Moss002/Moss002_1K-JPG_Roughness.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/broken_wall/broken_wall_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/broken_wall/broken_wall_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/broken_wall/broken_wall_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/broken_wall/broken_wall_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/broken_wall/broken_wall_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/broken_wall/broken_wall_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/castle_brick_01/castle_brick_01_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/castle_brick_01/castle_brick_01_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/castle_brick_01/castle_brick_01_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/castle_brick_01/castle_brick_01_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/castle_brick_01/castle_brick_01_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/castle_brick_01/castle_brick_01_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/castle_wall_slates/castle_wall_slates_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/castle_wall_slates/castle_wall_slates_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/castle_wall_slates/castle_wall_slates_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/castle_wall_slates/castle_wall_slates_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/castle_wall_slates/castle_wall_slates_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/castle_wall_slates/castle_wall_slates_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/dirt_floor/dirt_floor_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/dirt_floor/dirt_floor_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/dirt_floor/dirt_floor_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/dirt_floor/dirt_floor_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/dirt_floor/dirt_floor_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/dirt_floor/dirt_floor_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/floor_pattern_01/floor_pattern_01_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/floor_pattern_01/floor_pattern_01_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/floor_pattern_01/floor_pattern_01_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/floor_pattern_01/floor_pattern_01_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/floor_pattern_01/floor_pattern_01_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/floor_pattern_01/floor_pattern_01_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_alchemy_circle_albedo.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_alchemy_circle_albedo.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_blood_drag_albedo.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_blood_drag_albedo.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_blood_drag_normal.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_blood_drag_normal.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_blood_dried_a_albedo.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_blood_dried_a_albedo.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_blood_dried_a_normal.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_blood_dried_a_normal.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_blood_dried_b_albedo.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_blood_dried_b_albedo.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_blood_dried_b_normal.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_blood_dried_b_normal.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_broken_circle_mark_albedo.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_broken_circle_mark_albedo.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_broken_circle_mark_normal.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_broken_circle_mark_normal.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_claws_albedo.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_claws_albedo.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_claws_normal.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_claws_normal.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_dark_oily_albedo.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_dark_oily_albedo.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_dark_oily_normal.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_dark_oily_normal.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_leaking_albedo.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_leaking_albedo.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_sigils_charcoal_albedo.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/decal_sigils_charcoal_albedo.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/drekavac_blood_icon.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/drekavac_blood_icon.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/dust_noise.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/dust_noise.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/ivy_leaves_albedo.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/ivy_leaves_albedo.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/leather_cover.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/leather_cover.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/paper_note_a.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/paper_note_a.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/paper_note_b.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/paper_note_b.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/paper_note_c.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/paper_note_c.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/ruin_breakup_noise.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/ruin_breakup_noise.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_brokencircle_ao.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_brokencircle_ao.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_brokencircle_mask.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_brokencircle_mask.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_brokencircle_normal.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_brokencircle_normal.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_eye_ao.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_eye_ao.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_eye_mask.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_eye_mask.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_eye_normal.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_eye_normal.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_hand_ao.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_hand_ao.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_hand_mask.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_hand_mask.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_hand_normal.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_hand_normal.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_heart_ao.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_heart_ao.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_heart_mask.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_heart_mask.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_heart_normal.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_heart_normal.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_sigils_ao.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_sigils_ao.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_sigils_mask.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_sigils_mask.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_sigils_normal.png
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/generated/sym_sigils_normal.png.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/medieval_wood/medieval_wood_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/medieval_wood/medieval_wood_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/medieval_wood/medieval_wood_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/medieval_wood/medieval_wood_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/medieval_wood/medieval_wood_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/medieval_wood/medieval_wood_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/monastery_stone_floor/monastery_stone_floor_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/monastery_stone_floor/monastery_stone_floor_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/monastery_stone_floor/monastery_stone_floor_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/monastery_stone_floor/monastery_stone_floor_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/monastery_stone_floor/monastery_stone_floor_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/monastery_stone_floor/monastery_stone_floor_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/mossy_rock/mossy_rock_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/mossy_rock/mossy_rock_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/mossy_rock/mossy_rock_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/mossy_rock/mossy_rock_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/mossy_rock/mossy_rock_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/mossy_rock/mossy_rock_nor_gl_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/old_planks_02/old_planks_02_arm_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/old_planks_02/old_planks_02_arm_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/old_planks_02/old_planks_02_diff_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/old_planks_02/old_planks_02_diff_1k.jpg.import
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/old_planks_02/old_planks_02_nor_gl_1k.jpg
Added  Models/DrekavacCamp/drekavacoldbigruin/textures/old_planks_02/old_planks_02_nor_gl_1k.jpg.import
Modified  Models/Player/player_appearance.gd
Modified  SFX/world_audio.gd
Modified  UI/game_settings.gd
Modified  character_body_3d.gd</pre>
</details>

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
