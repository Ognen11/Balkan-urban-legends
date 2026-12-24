import bpy, numpy as np, sys
p=sys.argv[-1]
im=bpy.data.images.load(p); w,h=im.size; a=np.array(im.pixels[:],np.float32).reshape(h,w,4)[::-1,:,:3]
bg=np.median(a[:,:20].reshape(-1,3),0); d=np.abs(a-bg).sum(2)
print('bg',bg)
for r in range(500,1121,10):
    on=np.where(d[r]>0.02)[0]
    print('row',r,'sil cols',on.min() if len(on) else -1,on.max() if len(on) else -1)
