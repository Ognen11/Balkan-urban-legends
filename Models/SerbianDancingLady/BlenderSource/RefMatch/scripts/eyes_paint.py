"""Paint the Lady's eyes procedurally to match plate 01 (the plate projection only gave grey smears), and make
the lid margins read as a dark upper lash line with a softer lower lid.
blender -b data/stage2_head.blend --python eyes_paint.py -- ROOT [paint]   (saves in place)
Default (after eye_fit.py lines the openings up with the photo): keep the plate-projected iris texture, only make the
eye less mirror-like and split the lid margins into a dark upper lash line and a soft lower lid.
With "paint": replace the eye texture with a procedural iris/sclera (fallback, not used now).
Iris centres / sizes are measured on plate 01 (pupils at cols 503 / 760, row 550; iris ~47 px across, pupil ~16 px)."""
import bpy, bmesh, sys, os, math, numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
ARGS=sys.argv[sys.argv.index('--')+1:]; ROOT=ARGS[0]; PAINT='paint' in ARGS[1:]
sys.path.insert(0,os.path.join(ROOT,'scripts')); import projlib as PL
TEX=os.path.join(ROOT,'textures')
SPX=0.000277; CX=-0.0014; CZ=1.5631
def plate2world(col,row): return (CX+(col-627)*SPX, CZ+(627-row)*SPX)
IRIS=[plate2world(503,550),plate2world(760,550)]
RI=23.5*SPX; RP=8.0*SPX
eyes=bpy.data.objects['Eyes']
bm=bmesh.new(); bm.from_mesh(eyes.data); bm.transform(eyes.matrix_world); bvh=BVHTree.FromBMesh(bm)
H=[]
for (x,z) in IRIS:
    hit=bvh.ray_cast(Vector((x,-1.0,z)),Vector((0,1,0)))
    H.append(np.array(hit[0][:])); print('iris centre',np.round(H[-1],4))
if PAINT:
    SIZE=1024
    rigs=[o for o in bpy.data.objects if o.type=='ARMATURE']; saved=[r.data.pose_position for r in rigs]
    for r in rigs: r.data.pose_position='REST'
    bpy.context.view_layer.update()
    pos,nrm,mask=PL.bake_maps(eyes,'UVMap',SIZE)
    for r,s_ in zip(rigs,saved): r.data.pose_position=s_
    P_=pos[mask]; print('baked eye positions',P_.min(0).round(4),P_.max(0).round(4))
    rng=np.random.default_rng(5)
    col=np.zeros(pos.shape[:2]+(3,),np.float64)
    sclera=np.array([0.60,0.585,0.58])
    col[:]=sclera
    for h in H:
        side=np.sign(h[0])
        sel=(np.sign(pos[...,0])==side)&mask
        dx=pos[...,0]-h[0]; dz=pos[...,2]-h[2]; d=np.sqrt(dx*dx+dz*dz)
        front=(pos[...,1]<h[1]+0.006)
        # sclera: darker toward the corners and under the upper lid, faint pink at the corners
        corner=np.clip((np.abs(dx)-0.006)/0.010,0,1)
        top=np.clip((dz-0.002)/0.004,0,1)
        sc=sclera[None,None,:]*(1-0.35*corner[...,None])*(1-0.45*top[...,None])+np.array([0.05,0.0,0.0])*corner[...,None]
        # iris: dark brown-grey with radial fibres, darker limbal ring, lighter collarette, black pupil
        ang=np.arctan2(dz,dx)
        fib=1+0.35*np.sin(ang*37+3*np.sin(ang*7))*np.sin(ang*13+1.3)
        r=d/RI
        iris=np.array([0.060,0.047,0.038])[None,None,:]*fib[...,None]
        iris=iris*(1+0.6*np.exp(-((r-0.5)/0.12)**2))[...,None]                       # collarette
        iris=iris*np.clip(1-0.75*np.clip((r-0.80)/0.2,0,1),0,1)[...,None]              # limbal ring
        pupil=np.clip((d-RP)/(0.15*RP),0,1)[...,None]
        iris=iris*pupil+np.array([0.006,0.005,0.005])*(1-pupil)
        t=np.clip((RI-d)/(0.06*RI),0,1)[...,None]*front[...,None]
        here=sel[...,None]
        col=np.where(here,sc*(1-t)+iris*t,col)
    rgba=np.concatenate([col,np.ones(col.shape[:2]+(1,))],2).astype(np.float32)
    PL.save_np(rgba[::-1],os.path.join(TEX,'Lady_Eyes_Painted.png'))

# material: moist but not a mirror (a glossy eye reflects the bright sky as a white band across the iris)
m=eyes.data.materials[0]; nt=m.node_tree
bs=[n for n in nt.nodes if n.type=='BSDF_PRINCIPLED'][0]
if PAINT:
    ti=[n for n in nt.nodes if n.type=='TEX_IMAGE' and not (n.image and 'normal' in n.image.name.lower())]
    t=ti[0] if ti else nt.nodes.new('ShaderNodeTexImage')
    t.image=bpy.data.images.load(os.path.join(TEX,'Lady_Eyes_Painted.png'),check_existing=True); t.image.reload()
    nt.links.new(t.outputs['Color'],bs.inputs['Base Color'])
bs.inputs['Roughness'].default_value=0.45
try: bs.inputs['Specular IOR Level'].default_value=0.15
except Exception: pass
# lid margins: near-black upper lash line, muted pink-grey wet lower lid. Split per face so it survives glTF export.
up=bpy.data.materials.new('Lady upper lash line'); up.use_nodes=True; ub=up.node_tree.nodes['Principled BSDF']
ub.inputs['Base Color'].default_value=(0.010,0.008,0.008,1); ub.inputs['Roughness'].default_value=0.6
lo=bpy.data.materials.new('Lady lower lid'); lo.use_nodes=True; lb=lo.node_tree.nodes['Principled BSDF']
lb.inputs['Base Color'].default_value=(0.20,0.165,0.175,1); lb.inputs['Roughness'].default_value=0.5
for n,h in zip(('Right tapered lid margins.001','Left tapered lid margins.001'),H):
    o=bpy.data.objects[n]; me=o.data
    me.materials.clear(); me.materials.append(lo); me.materials.append(up)
    mw=o.matrix_world; cnt=[0,0]
    for p in me.polygons:
        c=mw@p.center
        hi=1 if c.z>h[2]-0.0005 else 0
        p.material_index=hi; cnt[hi]+=1
    print('lid',n,'lower/upper faces',cnt)
bpy.ops.wm.save_as_mainfile(filepath=bpy.data.filepath)
print('DONE')
