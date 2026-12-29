# Controls

| Action | Keyboard and mouse | Controller |
| --- | --- | --- |
| Move / look | W A S D / mouse | Left stick / right stick |
| Sprint | Shift | L3 |
| Jump | Space | A |
| Crouch | Left Ctrl | B |
| Interact, enter or leave a hiding spot | E | X |
| Flashlight: off, low, high | F | Y |
| Camcorder | C | LB |
| Use, throw, swing, take photo, read a held paper | Left mouse | RT |
| Peek while hiding, leave the camcorder | Hold right mouse | LT |
| Hotbar | 1–5 | D-pad left/right, then RB |
| Inventory | Tab | View |
| In the inventory: use / move an item | E / R | X / Y |
| [[Flip phone]] | T | Tap D-pad up |
| Push to talk | Hold V | Hold D-pad up |
| Hold breath underwater | G | R3 |
| Whistle | H | None |
| World map | M | None (open it from the inventory) |
| Thumbs up / middle finger | F1 / F2 | Tap / hold D-pad down |
| Pause | Esc | Start |

- Most actions can be rebound in Settings. V, Tab, 1–5, F1, F2, Esc and the mouse buttons cannot.
- Walking is 4 m/s and sprinting 7 m/s. The player needs about a quarter of a second to get up to walking speed or to stop, and longer for a sprint. Sideways is 85% and backwards 65% of that speed.
- The head bobs once per footstep, on the same beat as the sound of the step, and dips on landing. `tests/movement_feel.gd` checks it.
- Code: `UI/controller_support.gd`, `UI/game_settings.gd`, `character_body_3d.gd`.

Related: [[Items]], [[Hiding]]
