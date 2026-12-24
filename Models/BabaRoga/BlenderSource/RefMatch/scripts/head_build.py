"""Build the reference-matched Baba Roga head in Blender.
blender -b --factory-startup --python head_build.py -- ROOT
ROOT = ...\\BlenderSource\\RefMatch  (expects data\\baba_head_hi.npz, ..\\HeadSculptReferences\\*.png)"""
import bpy, sys, os, numpy as np, math, time
from mathutils import Vector
argv=sys.argv[sys.argv.index('--')+1:]
ROOT=argv[0]; MODE=argv[1] if len(argv)>1 else 'all'
REF=os.path.join(os.path.dirname(ROOT),'HeadSculptReferences')
TEX=os.path.join(ROOT,'textures'); REN=os.path.join(ROOT,'renders'); os.makedirs(TEX,exist_ok=True); os.makedirs(REN,exist_ok=True)
t0=time.time()
def log(*a): print('[head_build %.1fs]'%(time.time()-t0),*a,flush=True)
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
DV=np.load(os.path.join(ROOT,'data','head_geo_v.npz')); DF=np.load(os.path.join(ROOT,'data','head_geo_f.npz')); D=dict(np.load(os.path.join(ROOT,'data','head_attr.npz')))
V=DV['verts']; F=DF['faces']; nv,nf=len(V),len(F)
S=float(DV['scale']); VB=float(DV['vbase'])
D['uvF']=np.stack([(V[:,0]/S+627)/1254.0,1.0-(VB-V[:,2]/S)/1254.0],1).astype(np.float32)
D['uvS']=np.stack([(V[:,1]/S+627)/1254.0,1.0-(VB-V[:,2]/S)/1254.0],1).astype(np.float32)
me=bpy.data.meshes.new('BabaRoga_Head_HighRes')
me.vertices.add(nv); me.vertices.foreach_set('co',V.ravel())
me.loops.add(nf*3); me.loops.foreach_set('vertex_index',F.ravel().astype(np.int32))
me.polygons.add(nf); me.polygons.foreach_set('loop_start',np.arange(0,nf*3,3,dtype=np.int32))
try: me.polygons.foreach_set('loop_total',np.full(nf,3,dtype=np.int32))
except Exception as e: log('loop_total ro',e)
me.update(calc_edges=True); me.validate(clean_customdata=False)
me.polygons.foreach_set('use_smooth',np.ones(nf,dtype=bool))
fl=F.ravel()
for name,key in (('ProjFront','uvF'),('ProjSide','uvS')):
    uv=me.uv_layers.new(name=name); uv.data.foreach_set('uv',D[key][fl].ravel())
ca=me.color_attributes.new('ProjWeights','FLOAT_COLOR','POINT')
w=np.stack([D['wf'],np.clip(D['known']*1.6-0.3,0,1),D['wb'],np.ones(nv)],1).astype(np.float32)
ca.data.foreach_set('color',w.ravel())
cb=me.color_attributes.new('FillColor','BYTE_COLOR','POINT')
c=np.concatenate([D['col'].astype(np.float32)/255.0,np.ones((nv,1),np.float32)],1)
cb.data.foreach_set('color_srgb',c.ravel())
hi=bpy.data.objects.new('BabaRoga_Head_HighRes',me); bpy.context.scene.collection.objects.link(hi)
log('mesh',nv,nf)
# ---------------- projection material
def img(path,noncolor=False):
    im=bpy.data.images.load(path,check_existing=True)
    if noncolor: im.colorspace_settings.name='Non-Color'
    return im
mat=bpy.data.materials.new('BabaRoga_Head_Projection')
try: mat.use_nodes=True
except: pass
nt=mat.node_tree; N=nt.nodes; Lk=nt.links
for n in list(N): N.remove(n)
out=N.new('ShaderNodeOutputMaterial'); out.location=(900,0)
bsdf=N.new('ShaderNodeBsdfPrincipled'); bsdf.location=(600,0)
def uvtex(uvname,path,y):
    u=N.new('ShaderNodeUVMap'); u.uv_map=uvname; u.location=(-700,y)
    t=N.new('ShaderNodeTexImage'); t.image=img(path); t.extension='EXTEND'; t.interpolation='Cubic'; t.location=(-450,y)
    Lk.new(u.outputs['UV'],t.inputs['Vector']); return t
tf=uvtex('ProjFront',os.path.join(REF,'BabaRoga_Head_Front.png'),300)
ts=uvtex('ProjSide',os.path.join(REF,'BabaRoga_Head_LeftProfile.png'),0)
aw=N.new('ShaderNodeVertexColor'); aw.layer_name='ProjWeights'; aw.location=(-450,-300)
af=N.new('ShaderNodeVertexColor'); af.layer_name='FillColor'; af.location=(-450,-500)
sep=N.new('ShaderNodeSeparateColor'); sep.location=(-250,-300); Lk.new(aw.outputs['Color'],sep.inputs['Color'])
tb=uvtex('ProjFront',os.path.join(ROOT,'data','BabaRoga_Head_BackHair.png'),-150)
den=N.new('ShaderNodeMath'); den.operation='SUBTRACT'; den.inputs[0].default_value=1.0001; Lk.new(sep.outputs[0],den.inputs[1]); den.location=(-250,-150)
q=N.new('ShaderNodeMath'); q.operation='DIVIDE'; q.use_clamp=True; Lk.new(sep.outputs[2],q.inputs[0]); Lk.new(den.outputs[0],q.inputs[1]); q.location=(-100,-150)
m0=N.new('ShaderNodeMix'); m0.data_type='RGBA'; m0.location=(-50,0)
Lk.new(q.outputs[0],m0.inputs['Factor']); Lk.new(ts.outputs['Color'],m0.inputs[6]); Lk.new(tb.outputs['Color'],m0.inputs[7])
m1=N.new('ShaderNodeMix'); m1.data_type='RGBA'; m1.location=(-50,150)
Lk.new(sep.outputs[0],m1.inputs['Factor']); Lk.new(m0.outputs[2],m1.inputs[6]); Lk.new(tf.outputs['Color'],m1.inputs[7])
m2=N.new('ShaderNodeMix'); m2.data_type='RGBA'; m2.location=(150,0)
Lk.new(sep.outputs[1],m2.inputs['Factor']); Lk.new(af.outputs['Color'],m2.inputs[6]); Lk.new(m1.outputs[2],m2.inputs[7])
Lk.new(m2.outputs[2],bsdf.inputs['Base Color'])
bw=N.new('ShaderNodeRGBToBW'); bw.location=(150,-250); Lk.new(m2.outputs[2],bw.inputs[0])
bump=N.new('ShaderNodeBump'); bump.location=(350,-250); bump.inputs['Strength'].default_value=0.35; bump.inputs['Distance'].default_value=0.0006
Lk.new(bw.outputs[0],bump.inputs['Height']); Lk.new(bump.outputs['Normal'],bsdf.inputs['Normal'])
bsdf.inputs['Roughness'].default_value=0.62
try:
    bsdf.inputs['Subsurface Weight'].default_value=0.08; bsdf.inputs['Subsurface Radius'].default_value=(0.6,0.3,0.2); bsdf.inputs['Subsurface Scale'].default_value=0.004
except Exception as e: log('sss',e)
try: bsdf.inputs['Specular IOR Level'].default_value=0.35
except: pass
Lk.new(bsdf.outputs['BSDF'],out.inputs['Surface'])
me.materials.append(mat)
# ---------------- game mesh
lo=hi.copy(); lo.data=hi.data.copy(); lo.name='BabaRoga_Head'; lo.data.name='BabaRoga_Head'
bpy.context.scene.collection.objects.link(lo)
dm=lo.modifiers.new('dec','DECIMATE'); dm.ratio=float(argv[2]) if len(argv)>2 else 0.04
bpy.context.view_layer.objects.active=lo
for o in bpy.context.scene.objects: o.select_set(o==lo)
bpy.ops.object.modifier_apply(modifier='dec')
for uv in list(lo.data.uv_layers): lo.data.uv_layers.remove(uv)
for a in list(lo.data.color_attributes): lo.data.color_attributes.remove(a)
lo.data.uv_layers.new(name='UVMap')
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(70),island_margin=0.004,area_weight=0.6,scale_to_bounds=True)
bpy.ops.object.mode_set(mode='OBJECT')
log('lowpoly faces',len(lo.data.polygons))
RES=int(argv[3]) if len(argv)>3 else 2048
imC=bpy.data.images.new('BabaRoga_Head_BaseColor',RES,RES); imN=bpy.data.images.new('BabaRoga_Head_Normal',RES,RES); imN.colorspace_settings.name='Non-Color'
lm=bpy.data.materials.new('BabaRoga_Head')
try: lm.use_nodes=True
except: pass
ln=lm.node_tree.nodes; ll=lm.node_tree.links
lb=ln.get('Principled BSDF') or ln.new('ShaderNodeBsdfPrincipled')
lo_out=[n for n in ln if n.type=='OUTPUT_MATERIAL'][0]
tc=ln.new('ShaderNodeTexImage'); tc.image=imC; tc.location=(-500,250)
tn=ln.new('ShaderNodeTexImage'); tn.image=imN; tn.location=(-500,-150)
nm=ln.new('ShaderNodeNormalMap'); nm.location=(-200,-150)
lo.data.materials.clear(); lo.data.materials.append(lm)
# bake
sc=bpy.context.scene; sc.render.engine='CYCLES'
try:
    pr=bpy.context.preferences.addons['cycles'].preferences
    for dt in ('OPTIX','CUDA','HIP','ONEAPI'):
        try:
            pr.compute_device_type=dt; pr.get_devices()
            if any(d.type==dt for d in pr.devices):
                for d in pr.devices: d.use=True
                sc.cycles.device='GPU'; log('GPU',dt); break
        except Exception: pass
except Exception as e: log('gpu',e)
sc.cycles.samples=8
for o in sc.objects: o.select_set(o in (hi,lo))
bpy.context.view_layer.objects.active=lo
ln.active=tc; tc.select=True; tn.select=False
bk=sc.render.bake; bk.use_selected_to_active=True; bk.cage_extrusion=0.004; bk.max_ray_distance=0.012; bk.margin=8
bpy.ops.object.bake(type='DIFFUSE',pass_filter={'COLOR'},use_selected_to_active=True,cage_extrusion=0.004,max_ray_distance=0.012,margin=8)
log('baked color')
ln.active=tn; tn.select=True; tc.select=False
bpy.ops.object.bake(type='NORMAL',normal_space='TANGENT',use_selected_to_active=True,cage_extrusion=0.004,max_ray_distance=0.012,margin=8)
log('baked normal')
for im,fn in ((imC,'BabaRoga_Head_BaseColor.png'),(imN,'BabaRoga_Head_Normal.png')):
    im.filepath_raw=os.path.join(TEX,fn); im.file_format='PNG'; im.save()
    im.filepath=im.filepath_raw
ll.new(tc.outputs['Color'],lb.inputs['Base Color']); ll.new(tn.outputs['Color'],nm.inputs['Color']); ll.new(nm.outputs['Normal'],lb.inputs['Normal'])
lb.inputs['Roughness'].default_value=0.62
try:
    lb.inputs['Subsurface Weight'].default_value=0.08; lb.inputs['Subsurface Radius'].default_value=(0.6,0.3,0.2); lb.inputs['Subsurface Scale'].default_value=0.004
    lb.inputs['Specular IOR Level'].default_value=0.35
except: pass
# ---------------- eyeballs: real spheres behind the lids, so the eyes stay round from every side
import bmesh
from mathutils import Vector
S_=S; VB_=VB
def eye_mat(name,stops,rough=0.3):
    m=bpy.data.materials.new(name)
    try: m.use_nodes=True
    except: pass
    nt=m.node_tree; b=nt.nodes.get('Principled BSDF')
    at=nt.nodes.new('ShaderNodeAttribute'); at.attribute_name='EyeCos'
    cr=nt.nodes.new('ShaderNodeValToRGB'); el=cr.color_ramp.elements
    el[0].position,el[0].color=stops[0]; el[1].position,el[1].color=stops[-1]
    for pos,col in stops[1:-1]:
        e=el.new(pos); e.color=col
    nt.links.new(at.outputs['Fac'],cr.inputs['Fac']); nt.links.new(cr.outputs['Color'],b.inputs['Base Color'])
    for k,v in (('Roughness',rough),('Coat Weight',0.2),('Coat Roughness',0.08),('Subsurface Weight',0.15),('Subsurface Scale',0.002),('Specular IOR Level',0.3)):
        if k in b.inputs: b.inputs[k].default_value=v
    return m
scl=(0.16,0.12,0.085,1)
mR=eye_mat('BabaRoga_Eye_Right',[(0.0,scl),(0.84,scl),(0.868,(0.05,0.05,0.048,1)),(0.885,(0.042,0.04,0.032,1)),(0.975,(0.065,0.06,0.047,1)),(0.986,(0.012,0.010,0.009,1)),(1.0,(0.008,0.007,0.006,1))])
mL=eye_mat('BabaRoga_Eye_Clouded',[(0.0,(0.15,0.12,0.095,1)),(0.6,(0.24,0.21,0.185,1)),(0.88,(0.28,0.255,0.23,1)),(1.0,(0.31,0.285,0.26,1))],rough=0.2)
EB=[(-158,502,-210,45,45,(7,-4.5),mR),(148,502,-210,45,57,(-3,0),mL)]
eyes=[]
for xc,vc,yc,R,Rx,(gx,gv),mt in EB:
    bm=bmesh.new(); bmesh.ops.create_uvsphere(bm,u_segments=64,v_segments=40,radius=R*S_)
    c=Vector((xc*S_,yc*S_,(VB_-vc)*S_)); g=Vector((gx,-math.sqrt(max(R*R-gx*gx-gv*gv,1)),-gv)).normalized()
    dirs=[]
    for v in bm.verts:
        dirs.append(v.co.normalized()); v.co=Vector((v.co.x*Rx/R,v.co.y,v.co.z))+c
    em=bpy.data.meshes.new('eye'); bm.to_mesh(em); bm.free()
    for pl in em.polygons: pl.use_smooth=True
    a=em.attributes.new('EyeCos','FLOAT','POINT'); a.data.foreach_set('value',[d.dot(g) for d in dirs])
    em.materials.append(mt); eo=bpy.data.objects.new('eye',em); sc.collection.objects.link(eo); eyes.append(eo)
bpy.ops.object.select_all(action='DESELECT')
for o in eyes+[lo]: o.select_set(True)
bpy.context.view_layer.objects.active=lo; bpy.ops.object.join()
log('eyeballs joined; head verts',len(lo.data.vertices))
hi.hide_render=True; hi.hide_set(True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT,'BabaRoga_Head_RefMatch.blend'))
log('saved')
