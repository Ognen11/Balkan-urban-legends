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

## Videos
Three more videos arrive from the same unknown number while the player breaks gramophones: after the first, after half of them, and after the second to last (1st, 3rd and 5th when alone). Each comes 14 to 20 s after the hit.

1. **34 m away:** she dances, then the camera leaves her and finds the player.
2. **15 m away:** she stands and watches the player, then turns round to the camera: her head first, over the shoulder, then the rest of her.
3. **Right behind them, LIVE:** the player's own back, and her hand.

- They are filmed live by a second camera in the level, where the player is standing. A new model or face for her shows up in them by itself.
- **Fairness:** no video arrives or starts while she is hunting or near. If she comes near during one, it breaks into static and stays new. The player can walk away or fold the phone at any time.
- In [[Co-op]] everyone gets them on their own phone and sees their own back. Nothing is sent to the others.
- Watched videos are kept in the checkpoint.

## Where it lives
- In the hand: `Models/Phone/held_phone.gd`
- Screen: `Models/Phone/phone_screen.gd`
- Video message: `Models/Phone/phone_video.gd`, `Models/Phone/phone_video_cutscene.gd`
- Later videos: `Models/Phone/phone_clips.gd` (when), `Models/Phone/clip_camera.gd` (what is filmed), `Models/Phone/clip_turn.gd` (how she turns round), `tools/video/phone_clip_sounds.py` (sound)
- Calls: `Multiplayer/phone_calls.gd`

Every goal goes through `set_objective_text()` in `character_body_3d.gd`, so new goals show up on the phone by themselves.

Related: [[Health and sanity]], [[Blender models]]
