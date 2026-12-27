# Karakundzula level

A snowed-in Christmas village on a hill at night, with the [[Karakundzula]] loose in it. You start in the forest and follow the road up to the church.

- **Way in:** the trail sign in the [[Drekavac level]].
- **Way out:** a temporary sign beside the church leads to the [[Dancing Lady level]] (`Multiplayer/karakundzula_placeholder.gd`). In [[Co-op]] only the leader can use it. Remove it once the chapter has a real ending.
- **The Karakundzula** starts by the road below the first houses and wanders 28 m from there. After it is thrown off, it settles where it fled to.
- **Goals:** only "Follow the road up to the church", and where to shake it off. There are no items or checkpoints yet (`KarakundzulaVillage/night.gd`).
- **Edge:** invisible walls 250 m from the middle keep players in the valley.

## The village

It is `KarakundzulaVillage/village.tscn`, placed in `Karakundzula.tscn`. The houses cannot be entered yet.

- The road climbs from the forest in the south, past the houses, to the church at the top.
- **Safe places:** markers in the group `karakundzula_refuge`, with `kind` (`church` or `hearth`) and `radius`. The six houses with lit windows are the hearths.
- **Footprints:** `footprints.gd` keeps every print of every player for the whole night, friends in [[Co-op]] included. The [[Karakundzula]] follows them; the top of the file shows how to read them. House floors take no prints.
- **Rebuilding:** the scripts in `KarakundzulaVillage/Source` make everything. `build_village.gd` overwrites `village.tscn`, so change the scripts, not the scene. Then run `bake_paths.gd`, which makes the map the Karakundzula walks by.
- The whole ground is solid, not only the part near the player, or the Karakundzula falls through it.
- **Speed** (2026-12-27, RTX 3050 laptop, 1080p, Medium with 4x MSAA, no vsync, nothing else on the card): 185 FPS at the start, 234 by the first houses, 213 with the monster 4 m away, 199 while it rides you. The slowest 1% of frames stay above 160.

Related: [[What is left]]
