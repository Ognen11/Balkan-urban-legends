# Tests

Scripts in `tests/`, run one at a time with Godot. Nothing runs them automatically.

```
godot --headless --script res://tests/campaign_saves.gd
```

| Script | Checks | After `--` |
| --- | --- | --- |
| `gameplay_smoke.gd` | General smoke test (add `--fixed-fps 60`) | |
| `campaign_saves.gd` | [[Saves and checkpoints]] | |
| `phase_regressions.gd` | Checkpoints and lines of sight | |
| `level_fairness.gd` | Checkpoints, safe places, notes | `lady` or `baba` |
| `enemy_walks.gd` | Walk clips and sliding feet (add `--fixed-fps 60`) | `lady` or `baba` |
| `forest_trees.gd` | The three kinds of fir and their trunk collision | |
| `hands_one_item.gd` | One item in the hands | |
| `held_quest_items.gd` | Every quest item in the hand | |
| `hiding_items.gd` | [[Hiding]] | picture folder, optional |
| `baba_roga_pot_death.gd` | Pot death, alone | |
| `party_smoke.gd` | [[Co-op]] rooms, voice and calls | |
| `party_tasks.gd` | Shared goals | |
| `party_last_dance.gd` | Co-op ending | |
| `party_two_games.gd`, `party_pot_death.gd` | Two real games talking | `host` or `guest`, folder, port |
| `phone_call_monsters.gd` | Monsters going to a caller | `baba`, `lady` or `drekavac` |
| `ending_controller_subtitles.gd` | Ending, controller, subtitles | |

The files ending in `_shots.gd` take pictures. The `bake_` files build level data and are not tests.

Related: [[What is left]]
