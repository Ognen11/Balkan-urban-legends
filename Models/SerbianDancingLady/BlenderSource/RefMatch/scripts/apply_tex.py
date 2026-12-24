"""blender -b IN.blend --python apply_tex.py -- ROOT OUT.blend '{"Material": {"color": "tex.png", "normal_strength": 0.0, "roughness": 0.6}}'"""
import bpy, sys, os, json
argv=sys.argv[sys.argv.index('--')+1:]; ROOT=argv[0]; OUT=argv[1]; P=json.loads(argv[2])
for mn,cfg in P.items():
    m=bpy.data.materials.get(mn)
    if not m: print('missing',mn); continue
    nt=m.node_tree; bsdf=[n for n in nt.nodes if n.type=='BSDF_PRINCIPLED'][0]
    if 'color' in cfg:
        path=os.path.join(ROOT,'textures',cfg['color'])
        texs=[n for n in nt.nodes if n.type=='TEX_IMAGE' and n.image and 'normal' not in n.image.name.lower()]
        if texs: t=texs[0]
        else:
            t=nt.nodes.new('ShaderNodeTexImage'); nt.links.new(t.outputs[0],bsdf.inputs['Base Color'])
        img=bpy.data.images.load(path,check_existing=True); img.reload(); t.image=img
        uv=cfg.get('uv')
        if uv:
            u=nt.nodes.new('ShaderNodeUVMap'); u.uv_map=uv; nt.links.new(u.outputs[0],t.inputs[0])
    if 'normal_strength' in cfg:
        for n in nt.nodes:
            if n.type=='NORMAL_MAP': n.inputs['Strength'].default_value=cfg['normal_strength']
    if 'roughness' in cfg: bsdf.inputs['Roughness'].default_value=cfg['roughness']
    if 'color_value' in cfg:
        for l in list(bsdf.inputs['Base Color'].links): nt.links.remove(l)
        bsdf.inputs['Base Color'].default_value=cfg['color_value']
    print('applied',mn)
bpy.ops.wm.save_as_mainfile(filepath=OUT,copy=True)
