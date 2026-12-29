import numpy as np, cv2
VS=1.46484375; X0=-750.0; Z0=-1125.0; N=1024
PROJ='/home/claude/ognen11/balkan-urban-legends/'
def load_orig():
    return np.fromfile(PROJ+'tmp_mtn/height.bin',np.float32).reshape(N,N).astype(np.float64)
jj,ii=np.meshgrid(np.arange(N),np.arange(N))
WX=X0+jj*VS; WZ=Z0+ii*VS
def w2p(x,z): return ((x-X0)/VS, (z-Z0)/VS)
def sample(h,x,z):
    j,i=w2p(x,z); j0=int(np.floor(j)); i0=int(np.floor(i)); fj=j-j0; fi=i-i0
    j0=min(max(j0,0),N-2); i0=min(max(i0,0),N-2)
    return (h[i0,j0]*(1-fj)*(1-fi)+h[i0,j0+1]*fj*(1-fi)+h[i0+1,j0]*(1-fj)*fi+h[i0+1,j0+1]*fj*fi)
def slope_deg(h):
    gy,gx=np.gradient(h,VS); return np.degrees(np.arctan(np.hypot(gx,gy)))
# ---- simple value/gradient noise (deterministic) ----
def _hash(ix,iz,seed):
    h=(ix*374761393 + iz*668265263 + seed*1442695041) & 0xffffffff
    h=((h ^ (h>>13))*1274126177) & 0xffffffff
    return ((h ^ (h>>16)) & 0xffff)/65535.0
def vnoise(x,z,freq,seed):
    x=x*freq; z=z*freq
    ix=np.floor(x).astype(np.int64); iz=np.floor(z).astype(np.int64)
    fx=x-ix; fz=z-iz
    ux=fx*fx*fx*(fx*(fx*6-15)+10); uz=fz*fz*fz*(fz*(fz*6-15)+10)
    a=_hash(ix,iz,seed); b=_hash(ix+1,iz,seed); c=_hash(ix,iz+1,seed); d=_hash(ix+1,iz+1,seed)
    return (a+(b-a)*ux + (c-a)*uz + (a-b-c+d)*ux*uz)*2-1
def fbm(x,z,freq,oct,seed,lac=2.0,gain=0.5):
    s=0; amp=1; norm=0
    for o in range(oct):
        s=s+amp*vnoise(x,z,freq*lac**o,seed+o*31); norm+=amp; amp*=gain
    return s/norm
def ridged(x,z,freq,oct,seed,lac=2.0,gain=0.5):
    s=0; amp=1; norm=0; w=1.0
    for o in range(oct):
        n=1-np.abs(vnoise(x,z,freq*lac**o,seed+o*57)); n=n*n*w
        w=np.clip(n*2,0,1)
        s=s+amp*n; norm+=amp; amp*=gain
    return s/norm
def seg_dist(px,pz,ax,az,bx,bz):
    vx=bx-ax; vz=bz-az; L2=vx*vx+vz*vz
    t=np.clip(((px-ax)*vx+(pz-az)*vz)/L2,0,1)
    dx=px-(ax+t*vx); dz=pz-(az+t*vz)
    return np.sqrt(dx*dx+dz*dz), t
def smin(a,b,k):
    h=np.clip(0.5+0.5*(b-a)/k,0,1); return b*(1-h)+a*h - k*h*(1-h)
def smax(a,b,k): return -smin(-a,-b,k)
def hillshade_img(h, scale=1.0, contours=10, crop=None, marks=None, path=None):
    gy,gx=np.gradient(h,VS)
    L=np.array([-1,-1,1.4]);L/=np.linalg.norm(L)
    n=np.dstack([-gx,-gy,np.ones_like(h)]);n/=np.linalg.norm(n,axis=2,keepdims=True)
    sh=np.clip(n@L,0,1)
    hn=np.clip((h-0)/220,0,1)
    col=cv2.applyColorMap((hn*255).astype(np.uint8),cv2.COLORMAP_TURBO).astype(np.float32)
    img=(col*(0.25+0.75*sh[...,None])).astype(np.uint8)
    if contours:
        for lev in np.arange(0,260,contours):
            m=(h>=lev).astype(np.uint8)
            cs,_=cv2.findContours(m,cv2.RETR_LIST,cv2.CHAIN_APPROX_NONE)
            cv2.drawContours(img,cs,-1,(20,20,20) if lev%50 else (255,255,255),1)
    if path is not None:
        pts=np.array([w2p(x,z) for x,z in path],np.int32)
        cv2.polylines(img,[pts],False,(255,255,255),2)
    if marks:
        for name,(x,z) in marks.items():
            p=tuple(int(v) for v in w2p(x,z)); cv2.circle(img,p,4,(255,255,255),-1); cv2.putText(img,name,(p[0]+5,p[1]-3),0,0.45,(255,255,255),1)
    if crop: 
        (x0,z0,x1,z1)=crop; a=w2p(x0,z0); b=w2p(x1,z1)
        img=img[int(a[1]):int(b[1]),int(a[0]):int(b[0])]
    if scale!=1.0: img=cv2.resize(img,None,fx=scale,fy=scale,interpolation=cv2.INTER_AREA if scale<1 else cv2.INTER_LINEAR)
    return img
