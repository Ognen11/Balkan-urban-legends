import bpy, numpy as np, os, sys
SPX=0.000277; CX=0.001; CZ=1.5631
col=lambda x: 627+(x-CX)/SPX; row=lambda z: 627-(z-CZ)/SPX
def obj(n):
    o=bpy.data.objects[n]; return np.array([v.co[:] for v in o.data.vertices])
for n in ('Left tapered lid margins.001','Right tapered lid margins.001','Eyes'):
    c=obj(n)
    for side in (c[:,0]<0, c[:,0]>0):
        s=c[side]
        if len(s)==0: continue
        i0=s[:,0].argmin(); i1=s[:,0].argmax()
        print(n, 'x %.1f..%.1f'%(col(s[i0,0]),col(s[i1,0])), 'rows corners %.1f %.1f'%(row(s[i0,2]),row(s[i1,2])), 'rows top/bot %.1f %.1f'%(row(s[:,2].max()),row(s[:,2].min())), 'y front %.4f'%s[:,1].min())
f=bpy.data.objects['Face and neck']; me=f.data; co=obj('Face and neck')
mi=[i for i,m in enumerate(me.materials) if m and m.name=='Mouth interior'][0]
mv=np.array(sorted({v for p in me.polygons if p.material_index==mi for v in p.vertices}))
m=co[mv]; fr=m[:,1]<-0.07
print('mouth interior verts',len(mv),'front x cols %.1f..%.1f rows %.1f..%.1f'%(col(m[fr,0].min()),col(m[fr,0].max()),row(m[fr,2].max()),row(m[fr,2].min())))
# silhouette per row
pr=row(co[:,2]); pc=col(co[:,0])
for r in range(780,1121,20):
    s=np.abs(pr-r)<2
    mid=s&(np.abs(co[:,0])<0.003)
    print('row',r,'cols %.1f..%.1f'%(pc[s].min(),pc[s].max()),'mid y front %.4f'%(co[mid,1].min() if mid.any() else np.nan))
