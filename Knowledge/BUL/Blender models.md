# Blender models

Models are built or animated by Python scripts in Blender 5.3 and exported as `.glb`.

## Monsters
| Monster | File the game uses |
| --- | --- |
| [[Baba Roga]] | `Models/BabaRoga/BabaRoga_RefMatch.glb`, `baba_roga_walks.glb` |
| [[Drekavac]] | `Models/Drekavac/drekavac.glb` |
| [[Karakundzula]] | `Models/Karakundzula/Karakundzula.glb` |
| [[Dancing Lady]] | `Models/SerbianDancingLady/serbian_dancing_lady_animated.glb` |

## Props
- Baba Roga's yard, chest, photo crate and furniture: `Models/BabaRoga/Props/`
- Small things in her house (front door, rocking chair, plates, salt line, herbs, bedroom pictures) and the battery: `Models/BabaRoga/Props/`, built by `build_house_small.py` and `build_house_keepsakes.py`
- Outside of her house (roof, porch, timbers, bedroom ceiling, stone footing, chimney, window boards, shutter, dead ivy, well rope, weeds): `Models/BabaRoga/Props/`, built by `build_house_outside.py`
- Stairs, railings and round windows of her house: `Models/BabaRoga/Props/`, built by `build_house_inside.py`
- Stone of the ritual hollow: `Models/BabaRoga/Props/RitualHollow.glb`, built by `build_ritual_hollow.py`
- Hanging body on her mountain trail: `Models/BabaRoga/HangedBody/`, built by `build_hanged_body.py` in three stages (drape, dress, game)
- Quest items you can hold (lighter, key, card, photo, map, clipboard, rakija): `Models/QuestItems/`, built by `build_quest_items.py` in `Models/BabaRoga/Props/BlenderSource/scripts/`
- City cars, bins, benches and lamps: `Models/CityProps/`
- Hospital bed (made: `ward_bed.tscn`, slept in: `ward_bed_used.tscn`), bedside cabinet, reception, sink and toilet: `Models/Buildings/Hospital/`, built by `build_ward.py` and `build_ward_rest.py`
- Flashlight, motel computer desk, liquor store counter and shelf: `Models/Flashlight/Torch.glb`, `CityAssets/Props/UploadStation.glb`, `Models/Buildings/LiquorStore/`, built by `CityAssets/Props/BlenderSource/build_shop_props.py`
- [[Flip phone]]: `Models/Phone/flip_phone.glb`
- Trees in the Baba Roga and Dancing Lady levels: three light firs, `Models/Vegetation/FirTree01/fir_a_lods.scn`, `fir_b_lods.scn` and `fir_c_lods.scn`

The build scripts are in the `BlenderSource` folder beside each set of models.

## Shared scripts in `tools/blender/`
- `walk_cycles.py`: the monsters' walks
- `pot_cutscene.py`, `last_look_cutscene.py`, `roof_throw_cutscene.py`: the [[Cutscenes]]
- `glb_replace_anims.py`: swaps the animations in a finished `.glb`
- `rig_only.py`: copies a rig out of a heavy file so scripts run faster

## Watch out
- Full metal looks black in the game, because the rooms have no reflections. `dull_metal()` in `ward_kit.py` turns it down in the finished `.glb`.
- A rig saved in rest position exports every clip frozen.
- Keep Baba Roga's bone and material names. Her code looks them up by name.
- Many `BlenderSource` folders are not in Git, so they exist only on Ogi's laptop.

Related: [[Tests]], [[What is left]]
