# Items

The inventory has 25 slots: 20 pockets in a linen cloth, and the 5 loops of a leather strap below it, which are the hotbar. You hold **one thing at a time**: raising one puts the others away. The exception is the [[Drekavac level]], where the cross and the flashlight share the hands.

| Item | Chapter | Use |
| --- | --- | --- |
| Flashlight | [[Baba Roga level]], [[Drekavac level]] | Low and high beam. The high beam drains fast. Its light has the rings and spots of a real beam (`beam_pattern.png`). |
| Battery | Baba Roga | Recharges the flashlight fully |
| Cigarettes | Every chapter | +5 sanity each, 20 in a box |
| Rakija | Every chapter | Fills health and sanity to 100%, once. Put it in the hand, then left click to drink. |
| Blinding Despair | Baba Roga | A potion to throw at [[Baba Roga]] |
| House key | Baba Roga | Opens her front door |
| Lighter, salt, birthday card, photo | Baba Roga | The four offerings |
| Baba Roga's eye | Baba Roga | Trophy for defeating her |
| World map | Drekavac | Opens with M |
| Metal cross | Drekavac | Holds back the [[Drekavac]] |
| Blood of a Dead Drekavac | Drekavac | Found in the palace. Poured on the altar in the ritual. |
| Headlamp | [[Dancing Lady level]] | Worn, so it leaves the hands free |
| Sledgehammer | Dancing Lady | Breaks gramophones |
| Patient list | Dancing Lady | Torn in four pieces that share one slot. All four are needed for the last dance |

The camcorder and the [[Flip phone]] are always with you.

## Looking at things
- What you can pick up or use glows faintly while you look at it from close enough. In [[Co-op]] only you see your glow.
- Notes, drawers, chests and puzzle pieces glow too. Doors, hiding spots, vehicles and level exits do not: something that big looks painted.
- It glows only when the prompt offers something, so not with a full inventory or on an empty chest.
- The strength is in `Items/focus_glow.gdshader` (in light) and `focus_glow_dark.gdshader` (in the dark). A thing can name its glowing parts in `glow_parts()`.

## Rakija and cigarettes in the levels
| Players | Cigarette boxes | Rakija |
| --- | --- | --- |
| 1 | 3 | 2 |
| 2 | 4 | 3 |
| 3 | 5 | 4 |
| 4 | 6 | 5 |

- The same in every chapter. A box or bottle goes to the one player who takes it, and does not come back once it is empty.
- `party_size` on a pickup says how many players it takes for it to be there.
- The places are listed in `Items/Supplies/place_supplies.gd`. Run it again when the furniture under one has moved. The old ones on the coffee table, the camp shelf and in the liquor store, the one on the potion shelf, and those in the palace drawer and crate stay in their own scenes.
- Other rakija bottles, on village tables and in the distillery room, are only furniture.
- On 2026-12-27 rakija took the place of Blinding Despair on the potion shelf in the basement. The potion now stands on the steel shelf in her bedroom.

## The bag on screen
- Tab opens it. The chosen item is shown large on the right with its name and what it is for.
- E uses it or takes it in the hand, R picks it up to put it in another pocket. Dragging with the mouse works too.
- The bag and the item pictures are rendered from the game's own models by `tools/inventory_art`. An item without a picture in `Items/Icons` shows its name.
- `Items/adventure_menu.gd` has the slots, the descriptions (`DESCRIPTIONS`) and the places of the pockets.

## Taking things
- The item is in the bag at once. What you see is a copy that the left hand takes and carries down to the bag (`take()` in `player_emotes.gd`).
- The same hand opens doors, lids and drawers and hauls the well rope (`reach_for()`). It stays away while it is busy, for example with the phone or a cigarette.
- The arm is never stretched (Ogi, 2027-01-02). For things further off the view leans in, up to 0.84 m (1.04 m at the well rope): `lean_within()` in `Models/Player/interaction_feel.gd`.
- The sounds are in `SFX/Interactions/`, made by `tools/audio/make_interaction_sounds.py` and played through `SFX/interaction_sounds.gd`.
- No hand goes through what it touches (Ogi, 2027-01-02). `Models/Player/Emotes/hand_fit.gd` measures against the real triangles: fingers close until they meet the thing, a hand on a door or lid keeps back until it is clear of it, and a carried item moves off the palm as far as it has to.
- The two hands on the sledgehammer are fitted to its shaft the same way. The torn patient list says itself where it is held (`grip()` in `torn_list.gd`), because its corner moves with every piece found.
- Whatever is held is drawn in front of the room (`Models/Player/in_front.gd`), so a wall close by never cuts through it.

## In the hand
- The number key takes any quest item in the hand and puts it away again. Friends in [[Co-op]] see it.
- Left click with the birthday card, the photo or the world map in the hand opens it full screen.
- The first-person hands are `Models/Player/Emotes/left_hand.glb`, built by `BlenderSource/build_hands.py` there and mirrored for the right. Finger poses are in `player_emotes.gd`; `first_person_arm.gd` limits how far a wrist bends.
- How each item is held (hand pose, place, size) is one table: `Models/Player/held_items.gd`. The models are in `Models/QuestItems/`.

Code: `Items/adventure_inventory.gd` for the slots, `character_body_3d.gd` for using them.

Related: [[Hiding]], [[Health and sanity]]
