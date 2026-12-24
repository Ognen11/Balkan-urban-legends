"""Orthographic renders framed exactly like the reference images.
blender -b BabaRoga_Head_RefMatch.blend --python head_render.py -- ROOT PREFIX [lo|hi]"""
import bpy, sys, os, math, numpy as np
from mathutils import Vector
argv=sys.argv[sys.argv.index('--')+1:]; ROOT=argv[0]; PRE=argv[1]; WHICH=argv[2] if len(argv)>2 else 'lo'
S=0.00024; VB=1485.0
sc=bpy.context.scene
hi=bpy.data.objects['BabaRoga_Head_HighRes']; lo=bpy.data.objects['BabaRoga_Head']
hi.hide_render=(WHICH!='hi'); lo.hide_render=(WHICH=='hi'); hi.hide_set(False)
sc.render.engine='BLENDER_EEVEE'
sc.render.resolution_x=sc.render.resolution_y=int(argv[3]) if len(argv)>3 else 1254
try: sc.view_settings.view_transform='Standard'
except: pass
w=bpy.data.worlds.new('w'); sc.world=w
try: w.use_nodes=True
except: pass
bg=w.node_tree.nodes['Background']; bg.inputs[0].default_value=(0.29,0.255,0.245,1); bg.inputs[1].default_value=1.0
for o in list(bpy.data.objects):
    if o.type in('LIGHT','CAMERA'): bpy.data.objects.remove(o)
ctr=Vector((0,0,(VB-627)*S))
def light(name,d,energy,size):
    l=bpy.data.lights.new(name,'AREA'); l.energy=energy; l.size=size
    o=bpy.data.objects.new(name,l); sc.collection.objects.link(o); o.location=ctr+Vector(d)
    o.rotation_euler=(ctr-o.location).to_track_quat('-Z','Y').to_euler()
light('key',(-0.5,-0.8,0.5),18,1.2); light('fill',(0.7,-0.5,0.0),6,1.5); light('rim',(0.3,0.9,0.5),10,1.0)
cd=bpy.data.cameras.new('c'); cd.type='ORTHO'; cd.ortho_scale=1254*S
cam=bpy.data.objects.new('c',cd); sc.collection.objects.link(cam); sc.camera=cam
for name,az in (('front',0),('side',90),('threequarter',35),('threequarter_r',-35),('back',180)):
    a=math.radians(az); d=Vector((math.sin(a),-math.cos(a),0))
    cam.location=ctr+d*1.0; cam.rotation_euler=(ctr-cam.location).to_track_quat('-Z','Y').to_euler()
    sc.render.filepath=os.path.join(ROOT,'renders',f'{PRE}_{name}.png'); bpy.ops.render.render(write_still=True)
print('done renders')
