import bpy, numpy as np, sys
# _pair_clean.py A B OUT x0 y0 x1 y1 : side-by-side crop, no grid
a_=sys.argv[sys.argv.index('--')+1:]
def load(p):
    im=bpy.data.images.load(p); a=np.array(im.pixels[:],dtype=np.float32).reshape(im.size[1],im.size[0],im.channels)[::-1]
    if a.shape[2]==3: a=np.dstack([a,np.ones(a.shape[:2])])
    return a.copy()
x0,y0,x1,y1=map(int,a_[3:7])
A=load(a_[0])[y0:y1,x0:x1]; B=load(a_[1])[y0:y1,x0:x1]
s=np.concatenate([A,np.ones((A.shape[0],8,4)),B],1)[::-1]
im=bpy.data.images.new('g',s.shape[1],s.shape[0]); im.pixels=s.ravel(); im.filepath_raw=a_[2]; im.file_format='PNG'; im.save()
