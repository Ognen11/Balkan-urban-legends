# Tests

`scripts/Run-Tests.ps1` runs all of them and fails if one fails. `-Only party` runs only those with "party" in the name. A small window opens for the hiding test, which needs the mouse.

To run one by hand:

```
godot --headless --script res://tests/campaign_saves.gd
```

| Script | Checks | After `--` |
| --- | --- | --- |
| `gameplay_smoke.gd` | General smoke test (add `--fixed-fps 60`) | |
| `movement_feel.gd` | How the player starts, stops, steps and lands (add `--fixed-fps 60`; needs a window: `--windowed`, not `--headless`) | |
| `interaction_feel.gd` | Doors eased, opened and thrown open, a locked door, a pickup, climbing into [[Hiding]] and out, pushes on the view (add `--fixed-fps 60`; needs a window: `--windowed`, not `--headless`) | |
| `body_weight.gd` | How the monsters speed up, slow down and turn (add `--fixed-fps 60`) | |
| `interaction_movie.gd` | Checks nothing: plays the hands at work, to film them (see the top of the script) | parts to play, optional |
| `campaign_saves.gd` | [[Saves and checkpoints]] | |
| `phase_regressions.gd` | Checkpoints and lines of sight | |
| `level_fairness.gd` | Checkpoints, safe places, notes | `lady` or `baba` |
| `lady_stages.gd` | How broken gramophones change the [[Dancing Lady]] (add `--fixed-fps 60`) | picture folder, optional (then needs a window) |
| `enemy_walks.gd` | Walk clips and sliding feet, except while turning hard (add `--fixed-fps 60`) | `lady` or `baba` |
| `forest_trees.gd` | The three kinds of fir and their trunk collision | |
| `hanged_body.gd` | The hanging body swings from time to time and settles again | |
| `book_of_legends.gd` | The book that opens the game (needs a window: `--windowed`, not `--headless`) | picture folder, optional |
| `building_fronts.gd` | The [[Dancing Lady level]]'s building fronts, clear of doors and notices, and of the hospital roof throw and its cameras (needs a window: `--windowed`, not `--headless`) | |
| `karakundzula_table.gd` | The houses of the [[Karakundzula level]]: walking into all six and the church, and the whole Christmas table puzzle | |
| `karakundzula_snow.gd` | No snow in the [[Karakundzula level]] floats: every open edge lies on the ground, a roof or a wall (needs a window: `--windowed`, not `--headless`) | |
| `karakundzula_floating.gd` | Nothing in the [[Karakundzula level]] floats: every separate part of every model, every rock, stump, branch, grass tuft and tree touches the ground or something that does (needs a window: `--windowed`, not `--headless`) | |
| `karakundzula_graveyard.gd` | The graveyard of the [[Karakundzula level]]: 48 graves, 12 open, deep enough to fall into and reachable by the [[Karakundzula]]; smoke over every house with a fire; mist from Medium up | |
| `karakundzula_village.gd` | The village of the [[Karakundzula level]]: a clear road up the hill, a free way to every open door, nothing floating, footprints (a friend's too), safe places (needs a window: `--windowed`, not `--headless`) | |
| `town_sidewalks.gd` | The [[Dancing Lady level]]'s new paving and kerbs, with no plain concrete left and nothing above the collision | |
| `plot_ground.gd` | The ground around the [[Dancing Lady level]]'s buildings: one per plot, not indoors, only the paving solid, and walkable from the sidewalk to the walls | |
| `gramophone_clues.gd` | The lit window, door light and marked mailbox of every gramophone flat in the [[Dancing Lady level]], and that they go dark | |
| `gramophone_rooms.gd` | The twelve gramophone rooms of the [[Dancing Lady level]]: old furniture gone, and a player can walk from the front door to the stairs and from the landing to the gramophone | |
| `patient_list.gd` | The four pieces of the [[Dancing Lady level]]'s patient list, the ladder to the roof and her trust fall (add `--fixed-fps 60`) | |
| `party_patient_list.gd` | The same pieces in [[Co-op]], and that she leaves a friend alone during the fall (add `--fixed-fps 60`) | |
| `street_lamps.gd` | The [[Dancing Lady level]]'s street lamps: dead and failing ones, glow only while lit, lit fog from Medium up (add `--fixed-fps 60`) | |
| `lady_phone_video.gd` | The video message that opens the [[Dancing Lady level]] (needs a window: `--windowed`, not `--headless`) | picture folder, optional |
| `lady_phone_clips.gd` | The three later videos on the [[Flip phone]] (needs a window: `--windowed`, not `--headless`) | picture folder, optional |
| `hands_one_item.gd` | One item in the hands | |
| `held_quest_items.gd` | Every quest item in the hand | |
| `item_glow.gd` | The faint glow on [[Items]] the player looks at. Without a level it needs a window: `--windowed`, not `--headless`. | `baba`, `drekavac`, `karakundzula` or `lady`, then a picture folder, optional (then also a window) |
| `supplies.gd` | Rakija and cigarettes: how many for 1 to 4 players, that each rests on something and can be reached, and what they do. With `baba_roga` also the potion, up to her eye | `baba_roga`, `drekavac`, `dancing_lady` or `karakundzula`, optional |
| `house_props.gd` | Small props in Baba Roga's house: door, pictures, chair, battery | |
| `house_inside.gd` | Stairs, railings and round windows of her house, and the ritual hollow | |
| `house_outside.gd` | Outside of her house: models, what is solid, well rope, weeds | |
| `hiding_items.gd` | [[Hiding]] (needs a window: `--windowed`, not `--headless`) | picture folder, optional |
| `baba_roga_pot_death.tscn` | Pot death, alone (a scene, not a script) | |
| `baba_roga_bedroom_stairs.gd` | Baba Roga on the stairs and in the bedroom | |
| `karakundzula_level.gd` | The [[Karakundzula level]]: walking map, following footprints, the hunt and ride in the village, safe houses, climbing out of a grave, the way out (add `--fixed-fps 60`; needs a window: `--windowed`, not `--headless`) | picture folder, optional |
| `karakundzula_ending.gd` | The end of the [[Karakundzula]]: sitting, getting up, burning, and the church ending the chapter (add `--fixed-fps 60`) | |
| `karakundzula_ride.gd` | The [[Karakundzula]] catching, riding and leaving a player (add `--fixed-fps 60`; needs a window: `--windowed`, not `--headless`) | |
| `party_steam.gd` | A room with players from two connections; with `live`, a real room on Steam (needs a window and Steam signed in) | `live`, optional |
| `party_smoke.gd` | [[Co-op]] rooms, voice and calls | |
| `party_tasks.gd` | Shared goals | |
| `party_last_dance.gd` | Co-op ending | |
| `party_hiding.gd` | How many players fit in each [[Hiding]] spot | `baba` or `lady` |
| `karakundzula_burial.gd` | The [[Karakundzula]] dragging its carrier to an open grave, with and without sanity, and burying them (add `--fixed-fps 60`; needs a window: `--windowed`, not `--headless`) | picture folder, optional |
| `party_monsters.gd` | Monsters against a guest, a guest's cross, whistle and bag, and the relay's limits | `relay`, `drekavac`, `lady` or `karakundzula` |
| `party_two_games.gd`, `party_pot_death.gd`, `party_karakundzula.gd`, `party_buried.gd` | Two real games talking | `host` or `guest`, folder, port |
| `phone_call_monsters.gd` | Monsters going to a caller | `baba`, `lady` or `drekavac` |
| `ending_controller_subtitles.gd` | Ending, controller, subtitles | |

The files ending in `_shots.gd` take pictures. The `bake_` files build level data and are not tests.

Related: [[What is left]]
