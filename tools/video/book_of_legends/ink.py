"""Draws passes in pen: contour lines plus thousands of separate hatching strokes that follow the form.
blender -b --python ink.py -- <out folder> <boil seed> a.exr [b.exr ...]"""
import sys,os,numpy as np,OpenImageIO as oi
def png(p):return oi.ImageBuf(p).get_pixels(oi.FLOAT)
def read(p):
    if p.endswith('_c.png'):                                            # filmed in the game by summit.gd
        c,n,d=(png(p[:-5]+s+'.png')[...,:3] for s in 'cnd');sky=d[...,2]>.5;z=.05*np.exp((np.round(d[...,0]*255)+d[...,1])/255*np.log(20000.));z[sky]=1e9
        return np.dstack([c**2.2,1.-sky]),n*2-1,z,0*z
    "Each pass is its own part of the file, with its channels already in RGBA / XYZ order."
    d={}
    for i in range(4):
        b=oi.ImageBuf(p,i,0);d[b.spec().channelnames[0][len('ViewLayer.'):].split('.')[0]]=b.get_pixels(oi.FLOAT)
    return d['Combined'],d['Normal'],d['Depth'][...,0],d['Eye'][...,0]
def blur(a,s):
    if s<=0:return a
    r=int(3*s)+1;k=np.exp(-.5*(np.arange(-r,r+1)/s)**2);k=(k/k.sum()).astype('f')
    for ax in (0,1):
        p=[(0,0)]*a.ndim;p[ax]=(r,r);q=np.pad(a,p,'edge');o=np.zeros_like(a)
        for i,w in enumerate(k):o+=w*np.take(q,range(i,i+a.shape[ax]),ax) if 0 else w*(q[i:i+a.shape[0]] if ax==0 else q[:,i:i+a.shape[1]])
        a=o
    return a
sm=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
def grad(a):
    gy,gx=np.gradient(a);return gx,gy
def flow(tone,nrm,s):
    "Direction the pen runs: along folds, wrinkles and fur, from a smoothed structure tensor."
    E=F=G=0
    for ch,w in ((tone,1.6),(nrm[...,0],.8),(nrm[...,1],.8),(nrm[...,2],.8)):
        gx,gy=grad(blur(ch,1.0));E=E+w*gx*gx;F=F+w*gx*gy;G=G+w*gy*gy
    E,F,G=(blur(x,s) for x in (E,F,G));a=.5*np.arctan2(2*F,E-G)+np.pi/2
    return a,np.sqrt((E-G)**2+4*F*F)/(E+G+1e-7)
def sample(a,x,y):
    return a[np.clip(y.astype(int),0,a.shape[0]-1),np.clip(x.astype(int),0,a.shape[1]-1)]
def strokes(cv,dark,ang,ids,rng,gap,lo,hi,length,wid,turn=0,boil=None):
    """One layer of hatching. A stroke starts where it is darker than its own threshold and lifts off where it is not."""
    H,W=dark.shape;yy,xx=np.mgrid[0:H:gap,0:W:gap];n=xx.size
    x=(xx.ravel()+rng.uniform(-.5,.5,n)*gap);y=(yy.ravel()+rng.uniform(-.5,.5,n)*gap);th=rng.uniform(lo,hi,n);L=length*rng.uniform(.6,1.35,n);ww=wid*rng.uniform(.7,1.25,n);press=rng.uniform(.75,1,n)
    x+=boil.normal(0,.8,n);y+=boil.normal(0,.8,n);k=sample(dark,x,y)>th;x,y,th,L,ww,press=(v[k] for v in (x,y,th,L,ww,press));n=x.size
    if not n:return
    a0=sample(ang,x,y)+turn;home=sample(ids,x,y);wob=boil.normal(0,.05,n);out=[]
    for sgn in (1,-1):
        px,py=x.copy(),y.copy();vx,vy=np.cos(a0)*sgn,np.sin(a0)*sgn;live=np.ones(n,bool);st=1.0
        for i in range(int(L.max()/2/st)):
            if i:
                a=sample(ang,px,py)+turn+wob;dx,dy=np.cos(a),np.sin(a);f=np.sign(dx*vx+dy*vy);f[f==0]=1
                vx=.7*vx+.3*dx*f;vy=.7*vy+.3*dy*f;m=np.hypot(vx,vy)+1e-6;vx/=m;vy/=m;px+=vx*st;py+=vy*st
            live&=(i*st<L/2)&(sample(dark,px,py)>th*.82)&(np.abs(sample(ids,px,py)-home)<.06)&(px>1)&(py>1)&(px<W-2)&(py<H-2)
            if not live.any():break
            t=i*st/(L/2);r=ww*(1-t**2.2)*(.62+.6*np.clip(sample(dark,px,py)-th,0,1))
            out.append((px[live].copy(),py[live].copy(),r[live],press[live]))
    X,Y,Rr,P=(np.concatenate(c) for c in zip(*out));lay=np.zeros(H*W,'f');ix,iy=X.astype(int),Y.astype(int)
    for oy in range(-2,4):
        for ox in range(-2,4):
            d=np.hypot(ix+ox-X,iy+oy-Y);c=np.clip(Rr*.5+.5-d,0,1)*P;k=c>0
            np.maximum.at(lay,np.clip(iy[k]+oy,0,H-1)*W+np.clip(ix[k]+ox,0,W-1),c[k].astype('f'))
    cv*=1-lay.reshape(H,W)*.93
def contours(cv,maps,boil,H,W):
    e=np.zeros((H,W),'f')
    for m,g,s in maps:
        gx,gy=grad(blur(m,s));e=np.maximum(e,np.hypot(gx,gy)*g)
    # uneven pressure of the nib, and a hand that never repeats a line exactly
    p=blur(boil.normal(size=(H//8+2,W//8+2)).astype('f'),2.2);p=np.kron(p/p.std(),np.ones((8,8),'f'))[:H,:W];p=blur(p,4)
    cv*=1-.95*sm(.40+.10*p,.62+.10*p,e)
def warp(a,boil,amp):
    H,W=a.shape;d=[]
    for _ in range(2):
        n=blur(boil.normal(size=(H//16+2,W//16+2)).astype('f'),1.6);n=blur(np.kron(n/n.std(),np.ones((16,16),'f'))[:H,:W],8);d.append(n*amp)
    y,x=np.mgrid[0:H,0:W].astype('f');x=np.clip(x+d[0],0,W-1.01);y=np.clip(y+d[1],0,H-1.01);i,j=y.astype(int),x.astype(int);fy,fx=y-i,x-j
    return (a[i,j]*(1-fx)+a[i,j+1]*fx)*(1-fy)+(a[i+1,j]*(1-fx)+a[i+1,j+1]*fx)*fy
MOON={'baba':(.80,.17,.075),'drekavac':(.30,.20,.09),'karakondzula':(.80,.15,.07),'lady':(.66,.13,.06)}
BLEED=0            # 1 lets the drawing run off the page
def moon_in(c,sky):
    "The game's own moon: the brightest spot of the sky."
    l=blur(c[...,1]*sky,6);H,W=l.shape;y,x=np.unravel_index(l.argmax(),l.shape);return x/W,y/H,.022
def draw(p,seed):
    """Returns black ink and red ink, both 0 to 1 with 1 = bare paper."""
    c,n,z,eye=read(p);H,W=z.shape;al=np.clip(c[...,3],0,1);lum=(c[...,:3]@np.array([.3,.55,.15],'f'))
    hit=al>.5;game=p.endswith('_c.png');near=hit&(z<(5 if game else 7));t=np.clip(lum,0,None);hi=np.percentile(t[near],96);t=np.clip(t/hi,0,1)**.55;t=np.where(hit,t,1)
    loc=blur(t,14);t=np.clip(t+.7*(t-loc),0,1)          # a draughtsman exaggerates form
    far=sm(4.5,12,np.where(hit,z,0));dark=(1-t)*al*(1-.42*far)
    if game:
        soft=sm(.10,.03,blur(np.abs(n[...,1]-blur(n[...,1],2)),6))*(z<3.6);dark=np.maximum(dark,soft*np.clip(.36+.5*dark+.25*np.clip(-n[...,0],0,1),0,.8))   # the moon is in front of you
    y,x=np.mgrid[0:H,0:W].astype('f');u=np.abs(x/W-.5)*2;v=y/H
    mx,my,mr=MOON.get(os.path.basename(p).split('_')[0]) or moon_in(c,sky=1-al);d=np.hypot(x-mx*W,y-my*H)/W;sky=1-al
    r=blur(np.random.default_rng(5).normal(size=(H//8+1,W//8+1)).astype('f'),4);r=blur(np.kron(r/r.std(),np.ones((8,8),'f'))[:H,:W],6)
    clouds=blur(np.random.default_rng(8).normal(size=(H//8+1,W//8+1)).astype('f')*1,3);clouds=blur(np.kron(clouds/clouds.std(),np.ones((8,8),'f'))[:H,:W],8)
    dark=dark+sky*np.where(d<mr,0,np.clip(.30+.62*sm(mr,mr+.5,d)+.10*clouds,0,.86))
    g=sm(.97,.80,u+.05*r)*sm(.985,.90,v+.025*r)*sm(.015,.09,v+.02*np.clip(r,-3,.5))*sm(.0,.04,np.minimum(v,1-v))*sm(1,.93,u)
    g=np.maximum(g,BLEED);dark=dark*np.maximum(g,(not game)&near&(u<.9)&(v<.93))                              # the drawing stops where the hand stopped
    zz=np.where(hit,np.minimum(z,40),40);ids=np.log(zz)
    an,co=flow(t,n,3.0);ring=np.arctan2(y-my*H,x-mx*W)+np.pi/2;an=np.where(sky>.5,ring,an);flat=(far>.2)&(sky<.5)&(co<.6);an=np.where(flat,.9,an)
    rng=np.random.default_rng(11);boil=np.random.default_rng(seed);cv=np.ones((H,W),'f')
    strokes(cv,dark,an,ids,rng,4.6,.24,.60,36,1.2,0,boil)
    strokes(cv,dark,an,ids,rng,4.3,.50,.82,26,1.3,.85,boil)
    strokes(cv,dark*(1-.25*sky),an,ids,rng,3.6,.70,.97,24,1.6,.12,boil)
    strokes(cv,dark*(1-.35*sky),an,ids,rng,3.2,.82,1.0,18,1.9,-.8,boil)
    ge=np.maximum(g,(not game)&near&(u<.9)&(v<.93));moon=np.where((sky>.5)&(d<mr),0,1).astype('f')
    q=1-.8*far
    if game:
        busy=blur(np.abs(n[...,1]-blur(n[...,1],2)),6);q=q*sm(.16,.05,busy);ge=ge*(1-.75*sm(.05,.16,busy))
    contours(cv,[(ids,2.6*ge*(1-.72*far),.75),(n[...,0]*al,1.35*ge*q,1.1),(n[...,1]*al,1.35*ge*q,1.1),(n[...,2]*al,1.35*ge*q,1.1),(t,1.3*ge*(1-.7*far),1.1),(moon,1.2*sky,.8)],boil,H,W)
    k=blur((eye>.3).astype('f'),.8);cv=np.where(k>.02,np.minimum(1,cv+.25*k),cv)
    red=1-np.clip(k*(1.15-.5*t),0,1)
    return np.clip(warp(cv,boil,1.0),0,1),warp(red,boil,1.0),c
def save(a,p):
    a=np.ascontiguousarray((np.clip(a,0,1)*255+.5).astype('u1'));a=a[...,None] if a.ndim==2 else a
    b=oi.ImageBuf(oi.ImageSpec(a.shape[1],a.shape[0],a.shape[2],oi.UINT8));b.set_pixels(oi.ROI(),a);b.write(p)
PAPER=np.array([.86,.77,.60],'f');INK=np.array([.115,.080,.055],'f');RED=np.array([.55,.05,.03],'f')
def onpaper(b,r,paper=PAPER):
    a=paper*np.ones(b.shape+(3,),'f') if paper.ndim==1 else paper
    a=a*(1-(1-r[...,None])*(1-RED/PAPER));return a*(1-(1-b[...,None])*(1-INK/PAPER))
if __name__=='__main__':
    A=sys.argv[sys.argv.index('--')+1:];import time
    for p in A[2:]:
        t=time.time();b,r,c=draw(p,int(A[1]));o=os.path.join(A[0],os.path.basename(p)[:-4]).replace('_c','');save(onpaper(b,r),o+'_ink.png');save(np.clip(c[...,:3],0,1)**.45,o+'_raw.png');print('INK',p,round(time.time()-t,1))
