import numpy as np, cv2, subprocess
from scipy import ndimage
from common import *
import sys
SEED=int(sys.argv[1]) if len(sys.argv)>1 else 5
h0=load_orig()
# ---------------- edit mask ----------------
poly=[(-750,-1125),(-40,-1125),(10,-1000),(30,-860),(30,-700),(25,-560),(5,-430),(-30,-320),(-60,-230),(-95,-150),(-210,-105),(-430,-125),(-750,-190)]
pp=np.array([w2p(x,z) for x,z in poly],np.int32)
inside=np.zeros((N,N),np.uint8); cv2.fillPoly(inside,[pp],1)
dist_out=ndimage.distance_transform_edt(inside==0)*VS   # metres outside polygon
FEATHER=55.0
W=np.clip(1-dist_out/FEATHER,0,1); W=W*W*(3-2*W)
# river protection
riv=((WX>-20)&(h0<9)).astype(np.uint8)
rd=ndimage.distance_transform_edt(riv==0)*VS
rw=np.clip((rd-15)/70,0,1); rw=rw*rw*(3-2*rw)
W=W*rw
W=cv2.GaussianBlur(W.astype(np.float32),(0,0),2).astype(np.float64)
# --------------- base by harmonic inpaint -------------
# boundary = original outside polygon; world edges fixed (original, eased to ~105)
B=h0.copy()
fix=(inside==0)
edge=np.zeros_like(fix); edge[:34,:]=True; edge[:,:34]=True; edge&=(inside==1)
en=np.interp(WX,[-750,-400,-100,100],[85,75,40,22]); ew=np.interp(WZ,[-1125,-700,-400,-150,400],[85,70,55,45,45])
B[:34,:]=en[:34,:]; B[:,:34]=np.minimum(ew[:,:34],np.where(np.arange(N)[None,:34]>=0,ew[:,:34],0)); B[:34,:34]=85
fix=fix|edge
# multigrid-ish: solve at low res first
def inpaint_init(X,B,fix,iters):
    for it in range(iters):
        Xn=0.25*(np.roll(X,1,0)+np.roll(X,-1,0)+np.roll(X,1,1)+np.roll(X,-1,1))
        X=np.where(fix,B,Xn)
    return X
def inpaint(B,fix,iters):
    X=B.copy()
    # init with blurred
    for it in range(iters):
        Xn=0.25*(np.roll(X,1,0)+np.roll(X,-1,0)+np.roll(X,1,1)+np.roll(X,-1,1))
        X=np.where(fix,B,Xn)
    return X
X=None
for R in [32,64,128,256,512]:
    fa=cv2.resize(fix.astype(np.float64),(R,R),interpolation=cv2.INTER_AREA); Bs=cv2.resize(np.where(fix,B,0.0),(R,R),interpolation=cv2.INTER_AREA)/np.maximum(fa,1e-6); fs=fa>0.5
    init=Bs.copy() if X is None else cv2.resize(X,(R,R),interpolation=cv2.INTER_CUBIC)
    init=np.where(fs,Bs,init) if X is not None else np.where(fs,Bs,np.mean(Bs[fs]))
    X=inpaint_init(init,Bs,fs,1500)
X=np.where(fix,B,cv2.resize(X,(N,N),interpolation=cv2.INTER_CUBIC))
X=inpaint_init(X,B,fix,600)
base=X
np.save('base.npy',base)
# ---------------- relief skeleton (absolute heights) ----------------
# domain warp
wx=WX+38*fbm(WX,WZ,1/260,3,11)+10*fbm(WX,WZ,1/70,2,12)
wz=WZ+38*fbm(WX,WZ,1/260,3,13)+10*fbm(WX,WZ,1/70,2,14)
def peak(cx,cz,H,Wd,p=1.5,flat=0.0):
    d=np.hypot(wx-cx,wz-cz)/Wd
    d=np.maximum(d-flat,0)
    return np.exp(-d**p), H
def ridge(pts,Hs,Wd,p=1.6):
    best=np.zeros((N,N)); hh=np.zeros((N,N))
    out=None
    for k in range(len(pts)-1):
        d,t=seg_dist(wx,wz,pts[k][0],pts[k][1],pts[k+1][0],pts[k+1][1])
        Hc=Hs[k]+(Hs[k+1]-Hs[k])*t
        wd=Wd[k]+(Wd[k+1]-Wd[k])*t
        v=np.exp(-(d/wd)**p)
        lvl=Hc
        cand=v*1.0
        if out is None: out=(cand,lvl)
        else:
            m=cand*lvl>out[0]*out[1]
            out=(np.where(m,cand,out[0]),np.where(m,lvl,out[1]))
    return out
# envelope dome (asymmetric: NW higher)
ex=(wx+365)/340.0; ez=(wz+720)/420.0
r=np.sqrt(ex*ex+ez*ez)
E=np.clip(1-r,0,1); E=E*E*(3-2*E)
tilt=np.clip(0.75+0.25*((-(wx+365))/300.0)+0.25*((-(wz+720))/400.0),0.5,1.2)
E=E*tilt
# ridge-network noise (seeded), large scale
rn=ridged(wx,wz,1/330,6,SEED,2.1,0.52)
rn2=fbm(wx,wz,1/500,2,SEED+9)
relief=E**1.15*(55+150*rn+25*rn2)
h=base+np.maximum(relief,0)
# designed guidance: sanctuary shoulder and SE spur so the route exists
for v,H in [peak(-320,-650,152,110,2.4,flat=0.45)]:
    h=smax(h,base+(H-base)*v,8.0)
v,H=ridge([(-300,-610),(-240,-495),(-185,-385),(-130,-290),(-95,-225)],[147,122,95,62,32],[70,70,65,60,55],p=2.0)
h=smax(h,base+(H-base)*v,8.0)
np.save('relief_raw.npy',h)
# ------------- detail noise ---------------
rel=np.clip((h-base)/120,0,1)
det=ridged(wx,wz,1/90,5,77)*2-0.8
h=h+rel*(5*det)+1.5*fbm(WX,WZ,1/35,4,91)*(0.4+rel)
h=base+(h-base)*W  # apply edit weight against base, then blend with orig outside
h=h*W+h0*(1-W)
np.save('macro.npy',h); np.save('W.npy',W)
Win=W.copy(); di=ndimage.distance_transform_edt(Win>0.98)*VS; F=np.clip(di/150,0,1); F=F*F*(3-2*F); np.save('F.npy',F)
cv2.imwrite('macro_%d.png'%SEED,hillshade_img(h,contours=10,crop=(-750,-1125,100,-50)))
s=slope_deg(h); print('max h',h.max(),'slope p50/p90 in mask',np.percentile(s[W>0.9],[50,90]))
