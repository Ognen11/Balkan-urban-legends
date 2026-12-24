import bpy, os
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "renders")
s = bpy.context.scene
s.render.fps = 30
s.render.resolution_x, s.render.resolution_y, s.render.resolution_percentage = 1280, 720, 100
s.view_settings.view_transform = "Standard"
e = s.sequence_editor_create()
strips = e.strips
v = strips.new_movie("v", os.path.join(D, "game.avi"), 1, 1)
a = strips.new_sound("a", os.path.join(D, "game.avi"), 2, 1)
k = 720.0 / v.elements[0].orig_height; v.transform.scale_x = v.transform.scale_y = k; print("SIZE", v.elements[0].orig_width, k)
s.frame_start, s.frame_end = 331, 331 + 474
r = s.render.image_settings
if hasattr(r, "media_type"):
    r.media_type = "VIDEO"
r.file_format = "FFMPEG"
f = s.render.ffmpeg
f.format, f.codec, f.audio_codec = "MPEG4", "H264", "AAC"
f.constant_rate_factor = "NONE"
f.video_bitrate, f.maxrate, f.minrate, f.audio_bitrate = 9000, 12000, 0, 192
s.render.filepath = os.path.join(D, "clip.mp4")
s.render.use_file_extension = False
bpy.ops.render.render(animation=True)
print("MP4 DONE")


