"""Concept renders for revised old models.
blender -b file.blend --python render_concepts.py -- OUTDIR PREFIX HIDE_CSV FACE_X,FACE_Y,FACE_Z HEADBONE [full|face|all]
FACE_* is a rest-space point on the face; it is carried through the head bone's pose so
close-ups frame the face in the saved pose."""
import bpy, sys, math, os
from mathutils import Vector, Matrix
argv=sys.argv[sys.argv.index('--')+1:]
outdir, prefix = argv[0], argv[1]
hide=[h for h in argv[2].split(',') if h]
face_rest=Vector([float(v) for v in argv[3].split(',')])
headbone=argv[4]; mode=argv[5] if len(argv)>5 else 'all'
posemode=argv[6] if len(argv)>6 else 'pose'
os.makedirs(outdir,exist_ok=True)
sc=bpy.context.scene
for o in list(bpy.data.objects):
    if o.type in('LIGHT','CAMERA'): bpy.data.objects.remove(o); continue
    if o.name in hide or any(c.name=='glTF_not_exported' for c in o.users_collection): o.hide_render=True
rig=[o for o in bpy.data.objects if o.type=='ARMATURE'][0]
if posemode=='rest': rig.data.pose_position='REST'
elif posemode.startswith('frame'): bpy.context.scene.frame_set(int(posemode[5:]))
pb=rig.pose.bones[headbone]; b=rig.data.bones[headbone]
M=rig.matrix_world@pb.matrix@b.matrix_local.inverted()
face=M@face_rest
fwd=(M.to_3x3()@Vector((0,-1,0))).normalized()
dg=bpy.context.evaluated_depsgraph_get()
pts=[]
for o in bpy.data.objects:
    if o.type=='MESH' and not o.hide_render:
        e=o.evaluated_get(dg)
        for c in e.bound_box: pts.append(o.matrix_world@Vector(c))
mn=Vector([min(p[i] for p in pts) for i in range(3)]); mx=Vector([max(p[i] for p in pts) for i in range(3)])
ctr=(mn+mx)/2; h=mx.z-mn.z
sc.render.engine='BLENDER_EEVEE'
try: sc.eevee.use_raytracing=True
except: pass
w=bpy.data.worlds.new('rw'); sc.world=w; w.use_nodes=True
bg=w.node_tree.nodes['Background']; bg.inputs[0].default_value=(0.035,0.034,0.036,1); bg.inputs[1].default_value=1.0
try: sc.view_settings.view_transform='AgX'; sc.view_settings.look='AgX - Medium High Contrast'
except: pass
def light(name,loc,energy,size,color,target):
    l=bpy.data.lights.new(name,'AREA'); l.energy=energy; l.size=size; l.color=color
    o=bpy.data.objects.new(name,l); sc.collection.objects.link(o); o.location=loc
    o.rotation_euler=(target-Vector(loc)).to_track_quat('-Z','Y').to_euler(); return o
L=[light('key',ctr+Vector((-1.4,-2.0,1.5)),320,1.2,(1,.92,.82),ctr),
   light('fill',ctr+Vector((2.0,-1.4,0.2)),70,2.5,(.75,.82,1),ctr),
   light('rim',ctr+Vector((0.8,2.2,1.6)),260,1.0,(1,.95,.9),ctr)]
cd=bpy.data.cameras.new('cam'); cam=bpy.data.objects.new('cam',cd); sc.collection.objects.link(cam); sc.camera=cam
def shot(name,az,target,dist,lens,fwdv=Vector((0,-1,0)),up=0.05):
    cd.lens=lens; a=math.radians(az)
    f=Vector((fwdv.x,fwdv.y,0)).normalized() if fwdv.xy.length>1e-4 else Vector((0,-1,0))
    side=Vector((-f.y,f.x,0))
    d=(f*math.cos(a)+side*math.sin(a)).normalized()
    cam.location=target+d*dist+Vector((0,0,up*dist))
    cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
    sc.render.filepath=os.path.join(outdir,f'{prefix}_{name}.png')
    bpy.ops.render.render(write_still=True)
if mode in('full','all'):
    sc.render.resolution_x=1000; sc.render.resolution_y=1400
    fd=h*2.0
    for n,az in(('front',0),('threequarter',-35),('side',-90),('back',180)): shot(n,az,ctr,fd,50)
if mode in('face','all'):
    sc.render.resolution_x=1100; sc.render.resolution_y=1100
    # re-aim lights at the face
    for o,off in zip(L,[Vector((-0.6,-0.9,0.7)),Vector((0.9,-0.6,0.05)),Vector((0.4,0.8,0.6))]):
        o.location=face+off; o.rotation_euler=(face-o.location).to_track_quat('-Z','Y').to_euler()
    L[0].data.energy=60; L[1].data.energy=12; L[2].data.energy=40
    for n,az in(('face_front',0),('face_threequarter',-35),('face_side',-90)): shot(n,az,face,0.95,85,fwd,0.0)
