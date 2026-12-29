import numpy as np, cv2, sys, math
from scipy import ndimage
from common import *
SEED=int(sys.argv[1]) if len(sys.argv)>1 else 7
rng=np.random.default_rng(SEED)
h0=load_orig()
base=np.load('base.npy'); W=np.load('W.npy')
def bsample(x,z): return sample(base,x,z)
# ---------- ridge tree ----------
segs=[]   # (ax,az,bx,bz,ha,hb,slope_deg)
def add_poly(pts,hs,slope):
    for k in range(len(pts)-1):
        segs.append((pts[k][0],pts[k][1],pts[k+1][0],pts[k+1][1],hs[k],hs[k+1],slope))
def jitter_line(a,b,n,amp):
    pts=[a]
    dx,dz=b[0]-a[0],b[1]-a[1]; L=math.hypot(dx,dz); nx,nz=-dz/L,dx/L
    for i in range(1,n):
        t=i/n; o=rng.normal(0,amp)
        pts.append((a[0]+dx*t+nx*o, a[1]+dz*t+nz*o))
    pts.append(b); return pts
def spurs(pts,hs,level,slope):
    if level>1: return
    # walk along polyline, spawn spurs
    acc=0
    for k in range(len(pts)-1):
        ax,az=pts[k]; bx,bz=pts[k+1]; L=math.hypot(bx-ax,bz-az)
        dx,dz=(bx-ax)/L,(bz-az)/L
        step=[70,45,30][level]
        s=rng.uniform(0.2,0.8)*step
        while s<L:
            t=s/L; cx,cz=ax+dx*s,az+dz*s; hc=hs[k]+(hs[k+1]-hs[k])*t
            b=bsample(cx,cz); rel=hc-b
            if rel>12:
                for side in (-1,1):
                    if rng.random()<[0.9,0.75,0.55][level]:
                        ang=math.atan2(dz,dx)+side*math.radians(rng.uniform(50,95))
                        length=rel/math.tan(math.radians(slope))*rng.uniform(0.9,1.5)
                        ex,ez=cx+math.cos(ang)*length, cz+math.sin(ang)*length
                        n=max(2,int(length/25))
                        sp=jitter_line((cx,cz),(ex,ez),n,length*0.07)
                        he=[hc-(rel*0.92)*((i/n)**0.8) - 0.0 for i in range(n+1)]
                        he=[hc*0.985 if i==0 else max(v, bsample(*sp[i])+1) for i,v in enumerate(he)]
                        add_poly(sp,he,slope+rng.uniform(-4,4))
                        spurs(sp,he,level+1,slope+3)
            s+=step*rng.uniform(0.7,1.3)
main=[
 (jitter_line((-540,-560),(-385,-745),6,8),[160,212]),
 (jitter_line((-385,-745),(-245,-790),5,6),[212,188]),
 (jitter_line((-245,-790),(-90,-735),6,8),[188,70]),
 (jitter_line((-385,-745),(-335,-905),5,8),[212,178]),
 (jitter_line((-335,-905),(-180,-1060),6,10),[178,95]),
 (jitter_line((-335,-905),(-560,-990),6,10),[178,135]),
 (jitter_line((-540,-560),(-600,-380),5,10),[160,90]),
 (jitter_line((-385,-745),(-322,-662),3,3),[212,162]),           # summit -> sanctuary shoulder
 (jitter_line((-322,-662),(-245,-505),4,5),[152,126]),            # route spur
 (jitter_line((-245,-505),(-185,-385),4,5),[126,96]),
 (jitter_line((-185,-385),(-120,-280),4,5),[96,58]),
 (jitter_line((-120,-280),(-85,-215),3,4),[58,30]),
]
for pts,(ha,hb) in main:
    n=len(pts)-1; hs=[ha+(hb-ha)*(i/n) for i in range(n+1)]
    sl=22 if pts[0][1]>-670 and pts[-1][1]>-670 else 35
    add_poly(pts,hs,sl)
    spurs(pts,hs,0,sl-2)
print('segments',len(segs))
# rasterize: max-union of ridge cones with concave profile
wx=WX+14*fbm(WX,WZ,1/120,3,SEED+1); wz=WZ+14*fbm(WX,WZ,1/120,3,SEED+2)
R=base.copy()
for (ax,az,bx,bz,ha,hb,sl) in segs:
    hmax=max(ha,hb); rel=hmax-min(bsample(ax,az),bsample(bx,bz))
    reach=rel/math.tan(math.radians(sl))*1.9+20
    x0=min(ax,bx)-reach; x1=max(ax,bx)+reach; z0=min(az,bz)-reach; z1=max(az,bz)+reach
    j0=max(0,int((x0-X0)/VS)); j1=min(N,int((x1-X0)/VS)+1); i0=max(0,int((z0-Z0)/VS)); i1=min(N,int((z1-Z0)/VS)+1)
    if j1<=j0 or i1<=i0: continue
    px=wx[i0:i1,j0:j1]; pz=wz[i0:i1,j0:j1]
    d,t=seg_dist(px,pz,ax,az,bx,bz)
    hc=ha+(hb-ha)*t
    b=base[i0:i1,j0:j1]
    rel=np.maximum(hc-b,0.01)
    wdt=rel/math.tan(math.radians(sl))*1.9
    u=np.clip(d/wdt,0,1)
    prof=(1-u)**2.1          # concave flanks
    # rounded crest
    prof=np.minimum(prof, 1-0.06*(d/6.0)**2*0)  
    val=b+rel*prof
    R[i0:i1,j0:j1]=np.maximum(R[i0:i1,j0:j1],val)
np.save('ridges_%d.npy'%SEED,R)
F=np.load('F.npy')
h=base+(R-base)*F
# soften V-creases slightly and add detail
h=cv2.GaussianBlur(h.astype(np.float32),(0,0),1.6).astype(np.float64)
rel=np.clip((h-base)/110,0,1)
h=h+rel*3.5*(ridged(WX,WZ,1/55,4,SEED+5)*2-0.8)+1.0*fbm(WX,WZ,1/22,3,SEED+6)*(0.3+rel)
h=base+(h-base)*W; h=h*W+h0*(1-W)
np.save('macro2_%d.npy'%SEED,h)
cv2.imwrite('macro2_%d.png'%SEED,hillshade_img(h,contours=10,crop=(-750,-1125,100,-50)))
s=slope_deg(h); print('max h',h.max(),'slope p50/p90',np.percentile(s[W>0.9],[50,90]))
