import sys, json, math, random
sys.path.insert(0,'/home/claude/work/blender')
import numpy as np, bpy, bmesh
from mathutils import Vector, Matrix, noise
exec(open('/home/claude/work/blender/bl_lib.py').read())
OUT='/home/claude/ognen11/balkan-urban-legends/Models/DrekavacCamp/drekavacmountainritual/models/source'
for ob in list(bpy.data.objects): bpy.data.objects.remove(ob,do_unlink=True)
P=bpy.data.collections.new('Props'); bpy.context.scene.collection.children.link(P)
GROUND[0]=lambda x,z: 0.0
rng=random.Random(8080); random.seed(8080)
def obj(name,fn,seed):
    b=Builder(name); fn(b); return b.finalize(P,seed=seed)
# ---- grave stelae (rounded tops, carved cross), stone crosses ----
def stela(b,w,h,t,top='round',carve=True):
    pts=[(-w/2,-0.4),(w/2,-0.4),(w/2,h-(w/2 if top=='round' else 0.12))]
    if top=='round':
        for k in range(1,12): a=math.pi*k/12; pts.append((w/2*math.cos(a),h-w/2+w/2*math.sin(a)))
    elif top=='peak': pts.append((0,h))
    else: pts.append((w/2-0.08,h)); pts.append((-w/2+0.08,h))
    pts.append((-w/2,h-(w/2 if top=='round' else 0.12)))
    b.extrude_poly(pts,(0,0,0),(1,0,0),(0,0,1),t,'MR_AncientBlock','rubble',tile=(1.2,1.2))
    if carve:   # raised cross relief on the front
        b.box((0,h*0.58,t/2+0.012),(0.05,h*0.42,0.03),mat='MR_AncientBlock',preset='rubble')
        b.box((0,h*0.66,t/2+0.012),(w*0.42,0.05,0.03),mat='MR_AncientBlock',preset='rubble')
obj('GraveStela_A',lambda b: stela(b,0.55,1.05,0.16,'round'),1)
obj('GraveStela_B',lambda b: stela(b,0.48,0.85,0.18,'peak'),2)
obj('GraveStela_C',lambda b: stela(b,0.62,0.7,0.2,'flat',False),3)
def stone_cross(b,h,arm,t,wide):
    b.stone((0,h/2-0.3,0),(wide,h+0.6,t),chamfer=0.03,jitter=0.01,mat='MR_AncientBlock',preset='rubble')
    b.stone((0,h*0.72,0),(arm,wide*0.95,t),chamfer=0.03,jitter=0.01,mat='MR_AncientBlock',preset='rubble')
    b.cylinder((0,h*0.72-wide*0.45,-t/2-0.004),wide*0.42,0.02,segs=12,mat='MR_AncientBlock',preset='rubble',rot=Matrix.Rotation(math.radians(90),3,'X'))
obj('StoneCross_A',lambda b: stone_cross(b,1.25,0.78,0.16,0.2),4)
obj('StoneCross_B',lambda b: stone_cross(b,0.95,0.62,0.2,0.24),5)
# ---- weathered wooden crosses (Orthodox three-bar and simple) ----
def wcross(b,h,orth):
    b.box((0,h/2-0.35,0),(0.1,h+0.7,0.08),mat='PR_Beam',preset='wood',rot=Matrix.Rotation(math.radians(rng.uniform(-2,2)),3,'Z'))
    b.box((0,h*0.72,0.05),(0.62,0.08,0.06),mat='PR_Beam',preset='wood')
    if orth:
        b.box((0,h*0.86,0.05),(0.3,0.06,0.05),mat='PR_Beam',preset='wood')
        b.box((0,h*0.3,0.05),(0.4,0.06,0.05),mat='PR_Beam',preset='wood',rot=Matrix.Rotation(math.radians(-18),3,'Z'))
obj('WoodCross_A',lambda b: wcross(b,1.75,True),6)
obj('WoodCross_B',lambda b: wcross(b,1.4,False),7)
# ---- warning signs: two planks nailed to a post (texture added in Godot) ----
def sign(b,variant):
    b.box((0,0.75,0),(0.12,2.2,0.1),mat='PR_Beam',preset='wood')
    b.box((0,1.45,0.08),(1.15,0.42,0.035),mat='MR_SignBoard%s'%variant,preset='clean',tile=(1.15,0.42))
    if variant=='A': b.box((0.12,0.98,0.08),(0.9,0.3,0.035),mat='PR_Planks',preset='wood',rot=Matrix.Rotation(math.radians(-9),3,'Z'))
obj('WarningSign_A',lambda b: sign(b,'A'),8)
obj('WarningSign_B',lambda b: sign(b,'B'),9)
# ---- candle stubs cluster (old wax) ----
def candles(b):
    for k in range(7):
        r=rng.uniform(0.018,0.035); h=rng.uniform(0.03,0.14); a=rng.uniform(0,6.28); d=rng.uniform(0,0.18)
        b.cylinder((math.cos(a)*d,0,math.sin(a)*d),r,h,segs=10,mat='MR_Wax',preset='clean',top_fn=(lambda hh: (lambda ang: hh*(0.8+0.2*math.sin(ang*3))))(h))
    b.cylinder((0,0,0),0.24,0.008,segs=16,mat='MR_Wax',preset='clean')   # melted puddle
obj('CandleStubs',candles,10)
# ---- exposed roots: tapered bent tubes ----
def roots(b,seed):
    rr=random.Random(seed)
    for k in range(rr.randint(3,5)):
        a=rr.uniform(-0.7,0.7); L=rr.uniform(1.2,2.6); r0=rr.uniform(0.05,0.1); segs=8
        pts=[]
        for s in range(segs+1):
            t=s/segs; x=math.sin(a)*L*t+0.15*math.sin(t*5+k); z=math.cos(a)*L*t; y=0.12*math.sin(t*math.pi)*rr.uniform(0.6,1.4)-0.05*t
            pts.append(Vector((x,y,z)))
        for s in range(segs):
            p0,p1=pts[s],pts[s+1]; d=p1-p0; L2=d.length; mid=(p0+p1)/2
            q=d.to_track_quat('Y','Z').to_matrix()
            r=r0*(1-s/segs*0.8)
            b.cylinder(mid-d*0.5,r,L2+0.02,segs=7,mat='MR_Root',preset='wood',rot=q,cap_top=False,taper=0.85)
obj('Roots_A',lambda b: roots(b,1),11)
obj('Roots_B',lambda b: roots(b,2),12)
obj('Roots_C',lambda b: roots(b,3),13)
# ---- grave mound with sunken stones; offering slab; broken pedestal ----
def pedestal(b):
    b.stone((0,0.3,0),(1.1,0.6,1.1),chamfer=0.05,jitter=0.02,mat='PR_FortTrim',preset='rubble',cell_mode=TRIM_CELLS[5])
    b.stone((0,0.75,0),(0.85,0.3,0.85),chamfer=0.04,jitter=0.02,mat='PR_FortTrim',preset='rubble',cell_mode=TRIM_CELLS[9])
obj('StatuePedestal',pedestal,14)
def slab(b): b.stone((0,0.05,0),(1.6,0.22,0.9),pitch=2,roll=-3,chamfer=0.05,jitter=0.03,mat='MR_AncientBlock',preset='rubble')
obj('OfferingSlab',slab,15)
bpy.ops.object.select_all(action='DESELECT')
for o in P.objects: o.select_set(True)
bpy.context.view_layer.objects.active=P.objects[0]
bpy.ops.export_scene.gltf(filepath=OUT+'/mr_props.glb',use_selection=True,export_format='GLB',export_yup=True,export_apply=True,export_materials='EXPORT',export_image_format='NONE',export_vertex_color='ACTIVE')
print('props ok',[o.name for o in P.objects])
# ---- broken gothic statue (CC0, Poly Haven): bisect into a standing stump and a fallen torso ----
for ob in list(bpy.data.objects): bpy.data.objects.remove(ob,do_unlink=True)
bpy.ops.import_scene.gltf(filepath='/home/claude/ognen11/balkan-urban-legends/Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/gothic_statue/gothic_statue_1k.gltf')
src=[o for o in bpy.data.objects if o.type=='MESH']
bpy.ops.object.select_all(action='DESELECT')
for o in src: o.select_set(True)
bpy.context.view_layer.objects.active=src[0]
if len(src)>1: bpy.ops.object.join()
st=bpy.context.view_layer.objects.active
bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
zmin=min((st.matrix_world@Vector(c)).z for c in st.bound_box); zmax=max((st.matrix_world@Vector(c)).z for c in st.bound_box)
print('statue height',zmax-zmin)
cut=zmin+(zmax-zmin)*0.47
for keep_upper,name in [(False,'StatueBroken_Lower'),(True,'StatueBroken_Upper')]:
    o=st.copy(); o.data=st.data.copy(); bpy.context.scene.collection.objects.link(o); o.name=name
    bm=bmesh.new(); bm.from_mesh(o.data)
    geom=bm.verts[:]+bm.edges[:]+bm.faces[:]
    # slightly tilted fracture plane
    nrmv=Vector((0.18,0.1,1)).normalized()
    r=bmesh.ops.bisect_plane(bm,geom=geom,plane_co=(0,0,cut),plane_no=nrmv,clear_inner=keep_upper,clear_outer=not keep_upper)
    edges=[e for e in r['geom_cut'] if isinstance(e,bmesh.types.BMEdge)]
    try: bmesh.ops.holes_fill(bm,edges=edges,sides=0)
    except Exception as e: print('fill',e)
    bm.to_mesh(o.data); bm.free()
bpy.data.objects.remove(st,do_unlink=True)
bpy.ops.object.select_all(action='DESELECT')
for o in bpy.data.objects:
    if o.type=='MESH': o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT+'/mr_statue_broken.glb',use_selection=True,export_format='GLB',export_yup=True,export_apply=True,export_materials='EXPORT',export_image_format='NONE')
print('statue ok')
