import bpy, numpy as np, sys
a_=sys.argv[sys.argv.index('--')+1:]
def load(p):
    im=bpy.data.images.load(p); w,h=im.size; return np.array(im.pixels[:],np.float32).reshape(h,w,-1)[::-1,:,:3]
for p in a_:
    a=load(p); bg=np.median(a[:,:15].reshape(-1,3),0); d=np.abs(a-bg).sum(2)
    out=[]
    for r in range(0,1254,40):
        on=np.where(d[r]>0.12)[0]
        out.append('%d:%s'%(r,('%d-%d'%(on.min(),on.max())) if len(on) else '-'))
    print('OUT',p[-20:],' '.join(out))
