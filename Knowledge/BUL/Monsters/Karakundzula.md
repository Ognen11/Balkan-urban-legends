# Karakundzula

A furred creature 2.2 m tall that rides people. It is not in the [[Karakundzula level]] yet: try it in `tests/karakundzula_yard.tscn`, a flat test yard.

- **Hunting:** it wanders, sees 24 m, runs faster than you walk and slower than you sprint, and jumps from 3.4 m. The end of the jump does not follow you, so sprinting aside dodges it.
- **Riding:** being caught does not hurt. It sits on your back with its claws over your eyes. You keep control but walk at about half speed, cannot sprint, jump or hide, and stagger. It drags you and turns your head away from the nearest refuge, harder every few seconds.
- **Sanity** drains while you carry it, down to 20 and no further ([[Health and sanity]]).
- **Refuge:** a church or a lit hearth throws it off. It covers its face, runs, and leaves everyone alone for 25 seconds. It never hunts someone inside one.

A refuge is a `Marker3D` in the group `karakundzula_refuge` with its reach in metres as meta `radius`. Hide it when it is not safe, such as when the fire is out. The level also needs a navigation mesh.

- Behaviour: `Models/Karakundzula/karakundzula.gd`, in `karakundzula_monster.tscn`
- In the player: `rider`, `begin_riding()` and `end_riding()` in `character_body_3d.gd`
- Skeleton and clips: `tools/blender/karakundzula_rig.py`, then `karakundzula_clips.py`. Clips: Idle, Walk, Run, Leap, Ride, Shaken
- Look: `tools/blender/karakundzula_detail.py` (run by the rig script) grows the short fur, creases the hands and repaints teeth, gums and eyes. `karakundzula_import.gd` puts back the colours Godot drops from the glb, and `karakundzula_fur.gdshader` lights the fur
- Pictures of it in the game's renderer: `tools/karakundzula_shots.gd`
- Not built: riding in [[Co-op]], where only the carrier will see and hear it

Related: [[Blender models]], [[What is left]]
