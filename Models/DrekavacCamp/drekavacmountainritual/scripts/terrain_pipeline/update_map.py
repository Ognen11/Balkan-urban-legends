# Redraws the mountain part of the parchment survey map (Items/drekavac_world_map.png) from the new terrain.
import numpy as np, cv2
from scipy import ndimage
P='/home/claude/ognen11/balkan-urban-legends/'
old=cv2.imread(P+'Models/DrekavacCamp/drekavacmountainritual/backup/drekavac_world_map.png.orig').astype(np.float32)
S=old.shape[0]   # 768 px for 1500 m (origin -750,-1125)
h_old=np.fromfile(P+'tmp_mtn/height_orig.bin',np.float32).reshape(1024,1024)
h_new=np.fromfile(P+'tmp_mtn/height.bin',np.float32).reshape(1024,1024)
ho=cv2.resize(h_old,(S,S),interpolation=cv2.INTER_AREA); hn=cv2.resize(h_new,(S,S),interpolation=cv2.INTER_AREA)
mpp=1500.0/S
diff=np.abs(hn-ho)
mask=(diff>0.25).astype(np.uint8)
mask=cv2.dilate(mask,np.ones((9,9),np.uint8))
feather=cv2.GaussianBlur(mask.astype(np.float32),(0,0),5)
feather=np.clip(feather*1.4,0,1)
# --- lowland texture source: east forest (no contours, no river/palace) ---
src=old[30:330,615:745].copy()   # north-east forest: no river, palace, village or contours
river=(old[...,0]>old[...,2]+25)  # bluish
rng=np.random.default_rng(3)
base=np.zeros_like(old); wsum=np.zeros(old.shape[:2],np.float32)
ps=64; step=38
for y in range(-ps//2,S,step):
    for x in range(-ps//2,S,step):
        sy=rng.integers(0,src.shape[0]-ps); sx=rng.integers(0,src.shape[1]-ps)
        patch=src[sy:sy+ps,sx:sx+ps]
        if rng.random()<0.5: patch=patch[:,::-1]
        if rng.random()<0.5: patch=patch[::-1]
        w=np.outer(np.hanning(ps),np.hanning(ps)).astype(np.float32)+1e-3
        y0,x0=max(0,y),max(0,x); y1,x1=min(S,y+ps),min(S,x+ps)
        base[y0:y1,x0:x1]+=patch[y0-y:y1-y,x0-x:x1-x]*w[y0-y:y1-y,x0-x:x1-x,None]
        wsum[y0:y1,x0:x1]+=w[y0-y:y1-y,x0-x:x1-x]
base/=wsum[...,None]
# remove faint residual contour lines in the source by a light median
base=cv2.medianBlur(base.astype(np.uint8),3).astype(np.float32)
# --- elevation tint calibrated on the old mountain: colour of old pixels by old height ---
lowc=np.median(src.reshape(-1,3),0)
sel=(ho>170)&(ho<330); highc=np.median(old[sel].reshape(-1,3),0)
print('low',lowc,'high',highc)
t=np.clip((hn-45)/120,0,1); t=t*t*(3-2*t)
lum=base.mean(2,keepdims=True)/base.mean()
col=base*(1-t[...,None])+(highc[None,None,:]*(0.75+0.25*lum))*t[...,None]
# --- hillshade (light from the north-west, as on the original survey) ---
hsh=cv2.GaussianBlur(hn,(0,0),2.2)
gy,gx=np.gradient(hsh,mpp)
L=np.array([-0.6,-0.6,0.55]); L/=np.linalg.norm(L)
n=np.dstack([-gx,-gy,np.ones_like(hn)]); n/=np.linalg.norm(n,axis=2,keepdims=True)
sh=np.clip(n@L,0,1); sh0=float(np.median(sh))
col*=np.clip(1+0.32*(sh-sh0),0.75,1.15)[...,None]
# --- contours every 10 m (index line every 50 m) ---
cont=np.zeros((S,S),np.float32); hs=cv2.GaussianBlur(hn,(0,0),1.4)
for lev in range(10,260,10):
    m=(hs>=lev).astype(np.uint8)
    edge=m-cv2.erode(m,np.ones((3,3),np.uint8))
    cont=np.maximum(cont,edge*(0.6 if lev%50==0 else 0.38))
line=np.array([92,104,86],np.float32)
col=col*(1-cont[...,None])+line*cont[...,None]
out=old*(1-feather[...,None])+col*feather[...,None]
out[river]=old[river]   # keep the river exactly as drawn
cv2.imwrite(P+'Items/drekavac_world_map.png',np.clip(out,0,255).astype(np.uint8))
cv2.imwrite('/home/claude/work/map_new_preview.png',np.hstack([old[100:520,0:470],out[100:520,0:470]]).astype(np.uint8))
print('map updated')
