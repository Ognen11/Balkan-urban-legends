"""Small image helpers (numpy + OpenImageIO). Images are float RGB, top row first."""
import numpy as np, OpenImageIO as oiio
F={'0':'757557','1':'262227','2':'717477','3':'717177','4':'557111'}
G={'0':['111','101','101','101','111'],'1':['010','110','010','010','111'],'2':['111','001','111','100','111'],
   '3':['111','001','111','001','111'],'4':['101','101','111','001','001'],'5':['111','100','111','001','111'],
   '6':['111','100','111','101','111'],'7':['111','001','001','010','010'],'8':['111','101','111','101','111'],
   '9':['111','101','111','001','111'],'-':['000','000','111','000','000']}
def load(p):
    b=oiio.ImageBuf(str(p)); a=b.get_pixels(oiio.FLOAT); return a[...,:3].copy() if a.shape[2]>=3 else np.repeat(a[...,:1],3,2)
def loada(p):
    return oiio.ImageBuf(str(p)).get_pixels(oiio.FLOAT).copy()
def save(p,a):
    a=np.ascontiguousarray(np.clip(a,0,1).astype(np.float32)); s=oiio.ImageSpec(a.shape[1],a.shape[0],a.shape[2],'uint8')
    if a.shape[2]==4: s.attribute('oiio:UnassociatedAlpha',1)   # colour is not multiplied by alpha
    b=oiio.ImageBuf(s); b.set_pixels(oiio.ROI(0,a.shape[1],0,a.shape[0],0,1,0,a.shape[2]),a); b.write(str(p))
def resize(a,w,h):
    a=np.ascontiguousarray(a.astype(np.float32)); s=oiio.ImageSpec(a.shape[1],a.shape[0],a.shape[2],'float'); b=oiio.ImageBuf(s)
    b.set_pixels(oiio.ROI(0,a.shape[1],0,a.shape[0],0,1,0,a.shape[2]),a)
    return oiio.ImageBufAlgo.resize(b,roi=oiio.ROI(0,int(w),0,int(h),0,1,0,a.shape[2])).get_pixels(oiio.FLOAT)
def text(a,x,y,s,k=3,col=(1,1,0)):
    for ch in str(s):
        for r,row in enumerate(G.get(ch,G['-'])):
            for c,b in enumerate(row):
                if b=='1': a[max(0,y+r*k):y+(r+1)*k,max(0,x+c*k):x+(c+1)*k]=col
        x+=4*k
def grid(a,x0,y0,scale,step,col=(1,1,0)):
    """a shows source pixels from (x0,y0) at `scale`; draw labelled lines at multiples of step."""
    H,W=a.shape[:2]
    for v in range((x0//step+1)*step,int(x0+W/scale),step):
        x=int((v-x0)*scale); a[:,x:x+1]=a[:,x:x+1]*.5+np.array(col)*.5; text(a,x+3,3,v,2,col)
    for v in range((y0//step+1)*step,int(y0+H/scale),step):
        y=int((v-y0)*scale); a[y:y+1]=a[y:y+1]*.5+np.array(col)*.5; text(a,3,y+3,v,2,col)
    return a
def crop(a,x0,y0,w,h,scale):
    return resize(a[y0:y0+h,x0:x0+w],w*scale,h*scale).copy()
def hstack(*ims):
    h=min(i.shape[0] for i in ims); return np.concatenate([i if i.shape[0]==h else resize(i,i.shape[1]*h//i.shape[0],h) for i in ims],1)
