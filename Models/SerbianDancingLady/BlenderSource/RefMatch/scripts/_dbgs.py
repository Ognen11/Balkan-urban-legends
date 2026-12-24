import bpy, numpy as np
o=bpy.data.objects['Hands and feet']; co=np.array([v.co[:] for v in o.data.vertices])
rig=bpy.data.objects['DancingLadyRig']; B=rig.data.bones
E=np.array(B['UpperArm.L'].tail_local); W=np.array(B['Hand.L'].head_local)
for z in (0.98,0.96,0.94,0.92):
    s=co[(np.abs(co[:,2]-z)<0.004)&(co[:,0]>0.15)]
    if len(s)==0: continue
    t=(z-E[2])/(W[2]-E[2]); c=E+(W-E)*t
    print(z, 'skin r max', np.linalg.norm(s[:,:2]-c[:2],axis=1).max().round(4))
