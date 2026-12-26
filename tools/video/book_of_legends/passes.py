"""Renders one drawing's passes from the game's own models: tone, normal, depth, object id.
blender -b --python passes.py -- <plate> <out folder> <W> <H> frame [frame ...]"""
import bpy,sys,math,os,mathutils as M
A=sys.argv[sys.argv.index('--')+1:]; plate,out,W,H=A[0],A[1],int(A[2]),int(A[3]); frames=[int(f) for f in A[4:]]
R=os.path.abspath(os.path.dirname(os.path.abspath(__file__))+'/../../..')+'/Models/'
bpy.ops.wm.read_factory_settings(use_empty=True); S=bpy.context.scene; S.render.fps=24
V=M.Vector
def ss(a,b,x):
    t=min(1,max(0,(x-a)/(b-a)));return t*t*(3-2*t)
def load(p):
    old=set(S.objects);bpy.ops.import_scene.gltf(filepath=R+p);new=[o for o in S.objects if o not in old]
    for o in [o for o in new if o.name.startswith('Icosphere')]:new.remove(o);bpy.data.objects.remove(o)
    return new
def cam(loc,at,lens=50):
    c=bpy.data.objects.new('cam',bpy.data.cameras.new('cam'));S.collection.objects.link(c);S.camera=c
    c.location=loc;c.rotation_euler=(V(at)-V(loc)).to_track_quat('-Z','Y').to_euler();c.data.lens=lens;c.data.sensor_fit='VERTICAL';c.data.sensor_height=36;return c
def area(loc,at,e,size=1.5):
    l=bpy.data.objects.new('l',bpy.data.lights.new('l','AREA'));S.collection.objects.link(l);l.data.energy=e;l.data.size=size;l.location=loc;l.rotation_euler=(V(at)-V(loc)).to_track_quat('-Z','Y').to_euler();return l
def world(v):
    w=bpy.data.worlds.new('w');S.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(v,v,v,1)
def lighten(names,f):
    "A pen draws form, not dark cloth: lift the albedo so the shading can be read."
    for m in bpy.data.materials:
        if not m.use_nodes or not any(n in m.name for n in names):continue
        for n in m.node_tree.nodes:
            if n.type=='BSDF_PRINCIPLED':
                b=n.inputs['Base Color'];g=m.node_tree.nodes.new('ShaderNodeGamma');g.inputs[1].default_value=f
                if b.links:m.node_tree.links.new(b.links[0].from_socket,g.inputs[0])
                else:g.inputs[0].default_value=b.default_value
                m.node_tree.links.new(g.outputs[0],b);n.inputs['Roughness'].default_value=.75
                for l in list(n.inputs['Roughness'].links):m.node_tree.links.remove(l)
def rot(rig,bone,axis,deg):
    p=rig.pose.bones[bone];p.rotation_mode='QUATERNION';b=rig.data.bones[bone].matrix_local.to_quaternion()
    p.rotation_quaternion=b.inverted()@M.Quaternion(axis,math.radians(deg))@b
def ground(z=0):
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=160,y_subdivisions=160,size=14,location=(0,2,z));g=bpy.context.object
    t=bpy.data.textures.new('g','CLOUDS');t.noise_scale=.5;d=g.modifiers.new('d','DISPLACE');d.texture=t;d.strength=.22;d.mid_level=.62;return g
def act(rig,name):
    rig.animation_data_create();a=next(a for a in bpy.data.actions if a.name.startswith(name));rig.animation_data.action=a
    if a.slots:rig.animation_data.action_slot=a.slots[0]
    if rig.animation_data.nla_tracks:
        for t in list(rig.animation_data.nla_tracks):rig.animation_data.nla_tracks.remove(t)
pose=lambda f:None;MAP=lambda n:n*3
import random;RN=random.Random(4)
def grey(name,v,rough=.9):
    m=bpy.data.materials.new(name);m.use_nodes=True;b=next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED');b.inputs['Base Color'].default_value=(v,v,v,1);b.inputs['Roughness'].default_value=rough;return m
def box(x,y,z,sx,sy,sz,m):
    bpy.ops.mesh.primitive_cube_add(size=1,location=(x,y,z));o=bpy.context.object;o.scale=(sx,sy,sz);o.data.materials.append(m);return o
def place(objs,loc,scale=1,turn=0):
    e=bpy.data.objects.new('e',None);S.collection.objects.link(e)
    for o in objs:
        if o.parent is None or o.parent not in objs:o.parent=e
    e.location=loc;e.scale=(scale,)*3;e.rotation_euler=(0,0,turn);return e
def copies(objs,spots):
    for x,y,z,k,r in spots:
        n=[o.copy() for o in objs]
        for o in n:S.collection.objects.link(o);o.parent=None
        place(n,(x,y,z),k,r)
def dead_tree(loc,h,seed,lean=0):
    "Bare branches, grown limb by limb."
    r=random.Random(seed);c=bpy.data.curves.new('tree','CURVE');c.dimensions='3D';c.bevel_depth=1;c.bevel_resolution=2
    def limb(p,d,L,w,lv):
        n=9;sp=c.splines.new('POLY');sp.points.add(n-1);kids=[]
        for i in range(n):
            t=i/(n-1);sp.points[i].co=(*p,1);sp.points[i].radius=w*(1-.75*t)
            if lv<4 and i>1 and r.random()<(.62 if lv else .7 if i>3 else 0):kids.append((p.copy(),d.copy(),w*(1-.75*t)))
            d=(d+V((r.gauss(0,.2),r.gauss(0,.2),r.gauss(.03,.16)))).normalized();p=p+d*L/(n-1)
        for q,e,k in kids:
            s=V((r.gauss(0,1),r.gauss(0,.6),r.uniform(-.1,.8))).normalized();limb(q,(e*.55+s).normalized(),L*r.uniform(.4,.62),k*.62,lv+1)
    limb(V(loc),V((lean,0,1)).normalized(),h,h*.028,0);o=bpy.data.objects.new('tree',c);S.collection.objects.link(o);c.materials.append(grey('bark',.25));return o
def eyes(mat):
    "Marks the eyes, so that they can be gone over in red ink."
    nt=mat.node_tree;a=nt.nodes.new('ShaderNodeOutputAOV');a.aov_name='Eye';a.inputs['Value'].default_value=1
ground()
if plate=='baba':
    o=load('BabaRoga/BabaRoga_RefMatch.glb');rig=next(x for x in o if x.type=='ARMATURE');lighten(['Peat','Dried','Weathered','Head','Black','Staff'],.45)
    
    next(m for m in bpy.data.materials if m.name=='BabaRoga_Hair').node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value=0
    hn=next(m for m in bpy.data.materials if m.name=='BabaRoga_Hair').node_tree;[hn.links.remove(l) for l in list(hn.links) if l.to_socket.name=='Base Color'];hn.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.05,.05,.05,1)
    [eyes(m) for m in bpy.data.materials if m.name in('CloudedEye','BabaRoga_Eye_Right')]
    h=[]
    for p in('HouseRoof','PorchRoof','HouseTimber','HouseFront'):h+=load('BabaRoga/Props/'+p+'.glb')
    dk=grey('wall',.16);h.append(box(10,-2.9,4,11,9,7,dk))
    for x in(6.2,9.4,13.6):h.append(box(x,-7.6,4.6,.9,.5,1.1,(lambda m:(m.node_tree.nodes['Principled BSDF'].inputs['Emission Color'].__setattr__('default_value',(1,1,1,1)),m.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].__setattr__('default_value',3),m)[2])(grey('lit',1))))
    place(h,(-1.9,14.5,-.3),.36,.35)
    t=load('Vegetation/norway_spruce.glb');lighten(['pruce'],1.3);[o.hide_set(False) for o in t];copies(t,[(3.0,7,-.2,.36,0),(4.6,9.5,-.2,.45,1),(-3.6,7.5,-.2,.42,2),(2.2,11,-.2,.42,3),(-5.4,11,-.2,.5,4)])
    for o in t:o.hide_render=True
    cam((-.80,-2.42,.95),(.02,0,.84),50);area((-2.2,-1.6,2.6),(0,0,.9),120,.7);area((2,2,2),(0,0,1),60);world(.05)
    def pose(f):
        t=ss(6,40,f);l=ss(58,92,f);sh=math.sin(f*1.25)*l
        rot(rig,'Neck',(1,0,0),17*(1-t)-6*t-9*l+1.6*sh);rot(rig,'Head',(0,0,1),-15*t-3*l);rot(rig,'Spine',(1,0,0),13*l+.8*sh);rot(rig,'Jaw',(1,0,0),(13+4*sh)*l)
elif plate=='drekavac':
    MAP=lambda n:round(n*96/38)
    o=load('Drekavac/drekavac.glb');rig=next(x for x in o if x.type=='ARMATURE');act(rig,'Scream');lighten(['Drek'],.6)
    
    [eyes(m) for m in bpy.data.materials if m.name=='Clouded Eye']
    for a in((-2.6,3.4,-.1,4.6,31,.1),(2.3,3.6,-.1,5.4,8,-.1),(-4.6,7,-.1,6,5,.05),(-.9,10,-.1,5.5,12,0),(4.4,7.5,-.1,6,21,0)):dead_tree(a[:3],a[3],a[4],a[5])
    cam((1.6,-5.0,.85),(0,0,1.52),44);area((2.6,-2,3.6),(0,0,1.4),230,.7);area((-2.5,2,2.5),(0,0,1.5),110);world(.04)
elif plate=='karakondzula':
    KK=o=load('Karakundzula/Karakundzula.glb');lighten(['Body','Fur'],.42)
    for x in KK:
        if 'Shell' in x.name or 'Cards' in x.name:x.visible_shadow=False
    
    [eyes(m) for m in bpy.data.materials if m.name=='KK_Eyes']
    t=load('Vegetation/norway_spruce.glb');lighten(['pruce'],1.3);copies(t,[(2.2,4.5,-.2,.34,0),(3.5,7,-.2,.45,1),(-2.4,5,-.2,.38,2),(-3.9,8,-.2,.5,3),(1.0,10,-.2,.42,4),(-1.2,11,-.2,.46,5)])
    for o in t:o.hide_render=True
    cam((-.85,-3.6,.95),(0,0,1.17),46);area((-2.4,-2.2,3.6),(0,0,1.4),330,.8);area((2.6,2,2.5),(0,0,1.5),200);world(.05)
    import numpy as np
    sst=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1));BODY=[]
    for x in KK:
        if x.type=='MESH':
            c=np.empty(len(x.data.vertices)*3,'f');x.data.vertices.foreach_get('co',c);m=np.array(x.matrix_world);BODY.append((x,c.reshape(-1,3)@m[:3,:3].T+m[:3,3],np.linalg.inv(m)))
    def turn(P,w,piv,ax,deg):
        "Bends the part weighted w about a joint."
        a=np.radians(deg)*w;k=np.array(ax,'f');q=P-np.array(piv,'f');c,s=np.cos(a)[:,None],np.sin(a)[:,None];return q*c+np.cross(np.broadcast_to(k,q.shape),q)*s+(q@k)[:,None]*k*(1-c)+np.array(piv,'f')
    def pose(f):
        "It has no skeleton yet, so its breathing, its head and its reach are bent by hand here."
        b=math.sin(f/24*2.6);h=ss(8,34,f);r=ss(52,96,f)
        for x,P0,inv in BODY:
            P=P0;ax=np.abs(P[:,0]);z=P[:,2];arm=sst(.36,.52,ax)*sst(1.85,1.6,z)*sst(.35,.62,z+ax*.4);head=sst(1.60,1.80,z)*sst(.42,.30,ax);chest=sst(.95,1.5,z)
            Q=P+np.stack([0*z,-.018*b*chest*(1-head),.010*b*chest],1)
            Q=turn(Q,head,(0,.02,1.68),(0,1,0),11*h*(1-r*.7));Q=turn(Q,head,(0,.02,1.68),(0,0,1),-13*h);Q=turn(Q,head,(0,.02,1.68),(1,0,0),9*(1-h)-8*r)
            for s in(-1,1):
                w=arm*(P[:,0]*s>0);Q=turn(Q,w,(s*.42,.05,1.55),(1,0,0),-(60 if s<0 else 42)*r+2*b);fore=w*sst(1.15,.95,z);Q=turn(Q,w*0+fore*(r>0),(s*.60,.0,1.10),(1,0,0),0)
            Q=turn(Q,chest,(0,.05,.95),(1,0,0),13*r)
            Q=Q@inv[:3,:3].T+inv[:3,3];x.data.vertices.foreach_set('co',Q.astype('f').ravel());x.data.update()
elif plate=='lady':
    MAP=lambda n:min(n,27)*5+3                                           # she stops with both feet on the ground
    o=load('SerbianDancingLady/serbian_dancing_lady_animated.glb');rig=next(x for x in o if x.type=='ARMATURE');act(rig,'SerbianDance')
    whole=place([rig],(0,0,0))
    def pose(f):
        n=N;t=ss(0,27,n);r=ss(33,43,n)                                       # she turns once, stops facing you, then comes
        whole.rotation_euler=(0,0,math.tau*(t*.5+min(1,n/27)*.5));whole.location=(.42*.27*r,-.84*r,-.02*r)
        if n>29:rot(rig,'Head',(0,1,0),16*ss(29,32,n))
    
    [eyes(m) for m in bpy.data.materials if m.name=='Lady eyes']
    bpy.data.materials['Lady hair'].surface_render_method='DITHERED'  # blended hair is missing from the normal and depth passes
    wl,rf,wd=grey('plaster',.55),grey('tiles',.22),grey('window',.03)
    for side in(-1,1):
        y=1.5
        for i in range(5):
            w=RN.uniform(2,2.8);hh=RN.uniform(2.5,3.6);x=side*(2.35+RN.uniform(-.1,.15));box(x+side*1,y+w/2,hh/2,2,w-.06,hh,wl);b=box(x+side*.95,y+w/2,hh,1.6,w+.12,1.6,rf);b.rotation_euler=(0,math.radians(45),0)
            for k in(.28,.72):
                for z in(.32,.72):box(x-side*.01,y+w*k,hh*z,.06,.5,.7,wd);box(x-side*.05,y+w*k,hh*z-.4,.12,.62,.06,wl)
            y+=w
    l=load('CityProps/Streetlight.glb');P=[o.matrix_world@V(c) for o in l if o.type=='MESH' for c in o.bound_box];k=3.0/max(p.z for p in P);place(l,(-1.35,2.2,0),k,0)
    cam((.42,-3.2,.85),(0,0,.93),50);area((2.4,-1.4,2.8),(0,0,1),130,.7);area((-2,2,2.4),(0,0,1),60);world(.05)
S.view_layers[0].aovs.add().name='Eye';S.view_layers[0].aovs['Eye'].type='VALUE'
for i,o in enumerate(sorted(S.objects,key=lambda o:o.name)):o.pass_index=i+1
S.render.engine='BLENDER_EEVEE';S.eevee.taa_render_samples=24
S.render.resolution_x,S.render.resolution_y=W,H;S.render.film_transparent=True;S.view_settings.view_transform='Standard'
vl=S.view_layers[0];vl.use_pass_normal=vl.use_pass_z=True
s=S.render.image_settings
if hasattr(s,'media_type'):s.media_type='MULTI_LAYER_IMAGE'
s.file_format='OPEN_EXR_MULTILAYER';s.color_depth='16'
for f in frames:
    N=f;g_=MAP(f);S.frame_set(g_);pose(g_);S.render.filepath=os.path.join(out,f'{plate}_{f:03d}.exr');bpy.ops.render.render(write_still=True)
