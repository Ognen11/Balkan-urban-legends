"""The book on the table: paper, leather, candle light, turning pages and the camera.
blender -b --python book.py -- <pages folder> <out folder> <engine> <samples> <scale %> <first> <last> <step>   (or a comma list as first, then 0 0)"""
import bpy,sys,os,math,mathutils as M,bmesh
V=M.Vector;FPS=24;W,H,T,ZG,ZL=.216,.280,.032,.021,.0085;NX,NY=72,10
R=os.path.abspath(os.path.dirname(os.path.abspath(__file__))+'/../../..')+'/Models/'
ORDER=['baba','drekavac','karakondzula','lady']
OPEN=(2.4,4.6)
TURN=[(6.0,7.5),(12.2,13.6),(18.0,19.4),(23.8,25.2),(29.8,31.4)]          # when each leaf turns, in seconds
ALIVE=[t[1]+.9 for t in TURN[:4]]
def ss(a,b,x):
    t=min(1,max(0,(x-a)/(b-a)));return t*t*(3-2*t)
def rest(side):
    "Slope of the paper lying open, from the spine outwards."
    a=[]
    for i in range(NX):
        s=(i+.5)/NX*W
        if side>0:a.append(.62*math.exp(-s/.022)*1.0-.03*s/W)
        else:a.append(math.pi+ (.365*math.exp(-((s-.022)/.026)**2)))
    return a
RR,RL=rest(1),rest(-1)
def shape(t):
    "Cross-section of a leaf while it turns: the lifted edge leads near the start and trails at the end."
    x,z=[0.],[ZG]
    for i in range(NX):
        s=(i+.5)/NX;u=min(1,max(0,t*1.45-.45*s));u=u*u*(3-2*u)
        k=RR[i]+(RL[i]-RR[i])*u;k+=.55*math.sin(math.pi*u)*(s-.45)*(1-t)*1.2
        x.append(x[-1]+math.cos(k)*W/NX);z.append(z[-1]+math.sin(k)*W/NX)
    return x,z
def mat(name,rough=.8):
    m=bpy.data.materials.new(name);m.use_nodes=True;return m,m.node_tree,next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
def tex(nt,img,col=True):
    n=nt.nodes.new('ShaderNodeTexImage');n.image=img;n.extension='EXTEND'
    if not col:img.colorspace_settings.name='Non-Color'
    return n
def leaf(i,front,back):
    me=bpy.data.meshes.new(f'leaf{i}');vs=[(0,0,0)]*((NX+1)*(NY+1));fs=[(a*(NY+1)+b,(a+1)*(NY+1)+b,(a+1)*(NY+1)+b+1,a*(NY+1)+b+1) for a in range(NX) for b in range(NY)]
    me.from_pydata(vs,[],fs);uv=me.uv_layers.new().data
    for l in me.loops:a,b=divmod(l.vertex_index,NY+1);uv[l.index].uv=(a/NX,b/NY)
    for p in me.polygons:p.use_smooth=True
    o=bpy.data.objects.new(f'leaf{i}',me);S.collection.objects.link(o)
    m,nt,b=mat(f'paper{i}');g=nt.nodes.new('ShaderNodeNewGeometry');uvn=nt.nodes.new('ShaderNodeUVMap');mp=nt.nodes.new('ShaderNodeMapping');mp.inputs['Scale'].default_value=(-1,1,1);mp.inputs['Location'].default_value=(1,0,0)
    f,k=tex(nt,front),tex(nt,back);nt.links.new(uvn.outputs[0],f.inputs[0]);nt.links.new(uvn.outputs[0],mp.inputs[0]);nt.links.new(mp.outputs[0],k.inputs[0])
    x=nt.nodes.new('ShaderNodeMix');x.data_type='RGBA';nt.links.new(g.outputs['Backfacing'],x.inputs[0]);nt.links.new(f.outputs[0],x.inputs[6]);nt.links.new(k.outputs[0],x.inputs[7]);nt.links.new(x.outputs[2],b.inputs['Base Color'])
    n=nt.nodes.new('ShaderNodeTexNoise');n.inputs['Scale'].default_value=140;bu=nt.nodes.new('ShaderNodeBump');bu.inputs['Strength'].default_value=.12;bu.inputs['Distance'].default_value=.0006;nt.links.new(n.outputs[0],bu.inputs['Height']);nt.links.new(bu.outputs[0],b.inputs['Normal'])
    b.inputs['Roughness'].default_value=.82;b.inputs['Specular IOR Level'].default_value=.25
    me.materials.append(m);o['f'],o['b']=f.name,k.name;return o
def bend(o,t,dz):
    x,z=shape(t);co=[]
    for a in range(NX+1):
        for b in range(NY+1):co+=[x[a],(b/NY-.5)*H,z[a]+dz*min(1,a/6)]
    o.data.vertices.foreach_set('co',co);o.data.update()
def box(name,lo,hi,m,bev=.002):
    bm=bmesh.new();bmesh.ops.create_cube(bm,size=1);
    for v in bm.verts:v.co=V([(lo[i]+hi[i])/2+v.co[i]*(hi[i]-lo[i]) for i in range(3)])
    me=bpy.data.meshes.new(name);bm.to_mesh(me);bm.free();o=bpy.data.objects.new(name,me);S.collection.objects.link(o);me.materials.append(m)
    b=o.modifiers.new('b','BEVEL');b.width=bev;b.segments=3;return o
def img(p):return bpy.data.images.load(p,check_existing=True)
def main():
    global S
    A=sys.argv[sys.argv.index('--')+1:];TX,OUT,ENG,SMP,PCT=os.path.abspath(A[0])+'/',os.path.abspath(A[1])+'/',A[2],int(A[3]),int(A[4])
    frames=[int(f) for f in A[5].split(',')] if ',' in A[5] or A[6]=='0' else list(range(int(A[5]),int(A[6])+1,int(A[7])))
    bpy.ops.wm.read_factory_settings(use_empty=True);S=bpy.context.scene;S.render.fps=FPS
    # ---- the book
    lm,nt,b=mat('leather');b.inputs['Base Color'].default_value=(.055,.018,.012,1);b.inputs['Roughness'].default_value=.55
    tc=nt.nodes.new('ShaderNodeTexCoord');v=nt.nodes.new('ShaderNodeTexVoronoi');v.inputs['Scale'].default_value=420;n=nt.nodes.new('ShaderNodeTexNoise');n.inputs['Scale'].default_value=22;n.inputs['Detail'].default_value=8
    for q in(v,n):nt.links.new(tc.outputs['Object'],q.inputs['Vector'])
    bu=nt.nodes.new('ShaderNodeBump');bu.inputs['Strength'].default_value=.45;bu.inputs['Distance'].default_value=.0008;nt.links.new(v.outputs[0],bu.inputs['Height']);nt.links.new(bu.outputs[0],b.inputs['Normal'])
    cr=nt.nodes.new('ShaderNodeValToRGB');cr.color_ramp.elements[0].position=.35;cr.color_ramp.elements[0].color=(.020,.007,.005,1);cr.color_ramp.elements[1].position=.72;cr.color_ramp.elements[1].color=(.115,.042,.024,1);nt.links.new(n.outputs[0],cr.inputs[0]);nt.links.new(cr.outputs[0],b.inputs['Base Color'])
    cm=lm.copy();cm.name='cover';nt=cm.node_tree;b=next(x for x in nt.nodes if x.type=='BSDF_PRINCIPLED')
    g=tex(nt,img(TX+'cover.png'),False);mp=nt.nodes.new('ShaderNodeMapping');tc=next(x for x in nt.nodes if x.type=='TEX_COORD');nt.links.new(tc.outputs['Generated'],mp.inputs[0]);nt.links.new(mp.outputs[0],g.inputs[0])
    ge=nt.nodes.new('ShaderNodeSeparateXYZ');nt.links.new(tc.outputs['Normal'],ge.inputs[0]);mu=nt.nodes.new('ShaderNodeMath');mu.operation='MULTIPLY';nt.links.new(ge.outputs[2],mu.inputs[0]);nt.links.new(g.outputs[0],mu.inputs[1]);mu.use_clamp=True
    mx=nt.nodes.new('ShaderNodeMix');mx.data_type='RGBA';nt.links.new(mu.outputs[0],mx.inputs[0]);old=b.inputs['Base Color'].links[0].from_socket;nt.links.new(old,mx.inputs[6]);mx.inputs[7].default_value=(.62,.38,.13,1);nt.links.new(mx.outputs[2],b.inputs['Base Color']);nt.links.new(mu.outputs[0],b.inputs['Metallic'])
    em,nt,b=mat('edges');wv=nt.nodes.new('ShaderNodeTexNoise');tc=nt.nodes.new('ShaderNodeTexCoord');mp=nt.nodes.new('ShaderNodeMapping');mp.inputs['Scale'].default_value=(6,6,1500);nt.links.new(tc.outputs['Object'],mp.inputs[0]);nt.links.new(mp.outputs[0],wv.inputs[0]);cr=nt.nodes.new('ShaderNodeValToRGB');cr.color_ramp.elements[0].position=.3;cr.color_ramp.elements[0].color=(.12,.07,.035,1);cr.color_ramp.elements[1].position=.7;cr.color_ramp.elements[1].color=(.46,.33,.18,1);nt.links.new(wv.outputs[0],cr.inputs[0]);nt.links.new(cr.outputs[0],b.inputs['Base Color'])
    box('backboard',(-.004,-H/2-.007,0),(W+.010,H/2+.007,.004),lm)
    lid=box('lid',(.002,-H/2-.007,-.002),(W+.010,H/2+.007,.002),cm)
    endp=bpy.data.meshes.new('e');endp.from_pydata([(.006,-H/2+.003,-.0024),(W,-H/2+.003,-.0024),(W,H/2-.003,-.0024),(.006,H/2-.003,-.0024)],[],[(0,1,2,3)]);uv=endp.uv_layers.new().data
    for l,c in zip(endp.loops,((1,0),(0,0),(0,1),(1,1))):uv[l.index].uv=c
    ep=bpy.data.objects.new('endpaper',endp);S.collection.objects.link(ep);pm,nt,b=mat('endp');nt.links.new(tex(nt,img(TX+'endpaper.png')).outputs[0],b.inputs['Base Color']);b.inputs['Roughness'].default_value=.85;endp.materials.append(pm)
    hinge=bpy.data.objects.new('hinge',None);S.collection.objects.link(hinge);hinge.location=(-.002,0,(T+.006+.002)/2);
    for o in(lid,ep):o.parent=hinge;o.location=(0,0,(T+.006-.002)/2)
    bm=bmesh.new();bmesh.ops.create_cone(bm,segments=32,radius1=T/2+.005,radius2=T/2+.005,depth=H+.014);me=bpy.data.meshes.new('spine');
    for v in bm.verts:v.co=V((min(v.co.x*.5,0)-.001,v.co.z,v.co.y+T/2+.004))
    bm.to_mesh(me);bm.free();spine=bpy.data.objects.new('spine',me);S.collection.objects.link(spine);me.materials.append(lm)
    x,z=shape(0);bm=bmesh.new()                                                # the pages still to come, under the top one
    top=[[bm.verts.new((x[a]*(1-.004),y,z[a]-.0022)) for a in range(0,NX+1,3)] for y in(-H/2,H/2)];bot=[[bm.verts.new((x[a]*(1-.004),y,.004)) for a in range(0,NX+1,3)] for y in(-H/2,H/2)];k=len(top[0])
    for a in range(k-1):
        bm.faces.new((top[0][a],top[0][a+1],top[1][a+1],top[1][a]));bm.faces.new((bot[0][a],bot[0][a+1],top[0][a+1],top[0][a]));bm.faces.new((top[1][a],top[1][a+1],bot[1][a+1],bot[1][a]))
    bm.faces.new((bot[0][-1],bot[1][-1],top[1][-1],top[0][-1]));me=bpy.data.meshes.new('block');bm.to_mesh(me);bm.free();o=bpy.data.objects.new('block',me);S.collection.objects.link(o);me.materials.append(em)
    blank=[img(TX+f'paper_{k}.png') for k in ORDER]
    fronts=[img(TX+'title.png')]+blank;backs=[img(TX+f'text_{k}.png') for k in ORDER]+[img(TX+'last_left.png')]
    L=[leaf(i,f,b) for i,(f,b) in enumerate(zip(fronts,backs))]+[leaf(5,img(TX+'last_right.png'),img(TX+'endpaper.png'))]
    # ---- the table
    wm,nt,b=mat('wood');P=R+'BabaRoga/Props/BlenderSource/textures/wood_table_worn_'
    tc=nt.nodes.new('ShaderNodeTexCoord');mp=nt.nodes.new('ShaderNodeMapping');mp.inputs['Scale'].default_value=(1.5,1.5,1.5);nt.links.new(tc.outputs['Object'],mp.inputs[0])
    def rep(p,c):
        t=tex(nt,img(P+p),c);t.extension='REPEAT';nt.links.new(mp.outputs[0],t.inputs[0]);return t
    hs=nt.nodes.new('ShaderNodeHueSaturation');hs.inputs['Value'].default_value=.45;hs.inputs['Saturation'].default_value=.8;nt.links.new(rep('diff_2k.jpg',True).outputs[0],hs.inputs['Color']);nt.links.new(hs.outputs[0],b.inputs['Base Color'])
    sp=nt.nodes.new('ShaderNodeSeparateColor');nt.links.new(rep('arm_2k.jpg',False).outputs[0],sp.inputs[0]);nt.links.new(sp.outputs[1],b.inputs['Roughness'])
    nm=nt.nodes.new('ShaderNodeNormalMap');nm.inputs[0].default_value=1.2;nt.links.new(rep('nor_gl_2k.jpg',False).outputs[0],nm.inputs[1]);nt.links.new(nm.outputs[0],b.inputs['Normal'])
    me=bpy.data.meshes.new('table');me.from_pydata([(-1.5,-1,0),(1.5,-1,0),(1.5,1.5,0),(-1.5,1.5,0)],[],[(0,1,2,3)]);o=bpy.data.objects.new('table',me);S.collection.objects.link(o);me.materials.append(wm)
    def prop(p,at,size,turn=0,tilt=0):
        old=set(S.objects);bpy.ops.import_scene.gltf(filepath=R+p);new=[o for o in S.objects if o not in old and not o.name.startswith('Icosphere')]
        for o in[o for o in S.objects if o not in old and o not in new]:bpy.data.objects.remove(o)
        bpy.context.view_layer.update();P=[o.matrix_world@V(c) for o in new if o.type=='MESH' for c in o.bound_box];lo=V([min(p[i] for p in P) for i in range(3)]);hi=V([max(p[i] for p in P) for i in range(3)]);k=size/max(hi-lo)
        e=bpy.data.objects.new('p',None);S.collection.objects.link(e);c=V(((lo.x+hi.x)/2,(lo.y+hi.y)/2,lo.z))
        for o in new:
            if o.parent not in new:o.matrix_world=M.Matrix.Translation(-c)@o.matrix_world;o.parent=e
        e.location=at;e.scale=(k,)*3;e.rotation_euler=(tilt,0,turn);return e,(hi-lo)*k
    c1,sz=prop('BabaRoga/Props/CandleHolder.glb',(-.33,.21,0),.17,.4);print('CANDLE',sz)
    prop('BabaRoga/Props/DriedHerbs.glb',(.30,.27,.035),.26,2.3,1.5);prop('QuestItems/HouseKey.glb',(.33,-.10,.004),.10,.7)
    # ---- light
    fl=(-.33,.21,sz.z+.018)
    def light(kind,at,e,col,size,aim=None):
        l=bpy.data.objects.new('l',bpy.data.lights.new('l',kind));S.collection.objects.link(l);l.location=at;l.data.energy=e;l.data.color=col
        if kind=='POINT':l.data.shadow_soft_size=size
        else:l.data.size=size;l.rotation_euler=(V(aim)-V(at)).to_track_quat('-Z','Y').to_euler()
        return l
    k=light('POINT',(fl[0],fl[1],fl[2]+.05),3.6,(1,.68,.38),.012);k2=light('POINT',(.42,.40,.30),3.0,(1,.66,.36),.02);light('AREA',(.1,-1.0,.55),3.0,(.80,.84,1),.7,(0,0,0));light('AREA',(-.05,.15,.75),2.0,(1,.72,.45),.35,(0,0,0))
    fm,nt,b=mat('flame');b.inputs['Base Color'].default_value=(0,0,0,1);b.inputs['Emission Color'].default_value=(1,.50,.14,1);b.inputs['Emission Strength'].default_value=14
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1,segments=20,ring_count=14,location=fl);fo=bpy.context.object;fo.data.materials.append(fm);fo.visible_shadow=False
    for v in fo.data.vertices:
        h=(v.co.z+1)/2;r=(1-h)**.7*(.35+h)*1.5;v.co=V((v.co.x*.0065*r,v.co.y*.0065*r,h*.034-.006))
    for p in fo.data.polygons:p.use_smooth=True
    w=bpy.data.worlds.new('w');S.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(.0012,.0016,.0028,1)
    # ---- camera: position, target, lens, focus follows the target
    c=bpy.data.objects.new('cam',bpy.data.cameras.new('cam'));S.collection.objects.link(c);S.camera=c;c.data.dof.use_dof=True;c.data.dof.aperture_fstop=5.6;c.data.clip_start=.01
    zf=.62;rz=.028
    KEY=[(0,(-.20,-.62,.30),(.10,.0,.03),50),(2.2,(-.04,-.56,.36),(.10,0,.03),50),(4.8,(.0,-.52,.50),(.03,.0,.02),46),(7.4,(.0,-.44,.56),(.0,.0,.02),46),
         (9.6,(.06,-.36,.50),(.085,.01,.025),50),(12.0,(.13,-.10,.29),(.118,.066,.03),52),(13.8,(.0,-.42,.55),(.0,.0,.02),46),(15.6,(.13,-.33,.47),(.10,.0,.03),50),(17.8,(.12,-.14,.32),(.10,.042,.03),52),
         (19.6,(.0,-.42,.55),(.0,.0,.02),46),(21.4,(.05,-.34,.46),(.10,.01,.03),50),(23.6,(.10,-.11,.30),(.112,.056,.03),52),(25.4,(.0,-.42,.55),(.0,.0,.02),46),(27.2,(.13,-.34,.48),(.10,.0,.03),50),(29.6,(.12,-.12,.31),(.106,.052,.03),52),
         (31.8,(.0,-.34,.60),(.0,.0,.02),46),(34.8,(.0,-.0002,.574),(.0,.0,.02),46),(42,(.0,-.0002,.574),(0,0,.02),46)]
    def camera(t):
        i=max(j for j,q in enumerate(KEY) if q[0]<=t or j==0);i=min(i,len(KEY)-2);a,b=KEY[i],KEY[i+1];h=(t-a[0])/(b[0]-a[0]);h=min(1,max(0,h))
        def val(j,k):return V(KEY[min(max(j,0),len(KEY)-1)][k])
        def her(k):                                                           # smooth through every key
            p0,p1,p2,p3=val(i-1,k),val(i,k),val(i+1,k),val(i+2,k);tm=lambda j:KEY[min(max(j,0),len(KEY)-1)][0]
            d=b[0]-a[0];m1=(p2-p0)/max(1e-3,tm(i+1)-tm(i-1))*d*.6;m2=(p3-p1)/max(1e-3,tm(i+2)-tm(i))*d*.6
            return p1*(2*h**3-3*h*h+1)+m1*(h**3-2*h*h+h)+p2*(3*h*h-2*h**3)+m2*(h**3-h*h)
        p,q=her(1),her(2);p+=V((math.sin(t*.9)*.0012,math.sin(t*.7+1)*.0012,math.sin(t*1.1+2)*.0008))*(1-ss(33,35,t))
        z=(p-q).normalized();x=V((0,0,1)).lerp(V((0,1,0)),ss(32.5,34,t)).cross(z).normalized()       # looking straight down, 'up' has to be the top of the page
        c.location=p;c.rotation_euler=M.Matrix((x,z.cross(x),z)).transposed().to_euler();c.data.lens=a[3]+(b[3]-a[3])*ss(0,1,h);c.data.dof.focus_distance=(q-p).length
    def drawing(k,t):
        "Which pen drawing is on the paper: eight a second once the creature moves, a slower tremble before."
        n=int((t-ALIVE[k])*8);n=n if n>=0 else 0
        p=TX+f'art/{ORDER[k]}_{n:03d}.png'
        while n>0 and not os.path.exists(p):n-=1;p=TX+f'art/{ORDER[k]}_{n:03d}.png'
        return p
    def put(o,side,p):
        n=o.data.materials[0].node_tree.nodes[o[side]]
        if bpy.path.abspath(n.image.filepath)!=p:
            old=n.image;n.image=img(p)
            if old.users==0:bpy.data.images.remove(old)
    S.render.engine={'E':'BLENDER_EEVEE','C':'CYCLES'}[ENG]
    if ENG=='C':
        pr=bpy.context.preferences.addons['cycles'].preferences;pr.compute_device_type='OPTIX';pr.get_devices()
        for d in pr.devices:d.use=d.type=='OPTIX'
        S.cycles.device='GPU';S.cycles.samples=SMP;S.cycles.use_denoising=True;S.cycles.denoiser='OPTIX';S.cycles.max_bounces=5;S.render.use_persistent_data=True;S.cycles.use_adaptive_sampling=True;S.cycles.adaptive_threshold=.03
    else:S.eevee.taa_render_samples=SMP;S.eevee.use_raytracing=True
    S.render.resolution_x,S.render.resolution_y,S.render.resolution_percentage=1920,1080,PCT;S.view_settings.view_transform='AgX';S.view_settings.look='AgX - Medium High Contrast';S.view_settings.exposure=.3
    S.render.image_settings.file_format='PNG'
    import random,time
    for f in frames:
        t=f/FPS;s=time.time()
        o=ss(*OPEN,t);o=o*o*(3-2*o)*.5+o*.5;hinge.rotation_euler=(0,-math.pi*o,0)
        hinge.location.x=-.002-.004*o
        spine.scale=(1,1,1-.52*o)
        done=sum(t>=b for a,b in TURN)
        for i,l in enumerate(L):
            tt=min(1,max(0,(t-TURN[i][0])/(TURN[i][1]-TURN[i][0]))) if i<5 else 0
            tt=ss(0,1,tt)*.6+tt*.4
            l.hide_render=not(done-2<=i<=done+1 or i==0 and done<2);bend(l,tt,(-(i)*.00035)*(1-tt)+i*.00035*tt)
        for k_ in range(4):
            if not L[k_+1].hide_render:put(L[k_+1],'f',drawing(k_,t))
        if t>TURN[4][0]-.1:
            for sd,o_,w_ in(('left',L[4],'b'),('right',L[5],'f')):put(o_,w_,TX+f'last/{sd}_{min(11,max(0,int((t-34.0)*8+1e-6))):02d}.png')
        r=random.Random(f//2);fk=1+.10*math.sin(t*9.1)*math.sin(t*3.7)+.05*(r.random()-.5);k.data.energy=3.6*fk;k2.data.energy=3.0*(1+.08*math.sin(t*7.3+1));fo.scale=(1,1,.9+.2*fk-.1);k.location.x=fl[0]+.002*math.sin(t*8)
        camera(t);S.render.filepath=OUT+f'f_{f:04d}.png';bpy.ops.render.render(write_still=True);print('BOOK',f,round(time.time()-s,1),flush=True)
if __name__=='__main__':main()
