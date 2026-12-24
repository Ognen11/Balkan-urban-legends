"""Finishes the picture: fades in, moves from the filmed page into the drawing, floods it with ink, opens the eyes.
blender -b --python film.py -- <book frames> <out frames> <part> <parts> [first picture]"""
import sys,os;sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)));import numpy as np,ink,pages
from ink import blur,sm
FPS,W,H=24,1920,1080
INTO,FLAT,FLOOD,EYES,END=34.0,(34.9,35.5),(36.9,37.8),38.2,41.6          # seconds
def page(name):
    b=np.load(f'tex/last/{name}.npy').astype('f')/255;return b
def zoomed(a,k):
    y=np.linspace((1-1/k)/2*(H-1),(1+1/k)/2*(H-1),H);x=np.linspace((1-1/k)/2*(W-1),(1+1/k)/2*(W-1),W);i,j=np.minimum(y.astype(int),H-2),np.minimum(x.astype(int),W-2);fy,fx=(y-i)[:,None,None],(x-j)[None,:,None]
    return (a[i][:,j]*(1-fx)+a[i][:,j+1]*fx)*(1-fy)+(a[i+1][:,j]*(1-fx)+a[i+1][:,j+1]*fx)*fy
if __name__=='__main__':
    A=sys.argv[sys.argv.index('--')+1:];src,out,k,n=A[0],A[1],int(A[2]),int(A[3])
    pap=pages.paper(60,2*pages.W,pages.H);h=1215;t0=(1400-h)//2;pap=pap[t0:t0+h];yi=(np.arange(H)*h/H).astype(int);xi=(np.arange(W)*2160/W).astype(int);pap=pap[yi][:,xi]
    rd=lambda f:ink.png(f'{src}/f_{f:04d}.png')[...,:3]
    ones=np.ones((H,W),'f');light=None
    y,x=np.mgrid[0:H,0:W].astype('f');r=np.random.default_rng(3);no=pages.big(r,H,W,12,2)*.10+pages.big(r,H,W,48,2)*.13
    rag=no+.05*blur(r.normal(size=(H,W)).astype('f'),1.2)*4
    from_mid=np.hypot((x-W/2)/W,(y-H/2)/H*.7)*1.5+rag;moon=np.hypot((x-.378*W)/W,(y-.394*H)/W)*1.35+rag;BLACK=np.array([.030,.022,.018],'f')
    for f in range(int(END*FPS)):
        if f%n!=k or f<int((A+[0])[4]):continue
        t=f/FPS
        if t<FLAT[1]:a=rd(f)
        if t>=FLAT[0]:
            if light is None:light=blur(rd(int(FLAT[0]*FPS)-1),30)/np.maximum(.02,blur(ink.onpaper(page('%02d'%int((int(FLAT[0]*FPS)-1)/FPS*8-INTO*8)),ones,pap),30))
            if t<EYES:q=min(27,int((t-INTO)*8+1e-6));d=ink.onpaper(page('%02d'%q),ones,pap)*light
            else:d=ink.onpaper(page('eye%d'%(int(t*8)%4)),ones,pap)*light
            a=d if t>=FLAT[1] else a+(d-a)*sm(*FLAT,t)
        p=sm(*FLOOD,t)
        if p>0 and t<EYES:m=sm(-.06,.06,p*1.75-.35-from_mid)[...,None];a=a*(1-m)+BLACK*m
        if t>=EYES:m=sm(-.10,.10,sm(EYES,EYES+1.3,t)*1.9-.3-moon)[...,None];a=BLACK*(1-m)+a*m
        a=a*sm(.1,1.8,t);ink.save(a,f'{out}/f_{f:04d}.png')
    print('FILM',k,flush=True)
