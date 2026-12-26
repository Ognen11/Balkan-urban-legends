"""Tiny triangle rasteriser: fills attribute maps, with an optional depth test (smaller depth wins)."""
import numpy as np
def raster(xy,tris,attr,w,h,depth=None,grow=0.0):
    """xy: per-corner (nt,3,2) pixel coords, attr: (nt,3,c). Returns map (h,w,c) and mask."""
    out=np.zeros((h,w,attr.shape[2]),np.float32); m=np.zeros((h,w),bool); Z=np.full((h,w),1e9,np.float32)
    lo=np.floor(xy.min(1)-.5-grow).astype(int); hi=np.ceil(xy.max(1)-.5+grow).astype(int); a=xy[:,0];b=xy[:,1];c=xy[:,2]; det=(b[:,0]-a[:,0])*(c[:,1]-a[:,1])-(c[:,0]-a[:,0])*(b[:,1]-a[:,1])
    for i in np.where(np.abs(det)>1e-9)[0]:
        x0,y0=max(lo[i,0],0),max(lo[i,1],0); x1,y1=min(hi[i,0],w-1),min(hi[i,1],h-1)
        if x1<x0 or y1<y0: continue
        X=np.arange(x0,x1+1)+.5; Y=(np.arange(y0,y1+1)+.5)[:,None]
        l1=((X-a[i,0])*(c[i,1]-a[i,1])-(c[i,0]-a[i,0])*(Y-a[i,1]))/det[i]; l2=((b[i,0]-a[i,0])*(Y-a[i,1])-(X-a[i,0])*(b[i,1]-a[i,1]))/det[i]; l0=1-l1-l2
        e=grow/max(abs(det[i])**.5,.5)+1e-6; k=(l0>=-e)&(l1>=-e)&(l2>=-e)
        s=(slice(y0,y1+1),slice(x0,x1+1))
        if depth is not None:
            z=l0*depth[i,0]+l1*depth[i,1]+l2*depth[i,2]; k&=z<Z[s]; Z[s][k]=z[k]
        elif grow: k&=~(m[s]&((l0<0)|(l1<0)|(l2<0)))
        if not k.any(): continue
        out[s][k]=(l0[...,None]*attr[i,0]+l1[...,None]*attr[i,1]+l2[...,None]*attr[i,2])[k]; m[s][k]=True
    return (out,m) if depth is None else (out,m,Z)
def fill(a,w):
    """Push-pull: values where w>0 spread smoothly into the rest."""
    a=a.astype(np.float32); w=np.clip(w,0,1).astype(np.float32); lv=[(a*w[...,None],w)]
    while min(lv[-1][1].shape)>2:
        A,W=lv[-1]; H,Q=W.shape; A=np.pad(A,((0,H%2),(0,Q%2),(0,0)),'edge'); W=np.pad(W,((0,H%2),(0,Q%2)),'edge'); f=lambda t:t[::2,::2]+t[1::2,::2]+t[::2,1::2]+t[1::2,1::2]; A,W=f(A),f(W); s=np.maximum(W,1); lv.append((A/s[...,None],W/s))
    A,W=lv[-1]; cur=A/np.maximum(W,1e-6)[...,None]
    for A,W in lv[-2::-1]:
        H,Q=W.shape; c=np.pad(cur,((1,1),(1,1),(0,0)),'edge'); y=(np.arange(H)-.5)/2+1; x=(np.arange(Q)-.5)/2+1; y0=y.astype(int); x0=x.astype(int); fy=(y-y0)[:,None,None]; fx=(x-x0)[None,:,None]; y1=np.minimum(y0+1,c.shape[0]-1); x1=np.minimum(x0+1,c.shape[1]-1)
        up=(c[y0][:,x0]*(1-fx)+c[y0][:,x1]*fx)*(1-fy)+(c[y1][:,x0]*(1-fx)+c[y1][:,x1]*fx)*fy; cur=A+up*(1-W)[...,None]
    return cur
def blur(m,r):
    """Gaussian-like: three box passes."""
    m=np.asarray(m,np.float32); r=max(1,int(round(r)))
    for _ in range(3):
        for ax in(0,1):
            p=np.pad(m,[(r+1,r) if i==ax else (0,0) for i in range(m.ndim)],'edge'); c=np.cumsum(p,ax,dtype=np.float64); n=m.shape[ax]
            m=((np.take(c,range(2*r+1,2*r+1+n),ax)-np.take(c,range(0,n),ax))/(2*r+1)).astype(np.float32)
    return m
def bil(im,u,v):
    H,W=im.shape[:2]; u=np.clip(u-.5,0,W-1.001); v=np.clip(v-.5,0,H-1.001); x=u.astype(int); y=v.astype(int); fx=(u-x)[...,None]; fy=(v-y)[...,None]
    return (im[y,x]*(1-fx)+im[y,x+1]*fx)*(1-fy)+(im[y+1,x]*(1-fx)+im[y+1,x+1]*fx)*fy
