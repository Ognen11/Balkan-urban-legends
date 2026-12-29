# Health and sanity

All in `character_body_3d.gd`.

## On screen
- Two thin strokes at the bottom left, health above sanity, **always visible** (Ogi's decision, 2026-12-29). They turn red at 25 health and below 20 sanity. Under water a third one shows the air. Drawn by `UI/vital_meters.gd`.
- Below 50 health there is blood and shade at the edges of the picture, most at 0. The middle stays clear.
- Low health and sanity make it harder to see, but the player must always be able to tell things apart (Ogi's decision).

## Health
100 at most. At 0 you die.

## Sanity
Starts at 50 and goes from 0 to 100. Below 50 the picture turns grey and a little dim, sways and doubles, more the lower it gets. It eases as sanity comes back (`_update_drunk_vision`, drawn by `UI/mental_health_blur.gdshader`). Below 20 it also blurs a little and the head bobs more. At 0 you lose 5 health per second.

| Change | Amount |
| --- | --- |
| Smoking a cigarette | +5 |
| Drinking rakija | to 100, and health to 100 too |
| Resting in the restaurant or motel in the [[Dancing Lady level]] | slowly, up to 65 |
| Carrying the [[Karakundzula]] | −2 per second, all the way to 0 |
| Looking at [[Baba Roga]] | −2 per second |
| Watching the [[Dancing Lady]] dance | −10 |
| The scare in the palace | −6 |
| Making a call on the [[Flip phone]] | −30 |

## Movement
Walk 4 m/s, sprint 7, crouch 1.9. A full sprint lasts 8 s.

Related: [[Items]], [[Controls]]
