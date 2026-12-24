import bpy, numpy as np
o=bpy.data.objects['Face and neck']; me=o.data
co=np.array([v.co[:] for v in me.vertices])
mi=[i for i,m in enumerate(me.materials) if m and m.name=='Mouth interior'][0]
mv=set()
for p in me.polygons:
    if p.material_index==mi: mv.update(p.vertices)
mv=np.array(sorted(mv)); print('mouth interior verts',len(mv),'bbox',co[mv].min(0).round(4),co[mv].max(0).round(4))
sel=(np.abs(co[:,0])<0.002)&(co[:,2]>1.485)&(co[:,2]<1.52)&(co[:,1]<-0.06)
for i in np.argsort(co[sel][:,2]): print('V',co[sel][i].round(4), 'interior' if np.where(sel)[0][i] in set(mv.tolist()) else '')
# groups
print('VG',[g.name for g in o.vertex_groups])
