# Dancing Lady

Walks the streets of the [[Dancing Lady level]]. Code: `Models/SerbianDancingLady/serbian_dancing_lady_dance.gd`.

## How to know she is near
Her song plays wherever she walks. Up close it drags and goes out of tune, which no gramophone does. It stops dead when she notices you.

## What the gramophones do to her
Every broken gramophone brings her closer to her next stage. The stages follow the party's total, so all players see the same one, and a solo retry keeps it.

| Stage | Alone (6) | 8 / 10 / 12 | What changes |
| --- | --- | --- | --- |
| Dances | 0 | 0 | As described below |
| Frenzy | 2 | 3 / 4 / 4 | Dances 1.5 times as fast, and waits 6 s between dances instead of 10 |
| Watches | 4 | 6 / 7 / 8 | Never dances. She stands at building corners, 20 to 32 m away, and stares. Stare back for 3 s and she leaves for another corner |
| Silence | 5 | 7 / 9 / 11 | Still watches, and all music stops: her song and the last record |
| Last dance | 6 | 8 / 10 / 12 | Dances at normal speed again, because the photo needs it |

- Her corners are outside the 16 m at which she gives chase, so she never starts a chase from one unless you come closer.
- Where she used to dance for someone at a window or in a car, she stares instead, with the same rules.
- In the silence her footsteps can be heard, and the streetlights within 15 m of her stutter.
- The phone's hint changes with each stage.

## How she finds you
- **On the street:** within 16 m, in front of her, with a clear view. She turns her head to you and screams for about a second, then runs. Within 2.2 m she runs at once.
- **Indoors:** if she sees you in a building within 38 m, she dances outside. If you watched, you lose 10 sanity when the dance ends.
- **Phone calls** bring her to the caller while she is patrolling. See [[Flip phone]].

## How to escape
- She runs a little slower than your sprint.
- Entering a building or a hiding spot ends the chase.
- In a car she keeps coming, but she only dances beside it.
- The restaurant and motel are safe until the last dance.

## How she kills
- Caught on the street: she throws you off the hospital roof. See [[Cutscenes]].
- Caught indoors: she eats you.

She cannot be hurt. The chapter ends by photographing her last dance.

## Model
`serbian_dancing_lady_animated.glb`. See [[Blender models]].

Built in `BlenderSource/Screaming/scripts/` from the pictures in `BlenderSource/ModelingReferences/Screaming/`: `stage1_body.py` to `stage7_rig.py`, then `clips.py` for each move (dance, stare, walk, run, scream, grab, throw), then `export_game.py`. After a new export, run `tools/blender/roof_throw_cutscene.py` as well, because the roof throw has its own copy of her moves.

- Her skirt (12 chains) and hair (20 chains) are bones. Their movement is worked out by `sim.py` and saved in the clips, so nothing is simulated while playing.
- `lady_import.gd` runs when Godot imports her and sets up her face, dress and hair.
- Her face has a calm and a screaming picture. `lady_face.gd` fades between them as the mouth opens. The jaw bone and the Snarl and Scream shapes belong together; never turn the jaw alone.
- The red eyes in `roof_grin.gd` are placed by hand. Move them if her face changes.
