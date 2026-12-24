import bpy, bmesh, numpy as np
o=bpy.data.objects['Layered hair']; me=o.data
bm=bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table()
# islands
seen=np.zeros(len(bm.verts),bool); isl=[]
for v in bm.verts:
    if seen[v.index]: continue
    st=[v]; seen[v.index]=True; comp=[]
    while st:
        x=st.pop(); comp.append(x.index)
        for e in x.link_edges:
            y=e.other_vert(x)
            if not seen[y.index]: seen[y.index]=True; st.append(y)
    isl.append(comp)
co=np.array([v.co[:] for v in me.vertices])
sz=np.array([len(c) for c in isl]); print('islands',len(isl),'size min/med/max',sz.min(),np.median(sz),sz.max())
for c in isl[:5]:
    p=co[c]; print('ISL',len(c),p.min(0).round(3),p.max(0).round(3))
lens=[co[c][:,2].max()-co[c][:,2].min() for c in isl]; print('zlen med',np.median(lens))
print('faces per island',len(me.polygons)/len(isl), 'mats', [m.name for m in me.materials])
tops=np.array([co[c][np.argmax(co[c][:,2])] for c in isl]); bots=np.array([co[c][np.argmin(co[c][:,2])] for c in isl])
print('top z range',tops[:,2].min(),tops[:,2].max(),'bottom z range',bots[:,2].min(),bots[:,2].max())
print('VG',[g.name for g in o.vertex_groups])
big=sorted([(len(c),i) for i,c in enumerate(isl)],reverse=True)[:8]
for n,i in big:
    p=co[isl[i]]; print('BIG',n,p.min(0).round(3),p.max(0).round(3))
c=isl[0]; print('ORDER',[tuple(co[k].round(3)) for k in c[:6]])
