"""Put the reference-matched head on the old Baba Roga body, slim it, hunch it over a staff.
blender -b ..\\OldModelRevision\\BabaRoga_Revised.blend --python body_build.py -- ROOT '{json params}'
Saves ROOT\\BabaRoga_RefMatch.blend (the old files are never overwritten)."""
import bpy, bmesh, sys, os, math, json, random, time
import numpy as np
from mathutils import Vector, Matrix, Quaternion
from mathutils.bvhtree import BVHTree
argv=sys.argv[sys.argv.index('--')+1:]
ROOT=argv[0]; P=json.loads(argv[1]) if len(argv)>1 else {}
t0=time.time()
def log(*a): print('[body_build %.1fs]'%(time.time()-t0),*a,flush=True)
C=bpy.context; sc=C.scene
rig=bpy.data.objects['BabaRogaRig']
def upd(): C.view_layer.update()
def remove(name):
    o=bpy.data.objects.get(name)
    if o: bpy.data.objects.remove(o,do_unlink=True)
for n in ('AshHair','HairUnderlayer','CreasesAndLips','DeepShadow','AmberIris','CloudedEye','Icosphere','c','k'): remove(n)
def vweights(o):
    names=[g.name for g in o.vertex_groups]; n=len(o.data.vertices)
    W=np.zeros((n,len(names)),np.float32)
    for v in o.data.vertices:
        for g in v.groups: W[v.index,g.group]=g.weight
    return names,W
def delete_verts(o,mask):
    bm=bmesh.new(); bm.from_mesh(o.data); bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm,geom=[bm.verts[i] for i in np.where(mask)[0]],context='VERTS')
    bm.to_mesh(o.data); bm.free(); o.data.update()
def coords(o):
    co=np.zeros(len(o.data.vertices)*3); o.data.vertices.foreach_get('co',co); return co.reshape(-1,3)
# ---- 1. strip the old face, teeth, staff
sk=bpy.data.objects['WeatheredSkin']
if sk.data.shape_keys:
    sk.shape_key_clear()
names,W=vweights(sk); dom=np.array(names)[W.argmax(1)]
co=coords(sk)
kill=np.isin(dom,['Head','Jaw','Eye_L','Eye_R','Neck'])
# the old rig weighted a plate of chest/shoulder skin to the forearms; drop skin that sits far from its forearm bone
far=np.zeros(len(co),bool)
for side in ('L','R'):
    b=rig.data.bones['Forearm_'+side]; a=np.array(b.head_local); d=np.array(b.tail_local)-a
    m=dom=='Forearm_'+side; t=np.clip(((co-a)@d)/(d@d),0,1); dist=np.linalg.norm(co-(a+t[:,None]*d),axis=1)
    far|=m&(dist>P.get('forearm_r',0.075))
kill|=far
delete_verts(sk,kill); log('skin: removed old head/neck verts',int(kill.sum()),'of which stray forearm plate',int(far.sum()))
iv=bpy.data.objects['StainedIvory']; names,W=vweights(iv); dom=np.array(names)[W.argmax(1)]
delete_verts(iv,np.isin(dom,['Head','Jaw'])); log('removed old teeth')
bt=bpy.data.objects['Blackthorn']; names,W=vweights(bt); dom=np.array(names)[W.argmax(1)]
staff_mat=bt.data.materials[0] if bt.data.materials else None
delete_verts(bt,np.isin(dom,['Hand_L','Hand_R','Forearm_L','Forearm_R'])); bt.name='BareFeet'; log('removed old staff')
# ---- 2. slim: pull every vertex toward its bones' axes
K=P.get('slim',{'Pelvis':0.80,'Spine':0.78,'Chest':0.78,'Clavicle':0.86,'UpperArm':0.78,'Forearm':0.80,'Hand':0.92,'Finger':0.88,'Thigh':0.82,'Shin':0.84,'Foot':0.92,'Neck':0.8})
def kfor(n):
    for key in ('Index','Middle','Ring','Little','Thumb'):
        if n.startswith(key): return K['Finger']
    for key,val in K.items():
        if n.startswith(key): return val
    return 1.0
bonesegs={b.name:(np.array(b.head_local),np.array(b.tail_local)) for b in rig.data.bones}
def slim(o,extra=1.0):
    names,W=vweights(o); co=coords(o)
    tgt=np.zeros_like(co); ksum=np.zeros(len(co)); wsum=W.sum(1)+1e-9
    for gi,gn in enumerate(names):
        if gn not in bonesegs: continue
        w=W[:,gi]; 
        if not w.any(): continue
        a,b=bonesegs[gn]; d=b-a; t=np.clip(((co-a)@d)/(d@d),0,1); cp=a+t[:,None]*d
        tgt+=w[:,None]*cp; ksum+=w*kfor(gn)
    tgt/=wsum[:,None]; k=(ksum/wsum)*extra
    has=W.sum(1)>0
    new=np.where(has[:,None],tgt+(co-tgt)*k[:,None],co)
    o.data.vertices.foreach_set('co',new.ravel()); o.data.update()
for n in ('PeatWool','DriedLinen','WeatheredSkin','StainedIvory','BareFeet'): slim(bpy.data.objects[n]); 
log('slimmed')
# ---- 3. new head (appended from the head file), placed on the Head bone with its neck along the Neck bone
hp=os.path.join(ROOT,'BabaRoga_Head_RefMatch.blend')
with bpy.data.libraries.load(hp,link=False) as (df,dt): dt.objects=['BabaRoga_Head']
head=dt.objects[0]; sc.collection.objects.link(head)
S=0.00024; KH=P.get('head_scale',1.1)
jl=Vector((0,(745-627)*S,(1485-740)*S))
hb=rig.data.bones['Head']; nb=rig.data.bones['Neck']
J=hb.head_local.copy()
nd=(nb.head_local-nb.tail_local).normalized()      # from joint down to the neck root
alpha=math.atan2(nd.y,-nd.z)
M=Matrix.Translation(J)@Matrix.Rotation(alpha,4,'X')@Matrix.Scale(KH,4)@Matrix.Translation(-jl)
hco=coords(head)
zl=hco[:,2]; yl=hco[:,1]; vpx=1485-zl/S; ypx=yl/S
head.data.transform(M); head.matrix_world=Matrix.Identity(4); head.data.update()
log('head placed, alpha=%.1f'%math.degrees(alpha))
def smooth(e0,e1,x): t=np.clip((x-e0)/(e1-e0),0,1); return t*t*(3-2*t)
wh=smooth(P.get('hw0',0.04),P.get('hw1',0.095),zl)
gH=head.vertex_groups.new(name='Head'); gN=head.vertex_groups.new(name='Neck')
for i in range(len(wh)):
    if wh[i]>0: gH.add([i],float(wh[i]),'REPLACE')
    if wh[i]<1: gN.add([i],float(1-wh[i]),'REPLACE')
# hair root region: behind the hairline, above the nape (side-image pixel coords)
hl=np.interp(vpx,[100,300,460,560,760,900],[470,560,640,700,720,760])
hairroot=(ypx+627>hl)&(vpx<P.get('nape',930))&(vpx>20)
ear=(vpx>500)&(vpx<790)&(ypx+627>640)&(ypx+627<920)        # ears stay bare, as in the references
hairroot&=~ear
stray=(ypx+627>hl)&(ypx+627<hl+60)&(vpx>380)&(vpx<560)        # a few loose strands at the temples
gR=head.vertex_groups.new(name='HairRoots')
idx=np.where(hairroot)[0].tolist(); gR.add(idx,1.0,'REPLACE')
gS=head.vertex_groups.new(name='HairStray'); gS.add(np.where(stray)[0].tolist(),1.0,'REPLACE')
head.parent=rig; head.matrix_parent_inverse=Matrix.Identity(4)
am=head.modifiers.new('Armature','ARMATURE'); am.object=rig
log('head skinned; hair roots',len(idx))
# ---- 4. pose
for pb in rig.pose.bones:
    pb.rotation_mode='QUATERNION'; pb.rotation_quaternion=(1,0,0,0); pb.location=(0,0,0); pb.scale=(1,1,1)
rig.data.pose_position='POSE'; upd()
PB=rig.pose.bones
def rot_world(name,axis,ang):
    pb=PB[name]; Mx=pb.matrix.copy(); p=Mx.translation.copy()
    pb.matrix=Matrix.Translation(p)@Matrix.Rotation(math.radians(ang),4,axis)@Matrix.Translation(-p)@Mx; upd()
def set_world_delta(name,R):
    pb=PB[name]; p=pb.matrix.translation.copy()
    Mx=R.to_4x4()@pb.bone.matrix_local.to_3x3().to_4x4(); Mx.translation=p; pb.matrix=Mx; upd()
X=Vector((1,0,0)); Z=Vector((0,0,1)); Y=Vector((0,1,0))
rot_world('Pelvis',X,P.get('pelvis',8))
for s in ('L','R'): rot_world('Thigh_'+s,X,-P.get('pelvis',8)+P.get('thigh',-14))
for s in ('L','R'): rot_world('Shin_'+s,X,P.get('shin',26))
rot_world('Spine',X,P.get('spine',16)); rot_world('Chest',X,P.get('chest',24))
rot_world('Clavicle_L',Z,-P.get('clav',18)); rot_world('Clavicle_R',Z,P.get('clav',18))
rot_world('Clavicle_L',Y,P.get('clavdown',8)); rot_world('Clavicle_R',Y,-P.get('clavdown',8))
set_world_delta('Neck',Matrix.Rotation(math.radians(P.get('neck',0)),3,'X'))
set_world_delta('Head',Matrix.Rotation(-alpha-math.radians(P.get('lookup',6)),3,'X'))
# feet flat
for s in ('L','R'): set_world_delta('Foot_'+s,Matrix.Rotation(0,3,'X'))
# drop the whole body so the feet touch the floor
fz=min(min((PB['Foot_'+s].matrix@Vector((0,0,0))).z,(rig.matrix_world@PB['Foot_'+s].tail).z) for s in ('L','R'))
restfz=min(rig.data.bones['Foot_L'].tail_local.z,rig.data.bones['Foot_L'].head_local.z)
dz=fz-restfz
pb=PB['Pelvis']; Mx=pb.matrix.copy(); Mx.translation.z-=dz; pb.matrix=Mx; upd()
log('posed spine; dropped %.3f'%dz)
# arms to the staff with temporary IK
WR=Vector(P.get('wrist_r',[-0.09,-0.45,0.90])); WL=WR+Vector(P.get('wrist_l_off',[0.07,0.03,0.05]))
def aim(name,target):
    pb=PB[name]; p=pb.matrix.translation.copy(); y0=(pb.matrix.to_3x3()@Vector((0,1,0))).normalized()
    q=y0.rotation_difference((target-p).normalized())
    pb.matrix=Matrix.Translation(p)@q.to_matrix().to_4x4()@Matrix.Translation(-p)@pb.matrix; upd()
def two_bone(side,W,hint):
    """place the elbow analytically: upper arm + forearm reach W, elbow bends toward hint"""
    ua=PB['UpperArm_'+side]; fa=PB['Forearm_'+side]
    S_=ua.matrix.translation.copy(); l1=ua.bone.length; l2=fa.bone.length
    v=W-S_; d=min(v.length,(l1+l2)*0.999); u=v.normalized()
    a=(l1*l1-l2*l2+d*d)/(2*d); r=math.sqrt(max(l1*l1-a*a,0))
    hp=(hint-u*hint.dot(u)).normalized(); E=S_+u*a+hp*r
    aim('UpperArm_'+side,E); aim('Forearm_'+side,S_+u*d)
    return E
hx,hy,hz=P.get('elbow_hint',[0.55,0.55,-0.45])
ER=two_bone('R',WR,Vector((-hx,hy,hz))); EL=two_bone('L',WL,Vector((hx,hy,hz)))
log('elbows',tuple(round(c,3) for c in ER),tuple(round(c,3) for c in EL))
# hands: tip the wrist down onto the staff, then curl the fingers around it
for s,a in (('R',P.get('wrist_bend',25)),('L',P.get('wrist_bend',25)+10)):
    pb=PB['Hand_'+s]; d=(pb.matrix.to_3x3()@Vector((0,1,0))).normalized(); ax=d.cross(Vector((0,0,-1))).normalized()
    rot_world('Hand_'+s,ax,a)
def palm_normal(s):
    pb=PB['Hand_'+s]; Rd=pb.matrix.to_3x3()@pb.bone.matrix_local.to_3x3().inverted(); return (Rd@Vector((0,0,-1))).normalized()
for s in ('R','L'):
    n=palm_normal(s)
    for f in ('Index','Middle','Ring','Little','Thumb'):
        for j in (1,2,3):
            bn=f'{f}{j}_{s}'
            if bn not in PB: continue
            pb=PB[bn]; d=(pb.matrix.to_3x3()@Vector((0,1,0))).normalized(); ax=d.cross(n)
            if ax.length<1e-4: continue
            ang=P.get('curl',[38,48,40])[j-1]*(0.45 if f=='Thumb' else 1.0)
            tail0=(pb.matrix@Vector((0,pb.bone.length,0))).z
            rot_world(bn,ax.normalized(),ang)
            if (pb.matrix@Vector((0,pb.bone.length,0))).z>tail0+1e-5:   # curled the wrong way: fingers must close down around the staff
                rot_world(bn,ax.normalized(),-2*ang)
log('arms and hands posed')
# ---- 5. apply this pose as the new rest pose
for o in [o for o in bpy.data.objects if o.parent==rig and o.type=='MESH']:
    if o.data.shape_keys: o.shape_key_clear()
    mod=[m for m in o.modifiers if m.type=='ARMATURE']
    for m in mod:
        with C.temp_override(object=o,active_object=o,selected_objects=[o]):
            bpy.ops.object.modifier_apply(modifier=m.name)
C.view_layer.objects.active=rig
for o in C.view_layer.objects: o.select_set(o==rig)
bpy.ops.object.mode_set(mode='POSE'); bpy.ops.pose.select_all(action='SELECT')
bpy.ops.pose.armature_apply(selected=False); bpy.ops.object.mode_set(mode='OBJECT')
for o in [o for o in bpy.data.objects if o.parent==rig and o.type=='MESH']:
    m=o.modifiers.new('Armature','ARMATURE'); m.object=rig
upd(); log('pose applied as rest')
dg=C.evaluated_depsgraph_get()
# ---- 6. new staff under the right palm
hbR=rig.data.bones['Hand_R']
palm=(hbR.tail_local*0.6+hbR.head_local*0.4)
Rd=hbR.matrix_local.to_3x3()
pn=None
knob=palm+Vector((0,0,-P.get('knob_drop',0.045)))
bottom=Vector((knob.x+P.get('staff_dx',0.03),knob.y-P.get('staff_dy',0.10),0.0))
random.seed(3)
ns=10; nr=46
bm=bmesh.new(); rings=[]
axis=(knob-bottom); L=axis.length; ad=axis.normalized()
side=ad.cross(Vector((1,0,0))).normalized(); up2=ad.cross(side).normalized()
for i in range(nr+1):
    t=i/nr
    c=bottom+axis*t+side*0.018*math.sin(t*7.0+1.0)+up2*0.014*math.sin(t*4.3)
    r=0.014+0.005*t+0.004*math.sin(t*31)**8+random.uniform(-0.0012,0.0012)
    ring=[]
    for k in range(ns):
        a=2*math.pi*k/ns; rr=r*(1+0.12*math.sin(a*3+t*9))
        ring.append(bm.verts.new(c+side*math.cos(a)*rr+up2*math.sin(a)*rr))
    rings.append(ring)
for i in range(nr):
    for k in range(ns):
        bm.faces.new((rings[i][k],rings[i][(k+1)%ns],rings[i+1][(k+1)%ns],rings[i+1][k]))
bm.faces.new(list(reversed(rings[0])))
# gnarled knob
kc=knob+ad*0.012
res=bmesh.ops.create_icosphere(bm,subdivisions=3,radius=0.032)
for v in res['verts']:
    d=Vector(v.co); n=d.normalized()
    v.co=kc+Vector((d.x*1.05,d.y*0.95,d.z*0.75))*(1+0.18*math.sin(n.x*9)*math.sin(n.y*7)+0.08*math.sin(n.z*13))
me=bpy.data.meshes.new('BabaRoga_Staff'); bm.to_mesh(me); bm.free()
staff=bpy.data.objects.new('BabaRoga_Staff',me); sc.collection.objects.link(staff)
for p in me.polygons: p.use_smooth=True
smat=bpy.data.materials.new('BabaRoga_Staff')
try: smat.use_nodes=True
except: pass
nt=smat.node_tree; bs=nt.nodes.get('Principled BSDF')
tc=nt.nodes.new('ShaderNodeTexCoord'); mp=nt.nodes.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value=(1,1,0.07)
nt.links.new(tc.outputs['Object'],mp.inputs['Vector'])
nz=nt.nodes.new('ShaderNodeTexNoise'); nz.inputs['Scale'].default_value=55; nz.inputs['Detail'].default_value=10; nz.inputs['Roughness'].default_value=0.65
nt.links.new(mp.outputs['Vector'],nz.inputs['Vector'])
vo=nt.nodes.new('ShaderNodeTexVoronoi'); vo.inputs['Scale'].default_value=40; nt.links.new(tc.outputs['Object'],vo.inputs['Vector'])
cr=nt.nodes.new('ShaderNodeValToRGB'); cr.color_ramp.elements[0].position=0.3; cr.color_ramp.elements[1].position=0.75
cr.color_ramp.elements[0].color=(0.012,0.009,0.007,1); cr.color_ramp.elements[1].color=(0.075,0.05,0.032,1)
nt.links.new(nz.outputs['Fac'],cr.inputs['Fac']); nt.links.new(cr.outputs['Color'],bs.inputs['Base Color']); bs.inputs['Roughness'].default_value=0.7
b1=nt.nodes.new('ShaderNodeBump'); b1.inputs['Strength'].default_value=0.6; b1.inputs['Distance'].default_value=0.0015
b2=nt.nodes.new('ShaderNodeBump'); b2.inputs['Strength'].default_value=0.35; b2.inputs['Distance'].default_value=0.002
nt.links.new(nz.outputs['Fac'],b1.inputs['Height']); nt.links.new(vo.outputs['Distance'],b2.inputs['Height'])
nt.links.new(b1.outputs['Normal'],b2.inputs['Normal']); nt.links.new(b2.outputs['Normal'],bs.inputs['Normal'])
me.materials.append(smat)
g=staff.vertex_groups.new(name='Hand_R'); g.add(list(range(len(me.vertices))),1.0,'REPLACE')
staff.parent=rig; m=staff.modifiers.new('Armature','ARMATURE'); m.object=rig
log('staff built, length %.2f'%L)
# ---- 7. long stringy hair from the scalp, draped with gravity, kept off the head and body
headE=head.evaluated_get(dg)
def bvh_of(objs):
    vs=[];fs=[];off=0
    for o in objs:
        e=o.evaluated_get(dg); m=e.to_mesh(); mw=o.matrix_world
        vs+= [mw@v.co for v in m.vertices]; fs+=[[off+i for i in p.vertices] for p in m.polygons]; off+=len(m.vertices); e.to_mesh_clear()
    return BVHTree.FromPolygons(vs,fs)
hbvh=bvh_of([head])
bbvh=bvh_of([bpy.data.objects['PeatWool'],bpy.data.objects['DriedLinen'],bpy.data.objects['WeatheredSkin']])
Jp=rig.data.bones['Head'].head_local.copy()
nape_z=Jp.z-P.get('nape_drop',0.035)
def grp_verts(name):
    gi=head.vertex_groups[name].index
    return [(Vector(v.co),Vector(v.normal)) for v in head.data.vertices if any(g.group==gi and g.weight>0.5 for g in v.groups)]
roots=grp_verts('HairRoots'); strays=grp_verts('HairStray')
random.seed(11)
DOWN=Vector((0,0,-1)); BACK=Vector((0,1,-0.2)).normalized(); SEG=0.008
def push(q,tree,off):
    loc,nor,_,dist=tree.find_nearest(q)
    if loc is not None and (q-loc).dot(nor)<off: q=loc+nor*off
    return q
def grow(p,n,hang,jit,attach=True,off=0.0018):
    pts=[p+n*off]; d=(BACK-n*BACK.dot(n)).normalized(); k=0
    while attach and k<40:
        loc,nor,_,_=hbvh.find_nearest(pts[-1])
        pref=(BACK+DOWN*0.25+jit[k%len(jit)]*0.6).normalized()
        d=(d*0.55+pref*0.45); d=(d-nor*d.dot(nor)).normalized()
        q=pts[-1]+d*SEG; loc,nor,_,_=hbvh.find_nearest(q); q=loc+nor*off
        d=(q-pts[-1]).normalized(); pts.append(q); k+=1
        if q.z<nape_z or nor.z<-0.55: break
    nh=max(2,int(hang/SEG))
    for j in range(nh):
        g=0.35+0.05*j
        d=(d+DOWN*g+jit[(k+j)%len(jit)]).normalized()
        q=pts[-1]+d*SEG; q=push(q,hbvh,0.003); q=push(q,bbvh,0.004)
        d=(q-pts[-1]).normalized(); pts.append(q)
    return pts
strands=[]
NC=P.get('clumps',260); PER=P.get('per_clump',5)
for c in range(NC):
    p0,n0=random.choice(roots); hang=random.uniform(*P.get('hang',[0.06,0.30])); shade=random.random()
    jit=[Vector((random.gauss(0,0.10),random.gauss(0,0.05),random.gauss(0,0.03))) for _ in range(40)]
    for s_ in range(PER):
        if s_==0: p,n=p0,n0
        else:
            loc,nor,_,_=hbvh.find_nearest(p0+Vector((random.gauss(0,0.005),random.gauss(0,0.005),random.gauss(0,0.005)))); p,n=loc,nor
        jj=[j+Vector((random.gauss(0,0.02),random.gauss(0,0.02),0)) for j in jit]
        strands.append((grow(p,n,hang*random.uniform(0.8,1.1),jj,off=random.uniform(0.0012,0.0035)),random.uniform(0.00035,0.0007),shade))
for c in range(P.get('strays',10)):
    if not strays: break
    p,n=random.choice(strays); jit=[Vector((random.gauss(0,0.12),random.gauss(0,0.06),0)) for _ in range(40)]
    strands.append((grow(p,n,random.uniform(0.10,0.22),jit,attach=False,off=0.002),0.0003,random.random()))
verts=[];faces=[];scol=[]
def frame(t):
    a=Vector((0,0,1)) if abs(t.z)<0.9 else Vector((1,0,0))
    u=t.cross(a).normalized(); return u,t.cross(u).normalized()
for pts,r0,shade in strands:
    K_=len(pts)-1; base=len(verts)
    for k,q in enumerate(pts):
        t=(pts[min(k+1,K_)]-pts[max(k-1,0)]).normalized(); u,w=frame(t); r=r0*(1-0.7*k/K_)
        for a in range(3):
            ang=2*math.pi*a/3; verts.append(q+(u*math.cos(ang)+w*math.sin(ang))*r); scol.append(shade)
    for k in range(K_):
        for a in range(3):
            i0_=base+k*3+a; i1_=base+k*3+(a+1)%3
            faces.append((i0_,i1_,i1_+3,i0_+3))
NS=len(strands)
hm=bpy.data.meshes.new('BabaRoga_Hair'); hm.from_pydata([tuple(v) for v in verts],[],faces); hm.update()
for p in hm.polygons: p.use_smooth=True
at=hm.attributes.new('HairShade','FLOAT','POINT'); at.data.foreach_set('value',scol)
hair=bpy.data.objects.new('BabaRoga_Hair',hm); sc.collection.objects.link(hair)
hmat=bpy.data.materials.new('BabaRoga_Hair')
try: hmat.use_nodes=True
except: pass
b=hmat.node_tree.nodes.get('Principled BSDF')
hnt=hmat.node_tree; ha=hnt.nodes.new('ShaderNodeAttribute'); ha.attribute_name='HairShade'
hr=hnt.nodes.new('ShaderNodeValToRGB'); hr.color_ramp.elements[0].color=P.get('hair_dark',(0.045,0.037,0.03,1)); hr.color_ramp.elements[1].color=P.get('hair_light',(0.21,0.19,0.165,1))
hnt.links.new(ha.outputs['Fac'],hr.inputs['Fac']); hnt.links.new(hr.outputs['Color'],b.inputs['Base Color']); b.inputs['Roughness'].default_value=0.62
for k_,v_ in (('Coat Weight',0.0),('Sheen Weight',0.0),('Specular IOR Level',0.25)):
    if k_ in b.inputs: b.inputs[k_].default_value=v_
hm.materials.append(hmat)
g=hair.vertex_groups.new(name='Head'); g.add(list(range(len(hm.vertices))),1.0,'REPLACE')
hair.parent=rig; m=hair.modifiers.new('Armature','ARMATURE'); m.object=rig
log('hair strands',NS,'verts',len(verts))
# ---- 8. body skin tone to match the new face
for o in ('WeatheredSkin',):
    ob=bpy.data.objects[o]
    for mt in ob.data.materials:
        if not mt or not mt.node_tree: continue
        bs=[n for n in mt.node_tree.nodes if n.type=='BSDF_PRINCIPLED']
        for bsdf in bs:
            inp=bsdf.inputs['Base Color']
            src=inp.links[0].from_node if inp.links else None
            mix=mt.node_tree.nodes.new('ShaderNodeMix'); mix.data_type='RGBA'; mix.blend_type='MULTIPLY'; mix.inputs['Factor'].default_value=1.0
            if src: mt.node_tree.links.new(inp.links[0].from_socket,mix.inputs[6])
            else: mix.inputs[6].default_value=inp.default_value
            mix.inputs[7].default_value=P.get('skin_tint',(1.25,0.95,0.72,1))
            mt.node_tree.links.new(mix.outputs[2],inp)
# keep the old display action and the glTF helper collection as they were
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT,'BabaRoga_RefMatch.blend'))
log('saved BabaRoga_RefMatch.blend')
