# Baba Roga

Hunts in the [[Baba Roga level]]. Code: `Models/BabaRoga/baba_roga.gd`.

## How she finds you
- **Sight:** 16 m in a 120° cone, 6 m more once she is tracking you. Walls block it.
- **Hearing:** up to 27 m, including players talking.
- **Hiding:** she ignores you unless you peek, and then only within 5.5 m.
- **Calls:** a phone call sends her to the caller. See [[Flip phone]].
- About once a minute she goes to the basement to stir her pot. That is the moment for the photo.

## What she does
- Chases at 4.4 m/s, up to 6.6. You walk at 4 and sprint at 7.
- If she loses you, she heads where you were running, then searches.
- When she grabs you, alternate A and D to break free. Each capture makes the struggle harder.
- If the struggle timer runs out, she throws you in her pot. See [[Cutscenes]].

## How to fight her
- The flashlight's high beam makes her flee for 3.6 s.
- The potion Blinding Despair stands on the steel shelf in her bedroom, above the batteries. It only works once you have photographed her at her pot. Thrown at her, it blinds her, for a while or for good, depending on how well it hits.
- While she is blind, hold the high beam on her to defeat her: 3 s if blinded for good, 4.4 s if not. She drops her eye.

## Finding her way
- She has weight: she speeds up, slows down and turns in a curve (`Models/body_weight.gd`, shared with the [[Karakundzula]] and the [[Dancing Lady]]). Her feet still slide a little in a hard turn.
- She walks by two saved maps: `house_navigation.tres` indoors and `woods_navigation.res` outside.
- After moving or replacing furniture, stairs, rails or walls, run `tests/bake_baba_house_navigation.gd`. With an old map she walks into the new things.
- If something still blocks her for 1.5 s, she turns around and goes back the way she came. Blocked twice in the same place, she gives up and heads somewhere else.
- `tests/baba_roga_stuck.gd` walks her through the spots that used to stop her.

## Model
`BabaRoga_RefMatch.glb`, with walks from `baba_roga_walks.glb`. See [[Blender models]].
