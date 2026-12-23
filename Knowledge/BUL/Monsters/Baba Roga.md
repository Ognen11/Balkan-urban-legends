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
- A thrown Blinding Despair blinds her, for a while or for good, depending on how well it hits.
- While she is blind, hold the high beam on her to defeat her: 3 s if blinded for good, 4.4 s if not. She drops her eye.

## Model
`BabaRoga_RefMatch.glb`, with walks from `baba_roga_walks.glb`. See [[Blender models]].
