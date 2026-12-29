import numpy as np, cv2, math, json
from scipy.spatial import cKDTree
from scipy import ndimage
from common import *
from switchback import switchbacks
h=np.load('plateau.npy'); h0=load_orig(); W=np.load('W.npy')
hs=cv2.GaussianBlur(h.astype(np.float32),(0,0),6).astype(np.float64)
# ---------------- path layout ----------------
LOG=(88,4); A=(-75,-205); P=(-150,-252); B=(-242,-398); C0=(-240,-566); C1=(-290,-624); E=(-302,-640); T=(-310,-650)
s1=switchbacks(hs,P,B,g=0.12,half_width=30,first_side=1)
s2=switchbacks(hs,s1[-1],C0,g=0.12,half_width=28,first_side=-1)
def resample(pts,step=0.5):
    pts=np.array(pts,float); d=np.r_[0,np.cumsum(np.hypot(*np.diff(pts,axis=0).T))]
    s=np.arange(0,d[-1],step); return np.c_[np.interp(s,d,pts[:,0]),np.interp(s,d,pts[:,1])]
def smooth_poly(p,sig):
    q=p.copy(); q[:,0]=ndimage.gaussian_filter1d(p[:,0],sig,mode='nearest'); q[:,1]=ndimage.gaussian_filter1d(p[:,1],sig,mode='nearest'); return q
main=resample([A,(-110,-228)]+s1+s2[1:]+[(-236,-525),C0],0.5)
main=smooth_poly(main,6)            # 3 m smoothing
slot=resample([C0,(-252,-579),(-264,-594),(-276,-609),C1],0.5)
top=resample([C1,E,T],0.5)
route=np.vstack([main,slot[1:],top[1:]])
seg_id=np.r_[np.zeros(len(main)),np.ones(len(slot)-1),2*np.ones(len(top)-1)].astype(int)
ds=np.r_[0,np.cumsum(np.hypot(*np.diff(route,axis=0).T))]
print('route length',ds[-1])
# ---------------- height profile ----------------
ht=np.array([sample(hs,x,z) for x,z in route])
hp=ndimage.gaussian_filter1d(ht,24)          # 12 m smoothing
iC0=np.argmax(seg_id==1); iC1=np.argmax(seg_id==2)
hp[iC0:iC1+1]=np.linspace(hp[iC0],sample(h,*C1),iC1-iC0+1)   # slot = straight stair ramp
hp[iC1:]=np.linspace(hp[iC1],152.0,len(hp)-iC1)
# grade limits outside slot: rise <= 0.17, descent <= 0.04
for _ in range(3):
    for i in range(1,len(hp)):
        if iC0<i<=iC1: continue
        dsi=ds[i]-ds[i-1]; hp[i]=min(max(hp[i],hp[i-1]-0.04*dsi),hp[i-1]+0.17*dsi)
    for i in range(len(hp)-2,-1,-1):
        if iC0<=i<iC1: continue
        dsi=ds[i+1]-ds[i]; hp[i]=max(hp[i],hp[i+1]-0.17*dsi)
hp[:iC0]=ndimage.gaussian_filter1d(hp[:iC0],6,mode='nearest')
grade=np.gradient(hp,ds)
print('grade p50/p95/max (main)',np.percentile(grade[:iC0],[50,95]),grade[:iC0].max(),' slot',grade[iC0:iC1].mean())
# ---------------- carve ----------------
half=1.9+0.45*fbm(route[:,0],route[:,1],1/40,2,501)       # 2.9 .. 4.7 m wide
half[iC0:iC1]=1.6                                          # slot narrower 3.2 m
half[:60]=2.4
tree=cKDTree(route)
mask_box=(WX>-360)&(WX<-40)&(WZ>-680)&(WZ<-180)
pts=np.c_[WX[mask_box],WZ[mask_box]]
d,idx=tree.query(pts,distance_upper_bound=40)
ok=np.isfinite(d)
H=h.copy(); hv=H[mask_box]
dd=d[ok]; ii=idx[ok]
hpi=hp[ii]; core=half[ii]; delta=hv[ok]-hpi
is_slot=(seg_id[ii]==1)
a_cut=np.where(is_slot,1.6,0.95); a_fill=0.75   # tan of bank angles
x=np.maximum(dd-core,0)
newh=hpi+np.clip(delta,-x*a_fill,x*a_cut)
# slot walls: cleft cut through a rocky ridge mass
wall=hpi+np.clip((dd-core-0.4)*5.5,0,1)*(13+4*fbm(pts[ok,0],pts[ok,1],1/9,2,502))
wall_w=np.clip(1-(dd-core-4.5)/5,0,1)*is_slot
newh=np.where(is_slot,np.maximum(newh,newh*(1-wall_w)+wall*wall_w),newh)
# ridge mass around the cleft so walls are backed by rock, falling off over ~22 m
mass=hpi+12+4*fbm(pts[ok,0],pts[ok,1],1/9,2,502)-np.clip(dd-8.0,0,None)**1.25*0.55+3*fbm(pts[ok,0],pts[ok,1],1/25,2,505)
mass_w=is_slot*(dd>core+1.6)
newh=np.where(mass_w,np.maximum(newh,mass),newh)
hv2=hv.copy(); hv2[ok]=newh; H[mask_box]=hv2
# ---------------- pads: entrance, shelter, rest spots ----------------
def pad(H,cx,cz,rx,rz,yaw,hgt,feather=6.0,noise=0.08):
    c,s=math.cos(yaw),math.sin(yaw)
    lx=(WX-cx)*c+(WZ-cz)*s; lz=-(WX-cx)*s+(WZ-cz)*c
    q=np.maximum(np.abs(lx)-rx,0)**2+np.maximum(np.abs(lz)-rz,0)**2; q=np.sqrt(q)
    w=np.clip(1-q/feather,0,1); w=w*w*(3-2*w)
    return H*(1-w)+(hgt+noise*fbm(WX,WZ,1/5,2,503))*w
iB=np.argmin(np.hypot(route[:,0]-B[0],route[:,1]-B[1]))
tx,tz=route[min(iB+4,len(route)-1)]-route[max(iB-4,0)]; tl=math.hypot(tx,tz); tx/=tl; tz/=tl
gx=(sample(hs,B[0]+3,B[1])-sample(hs,B[0]-3,B[1])); gz=(sample(hs,B[0],B[1]+3)-sample(hs,B[0],B[1]-3))
nx,nz=-tz,tx
if nx*gx+nz*gz<0: nx,nz=-nx,-nz          # uphill side
SH_C=(route[iB,0]+nx*9.5,route[iB,1]+nz*9.5); SH_Y=math.atan2(tz,tx)
H=pad(H,SH_C[0],SH_C[1],7.5,6.0,SH_Y,hp[iB]+0.35,feather=5)
H=pad(H,A[0],A[1],9,7,math.atan2(route[20,1]-A[1],route[20,0]-A[0]),hp[0],feather=8)
# re-apply path surface on top of pads (keeps path continuous)
np.save('final_h.npy',H)
json.dump({'route':route.tolist(),'hp':hp.tolist(),'half':half.tolist(),'seg':seg_id.tolist(),'iC0':int(iC0),'iC1':int(iC1),'iB':int(iB),
  'shelter':[SH_C[0],SH_C[1],hp[iB]+0.35,SH_Y],'A':[A[0],A[1],hp[0]],'S':[-322,-668,152.0]},open('route.json','w'))
print('shelter',SH_C,hp[iB],'A h',hp[0],'C0',hp[iC0],'C1',hp[iC1])
