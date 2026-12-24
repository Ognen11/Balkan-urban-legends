import bpy
m=bpy.data.materials.new('t'); m.use_nodes=True
x=m.node_tree.nodes.new('ShaderNodeMix'); x.data_type='RGBA'
print('MIXIN',[(i,s.name,s.type,s.enabled) for i,s in enumerate(x.inputs)])
print('MIXOUT',[(i,s.name,s.type,s.enabled) for i,s in enumerate(x.outputs)])
for name in ('WeatheredSkin','Blackthorn','BabaRoga_Staff'):
    mt=bpy.data.materials.get(name)
    if not mt: print('NOMAT',name); continue
    print('MAT',name,[ (n.type,n.name, getattr(getattr(n,'image',None),'name',None)) for n in mt.node_tree.nodes])
    for l in mt.node_tree.links: print('  LINK',l.from_node.name,l.from_socket.identifier,'->',l.to_node.name,l.to_socket.identifier)
o=bpy.data.objects.get('BabaRoga_Staff'); print('STAFFMATS',[s.material.name if s.material else None for s in o.material_slots] if o else None)
