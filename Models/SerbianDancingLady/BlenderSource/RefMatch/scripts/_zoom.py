import bpy, numpy as np, sys
# _zoom.py REF RENDER OUT x0 y0 x1 y1 scale : side-by-side crop with 10/50/100 px grid in plate pixels
a_=sys.argv[sys.argv.index('--')+1:]
def load(p):
    im=bpy.data.images.load(p); a=np.array(im.pixels[:],dtype=np.float32).reshape(im.size[1],im.size[0],im.channels)[::-1]
    if a.shape[2]==3: a=np.dstack([a,np.ones(a.shape[:2])])
    return a.copy()
x0,y0,x1,y1,S=map(int,a_[3:8])
out=[]
for p in a_[:2]:
    img=load(p)[y0:y1,x0:x1]; img=np.repeat(np.repeat(img,S,0),S,1)
    for k in range((y0//10+1)*10,y1,10):
        c=(1,0.1,0.1,1) if k%100==0 else ((0.1,0.9,0.1,1) if k%50==0 else (0.35,0.35,0.9,1))
        if k%50==0 or S>=3: img[(k-y0)*S,:]=c
    for k in range((x0//10+1)*10,x1,10):
        c=(1,0.1,0.1,1) if k%100==0 else ((0.1,0.9,0.1,1) if k%50==0 else (0.35,0.35,0.9,1))
        if k%50==0 or S>=3: img[:,(k-x0)*S]=c
    out.append(img); out.append(np.ones((img.shape[0],6,4)))
s=np.concatenate(out[:-1],1)[::-1]
im=bpy.data.images.new('g',s.shape[1],s.shape[0]); im.pixels=s.ravel(); im.filepath_raw=a_[2]; im.file_format='PNG'; im.save()
