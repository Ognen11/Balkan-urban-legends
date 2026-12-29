# Mountain ritual architecture (Godot coordinates inside each structure frame; bl_lib converts to Blender on finalize).
import sys, json, math, random
sys.path.insert(0,'/home/claude/work/blender'); sys.path.insert(0,'/home/claude/work/mtn')
import numpy as np
import bpy, bmesh
from mathutils import Vector, Matrix, noise
exec(open('/home/claude/work/blender/bl_lib.py').read())
from common import sample as hsample
H=np.load('/home/claude/work/mtn/final_h.npy')
R=json.load(open('/home/claude/work/mtn/route.json'))
OUT='/home/claude/ognen11/balkan-urban-legends/Models/DrekavacCamp/drekavacmountainritual/models/source'
def world_ground(x,z): return float(hsample(H,x,z))
def frame_ground(ox,oy,oz,yaw):
    c,s=math.cos(yaw),math.sin(yaw)
    def g(lx,lz):
        wx=ox+lx*c+lz*s; wz=oz-lx*s+lz*c
        return world_ground(wx,wz)-oy
    return g
for ob in list(bpy.data.objects): bpy.data.objects.remove(ob,do_unlink=True)
def coll(name):
    c=bpy.data.collections.get(name)
    if not c:
        c=bpy.data.collections.new(name); bpy.context.scene.collection.children.link(c)
    return c
def export_coll(c,path):
    bpy.ops.object.select_all(action='DESELECT')
    for o in c.objects: o.select_set(True)
    if not c.objects: return
    bpy.context.view_layer.objects.active=c.objects[0]
    kw=dict(filepath=path,use_selection=True,export_format='GLB',export_yup=True,export_apply=True,export_materials='EXPORT',export_image_format='NONE',
            export_texcoords=True,export_normals=True,export_tangents=False,export_cameras=False,export_lights=False,export_animations=False)
    try: bpy.ops.export_scene.gltf(export_vertex_color='ACTIVE',**kw)
    except TypeError: bpy.ops.export_scene.gltf(export_colors=True,**kw)
META={}
WALL='PR_Slates'; RUBBLE_STONE='PR_BrokenWall'; FLOOR='PR_FloorStone'; BLOCK='MR_AncientBlock'; WOOD='PR_Beam'; PLANK='PR_Planks'; DIRT='PR_Dirt'
# ======================================================================================
# 1. FORGOTTEN SANCTUARY (local frame: origin plateau centre, +Z toward the arrival path)
# ======================================================================================
SX,SY,SZ=-322.0,152.0,-668.0
SYAW=math.atan2(-302-SX,-640-SZ)   # local +Z points at the arrival
GROUND[0]=frame_ground(SX,SY,SZ,SYAW)
rng=random.Random(1661); random.seed(1661)
ARCH=coll('Sanctuary'); C=Collider(); M={}
b=Builder('SanctuaryPlatform')
PLAT_R=15.5; STEP1=0.3; TOP=0.6
def ring_stones(r_in,r_out,y_top,h,n,mat,miss=0.05,tilt=1.5,preset='court'):
    for k in range(n):
        if rng.random()<miss: continue
        a0=2*math.pi*k/n; a1=2*math.pi*(k+1)/n; am=(a0+a1)/2
        rm=(r_in+r_out)/2; L=2*math.pi*rm/n-0.03
        cx,cz=rm*math.sin(am),-rm*math.cos(am)
        yaw=-math.degrees(am)
        b.stone((cx,y_top-h/2+rng.uniform(-0.03,0.01),cz),(L,h,r_out-r_in-0.02),yaw=yaw,pitch=rng.uniform(-tilt,tilt),roll=rng.uniform(-tilt,tilt),
                chamfer=0.04,jitter=0.02,mat=mat,preset=preset,cell_mode=rng.choice(TRIM_CELLS))
ring_stones(14.6,15.5,STEP1,0.55,64,'PR_FortTrim',miss=0.07)
ring_stones(13.9,14.65,TOP,0.5,58,'PR_FortTrim',miss=0.05)
# paving slabs in rings (radial joints staggered), some missing / cracked / heaved
r=4.7; ringi=0
while r<13.9:
    w=rng.uniform(0.95,1.25); r2=min(13.92,r+w); rm=(r+r2)/2
    n=max(8,int(2*math.pi*rm/rng.uniform(1.0,1.4))); off=rng.random()
    for k in range(n):
        a0=2*math.pi*(k+off)/n; a1=2*math.pi*(k+1+off)/n; am=(a0+a1)/2
        roll_=rng.random()
        if roll_<0.06: continue                      # missing slab -> dirt shows
        L=2*math.pi*rm/n-0.035
        cx,cz=rm*math.sin(am),-rm*math.cos(am); yaw=-math.degrees(am)
        heave=rng.uniform(-0.015,0.012)+(0.05 if roll_<0.1 else 0)
        if roll_<0.16:   # cracked into two
            for part in (-1,1):
                b.stone((cx+math.cos(am)*part*L*0.25,TOP-0.09+heave+rng.uniform(-0.02,0.02),cz+math.sin(am)*part*L*0.25),(L*0.48,0.18,r2-r-0.035),
                        yaw=yaw+rng.uniform(-3,3),pitch=rng.uniform(-2.5,2.5),roll=rng.uniform(-2.5,2.5),chamfer=0.03,jitter=0.015,mat=FLOOR,preset='court')
        else:
            b.stone((cx,TOP-0.09+heave,cz),(L,0.18,r2-r-0.035),yaw=yaw,pitch=rng.uniform(-0.8,0.8),roll=rng.uniform(-0.8,0.8),chamfer=0.03,jitter=0.012,mat=FLOOR,preset='court')
    r=r2; ringi+=1
# fill disc under the slabs (dark soil in gaps)
b.cylinder((0,TOP-0.5,0),13.95,0.38,segs=48,mat=DIRT,preset='floor',cap_top=True)
C.cyl((0,(STEP1-0.6)/2+0.0,0),15.5,STEP1+0.6,'platform_step')
C.cyl((0,(TOP-0.4)/2+0.2,0),14.6,TOP+0.0,'platform_top')
# dais (two steps) and front stairs, altar sits at (0,0.95,-9.5)
DZ=-9.5
for (sx,sz,top,mat) in [(8.2,6.4,0.775,'PR_FortTrim'),(7.0,5.2,0.95,'PR_FortTrim')]:
    # perimeter blocks
    nx=int(sx/1.2); nz=int(sz/1.2)
    for i in range(nx):
        for side in (-1,1):
            b.stone((-sx/2+sx*(i+0.5)/nx,top-0.2,DZ+side*sz/2-side*0.35),(sx/nx-0.03,0.4,0.7),yaw=rng.uniform(-1,1),chamfer=0.03,jitter=0.01,mat=mat,preset='court',cell_mode=rng.choice(TRIM_CELLS))
    for j in range(nz):
        for side in (-1,1):
            b.stone((side*sx/2-side*0.35,top-0.2,DZ-sz/2+0.7+(sz-1.4)*(j+0.5)/nz),(0.7,0.4,(sz-1.4)/nz-0.03),yaw=rng.uniform(-1,1),chamfer=0.03,jitter=0.01,mat=mat,preset='court',cell_mode=rng.choice(TRIM_CELLS))
    b.box((0,top-0.12,DZ),(sx-1.4,0.24,sz-1.4),mat=FLOOR,preset='court',tile=(3,3))
    C.box((0,(top+TOP-0.3)/2,DZ),(sx,top-TOP+0.3,sz),0,'dais')
# central channel from the dais to the binding circle (carved curbs)
for i in range(6):
    z0=DZ+2.6+i*0.45
    for side in (-1,1):
        b.stone((side*0.2,TOP+0.03,z0),(0.18,0.12,0.43),yaw=rng.uniform(-1,1),chamfer=0.02,jitter=0.01,mat='PR_FortTrim',preset='court')
M['ChannelStart']=[0,0.95,DZ+2.6]; M['ChannelEnd']=[0,TOP,-4.7]
b.finalize(ARCH,seed=11)
# ---------------- colonnade with broken arches (back arc) ----------------
b=Builder('SanctuaryColonnade')
CR=21.0
cols=[]
alphas=[-64,-48,-32,-16,0,16,32,48,64]
state=['full','full','stump','full','full','fallen','full','full','stump']
for a,stt in zip(alphas,state):
    ar=math.radians(a); x=CR*math.sin(ar); z=-CR*math.cos(ar)
    g=GROUND[0](x,z)
    base=g-0.3
    b.stone((x,base+0.35,z),(1.35,0.7,1.35),yaw=-a,chamfer=0.05,jitter=0.02,mat='PR_FortTrim',preset='ext',cell_mode=rng.choice(TRIM_CELLS))
    h=5.6 if stt=='full' else (rng.uniform(1.0,2.2) if stt=='stump' else 0.9)
    y=base+0.7; drums=[]
    while y<base+0.7+h-0.05:
        dh=min(rng.uniform(0.75,1.1),base+0.7+h-y)
        top_fn=None
        if stt!='full' and y+dh>=base+0.7+h-0.05:
            seed=rng.random()*10
            top_fn=(lambda dh_,s_: (lambda ang: dh_*(0.55+0.45*(0.5+0.5*math.sin(ang*2+s_)))))(dh,seed)
        b.cylinder((x+rng.uniform(-0.02,0.02),y,z+rng.uniform(-0.02,0.02)),0.42,dh-0.02,segs=16,mat=BLOCK,preset='ext',top_fn=top_fn,tile=(1.3,1.0))
        y+=dh
    if stt=='full':
        b.stone((x,y+0.15,z),(1.15,0.3,1.15),yaw=-a,chamfer=0.05,jitter=0.02,mat='PR_FortTrim',preset='ext',cell_mode=rng.choice(TRIM_CELLS))
    C.cyl((x,base+0.7+h/2,z),0.45,h+0.7,'column')
    cols.append((x,z,stt,y+0.3,a))
    if stt=='fallen':
        # drums lying outward
        dx,dz=math.sin(ar),-math.cos(ar)
        for k in range(4):
            d=2.0+k*1.05+rng.uniform(-0.1,0.2); px,pz=x+dx*d+rng.uniform(-0.3,0.3),z+dz*d+rng.uniform(-0.3,0.3)
            gy=GROUND[0](px,pz)
            rot=Matrix.Rotation(math.radians(90),3,'Z')
            b.cylinder((px,gy+0.38,pz),0.4,0.95,segs=16,mat=BLOCK,preset='rubble',rot=Matrix.Rotation(math.radians(-a+rng.uniform(-25,25)),3,'Y')@Matrix.Rotation(math.radians(90),3,'X'),cap_bottom=True)
            C.box((px,gy+0.38,pz),(0.8,0.8,0.95),-a,'drum')
# architraves + round arches between adjacent full columns
for i in range(len(cols)-1):
    x0,z0,s0,t0,a0=cols[i]; x1,z1,s1,t1,a1=cols[i+1]
    if s0=='full' and s1=='full':
        mid=((x0+x1)/2,(z0+z1)/2); L=math.hypot(x1-x0,z1-z0); yaw=-math.degrees(math.atan2(z1-z0,x1-x0))
        top=max(t0,t1)
        if i in (0,3,6):   # true arch: voussoirs on a semicircle
            span=L-0.9; rr=span/2; n=11
            for k in range(n):
                if i==6 and k>7: continue          # partially collapsed arch
                t=(k+0.5)/n; ang=math.pi*(1-t)
                ux=math.cos(ang)*rr; uy=math.sin(ang)*rr
                px=mid[0]+(x1-x0)/L*ux; pz=mid[1]+(z1-z0)/L*ux
                b.stone((px,top+uy+0.1,pz),(0.42,0.55,0.72),yaw=yaw,roll=math.degrees(ang)-90,chamfer=0.04,jitter=0.015,mat='PR_FortTrim',preset='ext',cell_mode=rng.choice(TRIM_CELLS))
            if i!=6:
                b.stone((mid[0],top+rr+0.55,mid[1]),(L+0.6,0.45,0.75),yaw=yaw,chamfer=0.05,jitter=0.02,mat='PR_FortTrim',preset='ext',cell_mode=rng.choice(TRIM_CELLS))
        else:
            b.stone((mid[0],top+0.22,mid[1]),(L+0.5,0.5,0.75),yaw=yaw,chamfer=0.05,jitter=0.02,mat='PR_FortTrim',preset='ext',cell_mode=rng.choice(TRIM_CELLS))
b.finalize(ARCH,seed=12)
# ---------------- outer ruined wall ring with gaps ----------------
b=Builder('SanctuaryOuterWall')
WR=27.5; segs=20
gaps={0,1,19, 5,6, 14,15}   # front entrance (local +Z is k~10?)  -> computed below
seg_list=[]
for k in range(segs):
    a0=2*math.pi*k/segs; a1=2*math.pi*(k+1)/segs
    p0=(WR*math.sin(a0),-WR*math.cos(a0)); p1=(WR*math.sin(a1),-WR*math.cos(a1))
    am=math.degrees((a0+a1)/2)%360
    # front entrance around am=180 (local +Z), side escape gaps at ~90 and ~270
    if 168<am<192 or 84<am<100 or 260<am<276: continue
    g0=GROUND[0](*p0); g1=GROUND[0](*p1); base=min(g0,g1)-0.4
    top=base+0.4+rng.uniform(1.4,2.6)
    L=math.hypot(p1[0]-p0[0],p1[1]-p0[1])
    br=[(rng.uniform(0,L*0.4),rng.uniform(L*0.5,L),rng.uniform(0.5,top-base-0.6))] if rng.random()<0.75 else []
    prof=profile_broken(L,top,br,rng)
    wall(b,C,p0,p1,base,0.85,prof,mat=WALL,preset='ext',tile=(3.2,3.2),rng=rng,loose=0.8)
    add_loose_stones_on_profile(b,p0,p1,prof,0.85,top,rng,count=5,mat=WALL)
b.finalize(ARCH,seed=13)
# ---------------- entrance gate + stairs (front, local +Z) ----------------
b=Builder('SanctuaryGate')
for side in (-1,1):
    x=side*2.6; z=WR
    g=GROUND[0](x,z)
    h=4.2 if side<0 else 2.3
    for k in range(int(h/0.55)):
        b.stone((x+rng.uniform(-0.03,0.03),g-0.2+0.275+k*0.55,z),(1.25,0.53,1.25),yaw=rng.uniform(-2,2),chamfer=0.05,jitter=0.02,mat='PR_FortTrim',preset='ext',cell_mode=rng.choice(TRIM_CELLS))
    C.box((x,g+h/2-0.2,z),(1.25,h,1.25),0,'gate_pier')
# fallen lintel
g=GROUND[0](1.0,WR+2.2)
b.stone((1.2,g+0.3,WR+2.0),(4.2,0.6,0.8),yaw=24,pitch=4,roll=-6,chamfer=0.06,jitter=0.03,mat='PR_FortTrim',preset='rubble',cell_mode=TRIM_CELLS[3])
C.box((1.2,g+0.3,WR+2.0),(4.2,0.6,0.8),24,'lintel')
# processional steps from gate up to platform level (3 broad steps)
gz=GROUND[0](0,WR-1)
for k in range(3):
    zc=WR-1.0-k*0.9; yt=gz+0.18*(k+1)
    for i in range(4):
        b.stone((-2.4+1.2*(i+0.5)+rng.uniform(-0.02,0.02),yt-0.2,zc),(1.17,0.4,0.88),yaw=rng.uniform(-1.5,1.5),chamfer=0.035,jitter=0.015,mat='PR_FortTrim',preset='court',cell_mode=rng.choice(TRIM_CELLS))
b.finalize(ARCH,seed=14)
M['SanctuaryEntrance']=[0,GROUND[0](0,WR+1),WR+1]
M['AltarOrigin']=[0,0.95,DZ]
M['BindingCircleCenter']=[0,TOP,0]
PILLARS={'EyePillar':(-10.2,-6.0),'HandPillar':(10.2,-6.0),'HeartPillar':(0.0,11.8)}
for k,(x,z) in PILLARS.items():
    M[k]=[x,TOP,z,math.degrees(math.atan2(-x,-z))]   # yaw so pillar +Z faces circle centre
json.dump({'origin':[SX,SY,SZ],'yaw':SYAW,'markers':M,'colliders':C.boxes},open(OUT+'/mr_sanctuary_meta.json','w'),indent=1)
export_coll(ARCH,OUT+'/mr_sanctuary.glb')
print('sanctuary ok')
# ======================================================================================
# 2. HERMIT'S SHELTER (local frame at the pad; +X along the path, +Z away from the path?)
# ======================================================================================
for o in list(bpy.data.objects): bpy.data.objects.remove(o,do_unlink=True)
SHX,SHZ,SHH,SHY=R['shelter']
# Godot yaw so that local +X runs along the path tangent (path heading angle SHY in XZ)
HY=-SHY
GROUND[0]=frame_ground(SHX,SHH,SHZ,HY)
rng=random.Random(902); random.seed(902)
SHEL=coll('Shelter'); C=Collider(); M={}
b=Builder('ShelterStone')
# footprint: 6.6 (x) x 5.0 (z), door on the -Z side (facing the path, which is downhill)
X0,X1,Z0,Z1=-3.3,3.3,-2.5,2.5; T=0.6; EAVE=2.35; RIDGE=3.9
def g(x,z): return GROUND[0](x,z)
base=min(g(X0,Z0),g(X1,Z0),g(X0,Z1),g(X1,Z1))-0.35
door={'u0':2.25,'u1':3.25,'sill':base+0.35,'spring':base+0.35+1.85,'kind':'flat'}
win={'u0':4.6,'u1':5.3,'sill':base+1.3,'spring':base+1.95,'kind':'flat'}
# front wall (z=Z0) with door + window, broken corner at right end
prof=profile_broken(X1-X0,EAVE,[(5.2,6.6,0.9)],rng)
wall(b,C,(X0,Z0),(X1,Z0),base,T,prof,openings=[door,win],mat=WALL,preset='ext',tile=(3,3),rng=rng)
# back wall into the slope
wall(b,C,(X1,Z1),(X0,Z1),base,T,profile_flat(X1-X0,EAVE),mat=WALL,preset='ext',tile=(3,3),rng=rng)
# gable side walls
for xs,(za,zb) in [(X0,(Z1,Z0)),(X1,(Z0,Z1))]:
    L=Z1-Z0
    gp=[(0.0,EAVE),(L/2,RIDGE),(L,EAVE)]
    if xs==X1: gp=[(0.0,EAVE),(L*0.3,EAVE+0.6),(L*0.45,EAVE+0.2),(L,EAVE)]   # damaged east gable
    ops=[{'u0':1.6,'u1':2.2,'sill':base+1.4,'spring':base+1.85,'kind':'flat'}] if xs==X0 else []
    wall(b,C,(xs,za),(xs,zb),base,T,gp,openings=ops,mat=WALL,preset='ext',tile=(3,3),rng=rng)
# fireplace in the north-west inner corner + chimney through the roof
fx,fz=X0+1.1,Z1-0.85
for k in range(5):
    b.stone((fx,base+0.35+0.2+k*0.4,fz),(1.5,0.4,1.0),yaw=rng.uniform(-2,2),chamfer=0.04,jitter=0.03,mat=WALL,preset='int')
b.box((fx,base+0.35+0.55,fz-0.35),(0.8,0.75,0.5),mat='PR_Dirt',preset='int')     # fire opening back (soot)
for k in range(6):
    b.stone((fx,base+2.4+k*0.42,fz+0.1),(0.9,0.42,0.8),yaw=rng.uniform(-3,3),chamfer=0.04,jitter=0.03,mat=WALL,preset='ext')
b.stone((fx,base+0.38,fz-0.75),(1.3,0.12,0.6),chamfer=0.02,jitter=0.01,mat='PR_FortTrim',preset='int')   # hearth stone
C.box((fx,base+1.6,fz+0.05),(1.5,3.2,1.0),0,'fireplace')
# dirt floor with flagstones near the hearth
b.quad_grid(X0+T/2,Z0+T/2,X1-T/2,Z1-T/2,lambda x,z: base+0.36,0.5,'PR_Dirt',preset='floor',tile=(2.5,2.5))
M['ShelterFloorY']=base+0.36
b.finalize(SHEL,seed=21)
# roof: beams + planks, partially collapsed (hole over the east half), one fallen rafter inside
b=Builder('ShelterRoof')
slope=math.atan2(RIDGE-EAVE,(Z1-Z0)/2)
b.box((0,base+0.35+RIDGE-0.05,0),(X1-X0+0.9,0.22,0.22),mat=WOOD,preset='wood',tile=(2,2))  # ridge beam
for xr in [X0+0.2,X0+1.8,X0+3.4]:
    for side in (-1,1):
        L=(Z1-Z0)/2/math.cos(slope)+0.5
        cz=side*(Z1-Z0)/4; cy=base+0.35+(EAVE+RIDGE)/2-0.1
        b.box((xr,cy,cz),(0.16,0.16,L),mat=WOOD,preset='wood',rot=Matrix.Rotation(side*slope,3,'X'),tile=(2,2))
# planks (west 60 % intact)
for side in (-1,1):
    n=12
    for k in range(n):
        x=X0-0.4+(X1-X0+0.8)*(k+0.5)/n
        if x>0.9 and rng.random()<0.75: continue
        L=(Z1-Z0)/2/math.cos(slope)+0.55
        cz=side*(Z1-Z0)/4; cy=base+0.35+(EAVE+RIDGE)/2+0.06
        b.box((x+rng.uniform(-0.02,0.02),cy+rng.uniform(-0.02,0.02),cz),((X1-X0+0.8)/n-0.03,0.05,L*rng.uniform(0.75,1.0)),mat=PLANK,preset='wood',rot=Matrix.Rotation(side*slope+math.radians(rng.uniform(-1.5,1.5)),3,'X'),tile=(1.2,2.5))
# fallen rafter and planks inside
b.box((1.6,base+0.9,0.3),(0.16,0.16,3.2),mat=WOOD,preset='wood',rot=Matrix.Rotation(math.radians(28),3,'X')@Matrix.Rotation(math.radians(20),3,'Y'))
for k in range(4):
    b.box((1.2+rng.uniform(-0.8,0.8),base+0.42+0.03*k,0.6+rng.uniform(-0.8,0.8)),(0.2,0.04,1.6),mat=PLANK,preset='wood',rot=Matrix.Rotation(math.radians(rng.uniform(0,180)),3,'Y'))
C.box((1.6,base+0.9,0.3),(0.3,0.3,3.0),20,'fallen_rafter')
# door leaf hanging open on one hinge
b.box((2.4,base+0.35+0.95,Z0-0.65),(0.06,1.8,0.95),mat='PR_DoorPlanks',preset='wood',rot=Matrix.Rotation(math.radians(-70),3,'Y')@Matrix.Rotation(math.radians(4),3,'Z'))
# interior shelves along the back wall and a plank bed in the east corner
for k in range(3):
    b.box((-0.2,base+0.35+0.9+k*0.48,Z1-T/2-0.2),(2.4,0.04,0.32),mat=PLANK,preset='wood')
    C.box((-0.2,base+0.35+0.9+k*0.48,Z1-T/2-0.2),(2.4,0.05,0.32),0,'shelf')
for (x,y,z,sx,sy,sz) in [(2.2,0.45,1.3,1.9,0.08,0.95),(1.3,0.2,0.88,0.08,0.45,0.08),(3.1,0.2,0.88,0.08,0.45,0.08),(1.3,0.2,1.75,0.08,0.45,0.08),(3.1,0.2,1.75,0.08,0.45,0.08)]:
    b.box((x-0.1,base+0.35+y,z),(sx,sy,sz),mat=PLANK if sy<0.1 else WOOD,preset='wood')
C.box((2.1,base+0.35+0.25,1.3),(1.9,0.5,0.95),0,'bed')
b.finalize(SHEL,seed=22)
M['Door']=[2.75,base+0.36,Z0]; M['Fireplace']=[fx,base+0.4,fz-0.6]; M['Table']=[-0.6,base+0.36,-0.2]; M['Bed']=[2.1,base+0.85,1.3]
M['ShelfTop']=[-0.2,base+0.35+0.9+2*0.48,Z1-T/2-0.2]; M['Window']=[4.95+X0,base+1.6,Z0]
json.dump({'origin':[SHX,SHH,SHZ],'yaw':HY,'markers':M,'colliders':C.boxes,'base':base},open(OUT+'/mr_shelter_meta.json','w'),indent=1)
export_coll(SHEL,OUT+'/mr_shelter.glb')
print('shelter ok')
# ======================================================================================
# 3. FORBIDDEN ENTRANCE (frame at the path start A, +Z = up the path)
# ======================================================================================
for o in list(bpy.data.objects): bpy.data.objects.remove(o,do_unlink=True)
route=np.array(R['route']); hp=np.array(R['hp'])
AX,AZ,AH=R['A']
d=route[24]-route[0]; EY=math.atan2(d[0],d[1])     # +Z up the path
GROUND[0]=frame_ground(AX,AH,AZ,EY)
rng=random.Random(404); random.seed(404)
ENT=coll('Entrance'); C=Collider(); M={}
b=Builder('EntranceArch')
# archway across the path at local z=4: piers at x=+-2.6, round arch, right side collapsed
ZA=4.0; gL=GROUND[0](-2.6,ZA); gR=GROUND[0](2.6,ZA); base=min(gL,gR)-0.4
prof=profile_broken(7.0,4.9,[(4.6,7.0,2.9)],rng)
wall(b,C,(-3.5,ZA),(3.5,ZA),base,1.0,prof,openings=[{'u0':1.55,'u1':5.45,'sill':base+0.3,'spring':base+0.4+2.7,'kind':'round'}],mat='PR_FortWall',preset='ext',tile=(3.5,3.5),rng=rng)
# fallen voussoirs and blocks on the ground beyond the broken side
for k in range(9):
    x=rng.uniform(1.5,5.5); z=ZA+rng.uniform(-2.5,2.5); gy=GROUND[0](x,z)
    s=(rng.uniform(0.45,0.8),rng.uniform(0.3,0.5),rng.uniform(0.5,0.9))
    b.stone((x,gy+s[1]*0.3,z),s,yaw=rng.uniform(0,180),pitch=rng.uniform(-15,15),roll=rng.uniform(-15,15),chamfer=0.05,jitter=0.03,mat='PR_FortTrim',preset='rubble',cell_mode=rng.choice(TRIM_CELLS))
    if s[0]>0.6: C.box((x,gy+s[1]*0.3,z),s,0,'block')
# standing stones (old markers) along the trail mouth
for k,(x,z,h) in enumerate([(-4.6,-1.0,1.7),(4.4,-2.2,1.2),(-3.8,7.5,1.45),(5.2,8.6,2.0)]):
    gy=GROUND[0](x,z)
    b.stone((x,gy+h/2-0.25,z),(0.55,h,0.32),yaw=rng.uniform(-20,20),pitch=rng.uniform(-6,6),roll=rng.uniform(-8,8),chamfer=0.07,jitter=0.05,mat='MR_AncientBlock',preset='rubble')
    C.box((x,gy+h/2-0.25,z),(0.55,h,0.32),0,'standing_stone')
    M['StoneMarker%d'%k]=[x,gy+h*0.6,z]
b.finalize(ENT,seed=31)
M['PathStart']=[0,GROUND[0](0,0),0]; M['ArchCenter']=[0,base+0.4,ZA]
json.dump({'origin':[AX,AH,AZ],'yaw':EY,'markers':M,'colliders':C.boxes},open(OUT+'/mr_entrance_meta.json','w'),indent=1)
export_coll(ENT,OUT+'/mr_entrance.glb')
print('entrance ok')
