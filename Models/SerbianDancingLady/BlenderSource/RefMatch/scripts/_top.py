import bpy, math, sys, os
from mathutils import Vector
out=sys.argv[sys.argv.index('--')+1:][0]
rig=bpy.data.objects.get('DancingLadyRig')
if rig:
    if rig.animation_data: rig.animation_data.action=None
    for pb in rig.pose.bones: pb.matrix_basis.identity()
sc=bpy.context.scene; sc.render.engine='BLENDER_EEVEE'; sc.render.resolution_x=sc.render.resolution_y=900
try: sc.eevee.taa_render_samples=64
except: pass
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[1].default_value=1.8
w.node_tree.nodes['Background'].inputs[0].default_value=(0.12,0.12,0.135,1)
for o in list(sc.objects):
    if o.type in ('LIGHT','CAMERA'): bpy.data.objects.remove(o)
d=bpy.data.lights.new('k','SUN'); d.energy=2.4; d.angle=0.6; lo=bpy.data.objects.new('k',d); sc.collection.objects.link(lo); lo.rotation_euler=(math.radians(30),0,math.radians(-20))
cd=bpy.data.cameras.new('c'); cd.type='ORTHO'; cd.ortho_scale=0.34
cam=bpy.data.objects.new('c',cd); sc.collection.objects.link(cam); sc.camera=cam
T=Vector((0,0.01,1.64))
for name,pitch,yaw in (('top',89,0),('high',55,0),('highback',55,180),('highside',50,90)):
    p=math.radians(pitch); a=math.radians(yaw)
    dirv=Vector((math.sin(a)*math.cos(p),-math.cos(a)*math.cos(p),math.sin(p)))
    cam.location=T+dirv*3
    cam.rotation_euler=(-dirv).to_track_quat('-Z','Y').to_euler()
    sc.render.filepath=os.path.join(out,f'crown_{name}.png'); bpy.ops.render.render(write_still=True)
print('DONE')
