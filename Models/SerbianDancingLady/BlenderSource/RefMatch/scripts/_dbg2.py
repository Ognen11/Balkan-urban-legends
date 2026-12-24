import bpy, sys, os, numpy as np
ROOT=sys.argv[sys.argv.index('--')+1]
sys.path.insert(0,os.path.join(ROOT,'scripts')); import projlib as PL
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
bpy.ops.mesh.primitive_uv_sphere_add(radius=0.05,location=(0.02,0,1.58))
v=dict(yaw=0,spx=0.000277,cx=0.001,cz=1.5631)
a=PL.render_posimg(v)
al=a[...,3]>0.5; ys,xs=np.where(al); print('T1 bbox cols',xs.min(),xs.max(),'rows',ys.min(),ys.max())
print('T1 expected cols',627+(0.02-0.05-0.001)/0.000277,627+(0.07-0.001)/0.000277,'rows',627-(1.63-1.5631)/0.000277,627-(1.53-1.5631)/0.000277)
c=(ys.min()+ys.max())//2, (xs.min()+xs.max())//2; print('T1 centre val',a[c])
