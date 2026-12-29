import numpy as np, cv2
from common import *
h=np.load('eroded_11.npy')
SX,SZ,SH=-322.0,-668.0,152.0
dx=WX-SX; dz=WZ-SZ
ang=np.arctan2(dz,dx)   # 0 = +x (east), -pi/2 = north (-z)
# irregular radius
r=np.hypot(dx,dz)
rr=r*(1+0.10*fbm(np.cos(ang)*40,np.sin(ang)*40,1/25,2,401))
toward0=np.cos(ang-np.arctan2(-745-SZ,-385-SX))
R0=40.0; R1=58.0+38.0*np.clip(-toward0,0,1)
t=np.clip((rr-R0)/(R1-R0),0,1); wflat=1-t*t*(3-2*t)
# slight natural undulation on plateau (architecture covers center)
pl=SH+0.35*fbm(WX,WZ,1/12,2,402)*np.clip((r-22)/10,0,1)
h=h*(1-wflat)+pl*wflat
# back wall: NW half (directions toward the summit) gets a rising cliff rim
toward=np.cos(ang-np.arctan2(-745-SZ,-385-SX))     # 1 when pointing at summit
arc=np.clip((toward-0.15)/0.5,0,1)*np.clip(0.55+1.2*fbm(np.cos(ang)*60,np.sin(ang)*60,1/18,2,404),0,1)                 # ~200 deg arc behind
band=np.clip((rr-46)/6,0,1)*np.clip((96-rr)/18,0,1)
rim=SH+np.clip((rr-44),0,None)*1.15+5*ridged(WX,WZ,1/22,3,403)
h=np.where(arc*band>0, np.maximum(h, h*(1-arc*band)+np.minimum(rim,h+18)*arc*band), h)
np.save('plateau.npy',h)
print('S',sample(h,SX,SZ), 'rim N', sample(h,SX,SZ-60), 'SE', sample(h,SX+55,SZ+40))
