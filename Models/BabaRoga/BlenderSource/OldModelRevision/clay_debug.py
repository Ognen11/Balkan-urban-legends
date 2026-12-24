"""Ortho clay renders of the head in REST pose for measuring. args: OUTDIR PREFIX CX CY CZ SCALE [objs csv]"""
import bpy, sys, os, math
from mathutils import Vector
a=sys.argv[sys.argv.index('--')+1:]
out,pre=a[0],a[1]; c=Vector((float(a[2]),float(a[3]),float(a[4]))); s=float(a[5])
keep=a[6].split(',') if len(a)>6 else ['WeatheredSkin','CloudedEye','AmberIris','DeepShadow','StainedIvory']
sc=bpy.context.scene
rig=[o for o in bpy.data.objects if o.type=='ARMATURE'][0]; rig.data.pose_position='REST'
clay=bpy.data.materials.new('clay'); clay.use_nodes=True
bs=clay.node_tree.nodes['Principled BSDF']; bs.inputs['Base Color'].default_value=(.55,.52,.5,1); bs.inputs['Roughness'].default_value=.6
for o in list(bpy.data.objects):
    if o.type in('LIGHT','CAMERA'): bpy.data.objects.remove(o); continue
    o.hide_render = o.name not in keep
    if o.type=='MESH' and o.name=='WeatheredSkin':
        for sl in o.material_slots: sl.material=clay
sc.render.engine='BLENDER_EEVEE'; sc.render.resolution_x=sc.render.resolution_y=1000
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(.02,.02,.02,1)
l=bpy.data.lights.new('k','SUN'); l.energy=3; lo=bpy.data.objects.new('k',l); sc.collection.objects.link(lo); lo.rotation_euler=(math.radians(50),0,math.radians(-30))
cd=bpy.data.cameras.new('c'); cd.type='ORTHO'; cd.ortho_scale=s; cam=bpy.data.objects.new('c',cd); sc.collection.objects.link(cam); sc.camera=cam
for n,d in (('front',Vector((0,-1,0))),('side',Vector((1,0,0)))):
    cam.location=c+d*2; cam.rotation_euler=(-d).to_track_quat('-Z','Y').to_euler()
    sc.render.filepath=os.path.join(out,f'{pre}_{n}.png'); bpy.ops.render.render(write_still=True)
