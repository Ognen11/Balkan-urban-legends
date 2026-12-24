import bpy, numpy as np, sys
# draw a labelled-ish grid (lines every 50px, thicker every 100) onto two images and put them side by side, crop rows 380-1100
def load(p):
    im=bpy.data.images.load(p); a=np.array(im.pixels[:],dtype=np.float32).reshape(im.size[1],im.size[0],im.channels)[::-1]
    if a.shape[2]==3: a=np.dstack([a,np.ones(a.shape[:2])])
    return a.copy()
a=load(sys.argv[-3]); b=load(sys.argv[-2])
for img in (a,b):
    for k in range(0,1254,50):
        c=(1,0.2,0.2,1) if k%100==0 else (0.2,0.9,0.2,1)
        img[k,:]=c; img[:,k]=c
y0,y1,x0,x1=380,1100,300,960
s=np.concatenate([a[y0:y1,x0:x1],b[y0:y1,x0:x1]],1)[::-1]
im=bpy.data.images.new('g',s.shape[1],s.shape[0]); im.pixels=s.ravel(); im.filepath_raw=sys.argv[-1]; im.file_format='PNG'; im.save()
