import bpy, numpy as np, sys
a_=sys.argv[sys.argv.index('--')+1:]
def load(p):
    im=bpy.data.images.load(p); a=np.array(im.pixels[:],dtype=np.float32).reshape(im.size[1],im.size[0],im.channels)
    if a.shape[2]==3: a=np.dstack([a,np.ones(a.shape[:2])])
    return a
ims=[load(p) for p in a_[:-1]]
s=np.concatenate(ims,1)
im=bpy.data.images.new('g',s.shape[1],s.shape[0]); im.pixels=s.ravel(); im.filepath_raw=a_[-1]; im.file_format='PNG'; im.save()
