"""Joins pictures and sound: blender -b --python join.py -- <pictures folder> <sound.wav> <out> <OGG|MPEG4>"""
import bpy,sys,os
A=[os.path.abspath(p) for p in sys.argv[sys.argv.index('--')+1:][:3]];K=sys.argv[-1]
S=bpy.context.scene;S.render.fps=24;S.render.resolution_x,S.render.resolution_y,S.render.resolution_percentage=1920,1080,100;S.view_settings.view_transform='Standard'
F=sorted(f for f in os.listdir(A[0]) if f.endswith('.png'));S.sequence_editor_create();Q=S.sequence_editor;Q=Q.strips
s=Q.new_image('film',os.path.join(A[0],F[0]),1,1)
for f in F[1:]:s.elements.append(f)
s.frame_final_duration=len(F);Q.new_sound('sound',A[1],2,1);S.frame_start,S.frame_end=1,len(F)
i=S.render.image_settings
if hasattr(i,'media_type'):i.media_type='VIDEO'
i.file_format='FFMPEG';f=S.render.ffmpeg;f.format=K;f.codec='THEORA' if K=='OGG' else 'H264';f.gopsize=15
f.constant_rate_factor='NONE' if K=='OGG' else 'HIGH';f.video_bitrate=12000;f.maxrate=60000;f.minrate=0;f.buffersize=60000
f.audio_codec='VORBIS' if K=='OGG' else 'AAC';f.audio_bitrate=192;f.audio_mixrate=44100;f.audio_channels='STEREO'
S.render.filepath=A[2];S.render.use_file_extension=False;S.render.use_sequencer=True;bpy.ops.render.render(animation=True);print('JOINED',len(F),os.path.getsize(A[2])//1024,'KB')
