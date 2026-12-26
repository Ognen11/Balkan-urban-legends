# Karakundzula level

Not built yet. The scene holds flat ground, a moon, the player and the [[Karakundzula]] model.

- **Way in:** the trail sign in the [[Drekavac level]].
- **Way out:** a temporary sign beside the creature leads to the [[Dancing Lady level]] (`Multiplayer/karakundzula_placeholder.gd`). In [[Co-op]] only the leader can use it. Remove it once the chapter has a real ending.
- There are no goals, items or checkpoints.
- `Multiplayer/online_chapter.gd` skips this chapter, so friends cannot see or hear each other inside it.

## The village (not in the level yet)

A snowed-in Christmas village on a hill, in `KarakundzulaVillage/village.tscn`. Open `village_preview.tscn` to walk in it. The houses cannot be entered yet.

- The road climbs from the forest in the south, past the houses, to the church at the top.
- **Safe places:** markers in the group `karakundzula_refuge`, with `kind` (`church` or `hearth`) and `radius`. The six houses with lit windows are the hearths.
- **Footprints:** `footprints.gd` keeps every print of every player for the whole night, friends in [[Co-op]] included. The [[Karakundzula]] can read them; the top of the file shows how.
- **Rebuilding:** the scripts in `KarakundzulaVillage/Source` make everything. `build_village.gd` overwrites `village.tscn`, so change the scripts, not the scene.

Related: [[What is left]]
