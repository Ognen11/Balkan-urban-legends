import numpy as np, cv2, json, math
from scipy.spatial import cKDTree
from scipy import ndimage
from common import *
P=PROJ
H=np.load('final_h.npy'); W=np.load('W.npy')
ctrl0=np.fromfile(P+'tmp_mtn/control_orig.bin',np.uint32).reshape(N,N)
r=json.load(open('route.json')); route=np.array(r['route']); half=np.array(r['half']); seg=np.array(r['seg'])
S=slope_deg(cv2.GaussianBlur(H.astype(np.float32),(0,0),0.8).astype(np.float64))
gy,gx=np.gradient(H,VS)
north=np.clip(gy/np.maximum(np.hypot(gx,gy),1e-6),-1,1)   # +1 when terrain rises toward +z => faces north(-z)
lap=ndimage.laplace(cv2.GaussianBlur(H.astype(np.float32),(0,0),3).astype(np.float64))
n1=fbm(WX,WZ,1/18,3,601)*0.5+0.5; n2=fbm(WX,WZ,1/7,2,602)*0.5+0.5; n3=fbm(WX,WZ,1/45,2,603)*0.5+0.5
tree=cKDTree(route)
d,idx=tree.query(np.c_[WX.ravel(),WZ.ravel()],distance_upper_bound=12)
d=d.reshape(N,N); idx=idx.reshape(N,N); has=np.isfinite(d); idx=np.where(has,idx,0)
hpx=half[idx]; sg=seg[idx]
base=np.full((N,N),7,np.uint32); over=np.full((N,N),0,np.uint32); bl=np.zeros((N,N))
# forest floor: matches the surrounding forest (mud_Forest base + leaf-scattered gravel overlay)
base[:]=0; over[:]=3; bl[:]=np.clip(13+(n1-0.2)*190+(n2-0.5)*40,0,150)
mud=(S<12)&(lap>0.02)&(n1>0.5)
bl[mud]=np.clip(bl[mud]*0.3,0,60)
leaves=(n3>0.52)&(S<20)
over[leaves]=11; bl[leaves]=np.clip((n3[leaves]-0.52)*380,0,140)
clear=(S<14)&(n3<0.3)&(H<120)&False
base[clear]=7; over[clear]=0; bl[clear]=np.clip((0.3-n3[clear])*900,0,170)
# exposed upper slopes: thinner soil
up=(H>100+40*n1)&(S<28)
# upper slopes: thin alpine meadow (grass_ground) broken by mossy rock patches
base[up]=7; over[up]=8; bl[up]=np.clip((n1[up]-0.52)*320,0,190)
# rock
T=np.interp(H,[60,120],[37,30])
r1=(S>T-7)&(S<=T)&(H>85)
base[r1]=8; over[r1]=3; bl[r1]=np.clip((n2[r1]-0.25)*320,0,190)
r1g=r1&(S<T-2)
base[r1g]=7; over[r1g]=8; bl[r1g]=np.clip(40+(n2[r1g]-0.5)*260,20,200)
r2=S>T
base[r2]=8; over[r2]=10; bl[r2]=np.clip(30+(n1[r2]-0.5)*160-north[r2]*60,0,90)
# moss patches on shaded rock & low walls
mz=(S>20)&(north>0.35)&(n2>0.6)
over[mz]=9; bl[mz]=np.clip((n2[mz]-0.6)*600,0,200)
# talus below cliffs
cliff=(S>T+1).astype(np.uint8)
near_cliff=ndimage.binary_dilation(cliff,iterations=5)&(S>14)&(S<=27)
base[near_cliff]=8; over[near_cliff]=10; bl[near_cliff]=np.clip((n2[near_cliff]-0.35)*260,0,130)
# plateau
SX,SZ=-322,-668
pd=np.hypot(WX-SX,WZ-SZ)
pl=(pd<44)
base[pl]=7; over[pl]=9; bl[pl]=np.clip((n1[pl]-0.45)*420,0,170)
pc=pd<24; base[pc]=0; over[pc]=11; bl[pc]=np.clip((n2[pc]-0.3)*260,20,160)
# path
core=has&(d<hpx)
sh=has&(d>=hpx)&(d<hpx+1.7)
base[core&(sg==0)]=5; over[core&(sg==0)]=3; bl[core&(sg==0)]=np.clip(30+(n2-0.5)*200,0,110)[core&(sg==0)]
c12=core&(sg>=1); base[c12]=12; over[c12]=3; bl[c12]=np.clip(60+(n2[c12]-0.5)*200,0,170)
tt=np.clip(1-(d-hpx)/1.7,0,1)*0.85*255
base[sh]=np.where(base[sh]==7,0,base[sh]); over[sh]=5; bl[sh]=tt[sh]
# entrance pad and shelter pad: compacted soil
A=r['A']; Sh=r['shelter']
for (cx,cz,rad) in [(A[0],A[1],10),(Sh[0],Sh[1],8)]:
    m=np.hypot(WX-cx,WZ-cz)<rad
    base[m]=0; over[m]=5; bl[m]=np.clip(80+(n2[m]-0.5)*200,30,200)
enc=(base<<27)|(over<<22)|(np.clip(bl,0,255).astype(np.uint32)<<14)
# keep the original control bits outside the edit (dithered blend)
keep=(W+0.15*(n2-0.5))<0.5
ed2=(W>0.02)
over[ed2&(over==2)]=8; base[ed2&(base==2)]=8
out=np.where(keep,ctrl0,enc).astype(np.uint32)
_ov=(out>>22)&31; _bs=(out>>27)&31
_m=ed2&(_ov==2); out[_m]=(out[_m]&~np.uint32(31<<22))|np.uint32(8<<22)
_m=ed2&(_bs==2); out[_m]=(out[_m]&~np.uint32(31<<27))|np.uint32(8<<27)
print('remapped rock-face px', int((ed2&(_ov==2)).sum()+(ed2&(_bs==2)).sum()))
out.tofile('ctrl_new.u32')
H.astype(np.float32).tofile('height_new.f32')
edited=(W>0.001)
np.save('edited.npy',edited)
u,c=np.unique((out[~keep]>>27)&31,return_counts=True); print('base ids',dict(zip(u.tolist(),c.tolist())))
# preview
pal={0:(50,90,60),2:(120,120,120),3:(80,110,110),5:(90,130,160),7:(60,105,70),8:(110,125,115),9:(60,140,80),10:(150,150,145),11:(40,80,120),12:(170,170,175)}
img=np.zeros((N,N,3),np.uint8)
b=(out>>27)&31
for k,v in pal.items(): img[b==k]=v
cv2.imwrite('ctrl_preview.png',cv2.resize(img[0:700,0:600],None,fx=1.2,fy=1.2,interpolation=cv2.INTER_NEAREST))
