# Balkan Urban Legends

A Godot 4.7 first-person horror game about Balkan legends, playable alone or in co-op for up to four.

This file holds stable decisions, architecture rules and progress summaries. Save decisions here, not
conversations. Details about the game belong in `/knowledge`.

## Session startup

Build context in this order:

1. This file
2. `/knowledge`: start at `Knowledge/BUL/Home.md` and open only the notes the task needs
3. The current code
4. The tests in `tests/`
5. Git history

If a note disagrees with the code, trust the code and fix the note.

## Knowledge

`/knowledge` is the permanent source of truth about the game. It is the Obsidian vault in
`Knowledge/BUL`: short notes joined by `[[links]]`. When finished work changes something a note
describes, update that note in the same commit. Leave notes the user wrote as they are.

## Handovers

`/handovers` is a temporary workspace for session handover files. It is separate from the permanent
knowledge system, and its files are intentionally excluded from version control.

- Never read anything in `/handovers` automatically. It is not part of session startup.
- Read a handover file only when the user provides or references it for the current session.
- A handover is supplemental context. It never overrides explicit user instructions, this file,
  `/knowledge`, or the current code and tests.
- Do not create, update or maintain handover files unless the user asks.

## Working rules

- Use subagents for exploration and research. If a task needs three or more files or multi-file
  analysis, spawn a subagent (Haiku by default) and have it return only summarized insights.
- Work locally. Do not push to GitHub until the user says so.
- Other sessions may be editing this folder. Commit only your own files, by name.
- Check in after each phase of a large task. Show concept pictures before putting new art in the game.
- This is a commercial game: use only licence-safe assets and list them in `CREDITS.md`.

## Architecture

- Chapter order lives in `Multiplayer/party_relay.gd` (`CHAPTERS`, `EXITS`), for solo and co-op alike.
- Autoloads: `Controller` (gamepad), `AdventureInventory` (items, quests, saves), `Party` (co-op),
  `Subtitles`.
- `character_body_3d.gd` is the player in every chapter, through `player.tscn`.
- Every objective goes through `set_objective_text()`, which feeds the flip phone. Do not add a
  separate objectives panel.
- The player holds one item at a time. Anything new that is held must go through `free_hands_for()`.
- In co-op only the leader's game runs the monster. Everyone else receives its position.
- The relay rejects commands it does not know. A new network command also needs relay code, and hosted
  relays must be updated.
- Mid-chapter checkpoints are solo only. In co-op the party starts the chapter over.
- Levels override script defaults, so check the `.tscn` before quoting a speed or a range.

## Progress

As of 2026-12-27:

- Playable: Baba Roga, Drekavac, Karakundzula and Serbian Dancing Lady, with the ending and credits.
- Karakundzula ends at a Christmas table puzzle and the church. It has no checkpoints yet.
- In progress: Blender models for the props in Baba Roga's house.
- Full list: `Knowledge/BUL/What is left.md`.

## Applied Learning

When something fails repeatedly, when the user has to re-explain, or when a workaround is found for a
platform or tool limitation, add a one-line bullet here. Keep each bullet under 15 words. No
explanations. Only add things that will save time in future sessions.

- Godot: `C:\Users\ognje\Desktop\Godot_v4.7.2-stable_win64.exe`. Blender: `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`.
- If `git` is not found, use `C:\Program Files\Git\cmd\git.exe`.
- No system Python; use the one bundled with Blender 5.3.
- Tests must point `AdventureInventory._checkpoint_store.directory` at a throwaway folder, never real saves.
- Set rigs to POSE position before exporting, or every clip exports frozen.
- Keep `use_physical_light_units` off.
- City roads have floor collision only near the player.
- After `Party.leave_game()`, wait for the menu before quitting, or Godot crashes.
- Run `tests/enemy_walks.gd` after changing a rig, walk clip or movement speed.
- Run every test with `scripts/Run-Tests.ps1`; `-Only party` picks by name.
- Connect only methods to Steam signals; a lambda crashes the game on exit.
- Tests that capture the mouse fail with `--headless`; give them a window.
- Terrain3D: use `get_surface_height()`; `get_height()` ignores slopes between whole metres.
- Terrain3D: all textures need the same size and format, and every one needs a normal.
