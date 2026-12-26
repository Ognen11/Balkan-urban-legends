"""Pose maths for whole clips at once (numpy only). Axes: x to her left, y backwards, z up; she faces -y.
A bone's Q is its world rotation away from rest; children inherit it. Arrays run over frames first."""
import numpy as np, os, json
DATA=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),'data'); r=np.load(DATA+'/rest.npz'); NAMES=[str(n) for n in r['names']]; IX={n:i for i,n in enumerate(NAMES)}; PAR=r['parent']; RR=r['R']; H0=r['head']; T0=r['tail']; JAW=json.loads(str(r['jaw'])); FPS=60
def ss(a,b,x): t=np.clip((np.asarray(x,float)-a)/(b-a),0,1); return t*t*(3-2*t)
def unit(v): return v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-9)
def rot(x=0,y=0,z=0):
    """Turn about x, then y, then z, in degrees; numbers or one value per frame."""
    x,y,z=np.broadcast_arrays(*[np.radians(np.asarray(a,float)) for a in(x,y,z)]); o=np.zeros_like(x); i=np.ones_like(x); c,s=np.cos,np.sin
    m=lambda *a:np.stack(a,-1).reshape(x.shape+(3,3)); return m(c(z),-s(z),o,s(z),c(z),o,o,o,i)@m(c(y),o,s(y),o,i,o,-s(y),o,c(y))@m(i,o,o,o,c(x),-s(x),o,s(x),c(x))
def about(ax,deg):
    a=np.radians(np.asarray(deg,float))[...,None,None]; ax=unit(np.asarray(ax,float)); K=np.zeros(ax.shape[:-1]+(3,3)); K[...,0,1]=-ax[...,2];K[...,0,2]=ax[...,1];K[...,1,0]=ax[...,2];K[...,1,2]=-ax[...,0];K[...,2,0]=-ax[...,1];K[...,2,1]=ax[...,0]; return np.eye(3)+np.sin(a)*K+(1-np.cos(a))*(K@K)
def frame(d,p):
    """Axes from a direction and a second direction that need not be square to it."""
    d=unit(d); p=unit(p-d*(p*d).sum(-1,keepdims=True)); return np.stack([d,p,np.cross(d,p)],-1)
def between(a,b):
    a,b=unit(a),unit(b); v=np.cross(a,b); c=(a*b).sum(-1)[...,None,None]; K=np.zeros(v.shape[:-1]+(3,3)); K[...,0,1]=-v[...,2];K[...,0,2]=v[...,1];K[...,1,0]=v[...,2];K[...,1,2]=-v[...,0];K[...,2,0]=-v[...,1];K[...,2,1]=v[...,0]; return np.eye(3)+K+K@K/np.maximum(1+c,1e-3)
def ap(Q,v): return np.einsum('...ij,...j->...i',Q,v)
def T(M): return np.swapaxes(M,-1,-2)
def curve(keys,t,loop=None,s=2.5):
    """Curve through (time, value or tuple) that never overshoots a key, then rounded over s frames. t must be evenly spaced."""
    x=np.array([k[0] for k in keys],float); y=np.array([np.atleast_1d(k[1]) for k in keys],float)
    if loop: x=np.r_[x-loop,x,x+loop]; y=np.r_[y,y,y]
    h=np.diff(x)[:,None]; d=np.diff(y,axis=0)/h; m=np.zeros_like(y); w1=2*h[1:]+h[:-1]; w2=h[1:]+2*h[:-1]; same=d[1:]*d[:-1]>0; e=np.where(same,d[:-1],1.),np.where(same,d[1:],1.); m[1:-1]=np.where(same,(w1+w2)/(w1/e[0]+w2/e[1]),0)
    q=np.clip(t,x[0],x[-1]); i=np.clip(np.searchsorted(x,q,'right')-1,0,len(x)-2); u=((q-x[i])/h[i,0])[:,None]; o=(2*u**3-3*u*u+1)*y[i]+(u**3-2*u*u+u)*h[i]*m[i]+(3*u*u-2*u**3)*y[i+1]+(u**3-u*u)*h[i]*m[i+1]; o=soft(o,s,bool(loop)); return o[:,0] if o.shape[1]==1 else o
def spline(keys,t,loop=None):
    """Smooth curve (continuous speed and acceleration) through (time, value or tuple). loop: length of the cycle."""
    x=np.array([k[0] for k in keys],float); y=np.array([np.atleast_1d(k[1]) for k in keys],float)
    if loop: x=np.r_[x-loop,x,x+loop]; y=np.r_[y,y,y]
    n=len(x); h=np.diff(x); A=np.zeros((n,n)); b=np.zeros_like(y); A[0,0]=A[-1,-1]=1
    if not loop: A[0,:2]=(2*h[0],h[0]); b[0]=6*(y[1]-y[0])/h[0]; A[-1,-2:]=(h[-1],2*h[-1]); b[-1]=-6*(y[-1]-y[-2])/h[-1]   # starts and ends at rest
    for i in range(1,n-1): A[i,i-1:i+2]=(h[i-1],2*(h[i-1]+h[i]),h[i]); b[i]=6*((y[i+1]-y[i])/h[i]-(y[i]-y[i-1])/h[i-1])
    m=np.linalg.solve(A,b); q=np.clip(t,x[0],x[-1]); i=np.clip(np.searchsorted(x,q,'right')-1,0,n-2); a=((x[i+1]-q)/h[i])[:,None]; c=1-a; hh=h[i][:,None]; o=a*y[i]+c*y[i+1]+((a**3-a)*m[i]+(c**3-c)*m[i+1])*hh**2/6; return o[:,0] if o.shape[1]==1 else o
def soft(y,s,loop=False):
    """Gaussian smoothing over frames; a loop wraps (last frame repeats the first)."""
    y=np.asarray(y,float); k=int(4*s)+1; g=np.exp(-.5*(np.arange(-k,k+1)/s)**2); g/=g.sum(); z=y[:-1] if loop else y; n=len(z); ix=np.arange(-k,n+k); p=z[ix%n] if loop else z[np.clip(ix,0,n-1)]; o=np.apply_along_axis(lambda c:np.convolve(c,g,'valid'),0,p); return np.concatenate([o,o[:1]]) if loop else o
def late(y,f,loop=False):
    """The same movement f frames later."""
    n=len(y); i=np.arange(n)-f; m=n-1; i=np.mod(i,m) if loop else np.clip(i,0,m); a=np.floor(i).astype(int); w=(i-a).reshape((-1,)+(1,)*(np.ndim(y)-1)); return y[a]*(1-w)+y[np.minimum(a+1,m)]*w
def hum(t,seed,f,loop=None,n=4):
    """Aimless small movement, -1..1; repeats every loop seconds."""
    rg=np.random.default_rng(seed); o=0
    for i in range(n): q=f*rg.uniform(.6,1.6); q=max(1,round(q*loop))/loop if loop else q; o=o+np.sin(2*np.pi*q*t+rg.uniform(0,6.28))/n**.5
    return o*.8
def orth(M):
    u,_,v=np.linalg.svd(M); return u@v
class Pose:
    def __init__(s,n): s.n=n; s.L={}; s.Q=np.tile(np.eye(3),(n,len(NAMES),1,1)); s.P=np.tile(H0,(n,1,1)).copy(); s.root=np.zeros((n,3)); s.face={'Snarl':np.zeros(n),'Scream':np.zeros(n)}; s.world={}
    def fk(s,upto=None):
        for i,nm in enumerate(NAMES):
            p=PAR[i]; q=s.Q[:,p] if p>=0 else np.eye(3); s.P[:,i]=(s.P[:,p]+ap(q,H0[i]-H0[p])) if p>=0 else H0[i]
            if nm=='Pelvis': s.P[:,i]=s.P[:,i]+s.root
            s.Q[:,i]=s.world[nm] if nm in s.world else (q@s.L[nm] if nm in s.L else q)
        return s
    def at(s,nm,rest): i=IX[nm]; return s.P[:,i]+ap(s.Q[:,i],np.asarray(rest,float)-H0[i])
    def limb(s,a,b,c,target,pole,rpole,Qc,share=.5):
        """Two-bone reach: joint c goes to target, the middle joint towards pole; the end bone gets world turn Qc."""
        ia,ib,ic=IX[a],IX[b],IX[c]; o=s.P[:,ia]; u,v=H0[ib]-H0[ia],H0[ic]-H0[ib]; l1,l2=np.linalg.norm(u),np.linalg.norm(v); L=l1+l2; d=target-o; m=np.linalg.norm(d,axis=1); e=unit(d); k=.03*L; m=np.where(m>L-k,L-k*np.exp(-(m-(L-k))/k),m); m=np.maximum(m,abs(l1-l2)+.02); tip=o+e*m[:,None]
        ca=np.clip((l1*l1+m*m-l2*l2)/(2*l1*m),-1,1); side=unit(pole-e*(pole*e).sum(1,keepdims=True)); mid=o+e*(l1*ca)[:,None]+side*(l1*np.sqrt(1-ca**2))[:,None]; rp=np.broadcast_to(np.asarray(rpole,float),o.shape)
        qa=frame(mid-o,side)@T(frame(np.broadcast_to(u,o.shape),rp)); qb=frame(tip-mid,side)@T(frame(np.broadcast_to(v,o.shape),rp)); s.world[a]=qa
        if share:   # the lower bone takes part of the end bone's roll, so the wrist does not wring
            ax=unit(tip-mid); D=Qc@T(qb); w=np.einsum('nij->n',D)-0; vx=np.stack([D[:,2,1]-D[:,1,2],D[:,0,2]-D[:,2,0],D[:,1,0]-D[:,0,1]],1)/2; qw=np.sqrt(np.maximum(0,1+w))/2; qv=vx/np.maximum(2*qw,1e-3)[:,None]; tw=2*np.degrees(np.arctan2((qv*ax).sum(1),qw)); tw=np.degrees(np.unwrap(np.radians(tw))); qb=about(ax,tw*share)@qb
        s.world[b]=qb; s.world[c]=Qc; return mid
    def basis(s):
        """Blender/glTF bone rotations and the pelvis, jaw offsets."""
        q=np.zeros((s.n,len(NAMES),3,3))
        for i in range(len(NAMES)): p=PAR[i]; q[:,i]=RR[i].T@((T(s.Q[:,p]) if p>=0 else np.eye(3))@s.Q[:,i])@RR[i]
        loc={'Pelvis':s.root@RR[IX['Pelvis']]}; sc,sn=s.face['Scream'],s.face['Snarl']; off=np.outer(sc,JAW['Scream'][1])+np.outer(sn,JAW['Snarl'][1]); loc['Jaw']=off@RR[IX['Jaw']]; return q,loc
    def jaw(s): s.L['Jaw']=rot(s.face['Scream']*JAW['Scream'][0]+s.face['Snarl']*JAW['Snarl'][0])
SIDE={'L':1,'R':-1}; FN=('Index','Middle','Ring','Little')
def hand(s,fingers,palm):
    """World turn that points a hand's fingers and palm along the given directions."""
    g=SIDE[s]; f0=unit(H0[IX['Middle1.'+s]]-H0[IX['Hand.'+s]]); return frame(np.asarray(fingers,float),np.asarray(palm,float))@frame(f0,np.array([-g,0.,0.])).T
def fingers(p,s,knuckle,curl,close=.7,thumb=None,wave=0.,t=None):
    """Degrees at the knuckles and in the fingers; positive closes the fist. wave ripples through them."""
    g=SIDE[s]; mid=unit(T0[IX['Middle1.'+s]]-H0[IX['Middle1.'+s]])
    for k,f in enumerate(FN):
        d=unit(T0[IX[f'{f}1.{s}']]-H0[IX[f'{f}1.{s}']]); a=np.degrees(np.arctan2(d[1],-d[2])-np.arctan2(mid[1],-mid[2])); w=0 if t is None else wave*np.sin(2*np.pi*t-k*.7); p.L[f'{f}1.{s}']=rot(-a*close if np.ndim(close)==0 else -a*close,0,0)@rot(0,g*(knuckle+w),0); p.L[f'{f}2.{s}']=rot(0,g*(curl*1.1+w),0); p.L[f'{f}3.{s}']=rot(0,g*(curl*.75+w*.6),0)
    th=curl*.35 if thumb is None else thumb
    for j,k in((1,.5),(2,.8),(3,1.)): p.L[f'Thumb{j}.{s}']=about([0,g*.9,0.4*g],np.asarray(th)*k)
