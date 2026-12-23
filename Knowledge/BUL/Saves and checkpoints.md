# Saves and checkpoints

- **Every chapter** saves when you enter it.
- **Mid-chapter checkpoints** exist in the [[Baba Roga level]] and the [[Dancing Lady level]], alone only. You come back at the nearest safe spot, never exactly where you were.
- **Palace progress** in the [[Drekavac level]] is only kept in memory. It survives a retry, but not closing the game.
- **Co-op** starts the chapter over. The save is on the leader's PC.

## Files
In Godot's `user://` folder:
- `campaigns/`: campaign saves, two copies each, so a broken write falls back to the older one
- `settings.cfg`: settings
- `profile.cfg`: finished campaigns

Code: `Items/checkpoint_store.gd` (files), `Items/chapter_checkpoint.gd` (mid-chapter), `Items/adventure_inventory.gd` (what is saved).

Test scripts must use a throwaway folder, because `user://` holds real saves. See [[Tests]].

Related: [[Co-op]], [[Story order]]
