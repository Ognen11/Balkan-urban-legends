import bpy, numpy as np
for n in ('Hands and feet','Face and neck','Nail plates','Seams and frayed threads'):
    o=bpy.data.objects[n]; co=np.array([v.co[:] for v in o.data.vertices])
    print(n,len(o.data.polygons), co.min(0).round(3),co.max(0).round(3), [m.name for m in o.data.materials],[u.name for u in o.data.uv_layers])
    if n=='Hands and feet':
        up=co[co[:,2]>0.5]; print(' arm part z range',up[:,2].min(),up[:,2].max(), 'top ring x', up[up[:,2]>up[:,2].max()-0.01][:,0].round(3)[:10])
    if n=='Face and neck':
        lo=co[co[:,2]<1.30]; print(' low neck', lo[:,0].min(),lo[:,0].max(), lo[:,1].min(), lo[:,1].max())
        for z in (1.24,1.28,1.32,1.36,1.40):
            s=co[np.abs(co[:,2]-z)<0.006]; print('  z',z,'x',s[:,0].min().round(3),s[:,0].max().round(3),'y',s[:,1].min().round(3),s[:,1].max().round(3))
d=bpy.data.objects['Dress and sash']; co=np.array([v.co[:] for v in d.data.vertices])
for z in (1.40,1.35,1.30,1.25,1.20,1.15,1.10,1.0,0.8,0.6,0.4,0.25):
    s=co[(np.abs(co[:,2]-z)<0.006)&(np.abs(co[:,0])<0.16)]
    print('dress z',z,'x',s[:,0].min().round(3),s[:,0].max().round(3),'y',s[:,1].min().round(3),s[:,1].max().round(3))
