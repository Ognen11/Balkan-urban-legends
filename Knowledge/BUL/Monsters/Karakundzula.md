# Karakundzula

A starved, corpse-like creature 2.2 m tall that rides people: skin stretched over bone, patchy matted hair, a torn grin and frostbitten hands. It hunts in the [[Karakundzula level]]. `tests/karakundzula_yard.tscn` is a flat yard for trying it.

- **Hunting:** it wanders, sees 24 m, runs faster than you walk and slower than you sprint, and jumps from 3.4 m. The end of the jump does not follow you, so sprinting aside dodges it.
- **Footprints:** within 6 m of prints less than a minute old, it follows them at 2.6 m/s until it sees someone. You walk at 4 m/s, so keep moving and it falls behind. It also tracks you after losing sight of you. The trail breaks at a refuge, on a floor, or at a gap over 8 m, and a noise draws it off.
- **Riding:** being caught does not hurt. It sits on your back with its claws over your eyes. You keep control but walk at about half speed, cannot sprint, jump or hide, and stagger. It drags you and turns your head towards the nearest open grave, harder every few seconds. Without any sanity left it does so 1.9 times as hard: you can still get away, but slowly.
- **Sanity** drains by 2 every second you carry it, all the way to 0 ([[Health and sanity]]).
- **Buried alive:** whoever it rides into an open grave dies there. It hangs upside down over your face and laughs, climbs off, shoves you in and throws the earth on you with its hands, about 18 seconds in all. Then comes the try again screen ([[Cutscenes]]). In [[Co-op]] friends see it happen at the grave, which stays filled.
- **Falling in alone** does not kill: the interact key climbs out (`KarakundzulaVillage/night.gd`).
- **Refuge:** a church or a lit hearth throws it off. It covers its face, runs, and leaves everyone alone for 25 seconds. It never hunts someone inside one.

- **The end:** once the Christmas table has its three candles lit, it lets go of anyone it rides and takes the fourth chair: when nobody looks, or after 12 seconds, in a blink of darkness. It is harmless there and stares at you. If the candles go out it screams, is gone, and hunts again from outside the house. When the bell is on its plate it looks round at the photo and at its claws, rings the bell once and holds the candle to its own arm. Its fur burns off with a person's skin beneath, and its scream turns into a person's. The body is gone once you are 12 m away.

A refuge is a `Marker3D` in the group `karakundzula_refuge` with its reach in metres as meta `radius`. Hide it when it is not safe, such as when the fire is out. The level also needs a navigation mesh.

- Behaviour: `Models/Karakundzula/karakundzula.gd`, in `karakundzula_monster.tscn`
- An open grave is a `Marker3D` in the group `open_grave`; the top of `play()` in `karakundzula_burial.gd` says what it needs. Without any, it drags its carrier away from the nearest refuge instead
- The burial: `karakundzula_burial.gd`, with `limp_body.gd` (the falling body, worked out as it falls and not animated), `grave_earth.gdshader` and `grave_lens.gdshader`
- At the table: `karakundzula_table.gd`, with `karakundzula_burn.gdshaderinc` (how the fire spreads) shared by the fur and the burning skin
- In the player: `rider`, `begin_riding()` and `end_riding()` in `character_body_3d.gd`
- Model: `karakundzula_model.py` in `tools/blender` sculpts it (shapes in `karakundzula_sculpt.py`), paints the skin and adds teeth, eyes, claws and hair. Then `karakundzula_rig.py` gives it bones and `karakundzula_clips.py` the clips Idle, Walk, Run, Leap, Ride, Shaken, Sit, Death, Dangle, Shove, Dig. Sit and Death expect the bell, candle and plate where the top of that part of the script says. All of it is generated, with no outside assets
- In Godot: `karakundzula_import.gd` puts back the colours Godot drops from the glb, and `karakundzula_fur.gdshader` lights the hair
- Pictures of it in the game's renderer: `tools/karakundzula_shots.gd`
- **In [[Co-op]]** only the carrier sees and hears it while it rides. Friends hear them breathe heavily within 18 m and find deeper footprints. It lets go if the carrier hides, dies or leaves the game

Related: [[Blender models]], [[What is left]]
