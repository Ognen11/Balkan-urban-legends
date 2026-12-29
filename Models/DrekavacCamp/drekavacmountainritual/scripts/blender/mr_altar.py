import sys; sys.path.insert(0,'/home/claude/work/blender')
from mr_common import *
import json
reset(); random.seed(31)
def glyph_cutters(face_origin, along, up, outward, length, z0, h, depth, n, seed):
    """Runic inscription band: strokes cut into a face. Returns cutter objects."""
    rnd=random.Random(seed); cuts=[]
    pitch=length/n
    for k in range(n):
        cx=-length/2+pitch*(k+0.5)
        kind=rnd.randint(0,7)
        strokes=[(0,0,0,1)]  # (x0,y0,x1,y1) in glyph units (w=0.6,h=1)
        if kind==0: strokes+= [(0,1,0.45,0.7),(0,0.7,0.45,0.4)]
        elif kind==1: strokes+= [(-0.3,0.65,0.3,0.35)]
        elif kind==2: strokes=[(-0.25,0,-0.25,1),(0.25,0,0.25,1),(-0.25,0.5,0.25,0.5)]
        elif kind==3: strokes+= [(0,0.5,0.4,1.0),(0,0.5,-0.4,1.0)]
        elif kind==4: strokes=[(-0.3,1,0.3,0),(0.3,1,-0.3,0)]
        elif kind==5: strokes+= [(0,1,0.4,0.75),(0.4,0.75,0,0.5)]
        elif kind==6: strokes=[(0,0,0,1),(-0.35,0.8,0.35,0.8),(-0.35,0.2,0.35,0.2)]
        else: strokes=[(-0.3,0,0,1),(0,1,0.3,0),(-0.15,0.45,0.15,0.45)]
        gw=pitch*0.5
        for (x0,y0,x1,y1) in strokes:
            a=Vector((cx+x0*gw,0,z0+y0*h)); b=Vector((cx+x1*gw,0,z0+y1*h))
            mid=(a+b)/2; L=(b-a).length
            ob=cube('gc',(0.032,depth*2,L+0.02))
            ang=math.atan2(b.x-a.x,b.z-a.z)
            ob.rotation_euler=(0,ang,0)
            ob.location=Vector((0,0,0))
            # map local (x along face, z up) to world via along/up/outward
            M=Matrix((along,outward,up)).transposed()
            ob.matrix_world=Matrix.Translation(face_origin+ M@Vector((mid.x,0,mid.z))) @ (M.to_4x4()) @ Matrix.Rotation(ang,4,'Y')
            cuts.append(ob)
    return cuts
parts=[]
# plinth (two slabs, slightly offset, irregular)
pl=cube('plinth',(3.0,2.0,0.26),(0,0,0.13),bevel=0.03,seg=2); parts.append(pl)
pl2=cube('plinth2',(2.72,1.76,0.14),(0.02,0.01,0.33),bevel=0.02,seg=2); parts.append(pl2)
# body
body=cube('body',(2.42,1.46,0.72),(0,0,0.76),bevel=0.035,seg=3); parts.append(body)
# slab
slab=cube('slab',(2.74,1.74,0.24),(0,0,1.24),bevel=0.04,seg=3); parts.append(slab)
# headstone (cross holder) at the back
hs=cube('head',(0.62,0.3,0.62),(0,0.6,1.62),bevel=0.03,seg=3); parts.append(hs)
cap=cyl('headcap',0.31,0.3,(0,0,0),verts=28); cap.rotation_euler=(math.radians(90),0,0); apply_all(cap)
bpy.context.view_layer.objects.active=cap; cap.select_set(True); bpy.ops.object.transform_apply(rotation=True)
for v in cap.data.vertices: v.co+=Vector((0,0.6,1.93))
parts.append(cap)
for p in parts: apply_all(p)
alt=join(parts,'Altar')
# --- carvings ---
# basin (ellipsoid)
bs=bpy.data.meshes.new('b'); bm=bmesh.new(); bmesh.ops.create_uvsphere(bm,u_segments=32,v_segments=16,radius=1.0)
for v in bm.verts: v.co=Vector((v.co.x*0.34,v.co.y*0.26,v.co.z*0.17))+Vector((0,-0.1,1.36+0.04))
basin=obj_from_bm(bm,'basin'); boolean(alt,basin)
# channels: front, left, right from basin to the edges, plus spout notches
def channel(p0,p1,w=0.06,d=0.045):
    a=Vector(p0);b=Vector(p1);L=(b-a).length;mid=(a+b)/2
    c=cube('ch',(w,L,d*2),mid); c.rotation_euler=(0,0,math.atan2(-(b-a).x,(b-a).y)); return c
for p0,p1 in [((0,-0.33,1.36),(0,-0.9,1.36)),((-0.3,-0.12,1.36),(-1.4,-0.2,1.36)),((0.3,-0.12,1.36),(1.4,-0.2,1.36)),
              ((-0.2,-0.28,1.36),(-0.85,-0.9,1.36)),((0.2,-0.28,1.36),(0.85,-0.9,1.36))]:
    boolean(alt,channel(p0,p1))
# ring groove around basin
rg=bpy.data.meshes.new('r'); bm=bmesh.new(); bmesh.ops.create_cone(bm,cap_ends=True,segments=40,radius1=0.5,radius2=0.5,depth=0.06)
for v in bm.verts: v.co=Vector((v.co.x,v.co.y*0.8,v.co.z))+Vector((0,-0.1,1.375))
ring_o=obj_from_bm(bm,'ringo')
bm=bmesh.new(); bmesh.ops.create_cone(bm,cap_ends=True,segments=40,radius1=0.44,radius2=0.44,depth=0.1)
for v in bm.verts: v.co=Vector((v.co.x,v.co.y*0.8,v.co.z))+Vector((0,-0.1,1.375))
ring_i=obj_from_bm(bm,'ringi'); boolean(ring_o,ring_i)
boolean(alt,ring_o)
# cross socket: vertical slot in headstone top + front recess shaped like a cross
sock=cube('sock',(0.075,0.05,0.5),(0,0.6,2.0)); boolean(alt,sock)
cv=cube('crossv',(0.07,0.06,0.42),(0,0.44,1.62)); boolean(alt,cv)
chh=cube('crossh',(0.3,0.06,0.07),(0,0.44,1.7)); boolean(alt,chh)
# symbol reliefs on the front of the body: eye, hand, heart (simplified)
def eye_cut(cx,cz):
    obs=[]
    e=cyl('e1',0.16,0.06,(cx,-0.74,cz),verts=32); e.rotation_euler=(math.radians(90),0,0); e.scale=(1,0.5,1); apply_all(e); obs.append(e)
    return obs
def ring_cut(cx,cz,r,w,depth=0.05):
    o=cyl_axis('ro',r,depth,(cx,-0.735,cz),'Y',40,scale=(1,0.6,1))
    i=cyl_axis('ri',r-w,depth*3,(cx,-0.735,cz),'Y',40,scale=(1,0.6,1))
    boolean(o,i); return o
# eye: almond ring + iris
for o in [ring_cut(-0.75,0.62,0.17,0.035)]: boolean(alt,o)
iris=cyl_axis('iris',0.055,0.08,(-0.75,-0.735,0.62),'Y',24); boolean(alt,iris)
# hand: palm + fingers
palm=cube('palm',(0.14,0.08,0.13),(0,-0.735,0.56)); boolean(alt,palm)
for k,dx in enumerate([-0.05,-0.017,0.017,0.05]):
    f=cube('f',(0.026,0.08,0.13+0.03*(1-abs(k-1.5)/1.5)),(dx,-0.735,0.70)); boolean(alt,f)
th=cube('th',(0.026,0.08,0.09),(0.095,-0.735,0.58)); th.rotation_euler=(0,math.radians(-40),0); boolean(alt,th)
# heart
for dx in (-0.045,0.045):
    c=cyl_axis('hc',0.06,0.08,(0.75+dx,-0.735,0.66),'Y',24); boolean(alt,c)
tri=bpy.data.meshes.new('t'); bm=bmesh.new()
vs=[bm.verts.new(Vector(p)) for p in [(0.75-0.105,-0.78,0.65),(0.75+0.105,-0.78,0.65),(0.75,-0.78,0.5),(0.75-0.105,-0.69,0.65),(0.75+0.105,-0.69,0.65),(0.75,-0.69,0.5)]]
bmesh.ops.convex_hull(bm,input=vs); boolean(alt,obj_from_bm(bm,'tri'))
# runic bands on sides and back
cuts=[]
cuts+=glyph_cutters(Vector((0,-0.73,0)),Vector((1,0,0)),Vector((0,0,1)),Vector((0,-1,0)),2.1,0.88,0.15,0.04,14,1)
cuts+=glyph_cutters(Vector((0,0.73,0)),Vector((-1,0,0)),Vector((0,0,1)),Vector((0,1,0)),2.0,0.6,0.16,0.04,12,2)
cuts+=glyph_cutters(Vector((1.21,0,0)),Vector((0,1,0)),Vector((0,0,1)),Vector((1,0,0)),1.1,0.6,0.16,0.04,7,3)
cuts+=glyph_cutters(Vector((-1.21,0,0)),Vector((0,-1,0)),Vector((0,0,1)),Vector((-1,0,0)),1.1,0.6,0.16,0.04,7,4)
for c in cuts:
    bpy.context.view_layer.objects.active=c; c.select_set(True); bpy.ops.object.transform_apply(location=True,rotation=True,scale=True); c.select_set(False)
    boolean(alt,c)
for sy in (-1,1):
    for px in (-0.62,0.62):
        if sy<0 and px<0: pass
        pan=cube('pan',(0.98,0.04,0.42),(px if sy>0 else px*1.2,sy*0.73,0.6)); boolean(alt,pan)
cr2=cube('crack2',(0.02,0.9,0.6),(-0.8,0.45,1.25)); cr2.rotation_euler=(0,math.radians(-6),math.radians(-35)); boolean(alt,cr2)
# a long crack across the slab and chipped corners
cr=cube('crack',(0.025,2.2,0.5),(0.35,0,1.3)); cr.rotation_euler=(0,math.radians(8),math.radians(23)); boolean(alt,cr)
for (x,y,z,r) in [(1.37,-0.87,1.36,0.16),(-1.37,0.87,1.30,0.13),(1.5,0.98,0.2,0.18),(-1.21,-0.73,0.45,0.1)]:
    bm=bmesh.new(); bmesh.ops.create_icosphere(bm,subdivisions=2,radius=r)
    for v in bm.verts: v.co=v.co*(1+0.35*noise.noise(v.co*7))+Vector((x,y,z))
    boolean(alt,obj_from_bm(bm,'chip'))
# --- weathering: voxel remesh + noise ---
remesh(alt,0.011)
displace(alt,0.010,0.35,seed=0,ntype='CLOUDS')
displace(alt,0.0035,0.03,seed=0,ntype='CLOUDS')
decimate(alt,0.06)
smooth(alt,40)
print('altar tris',sum(len(p.vertices)-2 for p in alt.data.polygons))
def stain(p,n):
    # dark old blood around basin, in channels and dripping down the front
    d=0.0
    r=math.hypot(p.x/0.45,(p.y+0.1)/0.35)
    if p.z>1.25: d=max(d,1.0-min(1,max(0,r-0.6)/0.6))
    if abs(p.x)<0.08 and p.y<-0.3 and p.z>0.3: d=max(d,0.85)
    return d*(0.7+0.3*noise.noise(p*9))
def chalk(p,n):
    return 0.0
vertex_masks(alt,ground_z=0.0,moss=0.5,damp_fn=stain,seed=3)
set_mat(alt,'MR_AltarStone')
# anchors (Godot coords: x, y=z_blender, z=-y_blender)
G=lambda v:[round(v[0],3),round(v[2],3),round(-v[1],3)]
anchors={'BloodBasin':G((0,-0.1,1.33)),'CrossSocket':G((0,0.6,2.03)),'InteractionAnchor':G((0,-1.15,1.0)),
 'BloodChannelFront':G((0,-0.9,1.33)),'BloodChannelLeft':G((-1.4,-0.2,1.33)),'BloodChannelRight':G((1.4,-0.2,1.33)),
 'BloodEffect':G((0,-0.1,1.45)),'CrossEffect':G((0,0.6,2.4)),'AltarAudio':G((0,0,1.2))}
json.dump(anchors,open(OUT+'/mr_altar_anchors.json','w'),indent=1)
export([alt],OUT+'/mr_altar.glb')
preview('/home/claude/work/blender/altar_prev.png',(3.2,-3.6,2.8),(0,0,0.9),lens=40)
