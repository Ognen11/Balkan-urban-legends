import bpy, sys
from mathutils import Vector
out=[]
for o in bpy.data.objects:
    s=f"{o.name} type={o.type} parent={o.parent.name if o.parent else None} loc={tuple(round(c,3) for c in o.location)} rot={tuple(round(c,3) for c in o.rotation_euler)} scale={tuple(round(c,3) for c in o.scale)} coll={[c.name for c in o.users_collection]}"
    if o.type=='MESH':
        s+=f" verts={len(o.data.vertices)} faces={len(o.data.polygons)} mats={[m.name if m else None for m in o.data.materials]} mods={[m.type for m in o.modifiers]} vgroups={len(o.vertex_groups)} uv={[u.name for u in o.data.uv_layers]} colattr={[a.name for a in o.data.color_attributes]}"
        bb=[o.matrix_world@Vector(c) for c in o.bound_box]; s+=f" zmin={min(v.z for v in bb):.3f} zmax={max(v.z for v in bb):.3f}"
    out.append(s)
rig=[o for o in bpy.data.objects if o.type=='ARMATURE'][0]
out.append('bones: '+', '.join(b.name for b in rig.data.bones))
for n in ('Head','Neck','Chest','Spine','Jaw','Eye_L','Eye_R'):
    b=rig.data.bones.get(n)
    if b: out.append(f"{n}: head={tuple(round(c,3) for c in b.head_local)} tail={tuple(round(c,3) for c in b.tail_local)} parent={b.parent.name if b.parent else None}")
for m in bpy.data.materials:
    if m.node_tree:
        out.append(f"mat {m.name}: "+', '.join(sorted(set(n.type for n in m.node_tree.nodes))))
for im in bpy.data.images: out.append(f"img {im.name} {im.filepath} packed={bool(im.packed_file)} size={tuple(im.size)}")
print('\n'.join('INSPECT '+l for l in out))
