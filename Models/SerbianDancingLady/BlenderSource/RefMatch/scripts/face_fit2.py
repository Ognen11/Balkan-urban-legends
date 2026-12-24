"""Stage 1b: reshape the Lady's face onto the front head plate (01) landmarks and outline.
blender -b data/stage1_head.blend --python face_fit2.py -- ROOT   -> data/stage1b_head.blend
Measured on the plate (ref face centre col 632, model axis x=0):
  the model's lower face was ~24 px (7 mm) short, its jaw 30-37 px per side too narrow, the inner eye
  corners 13 px too far out and 10 px too high, nose and mouth 7-8 px too low; cheeks had hollows,
  the nose bridge a hard ridge and the nostrils little pins.
Smooths those spots first, then applies a thin-plate-spline warp in the front plane (x, z)."""
import bpy, sys, os, numpy as np, mathutils
from mathutils.bvhtree import BVHTree
argv=sys.argv[sys.argv.index('--')+1:]; ROOT=argv[0]
SPX=0.000277; CZ=1.5631
def zr(r): return CZ-(np.asarray(r,float)-627)*SPX
def rz(z): return 627-(np.asarray(z,float)-CZ)/SPX
face=bpy.data.objects['Face and neck']; me=face.data
co=np.array([v.co[:] for v in me.vertices]); n=len(co)
mi=[i for i,m in enumerate(me.materials) if m and m.name=='Mouth interior'][0]
mouthv=np.array(sorted({v for p in me.polygons if p.material_index==mi for v in p.vertices}))
lids=np.concatenate([np.array([v.co[:] for v in bpy.data.objects[o].data.vertices]) for o in ('Left tapered lid margins.001','Right tapered lid margins.001')])
# ---------------- 1. smoothing of hollows / ridge / nostril pins ----------------
u=co[:,0]/SPX; r=rz(co[:,2]); au=np.abs(u); front=np.clip((-0.02-co[:,1])/0.02,0,1)
def soft(a,b,x,ramp): return np.clip((x-a)/ramp,0,1)*np.clip((b-x)/ramp,0,1)
w=np.zeros(n)
w=np.maximum(w,soft(585,815,r,25)*soft(85,265,au,25)*1.0)          # cheeks / under-eye hollows
w=np.maximum(w,soft(560,715,r,15)*soft(-1,48,au,12)*0.8)            # nose bridge ridge
w=np.maximum(w,np.exp(-(((au-34)/22)**2+((r-750)/16)**2))*1.0)     # nostril pins
w=np.maximum(w,soft(940,1030,r,20)*soft(-1,140,au,30)*0.8)          # flat chin plane
w*=front
def mind(P,Q):
    d=np.full(len(P),9.0)
    for i in range(0,len(Q),256):
        dd=np.sqrt(((P[:,None,:]-Q[None,i:i+256,:])**2).sum(2)).min(1); d=np.minimum(d,dd)
    return d
dl=mind(co,lids); dm=mind(co,co[mouthv])
w*=np.clip((dl-0.004)/0.004,0,1)*np.clip((dm-0.002)/0.003,0,1)
# the face is split into many islands with coincident seam vertices: smooth on welded positions
key=np.round(co*1e5).astype(np.int64); _,gid,ginv=np.unique(key,axis=0,return_index=True,return_inverse=True); ginv=ginv.ravel()
G=len(gid); gco=co[gid]; gw=np.zeros(G); np.maximum.at(gw,ginv,w)
nbs=set()
for e in me.edges:
    a,b=ginv[e.vertices[0]],ginv[e.vertices[1]]
    if a!=b: nbs.add((a,b)); nbs.add((b,a))
nbs=np.array(sorted(nbs)); off=nbs[:,0]; idx=nbs[:,1]; cnt=np.bincount(off,minlength=G)
def lap(P):
    s=np.zeros_like(P); np.add.at(s,off,P[idx]); return s/np.maximum(cnt,1)[:,None]-P
Pg=gco.copy()
for it in range(30):                     # Taubin: shrink then inflate, keeps volume
    Pg+= (0.5*gw)[:,None]*lap(Pg)
    Pg+= (-0.53*gw)[:,None]*lap(Pg)
P=Pg[ginv]
dd=np.linalg.norm(P-co,axis=1); im_=dd.argmax()
print('smooth move mm p99 %.2f max %.2f at u %.0f row %.0f y %.4f'%(np.percentile(dd,99)*1000,dd.max()*1000,u[im_],r[im_],co[im_,1]))
# cap: a vertex never travels more than 2.5 mm in smoothing (nostril interiors otherwise collapse far)
lim=0.0025; sc_=np.minimum(1,lim/np.maximum(dd,1e-9)); P=co+(P-co)*sc_[:,None]
co=P
# ---------------- 2. TPS warp in the front plane ----------------
# control points in (u px from axis, plate row) -> target (u, row); ref face centre = col 632
src=[];dst=[]
def cp(us,rs,ut,rt,sym=True):
    for s in ((1,-1) if sym else (1,)):
        src.append((s*us,rs)); dst.append((s*ut,rt))
def R(m):   # model row -> plate row (vertical remap: nose/mouth up 7-8 px, chin 24 px longer)
    return float(np.interp(m,[300,560,748,855,996,1060,1120],[300,560,741,847,1020,1075,1120]))
ref_hw={770:243,780:243.5,790:244,800:244,810:243,820:242,830:239.5,880:218,890:209.5,900:206.5,910:200,
        920:192.5,930:183.5,940:174.5,950:166,960:154,970:139,980:128,990:115,1000:101,1010:84,1020:0}
kk=sorted(ref_hw); hw=lambda R_: float(np.interp(R_,kk,[ref_hw[k] for k in kk]))
# eyes (lid margins): inner/outer corners, lid top/bottom
cp(76.4,551.3,63.5,561); cp(186.3,543.5,182.5,542.5); cp(131.3,530.4,123,530); cp(131.3,567.2,123,570)
cp(105,533,94,534); cp(158,533,152,533); cp(105,564,94,568); cp(158,563,152,563)
# brows and forehead follow the eyes a little, crown fixed
for uu in (0,60,130,190): cp(uu,490,uu*0.94,490)
for uu in (0,100,200,280): cp(uu,380,uu,380)
for uu in (0,150,260): cp(uu,300,uu,300)
# nose: tip, nostrils, bridge
cp(0,732,0,725,False); cp(33.5,748,35,741); cp(62,742,68,735); cp(0,620,0,620,False); cp(0,760,0,752,False)
# mouth: corners, centre, lips
cp(122,855,107.5,847); cp(0,855,0,847,False); cp(0,830,0,820,False); cp(0,880,0,880,False); cp(60,856,55,848)
# model jawline (front-view silhouette from a ray-cast depth scan) -> plate outline
f_bvh=BVHTree.FromPolygons([mathutils.Vector(p) for p in co],[tuple(p.vertices) for p in me.polygons])
def depth(c,row):
    h=f_bvh.ray_cast(mathutils.Vector((c*SPX,-0.5,float(zr(row)))),mathutils.Vector((0,1,0)))
    return h[0].y if h[0] is not None else np.nan
jaw=[]
us=np.arange(0,300,1.0); dn=np.array([depth(x,1045) for x in us])   # neck front depth per column
for m in range(800,1004,8):
    d=np.array([depth(x,m) for x in us])
    okc=np.isfinite(d)&np.isfinite(dn)&(d<dn-0.006)    # face surface clearly in front of the neck
    edge=None
    if okc.any():
        j=int(np.argmax(~okc)) if (~okc).any() else len(us)
        edge=us[j-1] if j>0 else None                  # contiguous run from the axis outward
    if m<900:                                          # higher up the jaw edge is a depth jump to the ear/neck side
        for j in range(len(us)-1):
            if np.isfinite(d[j]) and (not np.isfinite(d[j+1]) or d[j+1]-d[j]>0.006): edge=us[j]; break
    if edge is not None and jaw and jaw[-1][1] is not None and edge<jaw[-1][1]*0.6 and m<990: edge=None   # glitch
    jaw.append((m,edge))
for m,e in jaw:
    if e is None or e<5: continue
    t=hw(R(m))
    if t<=0: continue
    cp(e,m,t,R(m))
print('jaw',[(m,e) for m,e in jaw])
cp(0,996,0,1020,False); cp(0,960,0,R(960),False); cp(0,930,0,R(930),False)
# cheeks and temples: little change; neck and below fixed
for uu,rr in ((246,760),(268,700),(240,650)): cp(uu,rr,uu-2,rr)
for uu in (0,100,184,230): cp(uu,1090,uu,1090); cp(uu,1130,uu,1130)
src=np.array(src,float); dst=np.array(dst,float)
# de-duplicate the axis points that cp(...,sym=True) mirrored onto themselves
_,ui=np.unique(np.round(src,2),axis=0,return_index=True); src=src[np.sort(ui)]; dst=dst[np.sort(ui)]
def U(rr): return np.where(rr>0,rr*rr*np.log(np.maximum(rr,1e-9)),0)
N=len(src); K=U(np.sqrt(((src[:,None]-src[None])**2).sum(2)))
Pm=np.hstack([np.ones((N,1)),src]); A=np.zeros((N+3,N+3)); A[:N,:N]=K+np.eye(N)*2.0; A[:N,N:]=Pm; A[N:,:N]=Pm.T
rhs=np.zeros((N+3,2)); rhs[:N]=dst-src; W=np.linalg.solve(A,rhs)
def tps(q):
    out=np.zeros((len(q),2))
    for i in range(0,len(q),4096):
        qq=q[i:i+4096]; k=U(np.sqrt(((qq[:,None]-src[None])**2).sum(2)))
        out[i:i+4096]=k@W[:N]+np.hstack([np.ones((len(qq),1)),qq])@W[N:]
    return out
print('controls',N,'residual px',np.abs(tps(src)-(dst-src)).max())
def apply(o,P):
    q=np.stack([P[:,0]/SPX,rz(P[:,2])],1); d=tps(q)
    wy=np.clip((0.035-P[:,1])/0.04,0.2,1.0)            # front of the head moves fully, nape less
    wz=np.clip((1150-q[:,1])/40,0,1)                     # nothing below the neck moves
    ww=(wy*wz)[:,None]
    P=P.copy(); P[:,0]+=d[:,0]*SPX*ww[:,0]; P[:,2]-=d[:,1]*SPX*ww[:,0]
    return P
newf=apply(face,co); tpsf=newf.copy()
# ---------------- 3. profile (depth) corrections from the profile plate ----------------
# after aligning the profile plate on the nose-to-chin landmarks (offset 93 px, scale 1) the model's
# profile matches within ~4 px except: lower lip 20 px too far forward, upper nose bridge 6-11 px too
# deep, and the neck front ~35 px (10 mm) too far forward under the chin.
u2=newf[:,0]/SPX; r2=rz(newf[:,2]); y2=newf[:,1]
frontish=np.clip((-0.03-y2)/0.015,0,1)
dy=np.zeros(len(newf))
# data-driven midline depth: ref profile edge mapped onto model rows by landmarks, depth offset 93 px
REF=os.path.join(os.path.dirname(ROOT),'ModelingReferences','Bloodstained')
im=bpy.data.images.load(os.path.join(REF,'02_DancingLady_Head_Left_Profile.png')); w_,h_=im.size
pa=np.array(im.pixels[:],np.float32).reshape(h_,w_,4)[::-1,:,:3]
pbg=np.median(pa[:,:40].reshape(-1,3),0); pd=np.abs(pa-pbg).sum(2)
pedge=np.array([np.argmax(pd[yy_]>0.12) for yy_ in range(h_)]).astype(float)
# drop the lip-line shadow spikes
for yy_ in range(1,h_-1):
    if pedge[yy_]-0.5*(pedge[yy_-1]+pedge[yy_+1])>12: pedge[yy_]=0.5*(pedge[yy_-1]+pedge[yy_+1])
LM_ref=[540,552,686,738,782,802,836,884,932,978]
LM_mod=[538,550,724,778,796,822,840,914,950,1016]
mrows=np.arange(536,1016)
tcol=np.interp(np.interp(mrows,LM_mod,LM_ref),np.arange(h_),pedge)+93
ty=(tcol-627)*SPX+0.001                                       # target midline y
mid=np.abs(newf[:,0])<0.0035
my=np.full(len(mrows),np.nan)
for i,rr_ in enumerate(mrows):
    s_=mid&(np.abs(r2-rr_)<3)&(y2<-0.03)
    if s_.any(): my[i]=y2[s_].min()
ok=np.isfinite(my); my=np.interp(mrows,mrows[ok],my[ok])
d_=ty-my
# the mouth slit rows are noisy on both sides: bridge them
slit=(mrows>=812)&(mrows<=832); d_[slit]=np.interp(mrows[slit],mrows[~slit],d_[~slit])
k_=np.exp(-0.5*(np.arange(-10,11)/3.5)**2); k_/=k_.sum(); d_=np.convolve(np.pad(d_,10,mode='edge'),k_,'valid')
d_*=np.clip((mrows-536)/14,0,1)                               # fade in under the brow (forehead hidden by hair in the plate)
for rr_ in range(540,1016,24): print('  row',rr_,'depth change px %.1f'%(d_[rr_-536]/SPX))
d_=np.clip(d_,-15*SPX,30*SPX)
dyrow=np.interp(r2,mrows,d_,left=0,right=0)
sig=np.interp(r2,[520,560,610,700,770,800,880,940,1016],[95,95,45,32,45,70,80,110,120])
dl2=mind(newf,np.concatenate([np.array([v.co[:] for v in bpy.data.objects[o].data.vertices]) for o in ('Left tapered lid margins.001','Right tapered lid margins.001','Eyes')]))
dy=dyrow/SPX*np.exp(-(u2/sig)**2)*frontish*np.clip((dl2-0.003)/0.006,0,1)
# fuller cheeks: fill the hollow under the cheekbone (the plates show round young cheeks)
cheek=np.exp(-(((au2:=np.abs(u2))-165)/75)**2-((r2-705)/80)**2)*np.clip((0.0-y2)/0.02,0,1)
dy+= -30*cheek
neck=np.clip((r2-1018)/20,0,1)*np.clip((1190-r2)/60,0,1)*np.exp(-(u2/120)**2)*np.clip((0.0-y2)/0.02,0,1)
dy+= 36*neck
newf[:,1]+=dy*SPX
print('profile edits max mm',np.abs(dy).max()*SPX*1000)
# ---------------- 4. nostril pins: the little nostril islands stand proud of the nose; sink them ----------------
isl=np.zeros(n,int)-1
import bmesh
bm=bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table()
k=0
for v in bm.verts:
    if isl[v.index]>=0: continue
    st=[v]; isl[v.index]=k
    while st:
        a=st.pop()
        for e in a.link_edges:
            b=e.other_vert(a)
            if isl[b.index]<0: isl[b.index]=k; st.append(b)
    k+=1
bm.free()
sz=np.bincount(isl)
pin=np.zeros(n,bool)
for i in range(k):
    if sz[i]>220: continue
    m_=isl==i; uu=np.abs(u2[m_]); rr_=r2[m_]
    if uu.mean()>12 and uu.mean()<55 and rr_.mean()>728 and rr_.mean()<765 and y2[m_].mean()<-0.088: pin|=m_
newf[pin,1]+=0.0022; newf[pin,2]+=0.0006
print('nostril island verts sunk',pin.sum())
# ---------------- 5. relax the displacement field over the welded surface (no ripples) ----------------
D=newf-tpsf; Dg=np.zeros((G,3)); cntg=np.bincount(ginv,minlength=G)[:,None]; np.add.at(Dg,ginv,D); Dg/=np.maximum(cntg,1)
pinG=np.zeros(G,bool); pinG[ginv[pin]]=True
for it in range(35):
    Dg+= 0.5*lap(Dg)*(~pinG)[:,None]
D2=Dg[ginv]; D2[pin]=D[pin]
newf=tpsf+D2
me.vertices.foreach_set('co',newf.astype(np.float32).ravel()); me.update()
dw=np.linalg.norm(newf-co,axis=1); iw=dw.argmax(); print('face warp mm p99 %.2f max %.2f at u %.0f row %.0f'%(np.percentile(dw,99)*1000,dw.max()*1000,co[iw,0]/SPX,rz(co[iw,2])))
for on in ('Eyes','Left tapered lid margins.001','Right tapered lid margins.001'):
    o=bpy.data.objects[on]; Q=np.array([v.co[:] for v in o.data.vertices])
    Q=apply(o,Q)
    o.data.vertices.foreach_set('co',Q.astype(np.float32).ravel()); o.data.update()
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT,'data','stage1b_head.blend'),copy=True)
print('SAVED')
