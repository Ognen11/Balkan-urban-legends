"""Bake rest-pose position and normal maps for the OLD Lady meshes (UV space), so texture
paint can be placed in 3D (cheek, nostril, sash...) and written straight into texture pixels.

blender -b SerbianDancingLady_Revised_base.blend --python lady_bake_maps.py
Writes bake/<mesh>_pos.exr and bake/<mesh>_nrm.exr next to this script.
"""
import bpy, os
HERE = os.path.dirname(os.path.abspath(__file__))
os.makedirs(os.path.join(HERE, 'bake'), exist_ok=True)
sc = bpy.context.scene
sc.render.engine = 'CYCLES'
sc.cycles.samples = 1
sc.cycles.device = 'CPU'
rig = bpy.data.objects['DancingLadyRig']
rig.data.pose_position = 'REST'
SIZES = {'Face and neck': 2048, 'Dress and sash': 2048, 'Hands and feet': 1024}

# The old dress UVs reuse texture space (skirt side panels share texels with the sleeves),
# so the dress gets a unique layout 'UVUnique'; the old colour texture is transferred onto it.
def unique_uvs(o):
    me = o.data
    if 'UVUnique' not in me.uv_layers:
        me.uv_layers.new(name='UVUnique')
    me.uv_layers.active = me.uv_layers['UVUnique']
    me.uv_layers['UVUnique'].active_render = True
    for ob in bpy.context.view_layer.objects:
        ob.select_set(ob == o)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.004)
    bpy.ops.object.mode_set(mode='OBJECT')

def transfer_color(o, size):
    mat = o.material_slots[0].material
    src = [n.image for n in mat.node_tree.nodes if n.type == 'TEX_IMAGE' and n.image and n.image.name.endswith(' color')][0]
    img = bpy.data.images.new(o.name + '_color_unique', size, size, alpha=False)
    tmp = bpy.data.materials.new('bake_col'); tmp.use_nodes = True; nt = tmp.node_tree; nt.nodes.clear()
    uv = nt.nodes.new('ShaderNodeUVMap'); uv.uv_map = 'UVMap'
    tx = nt.nodes.new('ShaderNodeTexImage'); tx.image = src
    em = nt.nodes.new('ShaderNodeEmission'); out = nt.nodes.new('ShaderNodeOutputMaterial')
    nt.links.new(uv.outputs[0], tx.inputs[0]); nt.links.new(tx.outputs[0], em.inputs[0]); nt.links.new(em.outputs[0], out.inputs[0])
    tg = nt.nodes.new('ShaderNodeTexImage'); tg.image = img; nt.nodes.active = tg
    saved = [s.material for s in o.material_slots]
    for s in o.material_slots: s.material = tmp
    sc.view_settings.view_transform = 'Standard'
    bpy.ops.object.bake(type='EMIT')
    img.filepath_raw = os.path.join(HERE, 'bake', o.name.replace(' ', '_') + '_color_orig.png'); img.file_format = 'PNG'; img.save()
    for s, m in zip(o.material_slots, saved): s.material = m

UNIQUE = {'Dress and sash'}
for name, size in SIZES.items():
    o = bpy.data.objects[name]
    if name in UNIQUE:
        unique_uvs(o)
        for ob in bpy.context.view_layer.objects: ob.select_set(ob == o)
        bpy.context.view_layer.objects.active = o
        transfer_color(o, size)
    for kind in ('pos', 'nrm'):
        img = bpy.data.images.new(f'{name}_{kind}', size, size, float_buffer=True, alpha=False)
        tmp = bpy.data.materials.new(f'bake_{kind}'); tmp.use_nodes = True
        nt = tmp.node_tree; nt.nodes.clear()
        geo = nt.nodes.new('ShaderNodeNewGeometry')
        em = nt.nodes.new('ShaderNodeEmission'); out = nt.nodes.new('ShaderNodeOutputMaterial')
        nt.links.new(geo.outputs['Position' if kind == 'pos' else 'Normal'], em.inputs['Color'])
        nt.links.new(em.outputs[0], out.inputs[0])
        tn = nt.nodes.new('ShaderNodeTexImage'); tn.image = img; nt.nodes.active = tn
        saved = [s.material for s in o.material_slots]
        for s in o.material_slots:
            s.material = tmp
        for ob in bpy.context.view_layer.objects:
            ob.select_set(ob == o)
        bpy.context.view_layer.objects.active = o
        sc.render.bake.margin = 8
        bpy.ops.object.bake(type='EMIT')
        img.filepath_raw = os.path.join(HERE, 'bake', f'{name}_{kind}.exr'.replace(' ', '_'))
        img.file_format = 'OPEN_EXR'
        img.save()
        for s, m in zip(o.material_slots, saved):
            s.material = m
        print('BAKED', name, kind)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, 'SerbianDancingLady_Revised_uv.blend'), compress=True)
# also export the original colour textures as png for reference/compositing
for im in bpy.data.images:
    if im.name.endswith(' color') and im.size[0] > 0 and not im.name.startswith('Dress'):
        im.filepath_raw = os.path.join(HERE, 'bake', im.name.replace(' ', '_') + '_orig.png')
        im.file_format = 'PNG'
        im.save()
        print('SAVED', im.name)
