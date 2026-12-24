"""Stage 3 (v2): grow the Lady's hair as many thin strand-clump cards from the scalp.
blender -b data/stage2_head.blend --python hair2.py -- ROOT  -> data/stage3_hair.blend
Each clump starts at a root on the skull, slides down the skull away from a centre parting, leaves the
head at the widest point and falls with gravity, sliding over the shoulders/chest/back. Tips are tapered
and lengths vary, so there is no hard cut line. A separate fringe falls from the front hairline to the
eyes. Outline and lengths follow the Bloodstained plates."""
import bpy, bmesh, sys, os, math, numpy as np
from mathutils import Vector, Quaternion
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
argv=sys.argv[sys.argv.index('--')+1:]; ROOT=argv[0]
sys.path.insert(0,os.path.join(ROOT,'scripts')); import projlib as PL
rng=np.random.default_rng(11)
TEX=os.path.join(ROOT,'textures')
old=bpy.data.objects['Layered hair']; rig=bpy.data.objects['DancingLadyRig']
co_old=np.array([v.co[:] for v in old.data.vertices])
# ---------------- strand texture: 8 variants of piecey clumps made of visible strands ----------------
# vv = distance from the root (0) to the tip (1). Strands are 2-4 texels wide (about 0.1-0.2 mm on a card), so each
# one survives the alpha clip at game/render resolution. Long strands converge into 2-3 pointed clumps; extra short
# strands make the root end dense; lengths vary so tips are ragged.
TW,TH=2048,1024; NV=8; w=TW//NV
img=np.zeros((TH,TW,4),np.float32)
rows=np.arange(TH); vv1=rows/(TH-1)
def strand(al,lum,xc,wd,fade,lv):
    for dx in range(-6,7):
        col=np.floor(xc).astype(int)+dx; ok=(col>=0)&(col<w)&(fade>0)
        r_=rows[ok]; c_=col[ok]
        a=np.clip((wd[ok]-np.abs(c_+0.5-xc[ok]))*1.4,0,1)*fade[ok]
        upd=a>al[r_,c_]
        al[r_[upd],c_[upd]]=a[upd]; lum[r_[upd],c_[upd]]=lv[r_[upd]]
for k in range(NV):
    al=np.zeros((TH,w),np.float32); lum=np.zeros((TH,w),np.float32)
    ncl=(1+k%2) if k<4 else int(rng.integers(2,4)); ccs=(np.arange(ncl)+0.5)/ncl*w+rng.uniform(-12,12,ncl)   # variants 0-3: 1-2 big clumps (fringe)
    clen=rng.uniform(0.80,1.0,ncl)
    for s in range(70):
        x0=(0.5+0.47*np.sign(rng.uniform(-1,1))*rng.uniform(0,1)**1.6)*w; c=int(np.argmin(np.abs(ccs-x0)))
        L=clen[c]*rng.uniform(0.45,1.0)**0.5
        conv=rng.uniform(0.6,0.97)
        t=np.clip(vv1/L,0,1); sm=t**1.5
        xc=x0+(ccs[c]-x0)*conv*sm+rng.uniform(0,3)*np.sin(vv1*rng.uniform(1.5,4)*6.283+rng.uniform(0,6.3))
        wd=rng.uniform(1.0,2.0)*(1-0.5*t)                       # strands thin toward their tips
        s0=rng.uniform(0,0.05)
        fade=np.clip((L-vv1)/0.04,0,1)*np.clip((vv1-s0)/0.015,0,1)*(vv1<L)
        lv=(rng.uniform(0.05,1.0)**1.2*2.6)*(0.75+0.25*np.sin(vv1*rng.uniform(3,8)+rng.uniform(0,6.3)))
        strand(al,lum,xc,wd,fade,lv)
    for s in range(45):                                         # short strands: dense, opaque root end
        x0=(0.5+0.40*np.sign(rng.uniform(-1,1))*rng.uniform(0,1)**1.4)*w; L=rng.uniform(0.25,0.55)
        xc=x0+rng.uniform(-6,6)*vv1
        fade=np.clip((L-vv1)/0.06,0,1)*np.clip((vv1-rng.uniform(0,0.05))/0.015,0,1)*(vv1<L)
        strand(al,lum,xc,np.full(TH,rng.uniform(1.2,2.2)),fade,np.full(TH,rng.uniform(0.1,1.0)))
    for s in range(9):                                          # flyaways: wisps that break the card outline
        x0=rng.uniform(0.05,0.95)*w; L=rng.uniform(0.4,1.0); dxv=rng.uniform(-70,70)
        xc=x0+dxv*vv1**1.5
        fade=np.clip((L-vv1)/0.05,0,1)*(vv1<L)*np.clip(vv1/0.05,0,1)
        strand(al,lum,xc,np.full(TH,0.9),fade,np.full(TH,1.6))
    root=np.clip(vv1/0.25,0.6,1.0)[:,None]
    base=np.array([0.040,0.035,0.033])
    rgb=base[None,None,:]*(0.22+1.45*lum[...,None]**1.2)*root[...,None]
    img[:,k*w:(k+1)*w,:3]=rgb; img[:,k*w:(k+1)*w,3]=al
PL.save_np(img[::-1],os.path.join(TEX,'Lady_Hair_Cards.png'))
# ---------------- surfaces ----------------
face=bpy.data.objects['Face and neck']
fv=[v.co.copy() for v in face.data.vertices]
bvhF=BVHTree.FromPolygons(fv,[tuple(p.vertices) for p in face.data.polygons])
bm_=bmesh.new()
for o in (bpy.data.objects['Dress and sash'],face): bm_.from_mesh(o.data)
bvhB=BVHTree.FromBMesh(bm_)
C=Vector((0.0,0.005,1.62))
G=Vector((0,0,-1))
LIFT=0.003   # keeps crown cards above the scalp cap; the fringe keeps its approved shape with LIFT=0
def on_skull(p,off,floor=0.0):
    loc,nrm,_,_=bvhF.find_nearest(p)
    if nrm.dot(p-C)<0: nrm=-nrm
    k=0.25+0.75*(1-min(1,max(0,nrm.z)))**1.5      # volume grows smoothly from crown to sides: round dome, no square shoulders
    lf=LIFT*min(1,max(0,(loc.y-(C.y-0.06))/0.03))   # no lift over the forehead, so the front stays as approved
    return loc+nrm*max(lf+off*k,floor),nrm             # always above the scalp cap (0.0015): crown cards used to sit under it
def push_out(p,clr):
    loc,nrm,_,_=bvhB.find_nearest(p,0.2)
    if loc is None: return p
    ax=Vector((0,0.02,loc.z))
    if nrm.dot(loc-ax)<0: nrm=-nrm
    if nrm.dot(p-C*0+Vector((0,0,0))-loc)<0 and (p-loc).length<0.05: pass
    d=(p-loc)
    if d.dot(nrm)<clr: p=p+nrm*min(0.006,clr-d.dot(nrm))
    return p
# plate outline (front view half-width in m) the free-falling hair should not pass outside of
SPX=0.000277; CZ=1.5631
ROWS=np.array([320,400,480,560,640,720,800,880,960,1040,1120,1200]); HW=np.array([426,453,447,480,479,502,501,500,510,533,536,559])*SPX
def max_hw(z):
    row=627-(z-CZ)/SPX
    if row<320: return 0.2
    if row>1200: return HW[-1]+(row-1200)*0.00004
    return float(np.interp(row,ROWS,HW))
def grow(root,first_dir,off,zend,release_z,flare,bias=True,clr=None,ext=0,ramp=True):
    limk=rng.uniform(0.84,1.03)   # per-lock outline limit: ragged silhouette instead of a flat wall
    off_full=off; sl=0.0
    def offs(): return off_full*min(1.0,0.12+sl/0.07) if (off_full>0.005 and ramp) else off_full
    fl=0.0024 if (off_full>0.005 and ramp) else 0.0     # ramped (long) locks never dip under the scalp cap
    p,n=on_skull(root,offs(),fl); d=first_dir-n*first_dir.dot(n); d.normalize()
    pts=[p.copy()]; free=False; step=0.012
    q_=p.copy()
    for _ in range(ext):                 # start a little upstream of the root so neighbouring clumps overlap (no bald gaps)
        q_,_n=on_skull(q_-d*0.008,offs(),fl); pts.insert(0,q_.copy())
    while p.z>zend and len(pts)<220:
        if not free:
            g=G-n*G.dot(n)
            d=(d*0.55+g.normalized()*0.45) if g.length>1e-4 else d
            th_=math.degrees(math.atan2(p.x,-(p.y-C.y)))
            if bias and abs(th_)<55:      # sweep away from the face toward the sides/back
                r_=math.hypot(p.x,p.y-C.y)+1e-6
                e=Vector((-(p.y-C.y)/r_,p.x/r_,0))*math.copysign(1,th_ if abs(th_)>0.5 else p.x+1e-9)
                d=d+e*(1.4*min(1,(55-abs(th_))/20))
            d.normalize()
            sl+=step
            q,n=on_skull(p+d*step,offs(),fl)
            thq=abs(math.degrees(math.atan2(q.x,-(q.y-C.y))))
            if (n.z<-0.15 or q.z<release_z) and (thq>58 or not bias): free=True
            p=q
        else:
            d=(d*0.6+G*0.4).normalized()
            q=p+d*step
            # gentle outward drift on the sides, as the plate's outline widens toward the shoulders
            side=Vector((q.x,0,0))
            if abs(q.x)>0.03 and abs(q.x)>0.6*abs(q.y-C.y): q.x+=math.copysign(flare*step,q.x)
            q=push_out(q,(0.010+off) if clr is None else clr)
            lim=max_hw(q.z)*limk
            if abs(q.x)>lim: q.x=math.copysign(lim,q.x)
            d=(q-p).normalized(); p=q
        pts.append(p.copy())
    return pts
# one smooth comb direction for the whole scalp: away from a centre part that runs from the front hairline back to the
# crown (sideways next to the part, backward behind the crown). Separate direction zones left wedge-shaped bald gaps.
PART_Y=(-0.07,0.04)
def comb_dir(p):
    qy=min(max(p.y,PART_Y[0]),PART_Y[1])
    v=Vector((p.x,p.y-qy,0))
    if v.length<0.004: v=Vector((rng.choice([-1,1])*0.004,p.y-qy,0))
    v.normalize()
    return (v+Vector((0,0,-0.3))).normalized()
verts=[];faces=[];uvs=[]
def resample(pts,seg):
    L=np.cumsum([0]+[(pts[i+1]-pts[i]).length for i in range(len(pts)-1)])
    if L[-1]<1e-4: return pts
    out=[]
    for k in range(seg+1):
        s_=L[-1]*(k/seg)**0.9; j=min(int(np.searchsorted(L,s_)),len(pts)-1)
        if j==0: out.append(pts[0].copy()); continue
        f=(s_-L[j-1])/max(L[j]-L[j-1],1e-9); out.append(pts[j-1].lerp(pts[j],f))
    return out
def card(pts,width,variant,tipfrac=0.25,nrm_hint=None,point=False,twist=0.0):
    if len(pts)<3: return
    Ltot=sum((pts[i+1]-pts[i]).length for i in range(len(pts)-1))
    pts=resample(pts,int(np.clip(Ltot/0.03,4,14)))
    n_=len(pts)
    L=np.cumsum([0]+[(pts[i+1]-pts[i]).length for i in range(n_-1)]); L/=L[-1]
    b0=len(verts)
    for i,p in enumerate(pts):
        t=(pts[min(i+1,n_-1)]-pts[max(i-1,0)]).normalized()
        out=Vector((p.x,p.y-C.y,0)); out=out.normalized() if out.length>1e-5 else Vector((0,-1,0))
        if nrm_hint is not None: out=(out+nrm_hint).normalized()
        loc,nn,_,dd=bvhF.find_nearest(p)
        if dd<0.03:                      # near the skull: lie flat on it, not edge-on
            if nn.dot(p-C)<0: nn=-nn
            k_=min(1,max(0,(0.03-dd)/0.012)); out=(out*(1-k_)+nn*k_).normalized()
        if twist: out=Quaternion(t,twist)@out    # twisted outer clumps: strands fan out at the silhouette instead of a flat panel edge
        wv=t.cross(out)
        if wv.length<1e-4: wv=Vector((1,0,0))
        wv.normalize()
        f=L[i]; ww=(width*(1-0.55*f**1.6) if point else width*(1-0.75*max(0,(f-(1-tipfrac))/tipfrac)**1.5)*(0.85+0.15*min(1,f*6)))
        u0=(variant+0.03)/NV; u1=(variant+0.97)/NV
        for e,s in enumerate((-1,1)):
            verts.append(tuple(p+wv*s*ww*0.5)); uvs.append((u0 if e==0 else u1,1-(f**1.2 if point else f)))
        if i>0:
            a=b0+2*(i-1); faces.append((a,a+1,a+3,a+2))
# ---------------- roots on the skull (Fibonacci directions), exclude the face ----------------
roots=[]
N=750
for i in range(N):
    zz=1-(i+0.5)/N*1.25
    if zz<-0.25: break
    r_=math.sqrt(max(0,1-zz*zz)); ph=i*math.pi*(3-math.sqrt(5))
    d=Vector((r_*math.cos(ph),r_*math.sin(ph),zz))
    hit=bvhF.ray_cast(C+d*0.4,-d)
    if hit[0] is None: continue
    p=hit[0]; th=math.degrees(math.atan2(p.x,-(p.y-C.y)))
    a=abs(th)
    if a<62:  ok=p.z>1.712-0.0008*a              # front hairline (fringe covers the rest)
    elif a<115: ok=p.z>1.615-0.0004*(a-62)       # temples, above the ears
    else: ok=p.z>1.56
    if ok: roots.append((p,th))
print('roots',len(roots))
LAY=((0.006,0.018,0.026),(0.015,0.015,0.022),(0.023,0.012,0.018))
nlong=0
for (p,th) in roots:
    a=abs(th)
    for li,(off,wmin,wmax) in enumerate(LAY):
        if rng.random()<0.25*li: continue
        first=comb_dir(p)
        if a<110: zend=rng.uniform(1.02,1.16)       # sides/front: over the chest
        else: zend=rng.uniform(0.93,1.06)            # back: down the back
        top=(p-C).normalized().z>0.3
        offj=off*rng.uniform(0.75,1.5) if li==2 else off
        pts=grow(p,first,offj,zend,release_z=1.60 if a>100 else 1.63,flare=rng.uniform(0.08,0.18),ext=1 if top else 0)
        card(pts,rng.uniform(wmin,wmax),int(rng.integers(NV)),tipfrac=rng.uniform(0.2,0.4))
        nlong+=1
print('long clumps',nlong)
# ---------------- crown cover: short flat clumps under the long layers so no scalp shows on top of the head ----------------
ncr=0; N2=1400
for i in range(N2):
    zz=1-(i+0.5)/N2*2
    if zz<0.40: break
    r_=math.sqrt(max(0,1-zz*zz)); ph=i*math.pi*(3-math.sqrt(5))+0.7
    d=Vector((r_*math.cos(ph),r_*math.sin(ph),zz))
    hit=bvhF.ray_cast(C+d*0.4,-d)
    if hit[0] is None: continue
    p=hit[0]; th=math.degrees(math.atan2(p.x,-(p.y-C.y))); a=abs(th)
    if a<62 and not p.z>1.712-0.0008*a: continue
    if p.y<C.y-0.035: continue           # leave the forehead to the approved fringe
    first=comb_dir(p)
    pts=grow(p,first,0.003,p.z-rng.uniform(0.09,0.15),release_z=1.0,flare=0.0,ext=2)
    card(pts,rng.uniform(0.024,0.034),int(rng.integers(4,NV)),tipfrac=0.45)
    ncr+=1
print('crown cover clumps',ncr)
# whorl: clumps combed back over the top of the crown, where the side-parted and back-falling hair meet
nwh=0
for k in range(70):
    x=rng.uniform(-0.035,0.035); y=PART_Y[1]+rng.uniform(-0.03,0.03)
    hit=bvhF.ray_cast(Vector((x,y,2.2)),Vector((0,0,-1)))
    if hit[0] is None: continue
    p=hit[0]
    first=comb_dir(p)
    pts=grow(p,first,0.002,p.z-rng.uniform(0.07,0.13),release_z=1.0,flare=0.0,bias=False,ext=2)
    card(pts,rng.uniform(0.026,0.036),int(rng.integers(4,NV)),tipfrac=0.45)
    nwh+=1
print('whorl clumps',nwh)
# part cover: short clumps that start just across the centre part and lie over it, so the long clumps' see-through
# root ends never leave scalp showing along the part and crown
npc=0
for k in range(260):
    sg=rng.choice([-1,1]); x=-sg*rng.uniform(0.0,0.012); y=rng.uniform(-0.035,0.075)
    hit=bvhF.ray_cast(Vector((x,y,2.2)),Vector((0,0,-1)))
    if hit[0] is None: continue
    p=hit[0]
    first=Vector((sg,0.25 if y>0.04 else 0.0,-0.3)).normalized()
    pts=grow(p,first,0.0025,p.z-rng.uniform(0.06,0.11),release_z=1.0,flare=0.0,bias=False)
    card(pts,rng.uniform(0.022,0.032),int(rng.integers(4,NV)),tipfrac=0.45)
    npc+=1
print('part cover clumps',npc)
LIFT=0.0
# ---------------- fringe: piecey pointed clumps from the front of the crown to the brows, slight centre part ----------------
nfr=0
for li,(off,cnt) in enumerate(((0.004,70),(0.008,40),(0.012,22))):
    for k in range(cnt):
        th=rng.uniform(1.0,62)*rng.choice([-1,1])
        d=Vector((math.sin(math.radians(th))*0.6,-math.cos(math.radians(th))*0.6,rng.uniform(0.8,1.15))).normalized()
        hit=bvhF.ray_cast(C+d*0.4,-d)
        if hit[0] is None: continue
        rp=hit[0]
        a=abs(th)/62
        zend=rng.uniform(1.558,1.590)-0.05*a**2.0          # tips around the brows / upper lids, longer toward the temples
        first=Vector((math.sin(math.radians(th))*0.12,-1,-0.5)).normalized()
        pts=grow(rp,first,off,zend,release_z=1.628,flare=0.0,bias=False,clr=0.003+off*0.6,ramp=False)
        card(pts,rng.uniform(0.008,0.015),int(rng.integers(4)),point=True)
        nfr+=1
print('fringe clumps',nfr)
LIFT=0.003
# ---------------- face-framing locks: from the temples, straight down past the cheek edges ----------------
nfl=0
for k in range(70):
    side=1 if k%2 else -1; th=side*rng.uniform(42,68)
    d=Vector((math.sin(math.radians(th))*0.8,-math.cos(math.radians(th))*0.8,rng.uniform(0.55,0.8))).normalized()
    hit=bvhF.ray_cast(C+d*0.4,-d)
    if hit[0] is None: continue
    first=Vector((side*0.25,-0.2,-1)).normalized()
    pts=grow(hit[0],first,rng.uniform(0.004,0.012),rng.uniform(1.12,1.30),release_z=1.64,flare=0.02,bias=False,clr=0.006)
    card(pts,rng.uniform(0.010,0.016),int(rng.integers(NV)),tipfrac=0.35)
    nfl+=1
print('face locks',nfl)
me=bpy.data.meshes.new('Hair cards'); V=np.array(verts)
me.from_pydata(V.tolist(),[],faces); me.update()
uvl=me.uv_layers.new(name='UVMap')
for p in me.polygons:
    p.use_smooth=True
    for li in p.loop_indices: uvl.data[li].uv=uvs[me.loops[li].vertex_index]
ob=bpy.data.objects.new('Hair cards',me); old.users_collection[0].objects.link(ob); ob.parent=rig
# ---------------- skin weights from the old strand hair (same volume) ----------------
kd=KDTree(len(co_old))
for i,c in enumerate(co_old): kd.insert(c,i)
kd.balance()
gnames=[g.name for g in old.vertex_groups]; W=np.zeros((len(co_old),len(gnames)))
for v in old.data.vertices:
    for g in v.groups: W[v.index,g.group]=g.weight
groups={n:ob.vertex_groups.new(name=n) for n in gnames}
for i,p in enumerate(V):
    ws=np.zeros(len(gnames)); tot=0
    for (_,j,dist) in kd.find_n(Vector(p),6):
        wg=1/(dist+1e-3); ws+=W[j]*wg; tot+=wg
    ws/=tot
    for gi,n in enumerate(gnames):
        if ws[gi]>0.01: groups[n].add([i],float(ws[gi]),'REPLACE')
md=ob.modifiers.new('Dance deformation','ARMATURE'); md.object=rig
m=bpy.data.materials.new('Lady hair cards'); m.use_nodes=True; nt=m.node_tree
bsdf=nt.nodes['Principled BSDF']; t=nt.nodes.new('ShaderNodeTexImage')
t.image=bpy.data.images.load(os.path.join(TEX,'Lady_Hair_Cards.png'),check_existing=True); t.image.reload()
nt.links.new(t.outputs['Color'],bsdf.inputs['Base Color'])
clip=nt.nodes.new('ShaderNodeMath'); clip.operation='GREATER_THAN'; clip.inputs[1].default_value=0.4   # alpha clip, same as in game
nt.links.new(t.outputs['Alpha'],clip.inputs[0]); nt.links.new(clip.outputs[0],bsdf.inputs['Alpha'])
bsdf.inputs['Roughness'].default_value=0.5
try: bsdf.inputs['Specular IOR Level'].default_value=0.22
except Exception: pass
try: m.surface_render_method='DITHERED'
except Exception: pass
m.use_backface_culling=False
me.materials.append(m)
# ---------------- scalp cap: the face mesh's own skull above the hairline, dark ----------------
bm=bmesh.new(); bm.from_mesh(face.data)
keep=set()
for f in bm.faces:
    c=f.calc_center_median(); th=abs(math.degrees(math.atan2(c.x,-(c.y-C.y))))
    if (th<62 and c.z>1.668-0.0008*th) or (62<=th<115 and c.z>1.600) or (th>=115 and c.z>1.50):
        keep.add(f.index)
bmesh.ops.delete(bm,geom=[f for f in bm.faces if f.index not in keep],context='FACES')
for v in bm.verts:
    loc,nrm,_,_=bvhF.find_nearest(v.co)
    if nrm.dot(v.co-C)<0: nrm=-nrm
    v.co=loc+nrm*0.0015
capme=bpy.data.meshes.new('Scalp cap'); bm.to_mesh(capme); bm.free()
cap=bpy.data.objects.new('Scalp cap',capme); old.users_collection[0].objects.link(cap); cap.parent=rig
for g in face.vertex_groups: cap.vertex_groups.new(name=g.name)
cap.vertex_groups['Head'].add(list(range(len(capme.vertices))),1.0,'REPLACE')
cm_=cap.modifiers.new('Dance deformation','ARMATURE'); cm_.object=rig
cmat=bpy.data.materials.new('Lady scalp'); cmat.use_nodes=True; cb=cmat.node_tree.nodes['Principled BSDF']
cb.inputs['Base Color'].default_value=(0.022,0.020,0.020,1); cb.inputs['Roughness'].default_value=0.75   # same tone as the hair, so gaps read as hair in shadow, not scalp
try: cb.inputs['Specular IOR Level'].default_value=0.15
except Exception: pass
capme.materials.clear(); capme.materials.append(cmat)
for p in capme.polygons: p.material_index=0
# ---------------- hide the old strand hair ----------------
old.hide_render=True; old.hide_set(True)
col=bpy.data.collections.get('Old hair (not exported)') or bpy.data.collections.new('Old hair (not exported)')
if col.name not in bpy.context.scene.collection.children: bpy.context.scene.collection.children.link(col)
for c in list(old.users_collection): c.objects.unlink(old)
col.objects.link(old)
me.calc_loop_triangles(); capme.calc_loop_triangles()
print('TRIS hair cards',len(me.loop_triangles),'scalp cap',len(capme.loop_triangles),'old strand hair',len(old.data.polygons))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT,'data','stage3_hair.blend'),copy=True)
print('SAVED')
