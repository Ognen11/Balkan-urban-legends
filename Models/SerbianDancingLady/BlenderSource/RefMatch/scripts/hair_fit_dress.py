"""Push the hair cards out of the new dress (hair is grown before the dress exists).
blender -b data/stage4_dress.blend --python hair_fit_dress.py -- ROOT  (saves in place)
Offsets are carried root->tip along each card so strands stay continuous and drape over the dress."""
import bpy, bmesh, sys, os, numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
ROOT=sys.argv[sys.argv.index('--')+1:][0]
dress=bpy.data.objects['Lady dress']; hair=bpy.data.objects['Hair cards']
bm=bmesh.new(); bm.from_mesh(dress.data); bm.transform(dress.matrix_world)
bvh=BVHTree.FromBMesh(bm)
mw=hair.matrix_world; mi=mw.inverted()
me=hair.data; n=len(me.vertices)
edges=set()
for e in me.edges: a,b=e.vertices; edges.add((min(a,b),max(a,b)))
P=[mw@v.co for v in me.vertices]
off=[Vector((0,0,0)) for _ in range(n)]
CLR=0.012; moved=0
for v in range(n):
    if v>=2 and (v-2,v) in edges: off[v]=off[v-2].copy()
    p=P[v]+off[v]
    if p.z>1.47: continue
    loc,nrm,_,d=bvh.find_nearest(p,0.08)
    if loc is None: continue
    ax=Vector((0,0.0,loc.z))
    if nrm.dot(loc-ax)<0: nrm=-nrm
    s=(p-loc).dot(nrm)
    if s<CLR:
        off[v]+=nrm*(CLR-s); moved+=1
for v in range(n): me.vertices[v].co=mi@(P[v]+off[v])
me.update()
print('pushed',moved,'of',n)
bpy.ops.wm.save_as_mainfile(filepath=bpy.data.filepath)
