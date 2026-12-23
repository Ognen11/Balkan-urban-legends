# Drekavac

Roams the [[Drekavac level]]. Code: `Models/Drekavac/drekavac_ai.gd`. The speeds below are set in `Drekavac.tscn`, which overrides the script.

## How it finds you
- **Sight:** only 5 m, in front of it. Within 2 m it notices you from any side.
- **Whistle:** it hears H from 32 m and searches the spot for 12 s.
- **Voices and phone calls** draw it too. See [[Flip phone]].
- It cannot see you while you hide.

## What it does
- Chases at 6.8 m/s for up to 12 s, then rests for 14 s.
- Gives up if you get 46 m away, stay out of sight for 2.75 s, or enter the river.

## The cross
- Aim the raised cross at it within 14 m and it backs away.
- Hold it back for too long (6 s) and it becomes enraged and charges at 8.8 m/s. The charge knocks you down and can knock the cross away.
- An enraged Drekavac can grab and drag you: 8 damage every 0.75 s until you die or a cross breaks the grip.

There is no way to kill it.

## Model
`drekavac.glb`, with the clips Idle, Walk and Scream. `drekavac_reference.glb` is an older model that is not used. See [[Blender models]].
