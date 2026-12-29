# Baba Roga level

A forest at night, with her house, a campsite and a western mountain. The monster is [[Baba Roga]].

A new game opens here with the book of legends from [[Cutscenes]]. Its last drawing is the player's first view, so if the starting place or the trees around it change, the end of the film has to be made again.

## Goals, in order
1. **Open the chest** on the summit for the flashlight.
2. **Find four offerings:**
   - lighter: the campsite crate
   - jar of salt: the basement
   - birthday card: the cake upstairs
   - photo of Baba Roga: take it while she stirs her pot
3. **Place the offerings** in the recesses at the ritual hollow on the western mountain.
4. **Enter the ritual hollow.** This plays the last look scene from [[Cutscenes]] and opens the [[Drekavac level]].

The house is locked. Hold E at the well to raise the key.

The campsite has a crate to hide in. The trail from the summit to the house has none, by Ogi's decision.

## Where it lives
- Goals and checkpoints: `Models/BabaRoga/baba_roga_quest.gd`
- Yard and fog: `Models/BabaRoga/baba_roga_exterior.gd`
- Inside the house: `Models/BabaRoga/house_dread.gd`
- House shell: the models in `Exterior` and `YardDressing/Masonry` are all built in the house's own space, so they sit at zero. `Exterior/SolidParts` is what the player bumps into. No cross on the porch, by Ogi's decision
- House surfaces: the five `materials/house_*.tres` files, drawn by `house_boards.gdshader` (floors, ceilings, upstairs walls) and `house_wall.gdshader` (plaster, cellar stone and earth). They weather by world position, so `house_centre` in both shaders has to follow if the house moves
- Light outdoors: `materials/baba_roga_night_environment.tres` and `ColdMoonLight`. The level turns the moon down to `INDOOR_MOONLIGHT` while the player is in the house, or it lights the rooms through the walls
- Light indoors: `indoor_environment` in `baba_roga_level.gd` has its own ACES exposure and glow. The last look scene uses a copy without the glow
- Stairs: `StairsAndRailings` is what you see. Feet follow the ramps in `StairCollision`, and `RailingCollision` stops you at the railings
- Round windows: the oak frame is part of `Models/House/window_glass.tscn`. Its bars are staggered so that they don't look like a cross
- Bedroom wall: two family photos, a child's drawing and a broken painting of the house. Nothing religious hangs in the house, by Ogi's decision
- Performance: planted trees and grass are on their own render layer, which indoor lamps leave out of their shadows. A new indoor lamp with shadows should do the same (`WOODS_LAYER` in `cauldron.gd`)
- Performance: the camera draws only 70 m while the fog is on, because the fog hides the rest (`FOG_END` in `baba_roga_level.gd`). The moon shines through the fog, so the whole view is drawn while the moon can be on screen. Anything new that should be seen through the fog from further away needs the same
- Performance: `Models/BabaRoga/light_ground.gd` makes the ground shader cheaper with the same picture. After a Terrain3D update, look for its warning in the output
- Trees: painted with the first "tree" in Terrain3D. `terrain_tree_collision.gd` shares them out between three firs when the level loads
- Hanging body: `Models/BabaRoga/HangedBody/hanged_body.tscn`, on the inside of the first bend below the summit. It hangs still and swings when a gust comes (`calm_seconds` and `gust_strength` in `hanged_body.gd`). The hill hides it from the start, so the book film does not show it. The branch is fitted to one painted fir, so repainting the trees there leaves it in the air
- Lantern posts: `Models/BabaRoga/Props/LanternPost.res`, made by `BlenderSource/scripts/build_lantern_post.py` and then `tests/bake_lantern_post.gd`. The level groups every node named "Lamp…" when it loads
- Ritual hollow: `Items/mountain_eye_socket.gd`, `Items/ritual_recess.gd`. The solid pieces in `mountain_eye_socket.tscn` have to stay unrotated, because the level stretches the hollow unevenly

Related: [[Items]], [[Hiding]]
