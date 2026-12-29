import sys; sys.path.insert(0,'/home/claude/work/blender')
from mr_common import *
import json
def hull(name,pts):
    bm=bmesh.new(); vs=[bm.verts.new(Vector(p)) for p in pts]; bmesh.ops.convex_hull(bm,input=vs); return obj_from_bm(bm,name)
def eye_symbol(z,fy,s=1.0):
    out=[]
    # almond outline: two arcs -> approximate by ring of a squashed cylinder minus inner
    o=cyl_axis('eo',0.30*s,0.12,(0,fy,z),'Y',48,scale=(1,0.52,1)); i=cyl_axis('ei',0.25*s,0.3,(0,fy,z),'Y',48,scale=(1,0.42,1))
    boolean(o,i); out.append(o)
    out.append(cyl_axis('iris_r',0.11*s,0.12,(0,fy,z),'Y',32))
    return out
def hand_symbol(z,fy,s=1.0):
    out=[cube('palm',(0.24*s,0.12,0.24*s),(0,fy,z))]
    for k,dx in enumerate([-0.09,-0.03,0.03,0.09]):
        out.append(cube('fing',(0.045*s,0.12,(0.22+0.05*(1-abs(k-1.5)/1.5))*s),(dx*s,fy,z+0.22*s)))
    t=cube('thumb',(0.045*s,0.12,0.16*s),(0.165*s,fy,z+0.03*s)); t.rotation_euler=(0,math.radians(-42),0); out.append(t)
    return out
def heart_symbol(z,fy,s=1.0):
    out=[cyl_axis('hl',0.105*s,0.12,(-0.075*s,fy,z+0.05*s),'Y',32),cyl_axis('hr',0.105*s,0.12,(0.075*s,fy,z+0.05*s),'Y',32)]
    out.append(hull('ht',[(-0.175*s,fy-0.06,z+0.03*s),(0.175*s,fy-0.06,z+0.03*s),(0,fy-0.06,z-0.24*s),(-0.175*s,fy+0.06,z+0.03*s),(0.175*s,fy+0.06,z+0.03*s),(0,fy+0.06,z-0.24*s)]))
    # outer circle groove
    o=cyl_axis('hco',0.4*s,0.08,(0,fy,z-0.03*s),'Y',48); i=cyl_axis('hci',0.36*s,0.2,(0,fy,z-0.03*s),'Y',48); boolean(o,i); out.append(o)
    return out
def chips(ob,n,seed,rmin=0.06,rmax=0.16):
    rnd=random.Random(seed); bb=[ob.matrix_world@Vector(c) for c in ob.bound_box]
    lo=Vector((min(v.x for v in bb),min(v.y for v in bb),min(v.z for v in bb))); hi=Vector((max(v.x for v in bb),max(v.y for v in bb),max(v.z for v in bb)))
    me=ob.data; cs=[]
    verts=[ob.matrix_world@v.co for v in me.vertices]
    for k in range(n):
        p=verts[rnd.randrange(len(verts))]
        if p.z<0.5 or (p.y<-0.25 and 0.9<p.z<3.5): continue
        r=rnd.uniform(rmin,rmax); bm=bmesh.new(); bmesh.ops.create_icosphere(bm,subdivisions=2,radius=r)
        for v in bm.verts: v.co=v.co*(1+0.4*noise.noise(v.co*9+Vector((k,0,0))))+p
        cs.append(obj_from_bm(bm,'chip'))
    cut_all(ob,cs)
def finish(ob,name,mat,noise_amp=0.009,dec=0.08):
    chips(ob,14,hash(name)%1000)
    remesh(ob,0.012); displace(ob,noise_amp,0.4,ntype='CLOUDS'); displace(ob,0.003,0.03,ntype='CLOUDS'); decimate(ob,dec); smooth(ob,40)
    def chalk(p,n): return 0.0
    vertex_masks(ob,ground_z=0.0,moss=0.7,seed=hash(name)%97)
    set_mat(ob,mat); ob.name=name
    print(name,'tris',sum(len(p.vertices)-2 for p in ob.data.polygons))
def cut_all(ob,cutters):
    for c in cutters:
        bpy.context.view_layer.objects.active=c; c.select_set(True); bpy.ops.object.transform_apply(location=True,rotation=True,scale=True); c.select_set(False)
        boolean(ob,c)
anchors={}
G=lambda v:[round(v[0],3),round(v[2],3),round(-v[1],3)]
# ---------------- EYE pillar: round drums, misaligned, broken capital ----------------
reset(); random.seed(5)
parts=[cube('base',(1.7,1.7,0.42),(0,0,0.21),bevel=0.04,seg=2), cube('base2',(1.36,1.36,0.3),(0,0,0.57),bevel=0.03,seg=2)]
z=0.72
for k,(h,dx,dy) in enumerate([(1.15,0,0),(1.2,0.03,-0.02),(1.1,-0.02,0.02),(0.9,0.02,0.01)]):
    parts.append(cyl_axis('drum%d'%k,0.47-0.015*k,h-0.02,(dx,dy,z+h/2),'Z',40)); z+=h
parts.append(cube('neck',(1.05,1.05,0.18),(0,0,z+0.09),bevel=0.03,seg=2)); z+=0.18
parts.append(cube('abacus',(1.25,1.25,0.26),(0.02,0,z+0.13),bevel=0.03,seg=2)); topz=z+0.26
for p in parts: apply_all(p)
eye=join(parts,'EyePillar')
fy=-0.47
cut_all(eye,[cube('panel',(0.9,0.3,0.7),(0,fy-0.02,2.75))])     # flattened panel on the drum
cut_all(eye,eye_symbol(2.75,fy+0.09,1.25))
cut_all(eye,[cube('niche',(0.26,0.25,0.2),(0,fy+0.02,1.25),bevel=0.02)])
# broken top chunk
bm=bmesh.new(); bmesh.ops.create_icosphere(bm,subdivisions=3,radius=0.55)
for v in bm.verts: v.co=v.co*(1+0.3*noise.noise(v.co*4))+Vector((0.55,0.45,topz+0.1))
cut_all(eye,[obj_from_bm(bm,'brk')])
finish(eye,'EyePillar','MR_PillarStone')
anchors['EyePillar']={'Symbol':G((0,fy,2.75)),'InteractionAnchor':G((0,fy-0.55,1.25)),'EffectsAnchor':G((0,fy-0.2,2.75)),'height':topz}
export([eye],OUT+'/mr_pillar_eye.glb')
preview('/home/claude/work/blender/pillar_eye.png',(2.6,-4.2,2.6),(0,0,2.4),lens=35)
# ---------------- HAND pillar: square tapering obelisk, pyramidion ----------------
reset(); random.seed(6)
parts=[cube('base',(1.8,1.8,0.45),(0,0,0.225),bevel=0.04,seg=2),cube('base2',(1.3,1.3,0.32),(0,0,0.61),bevel=0.03,seg=2)]
shaft=hull('shaft',[(sx*0.5,sy*0.5,0.77) for sx in (-1,1) for sy in (-1,1)]+[(sx*0.38,sy*0.38,4.75) for sx in (-1,1) for sy in (-1,1)])
parts.append(shaft)
parts.append(hull('pyr',[(sx*0.44,sy*0.44,4.72) for sx in (-1,1) for sy in (-1,1)]+[(0,0,5.45)]))
for p in parts: apply_all(p)
hand=join(parts,'HandPillar')
fy=-0.47
cut_all(hand,[hull('pan',[(-0.34,fy-0.2,2.05),(0.34,fy-0.2,2.05),(-0.32,fy-0.2,3.25),(0.32,fy-0.2,3.25),(-0.34,fy+0.035,2.05),(0.34,fy+0.035,2.05),(-0.32,fy+0.05,3.25),(0.32,fy+0.05,3.25)])])
cut_all(hand,hand_symbol(2.55,fy+0.08,1.45))
cut_all(hand,[cube('niche',(0.26,0.25,0.2),(0,fy-0.02,1.2),bevel=0.02)])
# chamfer corners by cutting with rotated boxes
for sx in (-1,1):
    for sy in (-1,1):
        c=cube('cham',(0.12,0.12,4.2),(sx*0.47,sy*0.47,2.8)); c.rotation_euler=(0,0,math.radians(45)); cut_all(hand,[c])
bm=bmesh.new(); bmesh.ops.create_icosphere(bm,subdivisions=3,radius=0.3)
for v in bm.verts: v.co=v.co*(1+0.35*noise.noise(v.co*5))+Vector((-0.3,0.35,5.2))
cut_all(hand,[obj_from_bm(bm,'brk')])
finish(hand,'HandPillar','MR_PillarStone')
anchors['HandPillar']={'Symbol':G((0,fy,2.7)),'InteractionAnchor':G((0,fy-0.55,1.2)),'EffectsAnchor':G((0,fy-0.2,2.7)),'height':5.45}
export([hand],OUT+'/mr_pillar_hand.glb')
preview('/home/claude/work/blender/pillar_hand.png',(2.6,-4.2,2.6),(0,0,2.4),lens=35)
# ---------------- HEART pillar: octagonal shaft, horned crown ----------------
reset(); random.seed(7)
parts=[cyl_axis('base',1.0,0.45,(0,0,0.225),'Z',8),cyl_axis('base2',0.78,0.3,(0,0,0.6),'Z',8)]
parts.append(cyl_axis('shaft',0.52,3.9,(0,0,0.75+1.95),'Z',8,r2=0.46))
parts.append(cyl_axis('collar',0.6,0.22,(0,0,4.75),'Z',8))
parts.append(cyl_axis('crown',0.58,0.35,(0,0,5.03),'Z',8,r2=0.66))
for k in range(4):
    a=math.radians(45+90*k)
    parts.append(hull('horn%d'%k,[(math.cos(a)*0.4+dx,math.sin(a)*0.4+dy,5.1) for dx in (-0.08,0.08) for dy in (-0.08,0.08)]+[(math.cos(a)*0.72,math.sin(a)*0.72,5.75)]))
for p in parts:
    for v in p.data.vertices: v.co=Matrix.Rotation(math.radians(22.5),3,'Z')@v.co
    apply_all(p)
heart=join(parts,'HeartPillar')
fy=-0.47
cut_all(heart,[cube('pan',(0.62,0.3,1.0),(0,fy-0.12,2.6))])
cut_all(heart,heart_symbol(2.6,fy+0.06,1.15))
cut_all(heart,[cube('niche',(0.26,0.25,0.2),(0,fy+0.02,1.2),bevel=0.02)])
# chunk missing from shaft side + crack
bm=bmesh.new(); bmesh.ops.create_icosphere(bm,subdivisions=3,radius=0.35)
for v in bm.verts: v.co=v.co*(1+0.3*noise.noise(v.co*5))+Vector((0.5,0.2,3.7))
cut_all(heart,[obj_from_bm(bm,'brk'),])
c=cube('crack',(0.025,1.4,1.6),(0.1,0,1.9)); c.rotation_euler=(math.radians(10),0,math.radians(70)); cut_all(heart,[c])
finish(heart,'HeartPillar','MR_PillarStone')
anchors['HeartPillar']={'Symbol':G((0,fy,2.6)),'InteractionAnchor':G((0,fy-0.6,1.2)),'EffectsAnchor':G((0,fy-0.2,2.6)),'height':5.75}
export([heart],OUT+'/mr_pillar_heart.glb')
preview('/home/claude/work/blender/pillar_heart.png',(2.6,-4.2,2.6),(0,0,2.4),lens=35)
json.dump(anchors,open(OUT+'/mr_pillar_anchors.json','w'),indent=1)
