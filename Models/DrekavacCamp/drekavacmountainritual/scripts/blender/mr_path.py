# Path structures in WORLD coordinates (Godot), plus reusable props.
import sys, json, math, random
sys.path.insert(0,'/home/claude/work/blender'); sys.path.insert(0,'/home/claude/work/mtn')
import numpy as np, bpy, bmesh
from mathutils import Vector, Matrix, noise
exec(open('/home/claude/work/blender/bl_lib.py').read())
from common import sample as hsample
H=np.load('/home/claude/work/mtn/final_h.npy'); R=json.load(open('/home/claude/work/mtn/route.json'))
OUT='/home/claude/ognen11/balkan-urban-legends/Models/DrekavacCamp/drekavacmountainritual/models/source'
def hw(x,z): return float(hsample(H,x,z))
GROUND[0]=hw
for ob in list(bpy.data.objects): bpy.data.objects.remove(ob,do_unlink=True)
def coll(name):
    c=bpy.data.collections.get(name)
    if not c: c=bpy.data.collections.new(name); bpy.context.scene.collection.children.link(c)
    return c
def export_coll(c,path):
    bpy.ops.object.select_all(action='DESELECT')
    for o in c.objects: o.select_set(True)
    bpy.context.view_layer.objects.active=c.objects[0]
    kw=dict(filepath=path,use_selection=True,export_format='GLB',export_yup=True,export_apply=True,export_materials='EXPORT',export_image_format='NONE',
            export_texcoords=True,export_normals=True,export_tangents=False,export_cameras=False,export_lights=False,export_animations=False)
    try: bpy.ops.export_scene.gltf(export_vertex_color='ACTIVE',**kw)
    except TypeError: bpy.ops.export_scene.gltf(export_colors=True,**kw)
route=np.array(R['route']); hp=np.array(R['hp']); half=np.array(R['half']); seg=np.array(R['seg']); iC0=R['iC0']; iC1=R['iC1']
n=len(route)
tang=np.gradient(route,axis=0); tang/=np.linalg.norm(tang,axis=1,keepdims=True)
nrm=np.c_[-tang[:,1],tang[:,0]]
rng=random.Random(5150); random.seed(5150)
PATHC=coll('PathStructures'); C=Collider(); M={'retaining':[],'railing':[]}
# ---------- analyse banks ----------
cut=np.zeros((n,2)); drop=np.zeros((n,2))
for i in range(n):
    for k,sgn in enumerate((-1,1)):
        best=0; dmax=0
        for off in np.arange(half[i]+0.3,half[i]+3.2,0.4):
            p=route[i]+nrm[i]*sgn*off; hh=hw(p[0],p[1])
            best=max(best,hh-hp[i]); dmax=max(dmax,hp[i]-hh)
        cut[i,k]=best; drop[i,k]=dmax
def runs(mask,minlen):
    out=[]; s=None
    for i,m in enumerate(mask):
        if m and s is None: s=i
        if (not m or i==len(mask)-1) and s is not None:
            e=i if not m else i+1
            if e-s>=minlen: out.append((s,e))
            s=None
    return out
main=(seg==0)
# ---------- retaining walls (drystone) on uphill cuts ----------
b=Builder('RetainingWalls')
for k,sgn in enumerate((-1,1)):
    for (s,e) in runs(main&(cut[:,k]>1.5),6):
        i=s
        while i<e-2:
            j=min(e-1,i+rng.randint(5,8))     # 2.5-4 m pieces
            off0=half[i]+0.45; off1=half[j]+0.45
            p0=route[i]+nrm[i]*sgn*off0; p1=route[j]+nrm[j]*sgn*off1
            hb=min(hp[i],hp[j])-0.35
            top=hb+0.35+min(2.4,0.9*max(cut[i:j+1,k].max(),0.6))+rng.uniform(-0.15,0.1)
            L=float(np.hypot(*(p1-p0)))
            if L<0.6 or rng.random()<0.22: i=j; continue
            br=[(rng.uniform(0,L*0.5),rng.uniform(L*0.5,L),rng.uniform(0.3,0.9))] if rng.random()<0.45 else []
            prof=profile_broken(L,top,br,rng,step_w=(0.2,0.45),step_h=0.25)
            # wall face toward the path: order points so the wall's left normal faces the path
            a,c=(tuple(p0),tuple(p1)) if sgn<0 else (tuple(p1),tuple(p0))
            wall(b,C,a,c,hb,0.55,prof,mat=WALL if 'WALL' in globals() else 'PR_Slates',preset='ext',tile=(2.8,2.8),rng=rng,loose=0.5)
            M['retaining'].append([float(p0[0]),float(hb),float(p0[1])])
            i=j
b.finalize(PATHC,seed=41)
# ---------- wooden railings on drops ----------
b=Builder('Railings')
for k,sgn in enumerate((-1,1)):
    for (s,e) in runs(main&(drop[:,k]>2.0)&(cut[:,k]<0.6),8):
        posts=list(range(s,e,4))
        prev=None
        for i in posts:
            p=route[i]+nrm[i]*sgn*(half[i]+0.35); gy=hw(p[0],p[1])
            broken=rng.random()<0.15; h=1.1 if not broken else rng.uniform(0.35,0.7)
            lean=rng.uniform(-6,6)+(rng.uniform(8,20)*sgn if rng.random()<0.12 else 0)
            b.box((p[0],gy+h/2-0.25,p[1]),(0.12,h+0.5,0.12),mat='PR_Beam',preset='wood',rot=Matrix.Rotation(math.radians(lean),3,'Z'))
            C.box((float(p[0]),gy+h/2,float(p[1])),(0.14,h,0.14),0,'rail_post')
            if prev is not None and rng.random()>0.3:
                q,qh,qb=prev
                for ry in ((0.95,) if rng.random()<0.4 else (0.95,0.5)):
                    if qb and ry>0.6: continue
                    a=Vector((q[0],qh+ry-0.0,q[1])); c=Vector((p[0],gy+ry,p[1])); mid=(a+c)/2; L=(c-a).length
                    yaw=-math.degrees(math.atan2(c.z-a.z,c.x-a.x)); pitch=math.degrees(math.atan2(c.y-a.y,math.hypot(c.x-a.x,c.z-a.z)))
                    sag=rng.uniform(-3,3) if rng.random()>0.15 else rng.uniform(10,25)
                    b.box((mid.x,mid.y,mid.z),(L*rng.uniform(0.85,1.02),0.07,0.09),mat='PR_Beam',preset='wood',
                          rot=Matrix.Rotation(math.radians(yaw),3,'Y')@Matrix.Rotation(math.radians(pitch+sag),3,'Z'))
            prev=(p,gy,broken)
        M['railing'].append([int(s),int(e)])
b.finalize(PATHC,seed=42)
# ---------- slot stairs (broken stone flight between the rock walls) ----------
b=Builder('PassageStairs')
i=iC0; rise=0.165
y=hp[iC0]
steps=0
while True:
    # find next index where hp exceeds y+rise
    j=i
    while j<iC1 and hp[j]<y+rise: j+=1
    if j>=iC1: break
    p=route[j]; t=tang[j]; nn=nrm[j]; yaw=-math.degrees(math.atan2(t[1],t[0]))+90
    run=float(np.hypot(*(route[j]-route[i])))
    width=2*half[j]+0.4
    if rng.random()<0.07:   # missing step: rubble
        for q in range(3):
            o=rng.uniform(-width/2,width/2); pp=p+nn*o
            b.stone((pp[0],y+0.06,pp[1]),(rng.uniform(0.2,0.4),0.14,rng.uniform(0.2,0.35)),yaw=rng.uniform(0,180),pitch=rng.uniform(-10,10),chamfer=0.03,jitter=0.03,mat='PR_FortTrim',preset='rubble')
    else:
        nb=rng.choice([2,2,3]); edges=sorted([-width/2]+[(-width/2+width*(q+rng.uniform(-0.12,0.12))/nb) for q in range(1,nb)]+[width/2])
        for q in range(nb):
            a,c=edges[q],edges[q+1]; o=(a+c)/2; pp=p+nn*o-t*run*0.5
            b.stone((pp[0],y+rise-0.2+rng.uniform(-0.012,0.006),pp[1]),(c-a-0.02,0.4,run+0.08),yaw=yaw+rng.uniform(-2,2),pitch=rng.uniform(-1.2,1.2),roll=rng.uniform(-1.5,1.5),
                    chamfer=0.045 if rng.random()<0.4 else 0.02,jitter=0.015,mat='PR_FortTrim',preset='ext',cell_mode=rng.choice(TRIM_CELLS))
    y+=rise; i=j; steps+=1
print('passage steps',steps)
# ramp colliders under the stairs (piecewise)
for a in range(iC0,iC1,24):
    c=min(iC1,a+24); p0=route[a]; p1=route[c]; mid=(p0+p1)/2; L=float(np.hypot(*(p1-p0))); dy=hp[c]-hp[a]
    yaw=math.degrees(math.atan2(p1[0]-p0[0],p1[1]-p0[1]))
    ang=math.degrees(math.atan2(dy,L))
    C.box((float(mid[0]),(hp[a]+hp[c])/2-0.08,float(mid[1])),(2*half[a]+0.6,0.2,L+0.3),yaw,'stair_ramp',rot=(-ang,yaw,0.0))
# timber props wedged across the passage
for f in (0.18,0.36,0.55,0.74):
    i=int(iC0+(iC1-iC0)*f); p=route[i]; nn=nrm[i]; yy=hp[i]+rng.uniform(3.0,4.2)
    yaw=-math.degrees(math.atan2(nn[1],nn[0]))
    b.box((p[0],yy,p[1]),(7.0,0.22,0.24),mat='PR_Beam',preset='wood',rot=Matrix.Rotation(math.radians(yaw),3,'Y')@Matrix.Rotation(math.radians(rng.uniform(-8,8)),3,'Z'))
    if f in (0.36,0.74):   # leaning post on one wall
        q=p+nn*(half[i]+0.6)
        b.box((q[0],hp[i]+1.6,q[1]),(0.2,3.4,0.2),mat='PR_Beam',preset='wood',rot=Matrix.Rotation(math.radians(12),3,'X'))
        C.box((float(q[0]),hp[i]+1.6,float(q[1])),(0.22,3.4,0.22),0,'prop_post')
    M.setdefault('beams',[]).append([float(p[0]),yy,float(p[1])])
b.finalize(PATHC,seed=43)
# ---------- broad ancient steps on the final approach ----------
b=Builder('ApproachStairs')
i=iC1; y=hp[iC1]
while i<n-1:
    j=i
    while j<n-1 and hp[j]<y+0.14: j+=1
    if j>=n-1: break
    p=route[j]; t=tang[j]; nn=nrm[j]; yaw=-math.degrees(math.atan2(t[1],t[0]))+90; run=float(np.hypot(*(route[j]-route[i])))
    width=2*half[j]+1.6; nb=3
    for q in range(nb):
        o=-width/2+width*(q+0.5)/nb; pp=p+nn*o-t*run*0.5
        if rng.random()<0.1: continue
        b.stone((pp[0],y+0.14-0.22,pp[1]),(width/nb-0.03,0.44,run+0.06),yaw=yaw+rng.uniform(-2,2),pitch=rng.uniform(-1,1),chamfer=0.04,jitter=0.015,mat='PR_FortTrim',preset='court',cell_mode=rng.choice(TRIM_CELLS))
    y+=0.14; i=j
b.finalize(PATHC,seed=44)
json.dump({'colliders':C.boxes,'markers':M},open(OUT+'/mr_path_meta.json','w'),indent=1)
export_coll(PATHC,OUT+'/mr_path_structures.glb')
print('path ok', len(M['retaining']), 'walls', len(M['railing']),'railing runs')
