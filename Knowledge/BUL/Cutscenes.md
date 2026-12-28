# Cutscenes

| Scene | When | Script | Then |
| --- | --- | --- | --- |
| Book of legends | A new game begins, in the [[Baba Roga level]] | `Models/BookOfLegends/book_of_legends_cutscene.gd` | The player can walk, then [[Baba Roga]] speaks |
| Phone video | The [[Dancing Lady level]] begins | `Models/Phone/phone_video_cutscene.gd` | The player can walk |
| Pot death | The struggle with [[Baba Roga]] runs out of time | `Models/BabaRoga/pot_cutscene.gd` | Death screen |
| Last look | Entering the ritual hollow with every offering placed | `Models/BabaRoga/last_look_cutscene.gd` | [[Drekavac level]] |
| Roof throw | The [[Dancing Lady]] catches you on the street | `Models/SerbianDancingLady/roof_throw_cutscene.gd` | Death screen |
| Buried alive | The [[Karakundzula]] rides you into an open grave | `Models/Karakundzula/karakundzula_burial.gd` | Death screen |
| Ending | The last dance photo is uploaded | `UI/last_dance_ending.gd` | Credits, then the main menu |

- **Skipping:** alone, Enter skips all but the ending. In [[Co-op]] nobody can skip.
- **Book of legends:** an old book opens by candlelight. [[Baba Roga]], [[Drekavac]], [[Karakundzula]] and the [[Dancing Lady]] each have a page in Serbian and a pen drawing that comes alive. The last drawing is the player on the mountain: the view goes through the back of their head, and the drawing they open their eyes to fades into the game. No voices. A retry does not play it again, and neither does a headless game, so tests start without it. It is made by the scripts in `tools/video/book_of_legends/`. In [[Co-op]] everyone sees it.
- **Roof throw in co-op:** it stays in first person, so friends watch the real player being thrown.
- **Phone video:** a message from an unknown number. She dances for 6.7 s, turns to whoever is filming, runs them down, and the video ends in static. A retry does not play it again. The video is filmed in the game's own town: `tests/lady_phone_video_frames.gd`, then `tools/video/lady_phone_video.py`. In [[Co-op]] everyone gets it on their own phone.
- After the video, the [[Dancing Lady level]] also has a glimpse of her, and the palace in the [[Drekavac level]] has a scare after you take the vial. You keep control in both.

The animation for the pot death, the last look and the roof throw comes from the scripts in `tools/blender/`. See [[Blender models]].
