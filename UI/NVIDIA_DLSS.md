# NVIDIA DLSS, Frame Generation and Reflex

The options are in Settings > Upscaling. Godot has none of them built in, so they need the free add-on
"Latency & Upscaling" (MIT licence, one author) plus NVIDIA's own DLSS files. Until both are there the
options stay grey and the page says what is missing. FSR works without any of this.

## Installing it once, on the development computer

1. Close Godot. Copy the project folder first, as a backup.
2. Download the add-on zip under "Assets" from
   https://github.com/M-Rocchinotti/godot-latency-upscaling/releases/tag/v1.0.0
   (not "Source code": that one has no DLLs in it).
3. Unzip it so that this folder exists: `horor-game-project/addons/latency_upscaling/`.
4. Open the project. Project > Project Settings > Plugins: switch on "Latency & Upscaling".
5. A window shows NVIDIA's licence. Read it, accept it if you agree, and press Download (about 280 MB).
   The same window is under Project > Tools > "Latency & Upscaling: Get the NVIDIA DLSS Runtime...".
6. Restart Godot and start the game.
7. Settings > Upscaling: NVIDIA DLSS, quality "Quality", Apply and save. Close the game and start it again:
   DLSS needs Vulkan, and the graphics API can only change at the start.
8. Then choose Frame Generation, apply, and restart the game once more.

Frame Generation also needs Windows "Hardware-accelerated GPU scheduling" (Settings > System > Display >
Graphics) and an RTX 40 or 50 card. 3x and 4x need an RTX 50 card.

## How it works

- `UI/nvidia_features.gd` talks to the add-on. `UI/game_settings.gd` has the menu.
- The choice of Vulkan and the permission for Frame Generation are written to `override.cfg` next to
  project.godot (in an exported game: next to the .exe). Choosing Direct3D 12 removes them again.
  If the game ever fails to start after the change, delete `override.cfg`.
- While DLSS cannot run (no RTX card, before the restart), FSR 2.2 draws at the same quality level.
- With DLSS or FSR 2.2, MSAA, FXAA, TAA and dynamic resolution are off. With Frame Generation, vertical
  sync is off too.
- The FPS counter then shows two numbers: frames on screen, and frames the game really draws.

## Limits

- Frame Generation makes motion look smoother. It does not make the controls faster, and it works badly
  below about 50 drawn FPS.
- The HUD is part of the picture the extra frames are made from, so it can smear a little on fast turns.
- Before giving the game to other people with DLSS in it, read NVIDIA's RTX SDKs licence: it has rules
  about the player's terms, NVIDIA's logo and telling NVIDIA before a commercial release.
