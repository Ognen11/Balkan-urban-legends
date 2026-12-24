import bpy
import numpy as np
h = bpy.data.objects['BabaRoga_Hair']
me = h.data
print('HAIR verts', len(me.vertices), 'faces', len(me.polygons), 'groups', [g.name for g in h.vertex_groups][:10], len(h.vertex_groups))
sizes = np.zeros(len(me.polygons), int); me.polygons.foreach_get('loop_total', sizes)
print('HAIR face sizes', np.unique(sizes, return_counts=True))
for p in list(me.polygons)[:8]:
    print('HAIR face', list(p.vertices))
co = np.zeros(len(me.vertices) * 3); me.vertices.foreach_get('co', co); co = co.reshape(-1, 3)
print('HAIR first verts', co[:8])
print('HAIR attrs', [(a.name, a.domain, a.data_type) for a in me.attributes])
print('HAIR mods', [m.type for m in h.modifiers], 'parent', h.parent_type, h.parent.name if h.parent else None)
for o in bpy.data.objects:
    if o.type == 'MESH':
        print('OBJ', o.name, len(o.data.vertices), len(o.data.polygons), [m.type for m in o.modifiers], [mt.name for mt in o.data.materials], [u.name for u in o.data.uv_layers])
