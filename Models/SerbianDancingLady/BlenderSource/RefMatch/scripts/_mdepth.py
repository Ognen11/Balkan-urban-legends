import bpy, numpy as np, mathutils
from mathutils.bvhtree import BVHTree
SPX=0.000277; CX=0.001; CZ=1.5631
f=bpy.data.objects['Face and neck']; me=f.data
V=[v.co.copy() for v in me.vertices]; P=[tuple(p.vertices) for p in me.polygons]
bvh=BVHTree.FromPolygons(V,P)
rows=range(800,1081,4); cols=range(380,880,2)
D=np.full((len(rows),len(cols)),np.nan)
for i,r in enumerate(rows):
    z=CZ-(r-627)*SPX
    for j,c in enumerate(cols):
        x=CX+(c-627)*SPX
        hit=bvh.ray_cast(mathutils.Vector((x,-0.5,z)),mathutils.Vector((0,1,0)))
        if hit[0] is not None: D[i,j]=hit[0].y
np.save(r'C:\Users\ognje\AppData\Local\Temp\claude\s\987829329662\scratchpad\depth.npy',D)
cc=np.array(cols)
for i,r in enumerate(rows):
    d=D[i]; ok=np.isfinite(d)
    # jaw edge: outermost col on each side where depth jumps back by > 6 mm
    jl=jr=None
    for j in range(len(cc)-1):
        if ok[j] and ok[j+1]:
            if cc[j]<623 and d[j]-d[j+1]>0.006: jl=cc[j+1]
            if cc[j]>623 and d[j+1]-d[j]>0.006 and jr is None: jr=cc[j]
    mid=d[np.argmin(np.abs(cc-623))]
    print('row',r,'jaw',jl,jr,'mid y %.4f'%mid)
