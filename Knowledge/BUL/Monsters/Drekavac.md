# Drekavac

Roams the [[Drekavac level]]. Code: `Models/Drekavac/drekavac_ai.gd`. The speeds below are set in `Drekavac.tscn`, which overrides the script.

## How it finds you
- **Sight:** 8 m, in front of it. Within 2 m it notices you from any side.
- **Hearing:** running from 12 m, walking from 7.5 m, sneaking from 3 m, on every side.
- **Smell:** 3.5 m, even if you stand still. It stops and turns its head before it is sure.
- **Scent:** it finds your trail anywhere in the level and stalks you from 15 to 25 m, behind trunks and rocks. Stare at it and it slips away.
- **Whistle:** it hears H from 32 m and searches the spot for 12 s.
- **Voices and phone calls** draw it too. See [[Flip phone]].
- It cannot see you while you hide.

## What it does
- Chases at 6.8 m/s for up to 12 s at a time. A strike does 20 damage.
- Gives up if you get 46 m away or enter the river.
- Out of sight for 2.75 s: it searches for about 15 s.
- After about 30 s of hunting it loses interest and leaves you alone for 70 to 120 s.
- Its scream shakes and blurs the picture. Both can be switched off under Accessibility.

## The cross
- Aim the raised cross at it within 14 m and it backs away.
- Hold it back for too long (6 s) and it becomes enraged and charges at 8.8 m/s. The charge knocks you down and can knock the cross away.
- An enraged Drekavac can grab and drag you: 8 damage every 0.75 s until you die or a cross breaks the grip.

## The end
The ritual on the mountain in the [[Drekavac level]] is the only way to kill it. After that it stays dead on every load.

## Model
`drekavac.glb`, with 13 clips. `drekavac_ai.gd` picks the clip, `drekavac_moves.gd` holds their speeds, and `drekavac_voice.gd` plays the sounds. It must sound like a demon, never like an animal. See [[Blender models]].
