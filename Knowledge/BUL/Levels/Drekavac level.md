# Drekavac level

A forest camp with a church, two ruined houses, a river with a log bridge, and an abandoned palace. The monster is [[Drekavac]].

## Goals
At the camp, after the first scream:
1. **Investigate the camp**
2. **Find the map**
3. **Find the cross**

In the palace, a separate line of goals:
1. Explore the palace and solve the guardian puzzle: the Eye that witnesses, the Hand that takes, the Heart that remembers.
2. Search the chamber beneath the laboratory.
3. Find the specimen marked with the broken circle and take the sealed vial, the Blood of a Dead Drekavac.
4. Leave through the main gate.

The trail sign that leads out is open from the start. The map, the cross and the palace are not required to leave.

## Look
- Night with a moon: everything is dark, but nothing the player has to walk on is pure black. The flashlight is strong here, because the eye is set for the dark.
- `DrekavacTerrainData/night_environment.tres` holds the sky, fog and exposure, the `Moon` node the moonlight. Low graphics leaves out the lit fog.
- Ground: fallen leaves in the forest and trodden, wet mud on the trail and in the camp (`forest_ground.gdshader`).
- `forest_floor.scn` (weeds, ferns, shrubs, dead branches), the packed ground textures and the flashlight's beam pattern are made by `Models/DrekavacCamp/Source/build_camp_look.gd`.
- The church and the ruined houses share one stone, `materials/old_stone.tres`.

## Where it lives
- Camp goals: `Models/DrekavacCamp/camp_objectives.gd`
- Palace: `Models/DrekavacCamp/drekavacoldbigruin/scripts/`
- Trail exit: `Items/city_trail_exit.gd`, which leads to the [[Karakundzula level]]

Related: [[Items]], [[Saves and checkpoints]]
