"""Stage 4: rebuild the dress as one lean garment fitted to the old dress panels.
Body tube (bodice + gathered skirt with a clean hem), slim sleeves with bell cuffs, a thin sash with a bow at the back.
blender -b data/stage3_hair.blend --python dress_build.py -- ROOT  -> data/stage4_dress.blend"""
import bpy, bmesh, sys, os, math, numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
argv=sys.argv[sys.argv.index('--')+1:]; ROOT=argv[0]
rng=np.random.default_rng(11)
old=bpy.data.objects['Dress and sash']; rig=bpy.data.objects['DancingLadyRig']
me0=old.data; co0=np.array([v.co[:] for v in me0.vertices])
gn=[g.name for g in old.vertex_groups]; W0=np.zeros((len(co0),len(gn)))
for v in me0.vertices:
    for g in v.groups: W0[v.index,g.group]=g.weight
# ---- torso/skirt panels only (the 8 big islands) ----
bm=bmesh.new(); bm.from_mesh(me0); bm.verts.ensure_lookup_table()
seen=np.zeros(len(bm.verts),bool); comp=np.full(len(bm.verts),-1); sizes=[]
for v in bm.verts:
    if seen[v.index]: continue
    st=[v]; seen[v.index]=True; cid=len(sizes); n=0
    while st:
        x=st.pop(); comp[x.index]=cid; n+=1
        for e in x.link_edges:
            y=e.other_vert(x)
            if not seen[y.index]: seen[y.index]=True; st.append(y)
    sizes.append(n)
sizes=np.array(sizes); panel=sizes[comp]>1000
bmP=bm.copy(); bmP.verts.ensure_lookup_table()
bmesh.ops.delete(bmP,geom=[v for v in bmP.verts if not panel[v.index]],context='VERTS')
bvhP=BVHTree.FromBMesh(bmP)
print('panel verts',panel.sum())
AXC=np.array([0.0,0.012])
def ray_last(o,d,maxd=0.4):
    """outermost hit of the panels along a ray (the outer fabric shell)"""
    o=Vector(o); d=Vector(d).normalized(); last=None; t=0.0
    for _ in range(12):
        h=bvhP.ray_cast(o+d*(t+1e-4),d,maxd-t)
        if h[0] is None: break
        t=(h[0]-o).length; last=h[0]
    return last
# ---- body profiles ----
NC=96; NR=46
ths=np.arange(NC)/NC*2*np.pi-np.pi          # th=-pi..pi, 0 = front (-Y), +pi/2 = her left (+X)
def dirv(t): return np.array([math.sin(t),-math.cos(t)])
C=np.array([0.0,0.012,1.22])
profiles=[]
for t in ths:
    dv=dirv(t); pts=[]
    for ph in np.radians(np.arange(84,-31,-2.0)):
        d=(dv[0]*math.cos(ph),dv[1]*math.cos(ph),math.sin(ph))
        h=ray_last(C,d)
        if h is not None and h.z>1.17: pts.append(np.array(h))
    for z in np.arange(1.17,0.205,-0.01):
        h=ray_last((AXC[0],AXC[1],z),(dv[0],dv[1],0))
        if h is not None: pts.append(np.array(h))
    profiles.append(pts)
# convert to (r,z) per column, cleaned
def rz(p): d=p[:2]-AXC; return np.hypot(*d),p[2]
prof_rz=[np.array([rz(p) for p in P]) if len(P) else np.zeros((0,2)) for P in profiles]
ztop=np.array([P[:,1].max() if len(P) else np.nan for P in prof_rz])
# fill missing tops (armhole gaps) from neighbours
for _ in range(10):
    nb=np.nanmean(np.stack([np.roll(ztop,1),np.roll(ztop,-1)]),0); ztop=np.where(np.isnan(ztop),nb,ztop)
# radius as function of z on a fixed z grid per column (bodice part via the r of the elevation hits)
ZG=np.arange(0.165,1.46,0.005); RG=np.full((NC,len(ZG)),np.nan)
for c,P in enumerate(prof_rz):
    if len(P)<3: continue
    o=np.argsort(P[:,1]); zz=P[o,1]; rr=P[o,0]
    ok=(ZG>=zz.min())&(ZG<=zz.max()); RG[c,ok]=np.interp(ZG[ok],zz,rr)
    lo=ZG<zz.min(); RG[c,lo]=rr[0]                      # extend to the new hem straight down
# fill holes across columns, smooth
for _ in range(20):
    nb=np.nanmean(np.stack([np.roll(RG,1,0),np.roll(RG,-1,0)]),0); RG=np.where(np.isnan(RG),nb,RG)
for c in range(NC):
    r=RG[c]; ok=np.isfinite(r)
    if ok.any(): RG[c]=np.interp(ZG,ZG[ok],r[ok])
for _ in range(3): RG=(np.roll(RG,1,0)+2*RG+np.roll(RG,-1,0))/4
k=np.array([1,4,6,4,1])/16
RG=np.array([np.convolve(np.pad(r,2,mode='edge'),k,mode='valid') for r in RG])
zt_s=ztop.copy()
for _ in range(2): zt_s=(np.roll(zt_s,1)+2*zt_s+np.roll(zt_s,-1))/4
# a cleaner, slightly deeper wrap V at the front
for c,t in enumerate(ths):
    a=abs(t)
    if a<np.radians(40): zt_s[c]=min(zt_s[c],1.250+0.20*(a/np.radians(40))**1.3)
Z_SASH0,Z_SASH1=1.112,1.150; HEM=0.165
def skirt_scale(z):
    k=np.clip((1.04-z)/(1.04-HEM),0,1); return 1+0.14*k
NPLEAT=24
def body_point(c,z,extra=0.0):
    t=ths[c%NC]; r=np.interp(z,ZG,RG[c%NC])
    if z<Z_SASH0:
        r*=skirt_scale(z)
        a=(0.0015+0.010*np.clip((Z_SASH0-z)/(Z_SASH0-HEM),0,1)**0.8)
        r+=a*math.cos(NPLEAT*t)
    else:
        # gathered bodice under the bust: tiny ripples
        r+=0.0015*math.cos(NPLEAT*t)*np.clip((1.25-z)/0.1,0,1)
    r+=extra; dv=dirv(t)
    return np.array([AXC[0]+r*dv[0],AXC[1]+r*dv[1],z])
# rows: along z from the neckline to the hem, denser in the bodice
verts=[]; faces=[]; uvs=[]; part=[]
def add_grid(P,U,partid,close=True):
    nr,nc=len(P),len(P[0]); b0=len(verts)
    for i in range(nr):
        for j in range(nc): verts.append(P[i][j]); uvs.append(U[i][j]); part.append(partid)
    for i in range(nr-1):
        for j in range(nc-1):
            a=b0+i*nc+j; faces.append((a,a+1,a+nc+1,a+nc))
    return b0
# body tube: columns from centre back around to centre back (the UV seam is at the back)
order=list(range(0,NC))+[0]
fo=bpy.data.objects['Face and neck'].data
bvhN=BVHTree.FromPolygons([v.co.copy() for v in fo.vertices],[tuple(p.vertices) for p in fo.polygons])
def neck_r(t,z):
    dv=dirv(t); o=Vector((AXC[0],AXC[1],z)); d=Vector((dv[0],dv[1],0)); last=None; tt=0
    for _ in range(8):
        h=bvhN.ray_cast(o+d*(tt+1e-4),d,0.4-tt)
        if h[0] is None: break
        tt=(h[0]-o).length; last=tt
    return last
NROOF=5
P=[];U=[]
rowsP=[[None]*(NC+1) for _ in range(NROOF+NR)]
for jj,c in enumerate(order):
    t=ths[c]; zt=zt_s[c]; side=math.sin(t)**2
    droof=0.072*side
    zs=zt-droof
    rn=neck_r(t,zt)
    rs=np.interp(zs,ZG,RG[c])*(1-0.05*side)
    if rn is None or side<0.15: rn=np.interp(zt,ZG,RG[c])
    else: rn=min(rn+0.008,rs)
    for k in range(NROOF):
        f=k/NROOF
        z=zt-droof*(f**1.6); r=rn+(rs-rn)*(1-(1-f)**2)
        dv=dirv(t); rowsP[k][jj]=np.array([AXC[0]+r*dv[0],AXC[1]+r*dv[1],z])
    for i,s_ in enumerate(np.linspace(0,1,NR)):
        z=zs-(zs-HEM)*(s_**1.05); rowsP[NROOF+i][jj]=body_point(c,z)
NT_=NROOF+NR
for i in range(NT_):
    P.append(rowsP[i]); U.append([(jj/NC,0.30+0.70*(1-i/(NT_-1))) for jj in range(NC+1)])
body_b0=add_grid(P,U,0)
nbody=len(verts)
# ---- sleeves ----
def catmull(pts,n):
    pts=[np.array(p) for p in pts]; out=[]
    P_=[pts[0]]+pts+[pts[-1]]
    for i in range(1,len(P_)-2):
        p0,p1,p2,p3=P_[i-1],P_[i],P_[i+1],P_[i+2]
        for u in np.linspace(0,1,n,endpoint=False):
            out.append(0.5*((2*p1)+(-p0+p2)*u+(2*p0-5*p1+4*p2-p3)*u*u+(-p0+3*p1-3*p2+p3)*u**3))
    out.append(pts[-1]); return np.array(out)
B=rig.data.bones
NS=16
sleeve_info=[]
for side,sg in (('L',1),('R',-1)):
    J=np.array(B['UpperArm.'+side].head_local); E=np.array(B['UpperArm.'+side].tail_local)
    Wr=np.array(B['Hand.'+side].head_local); Hd=np.array(B['Hand.'+side].tail_local)
    S0=np.array([sg*0.125,0.012,1.345]); J=J+np.array([-sg*0.014,0,-0.032])
    fa=(Wr-E)/np.linalg.norm(Wr-E); end=Wr+fa*0.025
    ctrl=[S0,(S0+J)/2+np.array([0,0,0.004]),J,J+(E-J)*0.5,E,E+(Wr-E)*0.5,end]
    path=catmull(ctrl,4)
    L=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(path,axis=0),axis=1))]); tt=L/L[-1]
    tJ=np.interp(0,[0],[0]);
    # radius profile along the sleeve (by fraction of length): cap, slim upper arm, slim elbow, bell from mid-forearm
    def rad(t):
        return float(np.interp(t,[0,0.10,0.18,0.45,0.62,0.76,0.89,1.0],[0.040,0.044,0.041,0.038,0.037,0.040,0.048,0.060]))
    rows=[];urows=[]
    up=np.array([0,0,1.0])
    for i,(p,t) in enumerate(zip(path,tt)):
        tg=path[min(i+1,len(path)-1)]-path[max(i-1,0)]; tg/=np.linalg.norm(tg)
        ax1=np.cross(tg,np.array([0,1.0,0])); ax1/=np.linalg.norm(ax1)   # roughly outward (x)
        ax2=np.cross(tg,ax1)
        r=rad(t); row=[];urow=[]
        for j in range(NS+1):
            a=j/NS*2*np.pi
            # slightly oval cross-section, the bell hangs a little lower on the inside of the wrist
            rr=r*(1.0+0.08*math.cos(2*a))
            q=p+ax1*math.cos(a)*rr+ax2*math.sin(a)*rr
            row.append(q); u0=0.0 if side=='L' else 0.5
            urow.append((u0+0.5*j/NS, 0.02+0.26*(1-t)))
        rows.append(row); urows.append(urow)
    b0=add_grid(rows,urows,1 if side=='L' else 2)
    sleeve_info.append((side,b0,len(rows),tt,path))
nsl=len(verts)
# ---- sash band ----
SR=[Z_SASH1,(Z_SASH0+Z_SASH1)/2,Z_SASH0]
P=[];U=[]
for i,z in enumerate(SR):
    row=[];urow=[]
    for jj,c in enumerate(order):
        p=body_point(c,z,extra=0.0075 if i==1 else 0.0055)
        row.append(p); urow.append((jj/NC*0.70, 0.005+0.025*(1-i/2)))
    P.append(row);U.append(urow)
add_grid(P,U,3)
# ---- bow at the back ----
cback=NC//2  # th index for -pi..: ths[0]=-pi -> index 0 is the back
def back_point(x,z,extra):
    # point on the back of the body surface at horizontal offset x
    t=-np.pi+math.asin(np.clip(x/0.12,-1,1)) if x>=0 else np.pi+math.asin(np.clip(x/0.12,-1,1))
    c=int(round(((t+np.pi)/(2*np.pi))*NC))%NC
    p=body_point(c,z,extra); return p
yb=body_point(0,1.131,0.006)[1]
def ribbon(path,width,normal_fn,uv0,uv1,partid):
    P=[];U=[]
    n=len(path)
    for i,p in enumerate(path):
        wdir=normal_fn(i,p)
        P.append([p-wdir*width/2,p+wdir*width/2]); f=i/(n-1)
        U.append([(uv0[0],uv0[1]+(uv1[1]-uv0[1])*f),(uv1[0],uv0[1]+(uv1[1]-uv0[1])*f)])
    add_grid(P,U,partid)
zc_bow=1.132
for sg in (1,-1):
    # loop: ellipse sticking out sideways from the knot, ribbon width vertical
    pts=[]
    for a in np.linspace(0,2*np.pi,17):
        x=sg*(0.034-0.032*math.cos(a)); y=yb+0.008+0.010*math.sin(a)*(1 if sg>0 else -1)
        z=zc_bow+0.004*math.sin(a)
        pts.append(np.array([x,y,z]))
    ribbon(pts,0.026,lambda i,p:np.array([0,0,1.0]),(0.72,0.0),(0.76,0.028),4)
    # tail: from the knot down the back of the skirt
    pts=[]
    for i,z in enumerate(np.linspace(zc_bow-0.006,0.86,12)):
        f=i/11; x=sg*(0.008+0.030*f)
        p=back_point(x,z,0.008+0.004*f); pts.append(p)
    def nfn(i,p,pts=pts):
        a=pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]; a/=np.linalg.norm(a)
        n=np.array([0,1.0,0]); w=np.cross(a,n); return w/np.linalg.norm(w)
    ribbon(pts,0.024,nfn,(0.78 if sg>0 else 0.82,0.0),(0.81 if sg>0 else 0.85,0.028),4)
# knot
kn=[]
for i,z in enumerate((zc_bow+0.017,zc_bow,zc_bow-0.017)):
    row=[]
    for a in np.linspace(-np.pi/2,np.pi/2,6):
        row.append(np.array([0.013*math.sin(a),yb+0.006+0.012*math.cos(a),z]))
    kn.append(row)
add_grid(kn,[[(0.87+0.03*j/5,0.003+0.02*i/2) for j in range(6)] for i in range(3)],4)
# ---- build mesh ----
V=np.array(verts)
me=bpy.data.meshes.new('Lady dress'); me.from_pydata(V.tolist(),[],faces); me.update()
uvl=me.uv_layers.new(name='UVMap')
for poly in me.polygons:
    for li in poly.loop_indices:
        uvl.data[li].uv=uvs[me.loops[li].vertex_index]
bmx=bmesh.new(); bmx.from_mesh(me); bmx.verts.ensure_lookup_table()
bmesh.ops.remove_doubles(bmx,verts=[bmx.verts[i] for i in range(nbody)],dist=1e-6)   # weld the body seam, uvs stay split
bmesh.ops.recalc_face_normals(bmx,faces=bmx.faces[:])
bmx.to_mesh(me); bmx.free()
ob=bpy.data.objects.new('Lady dress',me); old.users_collection[0].objects.link(ob); ob.parent=rig
for p in me.polygons: p.use_smooth=True
# ---- weights ----
gr={n:ob.vertex_groups.new(name=n) for n in gn}
torso_idx=np.where(panel)[0]
kdt=KDTree(len(torso_idx))
for k_,i in enumerate(torso_idx): kdt.insert(co0[i],k_)
kdt.balance()
Vn=np.array([v.co[:] for v in me.vertices])
# map new verts to parts via nearest original vertex
part=np.array(part); kd2=KDTree(len(V))
for i,p in enumerate(V): kd2.insert(p,i)
kd2.balance()
newpart=np.array([part[kd2.find(Vector(p))[1]] for p in Vn])
def setw(i,ws):
    tot=sum(ws.values())
    for n,w in ws.items():
        if w/tot>0.005: gr[n].add([i],w/tot,'REPLACE')
for i,p in enumerate(Vn):
    pt=newpart[i]
    if pt in (1,2):
        side='L' if pt==1 else 'R'
        info=[s for s in sleeve_info if s[0]==side][0]; path=info[4]; tt=info[3]
        d=np.linalg.norm(path-p,axis=1); t=tt[int(np.argmin(d))]
        if t<0.12: ws={'Chest':1-t/0.12+1e-3,'UpperArm.'+side:t/0.12+1e-3}
        elif t<0.40: ws={'UpperArm.'+side:1.0}
        elif t<0.52: k_=(t-0.40)/0.12; ws={'UpperArm.'+side:1-k_+1e-3,'Forearm.'+side:k_+1e-3}
        elif t<0.80: ws={'Forearm.'+side:1.0}
        else: k_=(t-0.80)/0.20; ws={'Forearm.'+side:1-0.6*k_,'Cuff.'+side:0.6*k_+1e-3}
        setw(i,ws)
    else:
        ws={}
        for (q,k_,dd) in kdt.find_n(Vector(p),6):
            w=1/(dd+2e-3); j=torso_idx[k_]
            for gi,n in enumerate(gn):
                if W0[j,gi]>0 and not any(s in n for s in ('Arm','Cuff')): ws[n]=ws.get(n,0)+W0[j,gi]*w
        if not ws: ws={'Chest':1}
        setw(i,ws)
md=ob.modifiers.new('Dance deformation','ARMATURE'); md.object=rig
# material: reuse the old dress material for now (repainted in the next step)
m=bpy.data.materials.new('Lady dress'); m.use_nodes=True
bs=m.node_tree.nodes['Principled BSDF']; bs.inputs['Base Color'].default_value=(0.80,0.79,0.77,1); bs.inputs['Roughness'].default_value=0.85
m.use_backface_culling=False
me.materials.append(m)
# hide the old dress + seams/threads (kept for reference, not exported)
col=bpy.data.collections.get('Old dress (not exported)') or bpy.data.collections.new('Old dress (not exported)')
if col.name not in [c.name for c in bpy.context.scene.collection.children]: bpy.context.scene.collection.children.link(col)
for n in ('Dress and sash','Seams and frayed threads'):
    o=bpy.data.objects[n]
    for c in list(o.users_collection): c.objects.unlink(o)
    col.objects.link(o); o.hide_render=True; o.hide_set(True)
me.calc_loop_triangles()
print('TRIS new dress',len(me.loop_triangles),'old dress',len(me0.polygons),'+ seams',len(bpy.data.objects['Seams and frayed threads'].data.polygons))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT,'data','stage4_dress.blend'),copy=True)
print('SAVED')
