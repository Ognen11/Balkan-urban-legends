# Visual upgrade (Dec 27-28, 2026)

Measured on Nikola's RTX 5070 Laptop, 1920x1080, Godot 4.7.2, D3D12, vsync off.
Originals: `C:\Games\Balkan_Urban_Legends\Backups\visual_upgrade_2026-12-27\` (4 files).

## What it does
**Drekavac only (Nikola, Dec 28).** `game_settings.gd` creates the upgrade only in a level that has a `FirForest`. Baba Roga and the city look
and cost exactly what they did before, and their settings menu does not show the new options. When Drekavac closes, `_exit_tree()` puts the shared
materials, debanding and skin quality back.

Everything runs from `optimization/graphics/visual_upgrade/visual_upgrade.gd`, which `UI/game_settings.gd` creates when the Drekavac level starts.
**No scene file was changed, so the editor view looks as before. The effects appear only in the running game.**

| Part | How | Presets |
|---|---|---|
| Moonlight + soft shadows | Forest level, only when Sky3D has both its lights off (midnight). Comes from the moon the sky shader paints | all |
| Cheap moon shadows | The 4-triangle distant card of each fir casts the shadow instead of the 31-71k triangle model | all |
| Planar reflection | River only. Mirrored camera draws just firs, logs and sky, small, every 2nd frame, off when no water is on screen | High, Ultra |
| Volumetric light | Flashlight beam, moon, palace light shafts | High, Ultra |
| Colour grade | 24^3 LUT | all |
| Vignette | One blended quad, no screen copy | all |
| Glow | Flames, moon glint | Medium and up |
| Ambient occlusion | SSAO tuned; AO baked into five terrain textures; AO channel of ARM textures now used | SSAO: High, Ultra |
| Subsurface scattering | Skin of creatures and players; translucent leaves, needles, grass and wax | skin: High, Ultra; leaves: all |
| Particles | Floating dust, falling fir needles (not indoors) | Medium and up |
| Flashlight | Lens pattern, softer shadow edge | all |
| Debanding | Removes colour steps in dark skies | all |

New options in Settings > Graphics: Water reflections (planar), Glow, Colour grade, Vignette, Skin light scattering.
Preset version is now 7. Drekavac has its own volumetric switch (`light_beams`, on for High and Ultra); the shared `volumetric_fog` is as it was before.

## Darkness (Dec 28)
Nikola wants the game darker, because it is a horror game. The line `DARKNESS` at the top of `visual_upgrade.gd` sets it
(moon, ambient, fog, exposure; smaller = darker): moon 4.2 -> 2.0, ambient x0.7, mist x0.45, flashlight and candles unchanged.
The pictures and costs below were taken before this change. It has not been seen on the real GPU yet.

## Terrain textures
Gray rocks, riverbank and the **rocky trail** used completely flat normal maps with uniform roughness. They and leaf gravel got new
normal + roughness + AO maps made from their own height data. Forest ground keeps its normal map and got AO.
Files: `Textures/ground/detail/*_normal_roughness_ao.res`.
Terrain3D reads AO from the LENGTH of the normal, so AO costs no extra texture read. Mips are built per channel, because plain
mipmapping shortens normals and would darken the distance.

## GPU cost, before -> after (ms)
| Place | High | Ultra |
|---|---|---|
| Dense forest | 9.8 -> 11.6 | 13.6 -> 14.2 |
| River | 5.1 -> 6.1 | 10.7 -> 11.2 |
| Camp | 4.5 -> 6.3 | 11.3 -> 12.7 |
| Palace gate | 5.3 -> 6.9 | 11.0 -> 11.8 |
| Meadow | 6.4 -> 8.1 | 12.6 -> 14.6 |
| Palace hall | - | 8.5 -> 7.2 |

Low, meadow: 2.0 -> 2.4. Medium, river: 2.3 -> 3.0. High river, palace and meadow are from earlier runs the same night.
Single parts: moon 0.7-1.5 (of which shadows 0.5-0.9), volumetric 0.15-0.45, glow 0.2-0.4, all others within measuring noise (about 0.2).

## Lessons
- Full fir models in the moon's shadow map cost 2.9 ms in dense forest; the cards cost 0.5 ms and look the same on the ground.
  Render layer 17 = detailed firs, 18 = shadow cards, 19 = things the river reflects. Firs are no longer on layer 1.
- SDFGI is skipped in the night forest: it cost 1.3-3.5 ms and made the ground pitch black, because it replaces the ambient light.
- SSAO (there before) costs 1.3-2.2 ms. Low and medium quality measure the same.
- Compare effects by switching them on and off in short turns. The laptop GPU changes its clock speed, so separate runs differ by 1 ms.

## Test it
`optimization/benchmark/run_visual_compare.bat` (about 2 minutes, closes by itself). Reads `tmp\visual_upgrade\config.json`,
writes pictures and `cost.json` to `tmp\visual_upgrade\out\`.

## Not checked
- Playing with it: the tests use fixed cameras.
- Skin scattering on the creatures: they were hidden in the tests.
- The dawn after the final ritual together with the new moon. The ending dims every light that is on to 30%, the moon included.
