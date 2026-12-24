import bpy, json, sys, numpy as np
from mathutils import Vector
out=sys.argv[sys.argv.index('--')+1]
rig=bpy.data.objects['BabaRogaRig']
R={'rig_matrix':[list(r) for r in rig.matrix_world],'pose_position':rig.data.pose_position,
   'action':rig.animation_data.action.name if rig.animation_data and rig.animation_data.action else None}
bones={}
for b in rig.data.bones:
    pb=rig.pose.bones[b.name]
    bones[b.name]={'head':[round(v,4) for v in b.head_local],'tail':[round(v,4) for v in b.tail_local],'parent':b.parent.name if b.parent else None,
                   'roll_mat_z':[round(v,3) for v in b.matrix_local.to_3x3().col[2]],
                   'pose_rot':[round(v,4) for v in pb.rotation_quaternion] if pb.rotation_mode=='QUATERNION' else [round(v,4) for v in pb.rotation_euler],
                   'rot_mode':pb.rotation_mode,'pose_loc':[round(v,4) for v in pb.location],'pose_scale':[round(v,3) for v in pb.scale]}
R['bones']=bones
meshes={}
for o in bpy.data.objects:
    if o.type!='MESH' or o.parent!=rig: continue
    me=o.data; n=len(me.vertices)
    co=np.zeros(n*3); me.vertices.foreach_get('co',co); co=co.reshape(-1,3)
    names=[g.name for g in o.vertex_groups]
    W=np.zeros((n,len(names)),np.float32)
    for v in me.vertices:
        for g in v.groups: W[v.index,g.group]=g.weight
    dom=W.argmax(1)
    info={'n':n,'bbox':[co.min(0).round(4).tolist(),co.max(0).round(4).tolist()],'mw':[list(map(lambda x:round(x,4),r)) for r in o.matrix_world]}
    per={}
    for gi,gn in enumerate(names):
        sel=(dom==gi)&(W[:,gi]>0)
        if sel.sum()>0: per[gn]=[int(sel.sum()),co[sel].min(0).round(3).tolist(),co[sel].max(0).round(3).tolist()]
    info['dominant']=per
    meshes[o.name]=info
R['meshes']=meshes
json.dump(R,open(out,'w'),indent=1)
