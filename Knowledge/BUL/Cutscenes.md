# Cutscenes

| Scene | When | Script | Then |
| --- | --- | --- | --- |
| Pot death | The struggle with [[Baba Roga]] runs out of time | `Models/BabaRoga/pot_cutscene.gd` | Death screen |
| Last look | Entering the ritual hollow with every offering placed | `Models/BabaRoga/last_look_cutscene.gd` | [[Drekavac level]] |
| Roof throw | The [[Dancing Lady]] catches you on the street | `Models/SerbianDancingLady/roof_throw_cutscene.gd` | Death screen |
| Ending | The last dance photo is uploaded | `UI/last_dance_ending.gd` | Credits, then the main menu |

- **Skipping:** alone, Enter skips the first three. In [[Co-op]] nobody can skip.
- **Roof throw in co-op:** it stays in first person, so friends watch the real player being thrown.
- The [[Dancing Lady level]] also opens with a glimpse of her, and the palace in the [[Drekavac level]] has a scare after you take the vial. You keep control in both.

The animation for the first three comes from the scripts in `tools/blender/`. See [[Blender models]].
