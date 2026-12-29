# Balkan Urban Legends

A Godot 4.7 horror game. Open `baba_roga.tscn`, `Drekavac.tscn`, `Karakundzula.tscn`, or `SerbianDancingLady.tscn` and press **F6** to play that chapter. All of them use `player.tscn`. Hold **Ctrl** to crouch. **F1** gives a thumbs-up and **F2** gives the middle-finger gesture.

## Playing co-op

Open the Windows build from `build/windows/Balkan Urban Legends.exe`. Keep its `.pck` and Terrain3D `.dll` in the same folder. In the editor, press **F5** for the same menu.

Choose **Play Solo** to start a new local campaign or load a save. The game saves at each chapter entrance. **Save Checkpoint & Exit** in the pause menu returns to the main menu after saving that checkpoint.

Choose **Create Game** and share the six-digit code. Other players choose **Join Game** and enter it. The party holds up to four players. Before choosing **Start Game**, the leader can select **New Game** or one of the local saves listed by chapter. Starting a party from a solo or earlier checkpoint creates a separate co-op save on the leader's PC. Selecting an existing co-op save continues that co-op campaign.

Hold **V** to talk. Voices fade with distance, and speaking can draw a nearby monster. The pause menu has per-player mute controls and Settings has a separate Player Voice slider.

The campaign runs **Baba Roga → Drekavac → Karakundzula → Serbian Dancing Lady**. Entering the ritual hollow with every offering placed plays a short cutscene of Baba Roga at her pot, then opens Drekavac. In solo, **Enter** skips it. Its movement and cameras come from `tools/blender/last_look_cutscene.py`. The forest trail sign in Drekavac leads to Karakundzula. In its snowed-in village, a temporary sign beside the church leads on to the city.

### Playing over Steam (test)

Room codes work over Steam with no server of our own, using app ID 480, Valve's public test game. Steam must be running and signed in on every PC, each with its own account. While you play co-op, Steam shows you as playing Spacewar.

Build the ZIP with the Godot editor closed, then send `build/steam-playtest/Steam-Playtest.zip` to your friends. Everyone needs the same build.

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Package-SteamPlaytest.ps1
```

Extract the ZIP, start the game, and use **Create Game** and **Join Game** as usual. The leader's game runs the room, so the session ends when the leader quits. Solo play never starts Steam. If Steam is not running, the lobby says so and the room is only open to copies on the same PC. A `party_relay.cfg` beside the game switches Steam off and uses that relay instead.

Before release, replace `APP_ID` in `Multiplayer/steam_rooms.gd` with our own. Raise the number in `GAME` there whenever two versions can no longer play together.

### Testing room codes

Without Steam, run two copies on the same PC. The first copy that chooses Create Game opens a loopback relay on UDP port 24842.

For friends on different networks without Steam, install Tailscale on each PC and share the host PC with your friends. Once they accept, run this from the project folder in PowerShell 7.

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

Open the summit chest for the flashlight. Hold **E** at the well to raise the key, then use it to unlock the house. Collect the salt in the basement, the lighter from the campsite crate, and the birthday card from the cake in the upstairs bedroom. Photograph Baba Roga while she stirs her pot. The objectives are on the phone (**T**). After all four are complete, go to the glowing hollow on the western mountain. Aim at each labeled recess and press **E** to place the lighter, salt, birthday card, and photo. Then press **E** at the center to go on to Drekavac.

Baba Roga patrols the rock trail, searches around the campsite, and visits the ritual site. She senses when you enter the house and can open the house door while it is locked to you. Every minute she heads for the basement to stir the pot, where she focuses on cooking. Photograph her and the pot while she's stirring to unlock the use of Blinding Despair. You can shoot from anywhere with a clear view or hide in the basement crate, hold **RMB** to peek, and press **C** to use the camcorder. When she grabs you, alternate **A** and **D** or the left and right arrows to break free. Each capture makes the struggle harder, including after a checkpoint retry. The flashlight's high beam can also help you survive.

Two trash cans sit in front of the house, one at the campsite, and one along the trail. Each has one seat. The house wardrobe has two seats. Hold the right mouse button to peek while hiding. Baba Roga can spot you peeking at close range.

Sanity below 50 makes the picture dim, swaying and double, as if blackout drunk, until rakija or cigarettes bring it back. Below 20 it also adds blur and head bob. At zero sanity, you begin losing health. Drag items between slots to reorganize the monochrome inventory and hotbar. Spatial audio includes screams during capture and whispers as you approach the ritual. The settings menu has independent volume controls for Master, SFX, Ambience, Music, and Voice/Monster.

### Editing the house and grounds

- In `baba_roga.tscn`, expand **BabaRogasHouse → YardDressing** for exterior props, vegetation, lighting, and decals. The roof, porch, timbers, stone footing, chimney and window boards are Blender models (`HouseRoof`, `PorchRoof`, `HouseTimber`, `HouseStone` and `HouseFront` in `Models/BabaRoga/Props/`); **Exterior/SolidParts** holds what the player bumps into. The stairs and railings are `HouseStairs`, the window frames `RoundWindow` and the stone of the ritual hollow `RitualHollow`, in the same folder. Open **WallDetails** inside that branch for chipped plaster, exposed masonry, stone door and window trim, and damp stains.
- Open **BabaRogasHouse → HouseDread** for interior props, including the refuge screen, rocking chair, table settings, and family photos. The scenery is saved as editable nodes. At runtime, compatible static props and vegetation are batched and Terrain3D trunk collision is streamed around the player.
- Select **Terrain3D** to edit the painted forest. The tree asset uses three distance-based levels of detail. Trunk collision uses the painted instances.
- The player holds one thing at a time: the flashlight, the camcorder, the phone or an equipped hotbar item. Raising one puts the others away (`free_hands_for()` in `character_body_3d.gd`).
- Select **WorldEnvironment** and open its **Environment** resource to edit fog and background lighting. The outdoor depth-of-field settings are in `Models/BabaRoga/baba_roga_exterior.gd` and take effect with **Graphics → Volumetric fog** enabled.
- Shared materials live in `materials/`. The plaster, wood, roof, and stone use normal maps for surface detail. See [CREDITS.md](CREDITS.md) for the Poly Haven assets.

## Drekavac level

A night in the forest in five places: the ruined village, the river with two log crossings, the abandoned palace, the mountain, and the forgotten sanctuary near its top.

### Walkthrough

1. A scream from the village opens the level. Investigate the camp, then find the map and the **Old Cross** in the church.
2. Follow the road to the abandoned palace. Solve the guardian puzzle, open the vault, and take the **Blood of a Dead Drekavac** and the note *The Last Cry* beside it. Reading the note marks the sanctuary on the map. See [Drekavac palace ruins](#drekavac-palace-ruins--2026-12-12).
3. Go back over the river and climb the mountain trail. The Drekavac follows at a distance.
4. At the altar, hold **E** to set the cross, then again to pour the blood. The Last Cry brings the Drekavac to you.
5. Once he is there, wake the three guardians in the order Eye, Hand, Heart. A wrong order resets them. Lure him into the circle to bind and kill him. Dawn breaks and the titles roll.

The forest trail sign leads on to Karakundzula at any time. The ritual is not required.

### The Drekavac

- He follows your scent and stalks you from 15 to 25 m, behind trunks and rocks. Stare at him and he slips away.
- He sees 8 m ahead. From any side he hears running up to 12 m, walking up to 7.5 m and sneaking up to 3 m, and smells someone standing still up to 3.5 m. He stops and turns his head before he attacks.
- After about 30 seconds of hunting he loses interest and leaves you alone for a while.
- Aim the raised cross at him to hold him back. After 6 seconds he becomes enraged and charges.
- A whistle, a voice or a phone call brings him to the spot.
- He has 13 animation clips, a new voice, and a scream that shakes and blurs the picture. **Settings → Accessibility** can switch off both effects. Open `DrekavacModel.tscn` and press **F6** to try every move.

### Wheelbarrows

Two wheelbarrows stand on the village green. One player pushes and one can ride, with hotbar items still usable. **E** takes or lets go, **W** pushes, **A/D** or looking around steers, **Ctrl** slows down, and **S** pulls back. The settings are on the root of `Models/DrekavacCamp/wheelbarrow/wheelbarrow.tscn`.

### Where it lives

| Part | Folder or node |
| --- | --- |
| Village | `Models/DrekavacCamp/villageoverhaul/`, node `Campside/VillageOverhaul` |
| Palace | `Models/DrekavacCamp/drekavacoldbigruin/`, node `PalaceRuins` |
| Mountain, sanctuary and ritual | `Models/DrekavacCamp/drekavacmountainritual/`, node `DrekavacMountainRitual` |
| Level border and log crossings | `Models/DrekavacCamp/worldbounds/`, `Models/Vegetation/DeadTreeTrunk/HewnLogBridge/` |
| Terrain, grass, plants and night sky | `DrekavacTerrainData/` |
| Monster | `Models/Drekavac/`, sounds in `SFX/DrekavacSFX/` |

- After changing the terrain height on the mountain, run `scripts/tools/build_cliff_skin.gd` in the mountain folder.
- Do not run `build_mountain_scene.gd` again. It would undo the later work that set rocks, trees and statues firmly on the ground.
- To test the whole ritual, run `Models/DrekavacCamp/drekavacmountainritual/ritual/tools/test_final_quest.tscn` in a window.

**Lighting:** keep `rendering/lights_and_shadows/use_physical_light_units` off, as for the other chapters. The level was first lit with it on, and its lights were converted on 2026-12-29 to look the same without it.

## Graphics and performance

- **Settings → Upscaling** offers FSR 1.0, FSR 2.2, NVIDIA DLSS, Frame Generation and Reflex. DLSS and Frame Generation stay grey until the add-on in [UI/NVIDIA_DLSS.md](UI/NVIDIA_DLSS.md) is installed. They have not been tried on an RTX card yet.
- Looking around is drawn on the same frame as the mouse moves. Motion blur is now an option under **Graphics** and is off by default.
- `optimization/` holds the culling, detail levels, picture upgrade and measuring tools. Start with [optimization/README.md](optimization/README.md). `optimization/benchmark/run_benchmark.bat` measures FPS at fixed spots.

## Flip phone

Objectives live on the phone instead of in a corner of the screen. **Tasks** shows the current task and everything finished. In co-op, what one player finds or solves moves the tasks on for everyone.

**Calls** connects two players at any distance, with the voice at full volume. A call needs at least 50 sanity and costs the caller 30, and the chapter's monster sets off for the spot the caller dialed from. Hold push to talk to speak. Folding the phone hangs up.

Calls and shared tasks pass through the party relay, so a hosted relay must run the same version as the players. The model is built by `Models/Phone/BlenderSource/build_flip_phone.py`, and the sounds by `make_sounds.py` beside it.

## Working on different levels

Clone the repository once and use that same folder for future updates. Before starting work, save your scenes and run `git pull --ff-only origin main` on your local `main`. Git applies the differences since your last update, including added or deleted assets. Godot imports changed assets when it opens the project.

Commit each level edit together with its dependencies. Include new textures, models, scripts, Godot UID and import settings files, and any changed terrain region files. Baba Roga uses `BabaRogaTerrainData/` and Drekavac uses `DrekavacTerrainData/`. The generated `.godot/` cache stays local.

Each chapter records its entry inventory and completed objectives locally. Retry still restarts at the chapter entrance. A fresh launch restores the entry checkpoint for the chapter opened, and an interrupted write falls back to the previous valid checkpoint.

For example, a Baba Roga update can change `baba_roga.tscn` and a texture it references. Pulling that commit brings in both files. If both players edit separate levels, their scene files can be merged independently. Coordinate edits to shared files such as `player.tscn`. If Git reports overlapping edits or diverging branches, save local work on a branch and merge the changes before pushing.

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
| Left mouse button | Drink the rakija in your hand, open the paper you hold, or hold to preview and release to throw the potion |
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
- Removed the 146 firs that stood inside the palace footprint or on its path, and kept grass and rock scatter out of the walls and floors.
- The world map shows the palace, its clearing, and the path, with an "Abandoned palace" label.
- The metal cross is now held in the Caretaker's own textured hand, the same as the flashlight: the left hand while the flashlight is raised, the right hand otherwise.
- **Settings → Controls** can now rebind Crouch, World Map, Whistle, and Hold Breath. **Graphics → Small detail distance** sets how far props, plants, rubble, and stains stay visible. **Accessibility → Camera shake** turns off the puzzle and horror-event tremors.
- Added `Models/DrekavacCamp/drekavacoldbigruin/scripts/tools/test_palace.gd` (puzzle, vault, pickup, persistence, and collision checks) and `test_hands.gd` (held items, map, and settings captures). Run them in a windowed Godot with `--script`.

### Drekavac level scene update — 2026-12-12

- `Drekavac.tscn` was replaced with the latest version of the Drekavac level from the game's author. It includes the palace ruins and all of the author's other Drekavac level edits (sky and lighting values, camp and ruin placement, and scene settings).
- This replaces the earlier `Drekavac.tscn` in the repo. That version left out the `CityTrailExit` node (`Items/city_trail_exit.tscn`), the way on to Karakundzula. It is back in the level.
- The Baba Roga and Serbian Dancing Lady levels were not changed.

### Drekavac level files synced — 2026-12-12

- Updated the files from the game author's latest local project that had changed: the forest data (`fir_forest.scn`, with the trees around the palace removed), the Drekavac terrain data (`terrain3d_00-01.res`, `terrain3d_00_00.res`, `terrain_assets.tres`), `SFX/world_audio.gd` (village and palace room sound), `player.tscn`, `Items/metal_cross.tscn`, the candle scenes, and the church and house ruin scenes with their materials and import settings.
- Files that were not edited were left as they were. The Baba Roga and Serbian Dancing Lady levels were not changed.
