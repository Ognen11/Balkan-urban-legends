import bpy, numpy as np, json
from collections import Counter
o=bpy.data.objects['WeatheredSkin']
names=[g.name for g in o.vertex_groups]; n=len(o.data.vertices)
W=np.zeros((n,len(names)),np.float32)
for v in o.data.vertices:
    for g in v.groups: W[v.index,g.group]=g.weight
dom=np.array(names)[W.argmax(1)]; co=np.array([v.co[:] for v in o.data.vertices])
nog=W.sum(1)==0
out={'n':n,'nogroup':int(nog.sum())}
if nog.any(): out['bbox_nogroup']=[co[nog].min(0).round(3).tolist(),co[nog].max(0).round(3).tolist()]
for g,c in Counter(dom[~nog].tolist()).most_common():
    m=(dom==g)&~nog; out[g]=[c,co[m].min(0).round(3).tolist(),co[m].max(0).round(3).tolist()]
# material slots usage
mi=np.zeros(len(o.data.polygons),int); o.data.polygons.foreach_get('material_index',mi)
out['mat_use']=dict(Counter(mi.tolist())); out['mats']=[m.name for m in o.data.materials]
print('JSON'+json.dumps(out))
