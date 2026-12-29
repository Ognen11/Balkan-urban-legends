# Drekavac level

A forest at night: a ruined village with a church and two houses, a river with two log crossings, an abandoned palace, and a mountain with a forgotten sanctuary. The monster is [[Drekavac]].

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

The ritual, which ends the monster:
1. Read *The Last Cry* in the vault. It marks the sanctuary on the map.
2. Climb the mountain west of the river. The Drekavac follows but does not attack.
3. Set the cross in the altar, then pour the blood. He comes to the sanctuary.
4. Wake the guardians in the order Eye, Hand, Heart, while he is there. A wrong order resets them.
5. Lure him into the circle. He is bound and killed, dawn breaks, and the titles lead back to the main menu.

## Wheelbarrows
Two stand on the village green. One player pushes, one rides. A pushed one draws the Drekavac from 16 m.

The trail sign that leads out is open from the start. The map, the cross, the palace and the ritual are not required to leave.

## Look
- A dark night with a painted moon and stars. The moonlight, colours and mist come from `optimization/graphics/visual_upgrade/visual_upgrade.gd`, which runs in this level only.
- The flashlight has its own pattern here. The other levels use `beam_pattern.png`.
- `use_physical_light_units` stays off. The level was first lit with it on, and its lights were converted on 2026-12-29. New lights use plain `light_energy`, without lumens.
- The current goal also stands on a card in the top left corner, in this level only (`UI/objective_tracker.gd`).

## Where it lives
- Camp goals: `Models/DrekavacCamp/camp_objectives.gd`
- Palace: `Models/DrekavacCamp/drekavacoldbigruin/scripts/`
- Mountain and ritual: `Models/DrekavacCamp/drekavacmountainritual/`, with its own `README.md`
- Village: `Models/DrekavacCamp/villageoverhaul/`
- Level border: `Models/DrekavacCamp/worldbounds/`
- Wheelbarrow: `Models/DrekavacCamp/wheelbarrow/`
- Trail exit: `Items/city_trail_exit.gd`, which leads to the [[Karakundzula level]]

Related: [[Items]], [[Saves and checkpoints]]
