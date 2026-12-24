import bpy, numpy as np, sys
def load(p):
    im=bpy.data.images.load(p); a=np.array(im.pixels[:],dtype=np.float32).reshape(im.size[1],im.size[0],im.channels); return a[...,:4] if a.shape[2]==4 else np.dstack([a,np.ones(a.shape[:2])])
R=sys.argv[-1]
a=load(R+'/s5_tq.png'); b=load(R+'/s5_back.png')
sheet=np.concatenate([a,b],1)
im=bpy.data.images.new('sheet',sheet.shape[1],sheet.shape[0]); im.pixels=sheet.ravel(); im.filepath_raw=R+'/s5_tq_back.png'; im.file_format='PNG'; im.save()
