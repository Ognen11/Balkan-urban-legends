# Hiding

Press E to get in and out. Hold the right mouse button to peek. Code: `Items/hiding_spot.gd`.

You are hidden the moment you press E. Only the view takes 0.72 s to climb in, while the doors or the lid close behind you. `tests/interaction_feel.gd` checks it.

| Works inside | Does not work inside |
| --- | --- |
| Flashlight, [[Flip phone]], inventory, cigarettes, rakija, reading the card, photo and map | Sledgehammer, Blinding Despair, metal cross, holding quest items |
| Camcorder, while peeking | Moving, crouching, whistling |

## How many fit
Decided by Ogi on 2026-12-23, except the trashcan, which already had one place.

| Spot | Players |
| --- | --- |
| Crate | 1 |
| Cabinet, wardrobe | 2 |
| Car trunk | 1 |
| Truck cargo compartment | 4 |
| Trashcan | 1 |

- The number of markers under `Seats` in the spot's scene is the limit.
- In [[Co-op]] every game tells the others which seat its player is in. If two players take the last seat at the same moment, the one who joined the party first keeps it and the other is put outside.

## Is it safe?
- [[Baba Roga]] can spot you while you peek at close range.
- [[Drekavac]] cannot see you.
- The [[Dancing Lady]] gives up, except when you hide in a car trunk. In a truck you are hidden from her (Ogi, 2026-12-23).

Light inside a spot does not give you away. This was a default choice that Ogi has not confirmed.

Related: [[Items]], [[Controls]]
