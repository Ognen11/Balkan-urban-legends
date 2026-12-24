import bpy, numpy as np
o=bpy.data.objects['Lady dress']; me=o.data
c=np.array([p.center[:] for p in me.polygons]); n=np.array([p.normal[:] for p in me.polygons])
d=c[:,:2]-np.array([0,0.012]); out=(n[:,0]*d[:,0]+n[:,1]*d[:,1])>0
print('outward fraction body-ish', out[(np.abs(c[:,0])<0.12)].mean())
