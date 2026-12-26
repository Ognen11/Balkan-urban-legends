"""Bakes the clips of the current game model to numpy: world rotation change per bone and joint positions.
blender -b --factory-startup --python dump_old.py -- <glb>"""
import bpy,sys,numpy as np
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.context.scene.render.fps=60; bpy.ops.import_scene.gltf(filepath=sys.argv[-2]); rig=next(o for o in bpy.data.objects if o.type=='ARMATURE'); sc=bpy.context.scene; sc.render.fps=60
for o in bpy.data.objects:
    if o.type=='MESH': o.hide_viewport=True
nm=[b.name for b in rig.data.bones]; R0=np.array([np.array(rig.data.bones[n].matrix_local) for n in nm]); out={'names':np.array(nm),'rest':R0}
print('fps',sc.render.fps,'scale',rig.scale[:],rig.matrix_world.to_euler()[:])
for a in bpy.data.actions:
    rig.animation_data_create(); rig.animation_data.action=a
    if hasattr(rig.animation_data,'action_slot') and a.slots: rig.animation_data.action_slot=a.slots[0]
    s,e=[int(round(x)) for x in a.frame_range]; F=[]
    for f in range(s,e+1): sc.frame_set(f); F.append([np.array(rig.pose.bones[n].matrix) for n in nm])
    F=np.array(F); out[a.name]=F; h=F[...,:3,3][:,[nm.index(x) for x in("Pelvis","Head","Hand.L","Hand.R","Foot.L","Foot.R")]]; print(a.name,s,e,F.shape,'hands y range',h[:,2:4,1].min().round(2),h[:,2:4,1].max().round(2),'pelvis z',h[:,0,2].min().round(2),h[:,0,2].max().round(2))
np.savez_compressed(sys.argv[-1],**out)
