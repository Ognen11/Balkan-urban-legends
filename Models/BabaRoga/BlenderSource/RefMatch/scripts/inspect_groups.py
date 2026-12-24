import bpy, numpy as np, sys, json
from collections import Counter
out={}
for o in bpy.data.objects:
    if o.type!='MESH': continue
    names=[g.name for g in o.vertex_groups]; n=len(o.data.vertices)
    if not names: out[o.name]={'n':n}; continue
    W=np.zeros((n,len(names)),np.float32)
    for v in o.data.vertices:
        for g in v.groups: W[v.index,g.group]=g.weight
    dom=np.array(names)[W.argmax(1)]; co=np.array([v.co[:] for v in o.data.vertices])
    c=Counter(dom.tolist()); info={'n':n,'groups':dict(c.most_common(12))}
    mats=[m.name if m else None for m in o.data.materials]; info['mats']=mats
    for g in ('Head','Neck','Jaw','Chest'):
        m=dom==g
        if m.any(): info['bbox_'+g]=[co[m].min(0).round(3).tolist(),co[m].max(0).round(3).tolist()]
    info['bbox']=[co.min(0).round(3).tolist(),co.max(0).round(3).tolist()]
    out[o.name]=info
print('JSON'+json.dumps(out))
