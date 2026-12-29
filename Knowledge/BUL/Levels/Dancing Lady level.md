# Dancing Lady level

A Serbian town at night with flats, a restaurant, a motel, a liquor store and a hospital. The monster is the [[Dancing Lady]].

## Goals, in order
1. **Find the headlamp** in the restaurant.
2. **Find a sledgehammer**, also in the restaurant.
3. **Break the gramophones:** 6 alone, plus 2 for each extra player (8, 10, 12). They change her as they break, see [[Dancing Lady]]. The last one plays no music. Three of them bring a new video to the [[Flip phone]].
4. **Find the four pieces of the hospital's patient list**, in any order. The phone hints at the lowest one still missing.
5. **The Last Dance:** photograph her dancing, from a window.
6. **Take the photo to the computer** in motel room 01. This starts the ending.

## The hospital
Its patient list is torn in four:
1. On the mirror of the ground floor bathroom.
2. On the body in the medical room on the fourth floor, where "WE TRIED TO SAVE HER" is written in blood.
3. On the roof. A ladder on the tenth floor leads up to a red hatch door, which swings open for the first player who climbs and stays open.
4. On a wheelchair at the dark end of the seventh floor hall.

Coming near the piece on the roof starts her **trust fall** (`roof_scare.gd`), which cannot be avoided. She dances on the front edge with her feet together and her arms straight out, then falls backwards. The player walks to the edge to look, she comes up screaming, and leaves them with exactly 20 sanity. It never catches or hurts anyone, and it plays once.
- In co-op everyone sees their own when they come near. The leader's game keeps the real Lady off a friend while it plays.
- Alone, the real Lady is away while it plays and for 15 seconds after.
- Everything is in `Models/Buildings/Hospital/PatientPieces/` and is part of `hospital.tscn`, so it moves with the building. `BlenderSource/` there rebuilds the models.
- Invisible walls close the edges of the roof. The front one opens for the trust fall and for her roof throw.

## Safe places
- She never enters the restaurant or the motel. Resting there slowly raises sanity, up to 65.
- Once the last dance can be photographed, their lamps go out and no building is safe.

## Notes in town
Handwritten notes tell her story and hint at how she behaves (`town_notes.gd`). Ogi plans to rework this story later.

## Night lighting
Sky, fog and shade light live in `materials/serbian_city_night_environment.tres`. The sky has clouds, stars and the moon, and uses the same shader as the [[Karakundzula level]]. The moon's disc follows `ColdMoonLight`.
- The sky must stay at least as bright as the fog, or trees and buildings look like pale cardboard against it. A flat background colour turns bright blue instead.
- Keep `fog_sun_scatter` at 0. It makes the fog glow toward the moon, but not the sky, so trees and buildings on the east road shine.
- Away from the lamps the light comes from the moon (0.9), the shade light (0.32) and the fog (`fog_light_energy` 0.22). At 0.4 the fog washes the town out.
- Sky fog is 0.35, so that the clouds show.
- Brightness, contrast and saturation set in the editor do nothing in the game: brightness comes from the player's settings, the other two from `city_level.gd`. Use the fog or the exposure instead.
- The street lamps glow and light up the fog around them, from the Medium preset up. How strong is `LAMP_FOG` and `LENS_GLOW` in `town_atmosphere.gd`.
- Every ninth street lamp is dead and about one in six flickers (`town_atmosphere.gd`, `light_flicker.gd`).
- Keep the glow threshold in `city_level.gd` at 1.2 or higher, or the Lady's white dress glows in the flashlight.

## Roads
One flat mesh in `Landmarks/RoadMarkings.tscn` carries the asphalt, lane lines, crossings, kerb dirt and puddles for the whole town.
- Its look is set in `CityAssets/Streets/town_street.tres`: `brightness` for how dark the asphalt is. How worn the paint is sits in the shader next to it.
- It lies 1 cm above the flat ground and has no collision. If the ground stops being flat, it has to follow.
- `town_landmarks.gd` builds it. Bake it with a window open: a headless bake saves the manholes and drains without their positions.

## Sidewalks
`town_sidewalks.gd` replaces the plain sidewalks and kerbs with photo-scanned paving and worn kerb stones when the level loads. Only the look changes: the collision stays the same, and nothing may stand higher than its top at 0.30 m.
- Each block has its own: red or grey behaton, small squares, big slabs or asphalt. `PAVING` in `CityAssets/Streets/town_walk.gdshader` sets which, by position in the town.
- The seven scans are packed into `paving_color_height.png` and `paving_normal_rough_shade.png`, two across and four down.
- Patterns drawn in code were tried first and looked like toys. Use scans for surfaces seen up close.
- It finds the pieces by the names of their old materials, so a new sidewalk piece needs one of those names.

## Ground around the buildings
`plot_ground.gd` lays a thin sheet over each of the ten building plots when the level loads: its own mix of grass, pebbles, earth and its own path to a door further off, with loose stones, tufts, cabbage beds, painted tyres and edging stones on top.
- Each plot is a line in `PLOTS`, by its block's name. The look is in `CityAssets/Ground/plot_ground.gdshader`.
- Between a wall and the sidewalk the block's own sidewalk paving slopes from 0.27 m down to 0.05 m. It fills every gap under 1.5 m, and gaps under 3.7 m where there is a door or a shop. The hospital's front walk and the flats at the forest's edge have paved ways of their own.
- Only that paving is solid. Players and the Lady walk through the painted tyres and cabbages.
- Buildings stay where they are: rooms, saves and cutscenes use their positions. The paving finds a wall by the parts named "Wall" or "Window" under `Exterior` that start below 0.5 m.
- Bags, tyres and dumped things from `StreetDetail` are lifted onto the paving, on copies of their batches.
- It uses the doors and planting areas `city_greenery.gd` finds, and turns that script's dome bushes into real shrubs, so it must run after it.

## Buildings
The level reuses a few building models, so `building_fronts.gd` gives each one its own look when the level loads: paint, windows on blank walls, balconies, shops, lamps, curtains, chimneys and tiled roofs.
- Colours, balconies and roofs are set per building in `STYLES`, by the building's name in the level. A new building needs a line there.
- The parts are not solid, and stay outside each building's `Exterior`, which the Lady's barriers and sight are measured from.
- It must run after `city_optimizer.gd`, which cannot use painted walls to hide what is behind them.
- Balconies outside real landing windows always have open rails, so the street can be photographed from there.
- Shops keep clear of the notices on the walls.
- The motel and the restaurant are not in here: they have models of their own, see below.
- Its shaders are in `CityAssets/Fronts/`.

## Insides of the buildings
`building_interiors.gd` redoes the rooms, halls and stairs of every building when the level loads: worn two-colour paint, old tile or terrazzo floors, parquet and patterned walls in the flats. It must run after `city_optimizer.gd`.
- Each building is a line in `STYLES`: upper wall, painted band and hall floor. The look is in `CityAssets/Interiors/interior_surface.gdshader`, which works out the room from the place and gives each flat its own colours.
- Flats are numbered floor by floor, left to right, and the mailboxes in the entrance hall carry the same numbers. Names and numbers are the same for everyone in co-op.
- The doors keep their old collision and hinges, only the leaf is swapped. Nothing added is solid, and the hall lamps are dead, so the flashlight is still the only light.
- The hospital gets the paint, floors and stairs, but keeps its own doors and has no mailboxes.

## The motel and the restaurant
Both were remade from Ogi's pictures. `CityAssets/Landmarks/landmark_buildings.gd` swaps them in when the level loads, before anything is drawn. The editor still shows the old buildings.
- The old outer walls stay but are not drawn (`layers = 0`, never hidden): the Lady's barriers, her sight through the windows, the paving and the occluder are measured from them. The old rooms are removed.
- **Restaurant:** a dining room, and a kitchen behind doors that always stand open.
- **Motel:** a lobby with stairs where rooms 03 and 04 were, a back hall, room 01 with the computer for the photo, and an upstairs hall. The other rooms are locked. The front door has two leaves that open together.
- What the player bumps into is in `Motel_solids.json` and `Restaurant_solids.json`, written along with the models by `CityAssets/Landmarks/BlenderSource/`. The player is a metre wide, so doorways need more than that.
- Their lamps, neon and lit windows go out for the last dance. Only the bedside lamp in room 01 stays on.
- After a change, run `tests/landmark_buildings.gd`. It walks through every room and up the stairs.

## The gramophone rooms
Twelve flats, and the halls that lead to them, are each furnished to tell a story of their own. `gramophone_rooms.gd` puts them in when the level loads, for any party size, even where a small party has no gramophone.

| Building | Room |
|---|---|
| `Apartments3Story` | A table laid for guests who left in the middle of the meal |
| `Apartments5Story2` | Furniture pushed aside, a ring danced into the floor, mirrors |
| `3_Story` | Someone who watched the street, with photos of her on the walls |
| `Apartments3Story2` | Rows of odd chairs turned to the gramophone, a flower on each |
| `Apartments5Story` | A child's room, with rubber ducks walking to the music |
| `2_Story_Double2` | Boarded windows and furniture dragged to the door |
| `Apartments5Story5` | A television repairman's wall of sets |
| `Apartments3Story3` | A library, with the gramophone at the end of an aisle |
| `2_Story_Double` | Where rakija was made |
| `Apartments5Story4` | A bride's room |
| `CornerApartments` | Packed boxes, and pale patches where pictures hung |
| `Apartments5Story3` | Hanging herbs, and a ring of salt round the gramophone |

- The rooms are scenes in `CityAssets/Interiors/GramophoneRooms/`, written by `CityAssets/Interiors/BlenderSource/bake_gramophone_rooms.gd`. Change that script and run it again, not the scenes.
- Furniture at least 40 cm high and wide is solid. Leave a metre of clear floor, also next to the open door, which swings into the room.
- The gramophone's horn is its local +Z and must face the room.
- The order in `city_level.gd` matters: old furniture out, optimizer, `building_interiors.gd`, the rooms, then `gramophone_clues.gd`.

## How players find the gramophones
`gramophone_clues.gd` marks every flat that still has one, in co-op too. There are no signs over the doors any more.
- **From the street:** its windows glow orange, with the Lady's shadow dancing on the widest one. Nobody is there when you go in.
- **In the entrance hall:** its mailbox has the name scratched out and a red ribbon.
- **On the landing:** light leaks out under the door, and feet cross it. It stops once the door is open.
- **Inside:** a candle burns next to the gramophone.
- Breaking the gramophone puts out the candle, the windows and the door light. The ribbon stays.
- It runs after `building_interiors.gd`, which gives those flats their doors and mailboxes. The pictures come from `CityAssets/Interiors/BlenderSource/bake_gramophone_clues.gd`.

## Where it lives
All in `Models/SerbianDancingLady/`:
- Goals and gramophones: `city_level.gd`
- Safe places: `town_refuges.gd`
- Gramophone and sledgehammer: `CityAssets/Props/gramophone_table.tscn` and `sledgehammer.tscn`, built by `CityAssets/Props/BlenderSource/build_lady_props.py`. The gramophone's horn faces +Z, so the back of the table goes to the wall. `gramophone.gd` says where each broken piece lands
- Opening: `chapter_opening.gd`
- Performance: `city_optimizer.gd` runs on load, so props added in the editor are covered too. `wall_occluder.gd` stops the game drawing what is behind a building
- Performance: the optimizer also cuts street clutter batched for the whole town (`StreetDetail`) into 20 m squares, so only what is near and in view is drawn. `StreetDetail/Tyres` becomes `Tyres_x_z`, so look pieces up by the start of their name

Related: [[Cutscenes]], [[Items]], [[Hiding]]
