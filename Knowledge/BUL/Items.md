# Items

The inventory has 15 slots, and the first 5 are the hotbar. You hold **one thing at a time**: raising one puts the others away. The exception is the [[Drekavac level]], where the cross and the flashlight share the hands.

| Item | Chapter | Use |
| --- | --- | --- |
| Flashlight | [[Baba Roga level]], [[Drekavac level]] | Low and high beam. The high beam drains fast. |
| Battery | Baba Roga | Recharges the flashlight fully |
| Cigarettes | Baba Roga, Drekavac | +20 sanity each, 20 in a box |
| House key | Baba Roga | Opens her front door |
| Lighter, salt, birthday card, photo | Baba Roga | The four offerings |
| Blinding Despair | Baba Roga | A potion to throw at [[Baba Roga]] |
| Baba Roga's eye | Baba Roga | Trophy for defeating her |
| World map | Drekavac | Opens with M |
| Metal cross | Drekavac | Holds back the [[Drekavac]] |
| Blood of a Dead Drekavac | Drekavac | Found in the palace. No use for it yet. |
| Headlamp | [[Dancing Lady level]] | Worn, so it leaves the hands free |
| Sledgehammer | Dancing Lady | Breaks gramophones |
| Patient list | Dancing Lady | Needed for the last dance |

| Rakija | Dancing Lady | A bottle to carry. No goal uses it yet. |

The camcorder and the [[Flip phone]] are always with you.

## Looking at things
- What you can pick up or use glows faintly while you look at it from close enough. In [[Co-op]] only you see your glow.
- Notes, drawers, chests and puzzle pieces glow too. Doors, hiding spots, vehicles and level exits do not: something that big looks painted.
- It glows only when the prompt offers something, so not with a full inventory or on an empty chest.
- The strength is in `Items/focus_glow.gdshader` (in light) and `focus_glow_dark.gdshader` (in the dark). A thing can name its glowing parts in `glow_parts()`.

## In the hand
- The number key takes any quest item in the hand and puts it away again. Friends in [[Co-op]] see it.
- Left click with the birthday card, the photo or the world map in the hand opens it full screen.
- The first-person hands are `Models/Player/Emotes/left_hand.glb`, built by `BlenderSource/build_hands.py` there and mirrored for the right. Finger poses are in `player_emotes.gd`; `first_person_arm.gd` limits how far a wrist bends.
- How each item is held (hand pose, place, size) is one table: `Models/Player/held_items.gd`. The models are in `Models/QuestItems/`.

Code: `Items/adventure_inventory.gd` for the slots, `character_body_3d.gd` for using them.

Related: [[Hiding]], [[Health and sanity]]
