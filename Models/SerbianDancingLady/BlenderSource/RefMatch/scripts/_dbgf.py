import bpy, numpy as np
h=bpy.data.objects['Hair cards']; co=np.array([v.co[:] for v in h.data.vertices])
s=np.where((co[:,1]<-0.07)&(co[:,2]>1.66))[0]
print(len(co), len(s), s[:20], s[-20:])
for i in s[:6]: print(i, co[i])
c=bpy.data.objects['Scalp cap']; cc=np.array([v.co[:] for v in c.data.vertices]); print('cap', cc.min(0), cc.max(0))
