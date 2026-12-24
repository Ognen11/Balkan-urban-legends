"""Stage 3: replace the 66k-triangle strand hair with lean alpha hair cards that follow the old hair's
volume (so it still clears the body), lengthened to the plates, plus a fringe (bangs) over the brow.
blender -b data/stage2_head.blend --python hair_cards.py -- ROOT  -> data/stage3_hair.blend"""
import bpy, bmesh, sys, os, math, numpy as np
argv=sys.argv[sys.argv.index('--')+1:]; ROOT=argv[0]
sys.path.insert(0,os.path.join(ROOT,'scripts')); import projlib as PL
rng=np.random.default_rng(7)
TEX=os.path.join(ROOT,'textures')
old=bpy.data.objects['Layered hair']; rig=bpy.data.objects['DancingLadyRig']
co=np.array([v.co[:] for v in old.data.vertices])
AX=np.array([0.0,0.03])                                   # vertical axis (x,y) the hair hangs around
# ---------- strand texture atlas: 4 variants side by side ----------
TW,TH=1024,1024; NV=4
img=np.zeros((TH,TW,4),np.float32)
vv=np.linspace(0,1,TH)[:,None]
for k in range(NV):
    x0=k*TW//NV; w=TW//NV
    al=np.zeros((TH,w),np.float32); col=np.zeros((TH,w),np.float32)
    uu=np.arange(w)[None,:]
    for s in range(150):
        cx=rng.uniform(0.04,0.96)*w; amp=rng.uniform(0,3.5); fr=rng.uniform(2,7); ph=rng.uniform(0,6.3)
        tip=rng.uniform(0.55,1.0) if abs(cx/w-0.5)<0.38 else rng.uniform(0.35,0.9)
        root=rng.uniform(0.0,0.05)
        xc=cx+amp*np.sin(vv*fr*6.283+ph)+ (vv-0.5)*rng.uniform(-6,6)
        wd=rng.uniform(0.9,2.4)
        d=np.abs(uu-xc)/wd
        a=np.clip(1.2-d,0,1)*((vv>root)&(vv<tip))*np.clip((tip-vv)/0.04,0,1)
        al=np.maximum(al,a.astype(np.float32))
        shade=rng.uniform(0.55,1.25)
        col=np.where(a>0.3,np.maximum(col,shade*a),col)
    # dense core so the card does not look see-through in the middle, thinning to stringy edges/tips
    core=np.clip(1-np.abs((uu/w)-0.5)/0.34,0,1)**0.7*np.clip((0.62-vv)/0.25,0,1)
    al=np.maximum(al,0.85*core.astype(np.float32))
    col=np.where(col>0,col,0.8)
    base=np.array([0.050,0.044,0.042])
    rgb=base[None,None,:]*(0.40+0.95*col[...,None])
    img[:,x0:x0+w,:3]=rgb; img[:,x0:x0+w,3]=al
PL.save_np(img[::-1],os.path.join(TEX,'Lady_Hair_Cards.png'))
# ---------- gravity drape: hair hugs the skull, then hangs straight from the widest point above ----------
from mathutils import Vector
from mathutils.bvhtree import BVHTree
face=bpy.data.objects['Face and neck']; fm=face.data
fc=np.array([v.co[:] for v in fm.vertices])
bvh=BVHTree.FromPolygons([v.co.copy() for v in fm.vertices],[tuple(p.vertices) for p in fm.polygons])
body=bpy.data.objects['Dress and sash']; bc=np.array([v.co[:] for v in body.data.vertices])
NT=96; Z0,Z1,DZ=0.95,1.75,0.01; NZ=int(round((Z1-Z0)/DZ))
zc=Z0+(np.arange(NZ)+0.5)*DZ; thc=(np.arange(NT)+0.5)/NT*2*np.pi-np.pi
def polar(p):
    d=p[:,:2]-AX; return np.hypot(d[:,0],d[:,1]), np.arctan2(d[:,0],-d[:,1])
def binmax(p,sel):
    r,t=polar(p[sel]); ti=((t+np.pi)/(2*np.pi)*NT).astype(int)%NT; zi=((p[sel][:,2]-Z0)/DZ).astype(int)
    ok=(zi>=0)&(zi<NZ); R=np.zeros((NT,NZ)); np.maximum.at(R,(ti[ok],zi[ok]),r[ok]); return R
headR=binmax(fc,fc[:,2]>1.45)                 # skull/face only
bodyR=binmax(bc,(bc[:,2]>1.0)&(polar(bc)[0]<0.235))   # torso/shoulders, not the arms
neckR=binmax(fc,fc[:,2]<=1.45)
# fill empty head bins by angular neighbours
for _ in range(4):
    nb=np.maximum(np.roll(headR,1,0),np.roll(headR,-1,0)); headR=np.where(headR>0,headR,nb*(nb>0))
# skull top per column
ztop=np.array([zc[np.nonzero(headR[t])[0].max()] if headR[t].any() else 1.70 for t in range(NT)])
# drape radius: running max from the top down (hair cannot come back in once it leaves the skull)
base=np.maximum.accumulate(np.maximum(headR,neckR)[:,::-1],axis=1)[:,::-1]
bodyW=np.maximum(bodyR,np.maximum(np.roll(bodyR,2,1),np.roll(bodyR,-2,1)))
for _ in range(2): bodyW=np.maximum(bodyW,(np.roll(bodyW,1,0)+np.roll(bodyW,-1,0))/2)
for _ in range(2): base=(np.roll(base,1,0)+2*base+np.roll(base,-1,0))/4
FRONT=np.radians(56)
def zend(t):
    a=abs(t)
    if a<np.radians(100): return 1.04            # side locks fall over the collarbones
    return 1.00+0.05*np.cos((a-np.pi))            # back reaches mid-back
verts=[]; faces=[]; uvs=[]
def P(t,z,rad): return np.array([AX[0]+rad*math.sin(t),AX[1]-rad*math.cos(t),z])
def R(t,z,off):
    ti=int(((t+np.pi)/(2*np.pi)*NT))%NT; zi=int(np.clip((z-Z0)/DZ,0,NZ-1))
    return base[ti,zi]+off
# body surface for the hanging curtains (rest pose dress + neck)
bm_=bmesh.new()
for o in (body,face):
    bm_.from_mesh(o.data)
bvhB=BVHTree.FromBMesh(bm_)
def surf_y(x,z,front,clear):
    o=Vector((x,-0.6,z)) if front else Vector((x,0.6,z)); d=Vector((0,1,0)) if front else Vector((0,-1,0))
    h=bvhB.ray_cast(o,d)
    if h[0] is None: return None
    return h[0].y-clear if front else h[0].y+clear
Z_SPLIT=1.50
def curtain_x(t):
    a=abs(t)
    if a<np.radians(105): return math.copysign(0.068+0.075*(a-FRONT)/(np.radians(105)-FRONT),t), True
    return math.copysign(0.155*(np.pi-a)/(np.pi-np.radians(105)),t), False
last_y={}
def point(t,z,off,key):
    ph=P(t,z,R(t,z,off))
    k=np.clip((Z_SPLIT-z)/0.16,0,1); k=k*k*(3-2*k)
    if k<=0: return ph
    xt,front=curtain_x(t)
    # the curtain sits just off the body; probe at the max of the nearby rows so it hangs straight past the bust/shoulder blades
    ys=[surf_y(xt,zz,front,0.012+off) for zz in (z,z+0.03,z+0.06,z+0.09)]
    ys=[y for y in ys if y is not None]
    if ys: y=min(ys) if front else max(ys)
    else: y=last_y.get(key,ph[1])
    if front: y=min(y,last_y.get(key,y))
    else: y=max(y,last_y.get(key,y))
    last_y[key]=y
    pc=np.array([xt,y,z])
    return ph*(1-k)+pc*k
for layer,(nc,off) in enumerate(((44,0.009),(52,0.019),(60,0.031))):
    for c in range(nc):
        tc=-np.pi+(c+rng.uniform(0.2,0.8))*2*np.pi/nc
        if abs(tc)<FRONT: continue
        hw=np.pi/nc*rng.uniform(1.1,1.5)
        ti=int(((tc+np.pi)/(2*np.pi)*NT))%NT
        zt=ztop[ti]+0.004; zb=zend(tc)-rng.uniform(0,0.06)*(1+layer)
        nrow=max(6,int((zt-zb)/0.03)); b0=len(verts)
        for i in range(nrow+1):
            f=i/nrow; z=zt-(zt-zb)*f**0.85
            w=hw*(0.55+0.45*min(1,f*3))
            for e,ta in enumerate((tc-w,tc+w)):
                taa=ta if abs(ta)>=FRONT-0.05 else math.copysign(FRONT-0.05,ta)
                verts.append(point(taa,z,off+0.004*f,(layer,c,e))); uvs.append(((c%NV+(0.04 if e==0 else 0.96))/NV,1-f))
            if i>0:
                a_=b0+2*(i-1); faces.append((a_,a_+1,a_+3,a_+2))
# temple cover: short cards beside the fringe so the scalp never shows at the temples
for side in (1,-1):
    for c,(t0,t1) in enumerate(((0.70,0.86),(0.80,0.98),(0.92,1.10))):
        tc=side*(t0+t1)/2; hw=(t1-t0)/2*1.3; b0=len(verts); zt=1.725; zb=1.585-0.02*c
        nrow=7
        for i in range(nrow+1):
            f=i/nrow; z=zt-(zt-zb)*f
            for e,ta in enumerate((tc-hw,tc+hw)):
                verts.append(P(ta,z,R(ta,z,0.007+0.003*c))); uvs.append(((c%NV+(0.04 if e==0 else 0.96))/NV,1-0.6*f))
            if i>0:
                a_=b0+2*(i-1); faces.append((a_,a_+1,a_+3,a_+2))
# crown cover: short cards from the parting radiating down over the top of the skull, so no scalp shows through
for c in range(28):
    tc=-np.pi+(c+0.5)*2*np.pi/28; hw=np.pi/28*1.5
    b0=len(verts); nrow=5
    for i in range(nrow+1):
        f=i/nrow
        for e,ta in enumerate((tc-hw,tc+hw)):
            ti=int(((ta+np.pi)/(2*np.pi)*NT))%NT
            z=ztop[ti]+0.006-0.09*f
            rad=R(ta,z,0.008) if f>0 else 0.004
            verts.append(P(ta,z,rad)); uvs.append(((c%NV+(0.04 if e==0 else 0.96))/NV,1-0.4*f))
        if i>0:
            a=b0+2*(i-1); faces.append((a,a+1,a+3,a+2))
nlong=len(faces); nvl=len(verts)
def surf(x,z,off):
    hit=bvh.ray_cast(Vector((x,-0.4,z)),Vector((0,1,0)))
    if hit[0] is None:
        loc,nrm,_,_=bvh.find_nearest(Vector((x,-0.05,z))); return np.array(loc)+np.array(nrm)*off
    return np.array(hit[0])+np.array(hit[1])*off
# ---------- fringe ----------
for layer,(nb,off,zb0) in enumerate(((15,0.005,1.588),(12,0.010,1.597))):
    xs=np.linspace(-0.082,0.082,nb+2)
    for k,xc in enumerate(xs):
        hw=0.0085*rng.uniform(0.9,1.3); zt=1.712; zb=zb0-rng.uniform(0,0.014)-0.030*(abs(xc)/0.082)**3
        nrow=8; b0=len(verts)
        for i in range(nrow+1):
            f=i/nrow; z=zt-(zt-zb)*f
            for e,xx in enumerate((xc-hw,xc+hw)):
                p=surf(xx*(1-0.55*(1-f)**2),z,off+0.008*(1-f)**2)
                verts.append(p); uvs.append(((k%NV+(0.04 if e==0 else 0.96))/NV,1-(0.35+0.65*f)))
            if i>0:
                a=b0+2*(i-1); faces.append((a,a+1,a+3,a+2))
print('cards: long-hair quads',nlong,'fringe quads',len(faces)-nlong)
# ---------- flare to the front plate's hair outline (ref widens steadily below the temples) ----------
SPXH=0.000277; CZH=1.5631
ROWS=np.array([0,40,80,120,160,200,240,280,320,360,400,440,480,520,560,600,640,680,720,760,800,840,880,920,960,1000,1040,1080,1120,1160,1200])
REFHW=np.array([71,206,290,312,336,366,378,401,426,431,453,452,447,473,480,480,479,492,502,508,501,500,500,515,510,520,533,530,536,546,559])
MODHW=np.array([141,208,252,308,363,386,393,400,407,409,410,411,412,412,412,412,412,413,413,413,413,413,413,413,413,413,412,412,412,412,412])
XIN=240.0
Va=np.array(verts)
for i in range(nvl):
    x,y,z=Va[i]; row=627-(z-CZH)/SPXH
    rr=np.clip(row,0,1200)
    tgt=np.interp(rr,ROWS,REFHW); cur=np.interp(rr,ROWS,MODHW)
    if row>1200: tgt=cur+(tgt-cur)*np.clip((1700-row)/500,0,1)
    if row<160: continue                         # crown: leave the dome
    ax=abs(x)/SPXH
    if ax<=XIN: continue
    s2=(tgt-XIN)/max(cur-XIN,1)
    Va[i,0]=math.copysign((XIN+(ax-XIN)*s2)*SPXH,x)
verts=[tuple(v) for v in Va]
# ---------- face-framing locks: hang just over the cheek edge like the plate (hides the face/hair seam) ----------
FR_ROWS=[430,560,700,830,900,1000,1100,1200,1450]; FR_HW=[236,242,245,240,222,205,190,185,215]
for side in (1,-1):
    for j,dpx in enumerate((-14,-2,12,26,42,58)):
        b0=len(verts); nrow=14; hwc=13+rng.uniform(0,6); lasty=None
        r0=420+rng.uniform(-15,15); r1=1420+rng.uniform(-60,60)
        for i in range(nrow+1):
            f=i/nrow; row=r0+(r1-r0)*f; z=CZH-(row-627)*SPXH
            xc=(np.interp(row,FR_ROWS,FR_HW)+dpx)*SPXH
            for e,xx in enumerate((xc-hwc*SPXH,xc+hwc*SPXH)):
                h=bvhB.ray_cast(Vector((side*xx,-0.6,z)),Vector((0,1,0)))
                y=(h[0].y-0.004-0.002*j) if h[0] is not None else (lasty if lasty is not None else -0.03)
                if lasty is not None: y=min(y,lasty+0.01)
                lasty=y
                verts.append((side*xx,y,z)); uvs.append((((j+side)%NV+(0.16 if e==0 else 0.84))/NV,1-(0.1+0.5*f)))
            if i>0:
                a_=b0+2*(i-1); faces.append((a_,a_+1,a_+3,a_+2))
# ---------- build object ----------
me=bpy.data.meshes.new('Hair cards'); V=np.array(verts)
me.from_pydata(V.tolist(),[],faces); me.update()
uvl=me.uv_layers.new(name='UVMap')
for p in me.polygons:
    for li in p.loop_indices:
        uvl.data[li].uv=uvs[me.loops[li].vertex_index]
ob=bpy.data.objects.new('Hair cards',me); old.users_collection[0].objects.link(ob)
ob.parent=rig
for p in me.polygons: p.use_smooth=True
# skin weights: nearest old hair vertex
from mathutils.kdtree import KDTree
kd=KDTree(len(co))
for i,c in enumerate(co): kd.insert(c,i)
kd.balance()
gnames=[g.name for g in old.vertex_groups]; W=np.zeros((len(co),len(gnames)))
for v in old.data.vertices:
    for g in v.groups: W[v.index,g.group]=g.weight
groups={n:ob.vertex_groups.new(name=n) for n in gnames}
for i,p in enumerate(V):
    if i>=sum(1 for _ in range(0)) and p[2]>1.58 and abs(p[1]+0.09)<0.05 and i>=len(V)-(len(faces)-nlong)*2-200:
        pass
    found=kd.find_n(Vector(p),6); ws=np.zeros(len(gnames)); tot=0
    for (_,j,dist) in found:
        wgt=1/(dist+1e-3); ws+=W[j]*wgt; tot+=wgt
    ws/=tot
    for gi,n in enumerate(gnames):
        if ws[gi]>0.01: groups[n].add([i],float(ws[gi]),'REPLACE')
# fringe follows the head only
fr0=len(V)-(len(faces)-nlong)*0  # placeholder
md=ob.modifiers.new('Dance deformation','ARMATURE'); md.object=rig
# material
m=bpy.data.materials.new('Lady hair cards'); m.use_nodes=True; nt=m.node_tree
bsdf=nt.nodes['Principled BSDF']; t=nt.nodes.new('ShaderNodeTexImage')
t.image=bpy.data.images.load(os.path.join(TEX,'Lady_Hair_Cards.png'),check_existing=True)
nt.links.new(t.outputs['Color'],bsdf.inputs['Base Color']); nt.links.new(t.outputs['Alpha'],bsdf.inputs['Alpha'])
bsdf.inputs["Roughness"].default_value=0.55
try: bsdf.inputs['Specular IOR Level'].default_value=0.35
except Exception: pass
try: m.surface_render_method='DITHERED'
except Exception: pass
m.use_backface_culling=False
me.materials.append(m)
# scalp cap: keep the old hair's skull-cap island, recoloured with the card material's dark tone
bm=bmesh.new(); bm.from_mesh(old.data); bm.verts.ensure_lookup_table()
seen=set(); capv=None
for v in bm.verts:
    if v.index in seen: continue
    st=[v]; comp=[]; seen.add(v.index)
    while st:
        x=st.pop(); comp.append(x.index)
        for e in x.link_edges:
            y=e.other_vert(x)
            if y.index not in seen: seen.add(y.index); st.append(y)
    if len(comp)>2000 and co[comp][:,2].min()>1.5: capv=set(comp)
dele=[v for v in bm.verts if v.index not in capv]
bmesh.ops.delete(bm,geom=dele,context='VERTS')
capme=bpy.data.meshes.new('Scalp cap'); bm.to_mesh(capme); bm.free()
cap=bpy.data.objects.new('Scalp cap',capme); old.users_collection[0].objects.link(cap); cap.parent=rig
for g in old.vertex_groups: cap.vertex_groups.new(name=g.name)
# weights for cap: Head
hg=cap.vertex_groups['Head']; hg.add(list(range(len(capme.vertices))),1.0,'REPLACE')
md=cap.modifiers.new('Dance deformation','ARMATURE'); md.object=rig
cm=bpy.data.materials.new('Lady scalp'); cm.use_nodes=True; cb=cm.node_tree.nodes['Principled BSDF']
cb.inputs['Base Color'].default_value=(0.012,0.010,0.010,1); cb.inputs['Roughness'].default_value=0.85
capme.materials.clear(); capme.materials.append(cm)
# shrink the cap onto the skull so the hair cards always sit outside it
for v in capme.vertices:
    loc,nrm,_,_=bvh.find_nearest(v.co)
    if loc is not None: v.co=loc+nrm*0.003
# decimate the cap
dm=cap.modifiers.new('lean','DECIMATE'); dm.ratio=0.35
bpy.context.view_layer.objects.active=cap
for o in bpy.context.view_layer.objects: o.select_set(o==cap)
bpy.ops.object.modifier_apply(modifier='lean')
cap.modifiers.move(cap.modifiers.find('Dance deformation'),0) if False else None
# hide the old strand hair (kept in the file, not exported)
old.hide_render=True; old.hide_set(True)
col=bpy.data.collections.get('Old hair (not exported)') or bpy.data.collections.new('Old hair (not exported)')
if col.name not in bpy.context.scene.collection.children: bpy.context.scene.collection.children.link(col)
for c in list(old.users_collection): c.objects.unlink(old)
col.objects.link(old)
me.calc_loop_triangles(); capme.calc_loop_triangles()
print('TRIS hair cards',len(me.loop_triangles),'scalp cap',len(capme.loop_triangles),'old strand hair',len(old.data.polygons))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT,'data','stage3_hair.blend'),copy=True)
print('SAVED')
