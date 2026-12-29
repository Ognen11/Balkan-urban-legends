# Karakundzula level

A snowed-in Christmas village on a hill at night, with the [[Karakundzula]] loose in it. You start in the forest and follow the road up to the church.

- **Way in:** the trail sign in the [[Drekavac level]].
- **Way out:** once the [[Karakundzula]] has burned at the Christmas table, the chapter ends when everyone still alive is at the church, in front of it (`ChurchExit`, 7 m) or inside. It leads to the [[Dancing Lady level]] (`KarakundzulaVillage/night.gd`).
- **The Karakundzula** starts by the road below the first houses and wanders 28 m from there. After it is thrown off, it settles where it fled to.
- **Goals:** the Christmas table says what to do (`christmas_table.gd`), then "Go to the church". There are no checkpoints yet.
- **Edge:** invisible walls 250 m from the middle keep players in the valley.

## The village

It is `KarakundzulaVillage/village.tscn`, placed in `Karakundzula.tscn`. The six houses with lit windows can be entered (`Houses/`), and so can the stone church at the top; the others stay shut. A lantern by the road marks the way to each open house, and two stand before the church. The Karakundzula never comes inside on its own.

- The road climbs from the forest in the south, past the houses, to the church at the top.
- **Every house looks different.** `village_layout.py` says which look stands where, `build_village_models.py` makes the looks, and `SHELLS` in `build_houses.gd` picks the six that open. The rooms keep the same shape whatever the outside looks like.
- **Safe places:** markers in the group `karakundzula_refuge`, with `kind` (`church` or `hearth`) and `radius`. The six houses with lit windows are the hearths.
- **Footprints:** `footprints.gd` keeps every print of every player for the whole night, friends in [[Co-op]] included. The [[Karakundzula]] follows them; the top of the file shows how to read them. House floors take no prints.
- **Chimneys** stand right over the hearth and higher than the roof. The six houses with a fire smoke. The smoke is one simulated plume, played frame by frame like the fire: `Source/bake_smoke.py`.
- **Forest floor:** snowed rocks, stumps, branches, dry grass and young firs, laid out by `build_village.gd`. Mist in the low ground and light in the air round the lamps come from `night_environment.tres`; Low has no light in the air.
- **Nothing floats:** `build_village.gd` lowers every rock, stump, branch and tree until no side hangs over the slope. Ask Terrain3D for the ground with `get_surface_height()`; `get_height()` is only right on whole metres and is up to 2 m off on a steep bank.
- **Rebuilding:** the scripts in `KarakundzulaVillage/Source` make everything, in this order: `village_layout.py`, the models, `build_houses.gd`, `build_graveyard.gd`, `build_village.gd`, `bake_paths.gd`. `build_houses.gd` makes the rooms, the things in them and the table. `build_village.gd` overwrites `village.tscn`, so change the scripts, not the scene. Then run `bake_paths.gd`, which makes the map the Karakundzula walks by.
- **Fire** in the hearths and on the burning monster is one simulated fire, played frame by frame: `Source/bake_fire.py`, then `pack_fire.py`. A real 3D fire costs 1 to 2 ms more up close and looked no better.
- **Snow against the houses** is laid on the slope by `build_village.gd`, so run it after `build_houses.gd`. `tests/karakundzula_snow.gd` finds any snow that floats.
- **Fences** run from post to post and stay open where a way leads to a door. `tests/karakundzula_village.gd` checks that, and that nothing floats.
- **Night:** kept dark on purpose, so the lit windows and lanterns lead the way. The moon is set in `Karakundzula.tscn`, the rest in `night_environment.tres` and `night_sky.gdshader`.
- The whole ground is solid, not only the part near the player, or the Karakundzula falls through it.
- **Speed** (2026-12-27, RTX 3050 laptop, 1080p, Medium with 4x MSAA, no vsync, nothing else on the card): 185 FPS at the start, 234 by the first houses, 213 with the monster 4 m away, 199 while it rides you. In the house with the table: 199 empty, 140 with the monster on its chair, 119 while it burns (the slowest 1% stay above 109). Running up the whole road averages about 210, with a worst single frame of 26 ms. The new look of 2026-12-28 (glow, light in the mist, forest floor, graveyard, smoke) adds about 1 ms a frame on the graphics card: 5.6 to 6.2 ms in all from four places outdoors.

## The graveyard

In the forest west of the road, by the bend below the first houses. A lantern marks the gap in its wall.

- Four graves for each of the twelve houses (barns do not count): 48. A quarter, 12, are dug out, 1.6 m deep. Four of the open ones have no cross yet.
- `village_layout.py` places the graves and takes the ground away under the open ones. `build_graves.py` models the stones, walls and holes the way the props of the [[Baba Roga level]] were made; `build_graveyard.gd` puts them into `graveyard.tscn`.
- Each open grave is a marker in the group `open_grave`, with `size` and `depth`, and its earth is a separate `Heap`. The marker's +Z is the foot end; about 2.5 m there stays free of stones.
- Closed graves are low backs in the ground itself. Snow heaps laid on top looked like blobs.

## The Christmas table

House 5 has a table with four chairs, a candle at each place and a family photo above it. The photo shows whose place is whose, but the fourth face is scratched out. `christmas_table.gd` runs it and shares it in [[Co-op]].

1. Find the father's pipe (house 4), the mother's red scarf (house 6) and the child's wooden horse (house 3). Each lies by the candle in the bedroom.
2. Put each at its owner's place. Right lights the candle. Wrong blows it out and calls the [[Karakundzula]] there.
3. With three lit, the fourth chair slides out, the photo shows the fourth face with a bell, and the Karakundzula sits. The candles last 65, 90 and 115 seconds. Any of them can be lit again for 70 seconds. When all are out it gets up, but the things stay.
4. Bring the bell from inside the church, on a stool before the altar screen, to the fourth place. The door shuts and the Karakundzula burns itself.
5. The candles go out, a rooster crows and the family smiles in the photo. The bell rings once behind you as you leave.

Related: [[What is left]]
