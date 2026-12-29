# Shared helpers for the mountain ritual Blender builds (Blender coords: Z up, -Y = Godot +Z "front").
import bpy, bmesh, math, random, os
from mathutils import Vector, Matrix, noise
OUT='/home/claude/ognen11/balkan-urban-legends/Models/DrekavacCamp/drekavacmountainritual/models/source'
os.makedirs(OUT,exist_ok=True)
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
def obj_from_bm(bm,name,coll=None):
    me=bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    ob=bpy.data.objects.new(name,me); (coll or bpy.context.scene.collection).objects.link(ob); return ob
def cube(name,size,loc=(0,0,0),bevel=0.0,seg=2,sub=0):
    bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1.0)
    for v in bm.verts: v.co=Vector((v.co.x*size[0],v.co.y*size[1],v.co.z*size[2]))+Vector(loc)
    ob=obj_from_bm(bm,name)
    if bevel>0:
        m=ob.modifiers.new('bev','BEVEL'); m.width=bevel; m.segments=seg; m.limit_method='NONE'
    if sub>0:
        m=ob.modifiers.new('sub','SUBSURF'); m.levels=sub; m.render_levels=sub; m.subdivision_type='SIMPLE'
    return ob
def cyl(name,r,h,loc=(0,0,0),verts=24,r2=None):
    bm=bmesh.new(); bmesh.ops.create_cone(bm,cap_ends=True,cap_tris=False,segments=verts,radius1=r,radius2=r if r2 is None else r2,depth=h)
    for v in bm.verts: v.co+=Vector(loc)
    return obj_from_bm(bm,name)
def apply_all(ob):
    bpy.context.view_layer.objects.active=ob
    for m in list(ob.modifiers):
        try: bpy.ops.object.modifier_apply(modifier=m.name)
        except Exception as e: print('apply fail',m.name,e)
def boolean(ob,cutter,op='DIFFERENCE',apply=True,solver='MANIFOLD'):
    m=ob.modifiers.new('bool','BOOLEAN'); m.operation=op; m.object=cutter
    try: m.solver=solver
    except Exception: m.solver='EXACT'
    if apply:
        bpy.context.view_layer.objects.active=ob; bpy.ops.object.modifier_apply(modifier=m.name)
        bpy.data.objects.remove(cutter,do_unlink=True)
def join(obs,name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs: o.select_set(True)
    bpy.context.view_layer.objects.active=obs[0]; bpy.ops.object.join(); obs[0].name=name; return obs[0]
def remesh(ob,voxel):
    m=ob.modifiers.new('rem','REMESH'); m.mode='VOXEL'; m.voxel_size=voxel; m.use_smooth_shade=False; apply_all(ob)
def displace(ob,strength,scale,seed=0,mid=0.5,ntype='VORONOI'):
    tex=bpy.data.textures.new('n%d'%seed,'CLOUDS' if ntype=='CLOUDS' else 'VORONOI')
    tex.noise_scale=scale
    if ntype=='CLOUDS': tex.noise_depth=3
    m=ob.modifiers.new('disp','DISPLACE'); m.texture=tex; m.strength=strength; m.mid_level=mid; m.texture_coords='GLOBAL' if seed==0 else 'OBJECT'
    apply_all(ob)
def decimate(ob,ratio):
    m=ob.modifiers.new('dec','DECIMATE'); m.ratio=ratio; apply_all(ob)
def smooth(ob,angle=35):
    for p in ob.data.polygons: p.use_smooth=True
    try: ob.data.set_sharp_from_angle(angle=math.radians(angle))
    except Exception: pass
def vertex_masks(ob,ground_z=0.0,moss=0.6,damp_fn=None,chalk_fn=None,ao_cavity=True,seed=1):
    """COLOR_0: R moss, G damp/stain, B occlusion, A = 1-chalk (lime infill in carvings)."""
    me=ob.data
    if 'Col' not in me.color_attributes: me.color_attributes.new('Col','FLOAT_COLOR','POINT')
    ca=me.color_attributes['Col']
    bm=bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table(); bm.normal_update()
    # cavity from vertex normal vs neighbour positions
    cav={}
    for v in bm.verts:
        if not v.link_edges: cav[v.index]=0; continue
        acc=0
        for e in v.link_edges:
            o=e.other_vert(v); d=(o.co-v.co)
            if d.length>1e-6: acc+=v.normal.dot(d.normalized())
        cav[v.index]=acc/len(v.link_edges)   # >0 concave
    mw=ob.matrix_world
    for v in bm.verts:
        p=mw@v.co; n=(mw.to_3x3()@v.normal).normalized()
        hab=p.z-ground_z
        nz=noise.noise(p*1.7+Vector((seed,0,0))); nz2=noise.noise(p*0.6-Vector((0,seed,0)))
        up=max(0.0,n.z)
        m=moss*(max(0,up-0.35)/0.65)*(0.55+0.7*nz2)+0.45*moss*(1-min(1,hab/0.7))*(0.5+0.5*nz)
        c=max(0.0,cav[v.index])
        m+=c*1.2*moss
        d=0.35*(1-min(1,hab/1.4))
        if damp_fn: d=max(d,damp_fn(p,n))
        ao=1.0-0.35*(1-min(1,hab/0.8))-min(0.55,c*2.2)-0.15*max(0.0,-n.z) if ao_cavity else 1.0
        ch=chalk_fn(p,n) if chalk_fn else 0.0
        ca.data[v.index].color=(min(1,max(0,m)),min(1,max(0,d)),min(1,max(0.15,ao)),1.0-min(1,max(0,ch)))
    bm.free()
def set_mat(ob,name):
    m=bpy.data.materials.get(name) or bpy.data.materials.new(name)
    ob.data.materials.clear(); ob.data.materials.append(m)
def export(obs,path):
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs: o.select_set(True)
    bpy.context.view_layer.objects.active=obs[0]
    kw=dict(filepath=path,use_selection=True,export_format='GLB',export_yup=True,export_apply=True,export_materials='EXPORT',
            export_image_format='NONE',export_texcoords=True,export_normals=True,export_tangents=False,export_cameras=False,export_lights=False,export_animations=False)
    try: bpy.ops.export_scene.gltf(export_vertex_color='ACTIVE',**kw)
    except TypeError: bpy.ops.export_scene.gltf(export_colors=True,**kw)
def preview(path,cam_loc,target,res=(900,700),lens=45,objs=None,sun_rot=(50,10,-40)):
    sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.samples=24; sc.cycles.use_denoising=False
    sc.render.resolution_x,sc.render.resolution_y=res; sc.render.filepath=path
    w=bpy.data.worlds.get('pw') or bpy.data.worlds.new('pw'); sc.world=w; w.use_nodes=True
    w.node_tree.nodes['Background'].inputs[0].default_value=(0.35,0.38,0.42,1); w.node_tree.nodes['Background'].inputs[1].default_value=0.7
    if not bpy.data.objects.get('psun'):
        l=bpy.data.lights.new('psun','SUN'); l.energy=3.0; so=bpy.data.objects.new('psun',l); sc.collection.objects.link(so)
        so.rotation_euler=[math.radians(a) for a in sun_rot]
    cd=bpy.data.cameras.get('pcam') or bpy.data.cameras.new('pcam'); cd.lens=lens
    co=bpy.data.objects.get('pcam') or bpy.data.objects.new('pcam',cd)
    if co.name not in sc.collection.objects: sc.collection.objects.link(co)
    sc.camera=co; co.location=Vector(cam_loc); co.rotation_euler=(Vector(target)-Vector(cam_loc)).to_track_quat('-Z','Y').to_euler()
    # preview material: vertex colour driven
    for m in bpy.data.materials:
        if m.name.startswith('p_'): continue
        m.use_nodes=True; nt=m.node_tree; b=nt.nodes.get('Principled BSDF')
        if not b or nt.nodes.get('vcpre'): continue
        vc=nt.nodes.new('ShaderNodeAttribute'); vc.name='vcpre'; vc.attribute_name='Col'
        sep=nt.nodes.new('ShaderNodeSeparateColor'); nt.links.new(vc.outputs['Color'],sep.inputs[0])
        mix=nt.nodes.new('ShaderNodeMix'); mix.data_type='RGBA'; nt.links.new(sep.outputs[0],mix.inputs['Factor'])
        base=(0.42,0.41,0.38,1) if 'Wood' not in m.name else (0.25,0.17,0.1,1)
        mix.inputs[6].default_value=base; mix.inputs[7].default_value=(0.12,0.16,0.05,1)
        mul=nt.nodes.new('ShaderNodeMix'); mul.data_type='RGBA'; mul.blend_type='MULTIPLY'; mul.inputs['Factor'].default_value=1.0
        nt.links.new(mix.outputs[2],mul.inputs[6]); nt.links.new(sep.outputs[2],mul.inputs[7])
        # chalk: alpha
        chm=nt.nodes.new('ShaderNodeMix'); chm.data_type='RGBA'; inv=nt.nodes.new('ShaderNodeMath'); inv.operation='SUBTRACT'; inv.inputs[0].default_value=1.0
        nt.links.new(vc.outputs['Alpha'],inv.inputs[1]); nt.links.new(inv.outputs[0],chm.inputs['Factor'])
        nt.links.new(mul.outputs[2],chm.inputs[6]); chm.inputs[7].default_value=(0.75,0.72,0.66,1)
        nt.links.new(chm.outputs[2],b.inputs['Base Color']); b.inputs['Roughness'].default_value=0.85
    bpy.ops.render.render(write_still=True)
def cyl_axis(name,r,h,center,axis='Y',verts=32,r2=None,scale=(1,1,1)):
    """Cylinder whose axis is X, Y or Z, centred at center (Blender coords)."""
    bm=bmesh.new(); bmesh.ops.create_cone(bm,cap_ends=True,cap_tris=False,segments=verts,radius1=r,radius2=r if r2 is None else r2,depth=h)
    R={'X':Matrix.Rotation(math.radians(90),3,'Y'),'Y':Matrix.Rotation(math.radians(90),3,'X'),'Z':Matrix.Identity(3)}[axis]
    for v in bm.verts:
        c=v.co; c=Vector((c.x*scale[0],c.y*scale[1],c.z*scale[2])); v.co=R@c+Vector(center)
    return obj_from_bm(bm,name)
