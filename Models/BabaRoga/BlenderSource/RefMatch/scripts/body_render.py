"""blender -b BabaRoga_RefMatch.blend --python body_render.py -- ROOT PREFIX [full|face|all]"""
import bpy, sys, os, math
from mathutils import Vector
argv=sys.argv[sys.argv.index('--')+1:]; ROOT=argv[0]; PRE=argv[1]; MODE=argv[2] if len(argv)>2 else 'all'
out=os.path.join(ROOT,'renders'); os.makedirs(out,exist_ok=True)
sc=bpy.context.scene
for o in list(bpy.data.objects):
    if o.type in('LIGHT','CAMERA'): bpy.data.objects.remove(o)
for o in bpy.data.objects:
    if any(c.name=='glTF_not_exported' for c in o.users_collection) or o.name=='BabaRoga_Head_HighRes': o.hide_render=True
dg=bpy.context.evaluated_depsgraph_get()
pts=[]
for o in bpy.data.objects:
    if o.type=='MESH' and not o.hide_render:
        for c in o.evaluated_get(dg).bound_box: pts.append(o.matrix_world@Vector(c))
mn=Vector([min(p[i] for p in pts) for i in range(3)]); mx=Vector([max(p[i] for p in pts) for i in range(3)])
ctr=(mn+mx)/2; h=mx.z-mn.z
rig=bpy.data.objects['BabaRogaRig']; hb=rig.pose.bones['Head']
face=rig.matrix_world@(hb.matrix@Vector((0,0,0)))+Vector((0,-0.09,0.06))
sc.render.engine='BLENDER_EEVEE'
try: sc.view_settings.view_transform='AgX'; sc.view_settings.look='AgX - Base Contrast'
except: pass
w=bpy.data.worlds.new('rw'); sc.world=w
try: w.use_nodes=True
except: pass
bg=w.node_tree.nodes['Background']; bg.inputs[0].default_value=(0.20,0.18,0.17,1); bg.inputs[1].default_value=0.9
def light(name,loc,energy,size,target):
    l=bpy.data.lights.new(name,'AREA'); l.energy=energy; l.size=size
    o=bpy.data.objects.new(name,l); sc.collection.objects.link(o); o.location=loc
    o.rotation_euler=(target-Vector(loc)).to_track_quat('-Z','Y').to_euler(); return o
L=[light('key',ctr+Vector((-1.4,-2.0,1.5)),300,1.2,ctr),light('fill',ctr+Vector((2.0,-1.4,0.2)),90,2.5,ctr),light('rim',ctr+Vector((0.8,2.2,1.6)),220,1.0,ctr)]
cd=bpy.data.cameras.new('cam'); cam=bpy.data.objects.new('cam',cd); sc.collection.objects.link(cam); sc.camera=cam
def shot(name,az,target,dist,lens,up=0.05):
    cd.lens=lens; a=math.radians(az); d=Vector((math.sin(a),-math.cos(a),0))
    cam.location=target+d*dist+Vector((0,0,up*dist)); cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
    sc.render.filepath=os.path.join(out,f'{PRE}_{name}.png'); bpy.ops.render.render(write_still=True)
if MODE in('full','all'):
    sc.render.resolution_x=900; sc.render.resolution_y=1300
    for n,az in(('front',0),('threequarter',35),('side',90),('back',180),('threequarter_r',-35)): shot(n,az,ctr,h*2.3,50,0.08)
if MODE in('face','all'):
    sc.render.resolution_x=sc.render.resolution_y=1000
    for o,off in zip(L,[Vector((-0.6,-0.9,0.7)),Vector((0.9,-0.6,0.05)),Vector((0.4,0.8,0.6))]):
        o.location=face+off; o.rotation_euler=(face-o.location).to_track_quat('-Z','Y').to_euler()
    L[0].data.energy=60; L[1].data.energy=18; L[2].data.energy=40
    for n,az in(('face_front',0),('face_threequarter',35),('face_side',90)): shot(n,az,face,1.0,85,0.0)
    hand=rig.matrix_world@(rig.pose.bones['Hand_R'].matrix@Vector((0,0,0)))
    shot('hands',30,hand,0.9,85,0.25)
print('done renders')
