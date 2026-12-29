# What is left

As of 2026-12-23.

## Unfinished chapter
- [ ] Finish the Karakundzula chapter: the [[Karakundzula]] hunts in its village, alone and in co-op. It ends at the Christmas table and the church. Checkpoints in the [[Karakundzula level]] are left, and the sources of three screams and laughs in `CREDITS.md`.

## In progress
- [ ] Blender models for the props in Baba Roga's house: potion shelf, cake table, clothing cabinet, candles. See [[Blender models]].

## For Ogi
- [ ] Rework the [[Dancing Lady]]'s story in the town notes.
- [ ] Confirm the defaults in [[Hiding]]: light inside a spot does not give you away, and big items do not work there.
- [ ] Rakija has no drinking sound, and friends do not see the bottle being tipped.

## Before Steam
- [ ] Replace the room server with Steam's own networking. It is built on the test app ID 480 but not yet tried between two PCs, see [[Co-op]]. Our own app ID is still to come. The current server's certificate is not renewed by itself, and that stays so because Steam replaces it.

## Never tested for real
- [ ] A real microphone
- [ ] A controller
- [ ] Two separate PCs in [[Co-op]]

## Drekavac level
- [ ] It needs `use_physical_light_units` on in `project.godot`. The other chapters were lit with it off. One of the two has to be relit.
- [ ] The voice recordings came through a CC BY-NC collection. Download them again from freesound.org before a paid release, see `CREDITS.md`.
- [ ] DLSS and Frame Generation have never run on an RTX card.
- [ ] The wheelbarrows and four of the mountain's notes and carvings do not glow yet when looked at. They need `glow_parts()`, see [[Items]].

## Missing files
- [x] The Drekavac grass shader and ground textures were never pushed to GitHub. They are in since 2026-12-29.

## Small things found while writing these notes
- [ ] The main menu says saves resume at the chapter entrance, but solo saves can resume mid-chapter.
- [x] The README says the ritual hollow leads to the city. It leads to the [[Drekavac level]].
- [ ] Whistle and world map have no controller button. See [[Controls]].
