import bpy
for m in bpy.data.materials:
    if m.users==0 or not m.node_tree: continue
    print('MAT',m.name,[(n.type,n.name,(n.image.name if getattr(n,'image',None) else '')) for n in m.node_tree.nodes])
