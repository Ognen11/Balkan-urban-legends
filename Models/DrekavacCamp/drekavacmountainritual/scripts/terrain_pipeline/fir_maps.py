import numpy as np, json, cv2
from scipy.spatial import cKDTree
from common import *
H=np.fromfile('height_new.f32',np.float32).reshape(N,N).astype(np.float64)
H0=np.fromfile(PROJ+'tmp_mtn/height_orig.bin',np.float32).reshape(N,N).astype(np.float64)
m=np.fromfile('edit_mask.u8',np.uint8).reshape(N,N).astype(bool)
ctrl=np.fromfile('ctrl_new.u32',np.uint32).reshape(N,N); base=(ctrl>>27)&31
r=json.load(open('route.json')); route=np.array(r['route']); half=np.array(r['half']); seg=np.array(r['seg'])
S=slope_deg(H); T=np.interp(H,[60,120],[37,30])
d,idx=cKDTree(route).query(np.c_[WX.ravel(),WZ.ravel()],distance_upper_bound=30); d=d.reshape(N,N); idx=np.where(np.isfinite(d),idx.reshape(N,N),0); d=np.where(np.isfinite(d),d,99)
sg=seg[idx]; hf=half[idx]
p=np.zeros((N,N))
p=np.maximum(p,0.12+0.35*np.clip(fbm(WX,WZ,1/60,2,701),0,1))      # natural thinning + glades
p=np.maximum(p,np.where(S>T+3,1.0,np.where(S>T-4,0.75,0)))
p=np.maximum(p,np.select([base==2,base==8,base==10],[0.85,0.55,0.65],0))
p=np.maximum(p,np.clip((H-150)/30,0,1)*0.9)
p=np.maximum(p,(d<hf+1.4).astype(float))
p=np.maximum(p,((sg==1)&(d<14)).astype(float)); p=np.maximum(p,((sg==2)&(d<8)).astype(float))
pd=np.hypot(WX+322,WZ+668); p=np.maximum(p,np.where(pd<52,1.0,np.where(pd<64,0.7,0)))
Sh=r['shelter']; A=r['A']
p=np.maximum(p,(np.hypot(WX-Sh[0],WZ-Sh[1])<13).astype(float)); p=np.maximum(p,(np.hypot(WX-A[0],WZ-A[1])<8).astype(float))
p=np.where(m,p,0.0)
dh=np.where(m,H-H0,0.0)
p.astype(np.float32).tofile(PROJ+'tmp_mtn/in/fir_remove.f32'); dh.astype(np.float32).tofile(PROJ+'tmp_mtn/in/fir_dh.f32')
print('mean removal in mask',p[m].mean())
