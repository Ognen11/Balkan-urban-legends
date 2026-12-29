import numpy as np, cv2, sys
from common import *
SEED=11
h=np.load('macro2_%d.npy'%SEED); base=np.load('base.npy'); W=np.load('W.npy')
rel=np.clip((h-base)/(np.max(h-base)+1e-6),0,1)
# 1. sharpen upper massif
h=h+ (rel**2.0)*30*(ridged(WX,WZ,1/140,4,SEED+20)-0.35)
# 2. strata terraces (cliff bands) in patches
s=slope_deg(cv2.GaussianBlur(h.astype(np.float32),(0,0),3).astype(np.float64))
patch=np.clip((fbm(WX,WZ,1/160,3,SEED+30)+0.15)*2.2,0,1)
mask=np.clip((s-14)/12,0,1)*np.clip((rel-0.12)/0.3,0,1)*patch
step=11.0
hw=h+5*fbm(WX,WZ,1/60,2,SEED+31)
t=hw/step; k=np.floor(t); f=t-k
terr=(k+f**3.2)*step - (hw-h)
h=h+0.7*mask*(terr-h)
h=cv2.GaussianBlur(h.astype(np.float32),(0,0),0.9).astype(np.float64)
np.save('rocky_%d.npy'%SEED,h)
h.astype(np.float32).tofile('in.f32'); W.astype(np.float32).tofile('mask.f32')
