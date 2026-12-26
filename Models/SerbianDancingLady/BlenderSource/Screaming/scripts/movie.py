"""Joins the filmed moves into one mp4. blender -b --factory-startup --python movie.py"""
import bpy,os
R=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),'renders'); O=os.path.join(os.path.dirname(R),'review','4_moves.mp4'); sc=bpy.context.scene; ed=sc.sequence_editor_create(); st=ed.strips; f=1
NAMES={'1_dance':'Dance','2_stare':'Stare','3_scream':'Scream','4_scream_close':'Scream, close','5_walk':'Walk','6_chase':'Chase','7_grab':'Grab','8_throw':'Roof throw'}
for d in sorted(os.listdir(R+'/film')):
    p=f'{R}/film/{d}'; fs=sorted(os.listdir(p)); s=st.new_image(d,p+'/'+fs[0],1,f); [s.elements.append(x) for x in fs[1:]]
    t=st.new_effect(name='t'+d,type='TEXT',channel=2,frame_start=f,length=len(fs)); t.text=NAMES[d]; t.font_size=26; t.location=(.5,.06); f+=len(fs)
sc.frame_start,sc.frame_end=1,f-1; sc.render.fps=30; sc.render.resolution_x,sc.render.resolution_y=640,720; sc.render.resolution_percentage=100; sc.view_settings.view_transform='Standard'; im=sc.render.image_settings
if hasattr(im,'media_type'): im.media_type='VIDEO'
im.file_format='FFMPEG'; ff=sc.render.ffmpeg; ff.format='MPEG4'; ff.codec='H264'; ff.constant_rate_factor='HIGH'; sc.render.filepath=O; bpy.ops.render.render(animation=True); print('MOVIE',f-1,'frames',os.path.getsize(O)//1024,'KB')
