# The Last Cry: final chapter (ritual, boss, ending)

Everything for the final quest lives in this folder and is instanced once in
`scenes/DrekavacMountainRitual.tscn` as **`ForgottenSanctuary/RitualSystems`** (local space = the sanctuary).
`scripts/tools/build_mountain_scene.gd` re-adds the instance when the mountain is regenerated.

## Story flow
1. **Village**: map (existing) and the old cross on the church altar (existing pickup, now "Old Cross" with
   Eye/Hand/Heart carved on its back). A torn parish page beside the cross says the cross came from the
   sanctuary and fits a stone up there.
2. **Palace vault**: the Blood of a Dead Drekavac (existing pickup). The alchemist's *Research Note: The Last Cry*
   lies in the same hidden compartment; reading it reveals the Forgotten Sanctuary (and the trail landmarks) on the map.
3. **Return**: the forest grows quiet, the wind rises, distant cries, snapping branches. At the log the creature
   comes out on the village bank, screams and watches the player cross (it never steps onto the log while they are on it).
   Then it comes after them: its own AI follows the player up the mountain at a distance, from cover to cover, and shows
   itself between trees or on a ledge. `shadow_only` keeps it from attacking on this stretch.
4. **Sanctuary**: wind, quieter forest, sounds behind the walls. Nothing attacks.
   Hermit's notes in the shelter and the carving on the altar give the order and the rule:
   *Eye, Hand, Heart; none of them wakes until the beast is near.*
5. **Cross**: hold Interact at the altar - the cross is set into the cross-shaped recess of the headstone and stays there;
   the altar candles light.
6. **Last Cry**: hold Interact - the vial is lifted, uncorked and tipped; the blood fills the basin, runs through the carved
   channels and the floor groove to the circle; a distorted child's cry rolls into the valley.
7. **Lure**: the Drekavac answers from across the river, walks to the nearest log crossing, crosses on the log, runs to the
   trail mouth and climbs the trail (RouteCurve). If it had already followed the player over the river it answers and comes
   from where it is (`_route_from_here`). The player hears it come closer and may see it stop and scream on the
   switchbacks.
8. **Hunt**: it enters through the gate and hunts the player (navigation mesh). Guardians can only be woken now
   (Eye -> Hand -> Heart; wrong order resets with a groan). Waking one is loud: the creature comes to interrupt.
9. **Binding**: when all three are awake the circle fills with blood (about 7 s) and pulls at the creature; inside the filled
   circle it is bound.
10. **Kill**: dragged to the centre, three escape attempts, the cross begins to shine, blood burns through the channels, the
    guardians flare, the creature rises for its last cry, the final pulse, it collapses, chars and crumbles into ash and smoke.
11. **Dawn**: silence, the mist thins, wind softens, birds, sunrise over the valley; the camera drifts to the viewpoint,
    fade, **DREKAVAC** / *The Last Cry*, credits (`ui/credits.txt`), main scene.

## Fairness rules of the hunt
- Hunting speed 4.2 / 4.6 / 5.0 / 5.4 m/s by guardians awake (sprint is 7 m/s).
- Every attack has a 0.6 s wind-up (stops, eyes redden, growl) before a 0.85 s lunge. A hit knocks the player down for
  20 damage and interrupts the current action; the creature then retreats for 3.6 s. No instant kills.
  (Until Dec 27 it could not climb the platform's steps and its lunge was measured to the wrong point, so it never hit anyone.)
- Out of sight for 3 s it searches the last place and nearby cover; every ~30 s it withdraws behind the walls and comes back
  from another gap.
- The placed cross wards the altar: while the player stands within 3 m of it the creature cannot come closer, but after
  6.5 s of pressure the ward fails for 18 s.
- Hold-to-interact progress is kept when released; a hit halves it (never below the last quarter reached).

## Nodes and scripts (`scripts/`)
| Node | Script | Role |
|---|---|---|
| AltarRitual (+ CrossSocket, BloodBasin, BloodChannels, RitualEffects, Inscription) | altar_ritual.gd, ritual_readable.gd | cross placement, pouring, blood visuals, cross light |
| RitualPillars/Eye, Hand, HeartPillar | ritual_pillar.gd | keystone mechanism, ember glow in the carving, floor channel |
| BindingCircle (+ BindingZone, ActivationEffects) | binding_circle.gd | ring/spoke blood, mist, trap test `contains()` |
| Gameplay/RitualManager (+ Channel) | ritual_manager.gd, ritual_channel.gd | flow, order check, save/restore, hold-to-interact HUD |
| Gameplay/BossEncounterManager | boss_encounter_manager.gd | lure route, hunt, ward, pull, bind |
| Gameplay/QuestTriggers/* | ritual_quest_tracker.gd, sanctuary_atmosphere.gd, world_clue_spawner.gd, return_journey_director.gd | objectives, arrival mood, notes, return journey |
| Audio/DrekavacAudio | drekavac_audio.gd | creature steps, breath, growls |
| Cinematics/* | summoning_sequence.gd, binding_sequence.gd, death_sequence.gd, ending_sequence.gd, ending_titles.gd, ritual_cinematic.gd | Last Cry, kill, dawn, titles |
| - | ritual_state.gd (`RitualState`), ritual_fx.gd (`RitualFX`) | flags, shared helpers |

The level's Drekavac is driven through a small hook added to `Models/Drekavac/drekavac_ai.gd`
(`director`, `director_motion`, `director_kinematic`); the AI also frees itself for good once
`drekavac_ritual/drekavac_defeated` is set.

## Saved state
All in `AdventureInventory.world_flags` (prefix `drekavac_ritual/`), saved with the existing checkpoint at every major step:
cross_collected, blood_collected, instructions_read, sanctuary_discovered, cross_placed, blood_poured, drekavac_summoned,
lure_stage (0..3), pillar_progress (0..3), binding_circle_active, drekavac_trapped, drekavac_defeated, ending_unlocked,
bridge_encounter_done. A death retry rebuilds the encounter: the player wakes at `GameplayAnchors/RitualStartPoint`,
the creature resumes from the stage it had reached (village / trail / shelter / outside the walls), placed items stay placed,
the vial stays consumed. The project has no save-to-disk; quitting the game restarts the chapter from the level start.

## Changed shared files (originals in `C:\Games\Balkan_Urban_Legends\Backups\final_ritual_2026-12-20\`)
`Models/Drekavac/drekavac_ai.gd` (director hook, permanent death), `Items/adventure_menu.gd` and `character_body_3d.gd`
(cross/blood descriptions), `Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_state.gd` (blood description),
`Items/metal_cross.tscn` (carved back decal), `Items/metal_cross_pickup.tscn` (name, message),
`Models/DrekavacCamp/drekavacoldbigruin/scenes/PalaceRuins.tscn` (research note), `SFX/world_audio.gd` (ambience_scarcity),
`Models/DrekavacCamp/camp_objectives.gd` (palace hint, hand-over), `DrekavacTerrainData/night_sky.gdshader` (optional dawn,
off by default), `scenes/DrekavacMountainRitual.tscn` (instance), `scripts/tools/build_mountain_scene.gd`, `scripts/mountain_ritual.gd`.

## Assets
- `audio/rt_*.wav`: synthesised by `tools/gen_ritual_audio.py`; creature cries/growls processed from the game's own Drekavac
  recordings (SFX/DrekavacSFX, Models/Drekavac).
- `textures/`: generated by `tools/gen_ritual_textures.py` (all 1K or smaller): symbol embers that match the pillar carvings,
  the carved cross back, blood channel decal, smoke and ash sprites.
- `shaders/mr_blood_flow.gdshader` (liquid running along a groove), `shaders/mr_creature_dissolve.gdshader` (charring/crumbling).
- Reused in place: chemistry-set vial meshes and blood/glass materials (palace), metal cross model, candle flame, palace stone sounds.

## Testing
`tools/test_final_quest.tscn` plays the chapter in the real level with the real player controller (see the script header);
`C:\Games\Balkan_Urban_Legends\Run final quest test.bat` runs it and writes `tmp\final_quest\log.txt` and screenshots.
