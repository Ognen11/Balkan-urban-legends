import sys; sys.path.insert(0,'/home/claude/work/blender')
from mr_common import *
import json
reset(); random.seed(77); rnd=random.Random(77)
TOPZ=0.62
disc=cyl_axis('disc',4.68,0.32,(0,0,TOPZ-0.16),'Z',96)
def ring(r_out,r_in,depth,name):
    o=cyl_axis(name+'o',r_out,depth*2,(0,0,TOPZ),'Z',96); i=cyl_axis(name+'i',r_in,depth*4,(0,0,TOPZ),'Z',96); boolean(o,i); return o
cuts=[ring(4.45,4.28,0.05,'r1'),ring(2.78,2.62,0.05,'r2'),ring(1.0,0.86,0.04,'r3')]
# segmented joints of the disc (radial cracks/joints) so it reads as fitted stones
for k in range(16):
    a=2*math.pi*k/16+rnd.uniform(-0.04,0.04)
    c=cube('j',(0.02,1.6,0.1),(0,0,0)); 
    for v in c.data.vertices: v.co=Matrix.Rotation(-a,3,'Z')@(v.co+Vector((0,3.65,TOPZ)))
    cuts.append(c)
# runes in the band between r=2.8 and r=4.25
def stroke(p0,p1,w=0.05,d=0.035):
    a=Vector(p0);b=Vector(p1);mid=(a+b)/2;L=(b-a).length
    c=cube('s',(w,L+0.02,d*2),(0,0,0))
    ang=math.atan2(b.x-a.x,b.y-a.y)
    for v in c.data.vertices: v.co=Matrix.Rotation(-ang,3,'Z')@v.co+Vector((mid.x,mid.y,TOPZ))
    return c
n=28
for k in range(n):
    a=2*math.pi*(k+0.5)/n; ca,sa=math.cos(a),math.sin(a)
    def P(rr,t): # rr radius, t tangential offset
        return (sa*rr+ca*t, ca*rr-sa*t)
    kind=rnd.randint(0,6); r0,r1=3.05,3.95
    cuts.append(stroke(P(r0,0),P(r1,0)))
    if kind==0: cuts.append(stroke(P(r1,0),P(r1-0.35,0.22)))
    elif kind==1: cuts+= [stroke(P(r0+0.3,-0.2),P(r0+0.55,0.2))]
    elif kind==2: cuts+= [stroke(P(r1,0),P(r1-0.3,-0.22)),stroke(P(r1-0.3,0),P(r1-0.6,-0.22))]
    elif kind==3: cuts+= [stroke(P(r0+0.45,-0.22),P(r0+0.45,0.22))]
    elif kind==4: cuts+= [stroke(P(r0,0.0),P(r0+0.4,0.24)),stroke(P(r0,0.0),P(r0+0.4,-0.24))]
    elif kind==5: cuts+= [stroke(P(r1-0.1,-0.2),P(r1-0.1,0.2)),stroke(P(r0+0.15,-0.2),P(r0+0.15,0.2))]
    else: cuts+= [stroke(P((r0+r1)/2,-0.22),P(r1,0.0))]
# six spokes inner ring -> centre ring, three of them aimed at the pillars (wider)
for k in range(6):
    a=2*math.pi*k/6+math.pi/6
    cuts.append(stroke((math.sin(a)*1.0,math.cos(a)*1.0),(math.sin(a)*2.62,math.cos(a)*2.62),w=0.07 if k%2==0 else 0.045,d=0.04))
# centre binding stone socket (iron ring sits here later) and three notches
cuts.append(cyl_axis('sock',0.16,0.2,(0,0,TOPZ),'Z',32))
for c in cuts:
    bpy.context.view_layer.objects.active=c; c.select_set(True); bpy.ops.object.transform_apply(location=True,rotation=True,scale=True); c.select_set(False)
    boolean(disc,c)
# chips on the rim and a broken wedge
for k in range(10):
    a=rnd.uniform(0,2*math.pi); bm=bmesh.new(); bmesh.ops.create_icosphere(bm,subdivisions=2,radius=rnd.uniform(0.12,0.28))
    for v in bm.verts: v.co=v.co*(1+0.4*noise.noise(v.co*7+Vector((k,0,0))))+Vector((math.sin(a)*4.68,math.cos(a)*4.68,TOPZ))
    boolean(disc,obj_from_bm(bm,'chip'))
remesh(disc,0.014); displace(disc,0.008,0.4,ntype='CLOUDS'); displace(disc,0.003,0.03,ntype='CLOUDS'); decimate(disc,0.028); smooth(disc,40)
print('circle tris',sum(len(p.vertices)-2 for p in disc.data.polygons))
def stain(p,n):
    r=math.hypot(p.x,p.y)
    return 0.6 if (abs(r-4.36)<0.12 or abs(r-2.7)<0.1) else 0.15
vertex_masks(disc,ground_z=TOPZ-0.3,moss=0.55,damp_fn=stain,seed=8)
set_mat(disc,'MR_CircleStone'); disc.name='BindingCircleStone'
export([disc],OUT+'/mr_binding_circle.glb')
preview('/home/claude/work/blender/circle.png',(0,-7.5,6.0),(0,0,0.4),lens=35)
