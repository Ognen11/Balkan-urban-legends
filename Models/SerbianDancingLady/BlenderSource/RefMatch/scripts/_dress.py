import bpy, bmesh, numpy as np
o=bpy.data.objects['Dress and sash']; me=o.data
print('mats',[m.name if m else None for m in me.materials], 'uv',[u.name for u in me.uv_layers], 'mods',[(m.type,m.name) for m in o.modifiers])
print('vg',[g.name for g in o.vertex_groups])
co=np.array([v.co[:] for v in me.vertices]); print('nv',len(co),'bounds',co.min(0),co.max(0))
mi=np.array([p.material_index for p in me.polygons]); print('faces per mat',np.bincount(mi))
for k in range(len(me.materials)):
    vs=set()
    for p in me.polygons:
        if p.material_index==k: vs.update(p.vertices)
    c=co[list(vs)]; print(k, me.materials[k].name, len(vs), c.min(0).round(3), c.max(0).round(3))
bm=bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table()
seen=set(); comps=[]
for v in bm.verts:
    if v.index in seen: continue
    st=[v]; comp=[]; seen.add(v.index)
    while st:
        x=st.pop(); comp.append(x.index)
        for e in x.link_edges:
            y=e.other_vert(x)
            if y.index not in seen: seen.add(y.index); st.append(y)
    comps.append(comp)
comps.sort(key=len,reverse=True)
for c in comps[:15]:
    cc=co[c]; print('island',len(c),cc.min(0).round(3),cc.max(0).round(3))
print('n islands',len(comps))
for m in me.materials:
    print(m.name,[ (n.type, getattr(n,'image',None) and n.image.filepath) for n in m.node_tree.nodes if n.type in('TEX_IMAGE','BSDF_PRINCIPLED')])
rig=bpy.data.objects['DancingLadyRig']
for b in rig.data.bones:
    if any(k in b.name for k in ('Arm','Clav','Hand','Cuff','Chest','Spine','Pelvis','Skirt','Thigh')): print(b.name, tuple(round(x,3) for x in b.head_local), tuple(round(x,3) for x in b.tail_local))
