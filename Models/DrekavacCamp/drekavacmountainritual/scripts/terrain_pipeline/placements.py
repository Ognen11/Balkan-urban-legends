import numpy as np, json, math, cv2
from scipy.spatial import cKDTree
from common import *
rng=np.random.default_rng(424242)
H=np.load('final_h.npy'); W=np.load('W.npy')
ctrl=np.fromfile('ctrl_new.u32',np.uint32).reshape(N,N); base=(ctrl>>27)&31
r=json.load(open('route.json')); route=np.array(r['route']); half=np.array(r['half']); seg=np.array(r['seg']); hp=np.array(r['hp'])
S=slope_deg(H); T=np.interp(H,[60,120],[37,30])
tree=cKDTree(route)
gy,gx=np.gradient(H,VS)
SX,SZ=-322,-668
Sh=r['shelter']; A=r['A']
def pd(x,z): d,i=tree.query([x,z]); return d,i
def ok_spot(x,z,clear):
    d,i=pd(x,z)
    if d<half[i]+clear: return False
    if math.hypot(x-SX,z-SZ)<31: return False
    if math.hypot(x-Sh[0],z-Sh[1])<9: return False
    if math.hypot(x-A[0],z-A[1])<8: return False
    return True
def hgt(x,z): return float(sample(H,x,z))
def normal(x,z):
    a=sample(gx,x,z); b=sample(gy,x,z); n=np.array([-a,1,-b]); return n/np.linalg.norm(n)
ROCKS=['ph_rock_moss_set_01_rock01','ph_rock_moss_set_01_rock02','ph_rock_moss_set_01_rock03','ph_rock_moss_set_01_rock04','ph_rock_moss_set_01_rock05','ph_rock_moss_set_01_rock06',
       'ph_rock_moss_set_02_rock07','ph_rock_moss_set_02_rock08','ph_rock_moss_set_02_rock09','ph_rock_moss_set_02_rock10','ph_rock_moss_set_02_rock11','ph_rock_moss_set_02_rock12','ph_rock_moss_set_02_rock13']
out={'big':[],'medium':[],'small':[],'slot':[],'rim':[]}
def add(kind,x,z,scale,sink,tilt_to_slope=0.5,yaw=None,mesh=None):
    n=normal(x,z); y=hgt(x,z)-sink*scale
    out[kind].append({'m':mesh or ROCKS[rng.integers(len(ROCKS))],'p':[round(x,3),round(y,3),round(z,3)],'s':round(scale,3),'yaw':round(float(yaw if yaw is not None else rng.uniform(0,360)),1),
                      'n':[round(float(v),3) for v in (n*tilt_to_slope+np.array([0,1,0])*(1-tilt_to_slope))]})
# --- big cliff formations on steep ground (sampled by slope, denser near the path for readability) ---
cand=np.argwhere((S>T)&(W>0.5))
rng.shuffle(cand)
placed=[]
for i,j in cand[:20000]:
    x=WX[i,j]+rng.uniform(-0.7,0.7); z=WZ[i,j]+rng.uniform(-0.7,0.7)
    d,k=pd(x,z)
    p=0.35 if d<60 else 0.12
    if rng.random()>p: continue
    sc=rng.uniform(2.6,5.5)*(1.15 if S[i,j]>T[i,j]+8 else 1.0)
    if not ok_spot(x,z,1.45*sc+0.8): continue
    if placed and min(math.hypot(x-a,z-b) for a,b in placed[-400:])<5.5: continue
    add('big',x,z,sc,0.35,0.7); placed.append((x,z))
    if len(out['big'])>520: break
# --- passage walls: upright rock slabs (long axis vertical) lining the cleft, inner faces 0.4 m off the steps ---
SLAB={'ph_rock_moss_set_01_rock01':(-0.657,-1.701),'ph_rock_moss_set_01_rock02':(-0.466,-1.644),'ph_rock_moss_set_01_rock05':(-0.573,-1.351)}
iC0,iC1=r['iC0'],r['iC1']
tang=np.gradient(route,axis=0); tang/=np.linalg.norm(tang,axis=1,keepdims=True); nrm=np.c_[-tang[:,1],tang[:,0]]
for i in range(iC0-4,iC1+4,3):
    i=min(max(i,0),len(route)-1)
    for sgn,row in ((-1,0),(1,0),(-1,1),(1,1)):
        m=list(SLAB)[rng.integers(3)]; py,pz=SLAB[m]; sc=rng.uniform(2.5,3.2)
        t3=np.array([tang[i][0],0,tang[i][1]]); side=np.array([nrm[i][0]*sgn,0,nrm[i][1]*sgn]); up=np.array([0,1.0,0])
        lean=rng.uniform(-0.12,0.04)    # slight lean over the stairs
        upv=up+side*lean; upv/=np.linalg.norm(upv)
        X=t3; Z=upv; Y=np.cross(Z,X); Y/=np.linalg.norm(Y)
        if np.dot(Y,side)<0: X=-X; Y=-Y
        off=half[i]+0.45-py*sc+row*2.2
        cx,cz=route[i]+nrm[i]*sgn*off
        cy=hp[i]-0.6-pz*sc+row*rng.uniform(5.5,7.5)
        B=np.stack([X*sc,Y*sc,Z*sc],1)   # columns
        out['slot'].append({'m':m,'p':[round(float(cx),3),round(float(cy),3),round(float(cz),3)],'s':round(sc,3),'yaw':0,'n':[0,1,0],'b':[round(float(v),4) for v in B.T.ravel()]})
# --- plateau rim / cliff backdrop around the sanctuary (NW half) ---
for k in range(70):
    a=rng.uniform(0,2*math.pi); rr=rng.uniform(40,62)
    x=SX+math.cos(a)*rr; z=SZ+math.sin(a)*rr
    toward=math.cos(a-math.atan2(-745-SZ,-385-SX))
    if toward<-0.2 and rng.random()<0.8: continue
    d,i=pd(x,z); sc=rng.uniform(3.0,6.0)
    if d<half[i]+1.45*sc+0.8: continue
    add('rim',x,z,sc,0.3,0.6)
# --- medium boulders on mid slopes / forest (partly buried) ---
cnt=0
for t in range(60000):
    i=rng.integers(0,N); j=rng.integers(0,N)
    if W[i,j]<0.6 or S[i,j]<8: continue
    x=WX[i,j]; z=WZ[i,j]
    sc=rng.uniform(0.9,2.3)
    if not ok_spot(x,z,1.3*sc+0.5): continue
    p=0.5 if (S[i,j]>T[i,j]-8) else 0.12
    if rng.random()>p: continue
    add('medium',x,z,sc,0.3,0.8); cnt+=1
    if cnt>900: break
# --- small stones: talus under cliffs and along the path edges ---
from scipy import ndimage as _nd
cliffm=_nd.binary_dilation(S>T+1,iterations=6)
talus=np.argwhere((S>14)&(S<30)&cliffm&(W>0.5)); rng.shuffle(talus)
for i,j in talus[:2600]:
    x=WX[i,j]+rng.uniform(-0.7,0.7); z=WZ[i,j]+rng.uniform(-0.7,0.7)
    if not ok_spot(x,z,0.4): continue
    add('small',x,z,rng.uniform(0.18,0.5),0.3,0.9)
for i in range(0,iC0,3):
    for sgn in (-1,1):
        if rng.random()<0.55:
            off=half[i]+rng.uniform(0.15,1.2); x,z=route[i]+nrm[i]*sgn*off
            add('small',x,z,rng.uniform(0.12,0.35),0.35,0.9)
for k in out: print(k,len(out[k]))
json.dump(out,open('rocks.json','w'))
# ---------------- vegetation extras ----------------
veg={'stump':[],'log':[],'branches':[],'roots':[],'fern':[],'moss':[],'deadweed':[]}
F=np.load('/home/claude/work/firs_new.npy')
fx=F[:,0]; fz=F[:,2]
inm=np.array([W[int((z-Z0)/VS),int((x-X0)/VS)]>0.5 if (X0<x<X0+N*VS and Z0<z<Z0+N*VS) else False for x,z in zip(fx,fz)])
FM=F[inm]; print('firs on mountain',len(FM))
def veg_add(kind,x,z,s,yaw=None,sink=0.0,tilt=0.6,mesh=None):
    n=normal(x,z); y=hgt(x,z)-sink
    veg[kind].append({'p':[round(x,3),round(y,3),round(z,3)],'s':round(s,3),'yaw':round(float(yaw if yaw is not None else rng.uniform(0,360)),1),'n':[round(float(v),3) for v in (n*tilt+np.array([0,1,0])*(1-tilt))],**({'m':mesh} if mesh else {})})
for t in range(30000):
    i=rng.integers(0,N); j=rng.integers(0,N)
    if W[i,j]<0.6 or S[i,j]>30 or H[i,j]>165: continue
    x=WX[i,j]; z=WZ[i,j]
    if not ok_spot(x,z,1.5): continue
    roll=rng.random()
    if roll<0.006 and len(veg['log'])<16: veg_add('log',x,z,rng.uniform(0.8,1.15),sink=0.15,tilt=0.9)
    elif roll<0.02 and len(veg['stump'])<40: veg_add('stump',x,z,rng.uniform(0.8,1.4),sink=0.08,tilt=0.7)
    elif roll<0.07 and len(veg['branches'])<160: veg_add('branches',x,z,rng.uniform(0.7,1.3),sink=0.02,tilt=0.9)
# roots: at the path edges on the uphill cut where firs stand near the path
ft=cKDTree(FM[:,[0,2]])
for i in range(0,iC0,6):
    for sgn in (-1,1):
        x,z=route[i]+nrm[i]*sgn*(half[i]+0.9)
        dd,k=ft.query([x,z])
        if dd<4.0 and rng.random()<0.55:
            yaw=math.degrees(math.atan2(-nrm[i][0]*sgn,-nrm[i][1]*sgn))+rng.uniform(-35,35)
            veg_add('roots',x,z,rng.uniform(0.8,1.3),yaw=yaw,sink=0.05,tilt=0.8,mesh='Roots_'+'ABC'[rng.integers(3)])
# ferns & moss clustered at rock bases and shaded path banks
for rk in out['big']+out['medium']+out['slot']:
    x,y,z=rk['p']
    if rng.random()<0.45:
        for q in range(rng.integers(2,6)):
            a=rng.uniform(0,6.28); d=rk['s']*rng.uniform(0.55,1.3); xx=x+math.cos(a)*d; zz=z+math.sin(a)*d
            if not ok_spot(xx,zz,0.6): continue
            ii=int((zz-Z0)/VS); jj=int((xx-X0)/VS)
            if S[ii,jj]>34: continue
            veg_add('fern' if rng.random()<0.6 else 'moss',xx,zz,rng.uniform(0.9,1.6),tilt=0.5)
# dead plants on the upper slopes and around the sanctuary
for t in range(5000):
    i=rng.integers(0,N); j=rng.integers(0,N)
    if H[i,j]<135 or W[i,j]<0.6 or S[i,j]>30: continue
    x=WX[i,j]; z=WZ[i,j]
    if math.hypot(x-SX,z-SZ)<17: continue
    if not ok_spot(x,z,0.8) and math.hypot(x-SX,z-SZ)>31: continue
    veg_add('deadweed',x,z,rng.uniform(1.6,3.0),tilt=0.4)
    if len(veg['deadweed'])>420: break
# ---------------- meadow and slope vegetation (Dec 14 pass) ----------------
veg['shrub']=[]; veg['grassclump']=[]
blv=((ctrl>>14)&255)/255.
meadow=((base==7)&(blv<0.62))|((base==0)&(S<30))
ftree=cKDTree(F[:,[0,2]])
patch=fbm(WX,WZ,1/38.,3,99)
patch2=fbm(WX,WZ,1/17.,2,123)
cand=np.argwhere((W>0.5)&meadow&(S<32))
rng.shuffle(cand)
for i,j in cand:
    if len(veg['shrub'])>=1400: break
    if patch[i,j]<-0.05 or rng.random()>0.6: continue
    x=WX[i,j]+rng.uniform(-0.7,0.7); z=WZ[i,j]+rng.uniform(-0.7,0.7)
    if not ok_spot(x,z,1.8): continue
    veg_add('shrub',x,z,rng.uniform(0.75,1.55),sink=0.08,tilt=0.35,mesh='shrub_'+('b' if rng.random()<0.5 else 'd'))
cand=np.argwhere((W>0.5)&(S<38)&((base==7)|(base==0)|((base==8)&(S<30))))
rng.shuffle(cand)
for i,j in cand:
    if len(veg['grassclump'])>=40000: break
    if patch2[i,j]<-0.25 or rng.random()>0.75: continue
    x=WX[i,j]+rng.uniform(-0.7,0.7); z=WZ[i,j]+rng.uniform(-0.7,0.7)
    if not ok_spot(x,z,0.55): continue
    veg_add('grassclump',x,z,rng.uniform(2.6,4.4),sink=0.02,tilt=0.7,mesh=['seedheads','mixed','dry'][rng.choice(3,p=[0.2,0.5,0.3])])
cand=np.argwhere((W>0.5)&(S<34)&(base==0))
rng.shuffle(cand)
nf=0
for i,j in cand:
    if nf>=1600: break
    x=WX[i,j]+rng.uniform(-0.7,0.7); z=WZ[i,j]+rng.uniform(-0.7,0.7)
    dd,_=ftree.query([x,z])
    if dd>6.5 or rng.random()>0.6: continue
    if not ok_spot(x,z,0.7): continue
    veg_add('fern',x,z,rng.uniform(1.0,1.7),tilt=0.5); nf+=1
# young firs on the upper meadows (added to the shared FirForest by scripts/tools/add_mountain_firs.gd)
new_firs=[]
cand=np.argwhere((W>0.6)&(H>100)&(H<206)&(S<27)&((base==7)|(base==0)))
rng.shuffle(cand)
pts=list(F[:,[0,2]])
for i,j in cand:
    if len(new_firs)>=650: break
    if patch[i,j]<-0.05 or rng.random()>(0.25 if H[i,j]<130 else 0.6): continue
    x=WX[i,j]+rng.uniform(-0.7,0.7); z=WZ[i,j]+rng.uniform(-0.7,0.7)
    if not ok_spot(x,z,4.5): continue
    if math.hypot(x-SX,z-SZ)<40: continue
    dd,_=ftree.query([x,z])
    if dd<5.5: continue
    if new_firs and min(math.hypot(x-a,z-b) for a,b,_,_,_ in new_firs[-300:])<5.5: continue
    new_firs.append((round(x,3),round(z,3),round(hgt(x,z)-0.15,3),round(float(rng.uniform(0,360)),1),round(float(rng.uniform(0.5,0.9)),3)))
json.dump(new_firs,open('new_firs.json','w'))
print('new firs',len(new_firs))
for k in veg: print(k,len(veg[k]))
json.dump(veg,open('veg.json','w'))
