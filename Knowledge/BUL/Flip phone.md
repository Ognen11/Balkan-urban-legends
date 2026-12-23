# Flip phone

An in-world phone that replaced the objectives panel in the corner of the screen. T takes it out. Look down to read it, then point and click.

## Tasks
Shows the current goal and everything finished. In [[Co-op]], what one player does moves the goals on for everyone.

## Calls
- Between party members only, at any distance and at full volume.
- Calling needs **at least 50 sanity** and costs the caller **30**.
- The monster sets off for the spot the caller dialed from.
- Hold push to talk to speak. Folding the phone hangs up.
- An unanswered call stops after 25 s.

## Video message
At the start of the [[Dancing Lady level]] the phone comes up by itself and plays a video. The player cannot use it, or be called, until it is put away. See [[Cutscenes]].

## Where it lives
- In the hand: `Models/Phone/held_phone.gd`
- Screen: `Models/Phone/phone_screen.gd`
- Video message: `Models/Phone/phone_video.gd`, `Models/Phone/phone_video_cutscene.gd`
- Calls: `Multiplayer/phone_calls.gd`

Every goal goes through `set_objective_text()` in `character_body_3d.gd`, so new goals show up on the phone by themselves.

Related: [[Health and sanity]], [[Blender models]]
