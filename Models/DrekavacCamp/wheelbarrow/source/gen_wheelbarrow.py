"""Old village wheelbarrow (own work, CC0). Coordinates below are Godot space: x right, y up, -z forward.
Origin = wheel axle. Handles are at z=+1.95. Usage: python gen_wheelbarrow.py <out.glb> [preview.png texdir]"""
import bpy, bmesh, sys, math, random
from mathutils import Vector as V, Matrix, noise
random.seed(7)
bpy.ops.wm.read_factory_settings(use_empty=True)
R=0.29
def G(p): return V((p[0],-p[2],p[1]))
CELLS=[(.068,.162),(.177,.274),(.289,.386),(.401,.498),(.513,.61),(.625,.72),(.734,.836),(.851,.944)]
mats={}
for n in ('Wood','Iron','Sack'): mats[n]=bpy.data.materials.new(n)
class Part:
    def __init__(s): s.bm=bmesh.new(); s.uv=s.bm.loops.layers.uv.new('UVMap'); s.idx={'Wood':0,'Iron':1,'Sack':2}
    def loft(s,rings,mat,uvs,closed=False,caps=True,smooth=False):
        """rings: list of point rings (same count). uvs(i_ring,k)->(u,v) with k up to n (wraps)"""
        bm=s.bm; vs=[[bm.verts.new(G(p)) for p in r] for r in rings]; n=len(rings[0]); m=len(rings)
        for i in range(m if closed else m-1):
            j=(i+1)%m
            for k in range(n):
                l=(k+1)%n
                f=bm.faces.new((vs[i][k],vs[i][l],vs[j][l],vs[j][k])); f.material_index=s.idx[mat]; f.smooth=smooth
                for lp,(a,b) in zip(f.loops,((i,k),(i,k+1),(i+1,k+1),(i+1,k))): lp[s.uv].uv=uvs(a,b)
        if caps and not closed:
            for i,rev in ((0,True),(m-1,False)):
                f=bm.faces.new(vs[i][::-1] if rev else vs[i]); f.material_index=s.idx[mat]
                c=sum((x.co for x in vs[i]),V())/n; e1=(vs[i][0].co-c); e1.normalize(); nr=f.normal if f.normal.length else V((0,0,1)); f.normal_update(); e2=f.normal.cross(e1)
                u0,v0=uvs(i,0)
                for lp in f.loops:
                    d=lp.vert.co-c; lp[s.uv].uv=(u0+.03+d.dot(e1)*.5,v0+d.dot(e2)*.5)
    def board(s,a,b,w,t,up,taper=1.0,warp=.004,seg=6,mat='Wood',bev=.006,wear=.0035,cell=None):
        """plank from a to b, width w across, thickness t along `up`"""
        a,b=V(a),V(b); d=(b-a); L=d.length; d.normalize(); up=V(up); up=(up-d*up.dot(d)).normalized(); sd=d.cross(up)
        c0,c1=cell or random.choice(CELLS); v0=random.random(); sc=.9; ph=random.random()*50; bow=random.uniform(-1,1)*warp
        rings=[]
        for i in range(seg+1):
            q=i/seg; ww=w*(1+(taper-1)*q)/2; tt=t/2; c=a+d*(L*q)+up*(bow*4*q*(1-q)*2)
            def nz(k): return noise.noise(V((q*L*7+ph,k*3.1,ph)))*wear
            pts=[(-ww+bev,-tt),(ww-bev,-tt),(ww,-tt+bev),(ww,tt-bev),(ww-bev,tt),(-ww+bev,tt),(-ww,tt-bev),(-ww,-tt+bev)]
            rings.append([c+sd*(x+nz(k)*(1 if x>0 else -1))+up*(y+nz(k+9)) for k,(x,y) in enumerate(pts)])
        wd=c1-c0
        fr=[0,.94,1,.8,.7,.0,.06,.2,.0]  # around the section, staying inside one board of the texture
        fr=[.03,.97,.99,.85,.97,.03,.01,.15,.03]
        if mat=='Iron': 
            s.loft(rings,mat,lambda i,k:(v0+L*i/seg*1.3,.115+.075*fr[k%9]))
        else: s.loft(rings,mat,lambda i,k:(c0+wd*fr[k%9],v0+L*i/seg*sc))
    def pole(s,pts,rad,n=10,mat='Wood',sq=0.0):
        pts=[V(p) for p in pts]; c0,c1=random.choice(CELLS); v0=random.random(); acc=0; rings=[]; vv=[]
        for i,p in enumerate(pts):
            if i: acc+=(p-pts[i-1]).length
            vv.append(acc); d=(pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]).normalized(); r=rad[i] if isinstance(rad,(list,tuple)) else rad
            u=V((0,1,0)); u=(u-d*u.dot(d)).normalized() if abs(d.y)<.95 else V((1,0,0)); sd=d.cross(u); ring=[]
            q=sq[i] if isinstance(sq,(list,tuple)) else sq
            for k in range(n):
                a=2*math.pi*(k+.5)/n; ca,sa=math.cos(a),math.sin(a); m=max(abs(ca),abs(sa)); rr=r*((1-q)+q/m)*(1+.035*noise.noise(V((acc*6,k*1.7,v0*40))))
                ring.append(p+sd*(ca*rr)+u*(sa*rr))
            rings.append(ring)
        tri=lambda k:1-abs(2*(k/n)-1)
        if mat=='Iron': s.loft(rings,mat,lambda i,k:(v0+vv[i]*1.3,.115+.07*tri(k)),smooth=True)
        else: s.loft(rings,mat,lambda i,k:(c0+(c1-c0)*tri(k),v0+vv[i]*.9),smooth=True)
    def nail(s,p,nrm,r=.0075):
        p=V(p); nrm=V(nrm).normalized(); s.pole([p-nrm*.002,p+nrm*.003,p+nrm*.0055],[r,r*.9,r*.35],n=6,mat='Iron')
    def ring(s,cx,ro,ri,hw,mat,n=40,joints=0,smooth=True):
        """ring around the x axis"""
        rings=[]; v0=random.random()
        for i in range(n):
            a=2*math.pi*i/n; g=0
            c,sn=math.cos(a),math.sin(a); ws=noise.noise(V((c*3,sn*3,v0*9)))*.0025
            P=lambda x,r:V((cx+x,sn*r,c*r)); b=.004
            rings.append([P(-hw,ri+b),P(-hw,ro-b+ws),P(-hw+b,ro+ws),P(hw-b,ro+ws),P(hw,ro-b+ws),P(hw,ri+b),P(hw-b,ri),P(-hw+b,ri)])
        fr=[.05,.6,.7,.95,.97,.4,.3,.08,.05]
        if mat=='Iron': s.loft(rings,mat,lambda i,k:(i/n*2.4,.115+.075*fr[k%9]),closed=True,smooth=False)
        else:
            c0,c1=CELLS[3]; s.loft(rings,mat,lambda i,k:(c0+(c1-c0)*fr[k%9],i/n*1.65),closed=True,smooth=False)
    def done(s,name):
        me=bpy.data.meshes.new(name); s.bm.normal_update(); bmesh.ops.recalc_face_normals(s.bm,faces=s.bm.faces); s.bm.to_mesh(me); s.bm.free()
        for n in ('Wood','Iron','Sack'): me.materials.append(mats[n])
        o=bpy.data.objects.new(name,me); bpy.context.scene.collection.objects.link(o); return o
# ------------------------------------------------------------------ wheel
w=Part()
w.ring(0,R-.008,R-.066,.026,'Wood',n=40)
w.ring(0,R,R-.009,.028,'Iron',n=40)
w.pole([(-.085,0,0),(-.075,0,0),(-.045,0,0),(-.03,0,0),(.03,0,0),(.045,0,0),(.075,0,0),(.085,0,0)],[.036,.042,.05,.058,.058,.05,.042,.036],n=14)
for x in (-.066,.066): w.ring(x,.051,.03,.011,'Iron',n=16)
w.pole([(-.27,0,0),(.27,0,0)],.0125,n=8,mat='Iron')
for k in range(10):
    a=2*math.pi*k/10; d=V((0,math.sin(a),math.cos(a))); w.board(d*.045,d*(R-.05),.034,.026,(1,0,0),taper=.72,seg=3,bev=.006)
for k in range(5):   # felloe joints: iron plates and rivets
    a=2*math.pi*(k+.5)/5; d=V((0,math.sin(a),math.cos(a))); t=V((0,math.cos(a),-math.sin(a)))
    for sx in (-1,1):
        w.board(d*(R-.037)-t*.045+V((sx*.0275,0,0)),d*(R-.037)+t*.045+V((sx*.0275,0,0)),.022,.004,(sx,0,0),seg=1,mat='Iron',bev=.001,wear=0,warp=0)
        for q in (-.03,.03): w.nail(d*(R-.037)+t*q+V((sx*.029,0,0)),(sx,0,0),.006)
wheel=w.done('Wheel')
# ------------------------------------------------------------------ body
b=Part()
HZ=1.95
def shaft(sx,z):   # centre line of a shaft (resting pose, y relative to the axle)
    q=(z+.12)/(HZ+.12); return V((sx*(.155+.165*q**.9),.0+.215*q+.05*q*q,z))
for sx in (-1,1):
    zs=[-.12,-.02,.1,.3,.6,.9,1.2,1.45,1.62,1.72,1.8,1.95,2.0]
    b.pole([shaft(sx,z) for z in zs],[.026,.031,.033,.034,.034,.034,.033,.031,.027,.0225,.021,.0225,.02],n=10,sq=[.6,.75,.8,.8,.8,.8,.75,.6,.3,0,0,0,0])
    # axle bracket: iron strap folded under the shaft
    p=shaft(sx,0); b.board(p+V((sx*.034,-.045,-.02)),p+V((sx*.034,.04,.02)),.05,.007,(sx,0,0),seg=1,mat='Iron',bev=.001,wear=.001,warp=0)
    b.board(p+V((-sx*.034,-.045,-.02)),p+V((-sx*.034,.04,.02)),.05,.007,(sx,0,0),seg=1,mat='Iron',bev=.001,wear=.001,warp=0)
    b.nail(p+V((sx*.038,.026,.012)),(sx,0,0),.008); b.nail(p+V((sx*.038,-.03,-.014)),(sx,0,0),.008)
    # leg with a slight outward splay, a brace and an iron shoe
    t=shaft(sx,1.16)+V((sx*.045,.05,0)); f=V((sx*.335,-R+.012,1.22))
    b.board(t,f,.058,.046,(sx,0,0),taper=.85,seg=4)
    b.board(shaft(sx,.80)+V((sx*.045,-.01,0)),t.lerp(f,.68)+V((sx*.004,0,-.02)),.036,.022,(sx,0,0),seg=3)
    b.board(f+(t-f)*.13+V((sx*.027,0,0)),f+V((sx*.027,.0,0)),.054,.004,(sx,0,0),seg=1,mat='Iron',bev=.001,wear=0,warp=0)
    for q in (.12,.30): b.nail(t.lerp(f,q)+V((sx*.026,0,0)),(sx,0,0),.0085)
    b.nail(shaft(sx,.82)+V((sx*.058,-.012,0)),(sx,0,0)); b.nail(t.lerp(f,.62)+V((sx*.03,0,-.02)),(sx,0,0))
# cross pieces
for z,wd in ((.34,.05),(1.3,.05)):
    l,r=shaft(-1,z),shaft(1,z); b.board(l+V((-.05,-.05,0)),r+V((.05,-.05,0)),wd,.03,(0,1,0),seg=3)
l=V((-.31,-R+.17,1.2)); b.board(l,V((.31,-R+.16,1.2)),.042,.024,(0,0,1),seg=3)
# floor planks run lengthwise on the shafts
def floor_y(z): return shaft(1,z).y+.052
n=5
for i in range(n):
    x0=(i-(n-1)/2)*.098; x1=(i-(n-1)/2)*.116; e=random.uniform(-.015,.015)
    b.board((x0,floor_y(.32),.32+e),(x1,floor_y(1.36),1.36-e),.094 if i%2 else .097,.02,(0,1,0),taper=1.17,warp=.005)
    for z in (.36,1.3): b.nail((x0+(x1-x0)*(z-.32)/1.04,floor_y(z)+.0105,z),(0,1,0))
# flared side boards, two per side, uneven at the ends
FL=.30
def side(sx,z,h): # inner face line at height h above the floor
    q=(z-.32)/1.04; return V((sx*(.245+.05*q+h*FL),floor_y(z)+h,z))
H=.36
for sx in (-1,1):
    nr=V((sx,-FL,0)).normalized()
    for j in range(3):
        h=(j+.5)*H/3+.004; za,zb=.33-.10*(h/H)+random.uniform(-.012,.012),1.40+.05*(h/H)+random.uniform(-.03,.03)
        b.board(side(sx,za,h),side(sx,zb,h),H/3-.005,.019,nr,warp=.004,seg=7,taper=1.02)
    for z in (.42,.88,1.31): # outside stakes, nailed
        p,q=side(sx,z,-.10)+nr*.026,side(sx,z,H+.035)+nr*.026; b.board(p,q,.05,.03,nr,taper=.8,seg=3)
        for j in range(3): b.nail(side(sx,z,(j+.5)*H/3)+nr*.0415,nr)
    b.board(side(sx,.27,H-.02)-nr*.012,side(sx,1.42,H-.02)-nr*.012,.034,.0035,nr,seg=5,mat='Iron',bev=.001,wear=.001,warp=0) # worn iron rim strap inside
# front board leans over the wheel, level with the sides so the pusher sees over it; back board low so you can climb in
def panel(z0,lean,h0,h1,rows,wide):
    d=V((0,math.cos(lean),-math.sin(lean))); nr=V((0,math.sin(lean),math.cos(lean))); y=floor_y(z0)
    for j in range(rows):
        h=h0+(j+.5)*(h1-h0)/rows; c=V((0,y,z0))+d*h; hw=.245+h*FL+wide; b.board(c+V((-hw,0,0)),c+V((hw,random.uniform(-.004,.004),0)),(h1-h0)/rows-.005,.02,nr,warp=.004,seg=5)
        for sx in (-1,1): b.nail(c+V((sx*(hw-.02),0,0))+nr*.0105,nr)
    return d,nr,y
d,nr,y=panel(.315,math.radians(20),0,.375,3,.0)
for x in (-.13,.13): b.board(V((x,y-.03,.315))-nr*.024,V((x*1.15,y,.315))+d*.40-nr*.024,.048,.026,nr,seg=3)
panel(1.40,math.radians(-14),0,.20,2,.02)
# rope lashing on one handle, and a folded sack to sit on
p0=shaft(1,1.5)
for k in range(5):
    z=1.47+k*.013; c=shaft(1,z); b.pole([c+V((math.cos(a)*.037,math.sin(a)*.037,.004*math.sin(a))) for a in [i*math.pi/6 for i in range(13)]],.0065,n=5,mat='Sack')
def sack():
    bm=b.bm; N,M=16,14; grid=[]
    for i in range(N+1):
        row=[]
        for k in range(M+1):
            u,v=i/N,k/M; x=(u-.5)*.43; z=.66+v*.52; edge=min(u,1-u,v,1-v); h=.055*min(1,(edge*7)**.6 if edge>0 else 0)+.014*noise.noise(V((u*5,v*5,3)))*min(1,edge*8)+.006*noise.noise(V((u*16,v*14,9)))
            row.append(bm.verts.new(G((x*(1+.05*math.sin(v*9)),floor_y(z)+.012+max(h,0),z))))
        grid.append(row)
    for i in range(N):
        for k in range(M):
            f=bm.faces.new((grid[i][k],grid[i][k+1],grid[i+1][k+1],grid[i+1][k])); f.smooth=True; f.material_index=2
            for lp,(a,c) in zip(f.loops,((i,k),(i,k+1),(i+1,k+1),(i+1,k))): lp[b.uv].uv=(a/N*.9,c/M*1.1)
sack()
body=b.done('Body')
# ------------------------------------------------------------------ ambient occlusion and grime into vertex colours
import mathutils
def paint(o,mult_low):
    me=o.data; bv=mathutils.bvhtree.BVHTree.FromPolygons([v.co for v in me.vertices],[p.vertices[:] for p in me.polygons]); me.update()
    col=me.color_attributes.new('Col','FLOAT_COLOR','POINT'); dirs=[]
    for i in range(48):
        z=1-(i+.5)/48*2; r=math.sqrt(1-z*z); a=i*2.399963; dirs.append(V((r*math.cos(a),r*math.sin(a),z)))
    for v in me.vertices:
        nrm=v.normal; h=0;c=0
        for q in dirs:
            if q.dot(nrm)>.12:
                c+=1; hit=bv.ray_cast(v.co+nrm*.004,q,.35)
                if hit[0] is not None: h+=1-hit[3]/.35
        ao=1-(h/max(c,1))*.85; g=1-mult_low*max(0,min(1,(.12-(v.co.z+R))/.12)); g*=1+.10*noise.noise(v.co*9)
        col.data[v.index].color=(ao*g,ao*g*(.985),ao*g*.96,1)
paint(wheel,0.0); paint(body,.35)
tris=sum(len(p.vertices)-2 for o in (wheel,body) for p in o.data.polygons); print('TRIS',tris)
import json
hs=shaft(1,1.86); print('GRIP',list(hs)); print('FLOOR',floor_y(.9), 'SIDE', list(side(1,.75,H)))
bpy.ops.export_scene.gltf(filepath=sys.argv[1],export_format='GLB',export_materials='EXPORT',export_vertex_color='ACTIVE',export_all_vertex_colors=True,export_yup=True)
if len(sys.argv)>2:
    T=sys.argv[3]
    def mat(n,diff,nor,arm,tint,sc=1):
        m=mats[n]; m.use_nodes=True; nt=m.node_tree; bs=nt.nodes['Principled BSDF']
        def img(p,nc):
            i=nt.nodes.new('ShaderNodeTexImage'); i.image=bpy.data.images.load(T+p); i.image.colorspace_settings.name='Non-Color' if nc else 'sRGB'; return i
        a=img(diff,False); mx=nt.nodes.new('ShaderNodeVectorMath'); mx.operation='MULTIPLY'; vc=nt.nodes.new('ShaderNodeVertexColor'); vc.layer_name='Col'; m2=nt.nodes.new('ShaderNodeVectorMath'); m2.operation='MULTIPLY'; m2.inputs[1].default_value=tint
        nt.links.new(a.outputs[0],mx.inputs[0]); nt.links.new(vc.outputs[0],mx.inputs[1]); nt.links.new(mx.outputs[0],m2.inputs[0]); nt.links.new(m2.outputs[0],bs.inputs['Base Color'])
        nn=nt.nodes.new('ShaderNodeNormalMap'); x=img(nor,True); nt.links.new(x.outputs[0],nn.inputs['Color']); nt.links.new(nn.outputs[0],bs.inputs['Normal'])
        if arm: s=nt.nodes.new('ShaderNodeSeparateColor'); y=img(arm,True); nt.links.new(y.outputs[0],s.inputs[0]); nt.links.new(s.outputs[1],bs.inputs['Roughness'])
        bs.inputs['Specular IOR Level'].default_value=.2
    mat('Wood','wood/weathered_planks_diff_1k.jpg','wood/weathered_planks_nor_gl_1k.jpg','wood/weathered_planks_arm_1k.jpg',(1.7,1.55,1.4))
    mat('Iron','props/rusty_metal_diff_1k.jpg','props/rusty_metal_nor_gl_1k.jpg','props/rusty_metal_arm_1k.jpg',(.38,.34,.32))
    S=T+'../Models/DrekavacCamp/villageoverhaul/textures/'
    mats['Sack'].use_nodes=True; mats['Sack'].node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.30,.23,.14,1)
    sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.samples=40; sc.cycles.use_denoising=True; sc.render.resolution_x=1100; sc.render.resolution_y=760
    wd=bpy.data.worlds.new('w'); sc.world=wd; wd.use_nodes=True; wd.node_tree.nodes['Background'].inputs[0].default_value=(.55,.62,.7,1); wd.node_tree.nodes['Background'].inputs[1].default_value=.7
    bpy.ops.mesh.primitive_plane_add(size=30,location=(0,0,-R)); pl=bpy.context.object; gm=bpy.data.materials.new('g'); gm.use_nodes=True; gm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.12,.11,.08,1); pl.data.materials.append(gm)
    su=bpy.data.lights.new('s','SUN'); su.energy=3; su.angle=.05; so=bpy.data.objects.new('s',su); so.rotation_euler=(.8,.25,.9); sc.collection.objects.link(so)
    cd=bpy.data.cameras.new('c'); cd.lens=42; co=bpy.data.objects.new('c',cd); sc.collection.objects.link(co); sc.camera=co
    for i,(p,t) in enumerate([((2.4,1.3,-1.0),(0,.12,.8)),((3.1,.55,.95),(0,.12,.95)),((.9,1.5,3.6),(0,.1,.7))]):
        co.location=G(p); q=(G(t)-G(p)).to_track_quat('-Z','Y'); co.rotation_euler=q.to_euler(); sc.render.filepath=sys.argv[2].replace('.png',f'{i}.png'); bpy.ops.render.render(write_still=True)
