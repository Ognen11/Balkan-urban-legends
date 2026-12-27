# Karakundzula

A starved, corpse-like creature 2.2 m tall that rides people: skin stretched over bone, patchy matted hair, a torn grin and frostbitten hands. It hunts in the [[Karakundzula level]]. `tests/karakundzula_yard.tscn` is a flat yard for trying it.

- **Hunting:** it wanders, sees 24 m, runs faster than you walk and slower than you sprint, and jumps from 3.4 m. The end of the jump does not follow you, so sprinting aside dodges it.
- **Footprints:** within 6 m of prints less than a minute old, it follows them at 2.6 m/s until it sees someone. You walk at 4 m/s, so keep moving and it falls behind. It also tracks you after losing sight of you. The trail breaks at a refuge, on a floor, or at a gap over 8 m, and a noise draws it off.
- **Riding:** being caught does not hurt. It sits on your back with its claws over your eyes. You keep control but walk at about half speed, cannot sprint, jump or hide, and stagger. It drags you and turns your head away from the nearest refuge, harder every few seconds.
- **Sanity** drains while you carry it, down to 20 and no further ([[Health and sanity]]).
- **Refuge:** a church or a lit hearth throws it off. It covers its face, runs, and leaves everyone alone for 25 seconds. It never hunts someone inside one.

A refuge is a `Marker3D` in the group `karakundzula_refuge` with its reach in metres as meta `radius`. Hide it when it is not safe, such as when the fire is out. The level also needs a navigation mesh.

- Behaviour: `Models/Karakundzula/karakundzula.gd`, in `karakundzula_monster.tscn`
- In the player: `rider`, `begin_riding()` and `end_riding()` in `character_body_3d.gd`
- Model: `karakundzula_model.py` in `tools/blender` sculpts it (shapes in `karakundzula_sculpt.py`), paints the skin and adds teeth, eyes, claws and hair. Then `karakundzula_rig.py` gives it bones and `karakundzula_clips.py` the clips Idle, Walk, Run, Leap, Ride, Shaken. All of it is generated, with no outside assets
- In Godot: `karakundzula_import.gd` puts back the colours Godot drops from the glb, and `karakundzula_fur.gdshader` lights the hair
- Pictures of it in the game's renderer: `tools/karakundzula_shots.gd`
- **In [[Co-op]]** only the carrier sees and hears it while it rides. Friends hear them breathe heavily within 18 m and find deeper footprints. It lets go if the carrier hides, dies or leaves the game

Related: [[Blender models]], [[What is left]]
