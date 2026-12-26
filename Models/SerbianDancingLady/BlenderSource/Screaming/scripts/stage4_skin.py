"""Stage 4: the game body (quarter of the sculpt's points, same shapes) and its skin, painted from plates 01, 02 and 08.
blender -b data/s3_mouth.blend --python stage4_skin.py  -> data/s4_skin.blend + textures/Lady_Face_{Calm,Scream}.png, Lady_Body.png"""
import sys,os,time; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from common import *
from raster import *
from mathutils.kdtree import KDTree
import json
T0=time.time(); lap=lambda *a:print('[%5.1f]'%(time.time()-T0),*a,flush=True)
hi=bpy.data.objects['Body L2']; rig=bpy.data.objects['DancingLadyRig']; sc=bpy.context.scene
if 'Lady body' in bpy.data.objects: bpy.data.objects.remove(bpy.data.objects['Lady body'])
with bpy.data.libraries.load(DATA+'/s1_body.blend') as (a,b): b.objects=['Body L1','Body L2']
L1,L2=b.objects
def loops(me):
    uv=np.empty(len(me.loops)*2); me.uv_layers[0].data.foreach_get('uv',uv); lv=np.empty(len(me.loops),int); me.loops.foreach_get('vertex_index',lv); ls=np.empty(len(me.polygons),int); me.polygons.foreach_get('loop_start',ls); lt=np.empty(len(me.polygons),int); me.polygons.foreach_get('loop_total',lt); assert (lt==4).all(); return uv.reshape(-1,2)[ls[:,None]+np.arange(4)],lv[ls[:,None]+np.arange(4)]
uv2,q2=loops(L2.data); t2=np.floor(uv2.mean(1)); t2=(t2[:,0]+10*t2[:,1]).astype(int); used=np.zeros(len(L2.data.vertices),bool); used[q2[~np.isin(t2,(1,21))]]=True; R2=co(L2)[used]; assert len(R2)==len(hi.data.vertices)
uv,q=loops(L1.data); t=np.floor(uv.mean(1)); t=(t[:,0]+10*t[:,1]).astype(int); k=~np.isin(t,(1,21)); uv,q,t=uv[k],q[k],t[k]; vs,inv=np.unique(q,return_inverse=True); q=inv.reshape(q.shape); R1=co(L1)[vs]
kd=KDTree(len(R2)); [kd.insert(p,i) for i,p in enumerate(R2)]; kd.balance(); near=[kd.find(p) for p in R1]; idx=np.array([n[1] for n in near]); print('match mm',np.percentile([n[2]*1000 for n in near],[50,99,100]).round(3),'unique',len(np.unique(idx))==len(idx))
S={n:co(hi,n)[idx] for n in('Basis','Snarl','Scream')}; W,N=weights(hi); W=W[idx]
# tiles: face halves side by side, body in one atlas with both sides sharing
face=np.isin(t,(0,20)); u=uv-np.floor(uv.mean(1))[:,None]; right=t<20
cells={2:(0,.5,.5),4:(.5,.5,.5)}|{n:(.25*(i%4),.25*(i//4),.25) for i,n in enumerate((3,5,6,7,8,10,11,12))}
nu=np.empty_like(u)
for tt in np.unique(t):
    m=t==tt
    if tt in(0,20): nu[m]=u[m]*[.5,1]+[.0 if tt==0 else .5,0]; 
    else: x,y,s=cells[tt%20]; nu[m]=u[m]*s+[x,y]
me=bpy.data.meshes.new('Lady body'); me.from_pydata(S['Basis'].tolist(),[],q.tolist()); g=bpy.data.objects.new('Lady body',me); sc.collection.objects.link(g); g.parent=rig
me.uv_layers.new(name='UVMap').data.foreach_set('uv',nu.reshape(-1)); me.polygons.foreach_set('use_smooth',np.ones(len(q),bool)); me.polygons.foreach_set('material_index',(~face).astype(int))
g.shape_key_add(name='Basis')
for n in('Snarl','Scream'): sk=g.shape_key_add(name=n); sk.data.foreach_set('co',S[n].astype(np.float32).ravel()); sk.value=0
set_weights(g,W,N,4); g.modifiers.new('Armature','ARMATURE').object=rig; lap('game body',len(R1),'verts',2*len(q),'tris')
# ---------------------------------------------------------------- posed meshes
J=json.loads(rig['jaw_poses']); jb=np.array(rig.data.bones['Jaw'].head_local); jw=W[:,N.index('Jaw')]
def posed(P,jw,name):
    if name=='Basis': return P
    d,tr=J[name]; a=np.radians(d); R=np.array([[1,0,0],[0,np.cos(a),-np.sin(a)],[0,np.sin(a),np.cos(a)]]); return P+jw[:,None]*((P@R.T+jb-R@jb+np.array(tr))-P)
def normals(P,F):
    n=np.cross(P[F[:,2]]-P[F[:,0]],P[F[:,3]]-P[F[:,1]]); o=np.zeros_like(P)
    for i in range(4): np.add.at(o,F[:,i],n)
    return o/np.maximum(np.linalg.norm(o,axis=1,keepdims=True),1e-12)
fq=q[face]; ftri=np.concatenate([fq[:,[0,1,2]],fq[:,[0,2,3]]]); TW,TH=2048,1024; ful=nu[face]; ftuv=np.concatenate([ful[:,[0,1,2]],ful[:,[0,2,3]]])*[TW,-TH]+[0,TH]
blk=[]      # eyes and teeth hide skin behind them
for n in('Eyes','Teeth upper','Teeth lower','Mouth inside'):
    o=bpy.data.objects[n]; o.data.calc_loop_triangles(); tr=np.array([x.vertices[:] for x in o.data.loop_triangles]); w_,nn=weights(o); blk.append((o,tr,w_[:,nn.index('Jaw')] if 'Jaw' in nn else np.zeros(len(w_))))
def maps(state):
    P=posed(S[state],jw,state); n=normals(P,q); at=np.concatenate([P,n],1)[ftri]; m,k=raster(ftuv,ftri,at,TW,TH,grow=1.5); tris=[P[ftri]]
    for o,tr,w_ in blk: V=co(o,state if o.data.shape_keys else None); tris.append(posed(V,w_,state)[tr])
    return dict(P=m[...,:3],N=m[...,3:],k=k,tris=np.concatenate(tris))
def view(M,yaw):
    """Pixel coordinates in the plate, facing, visibility."""
    a=np.radians(yaw); r=np.array([np.cos(a),np.sin(a),0]); f=np.array([-np.sin(a),np.cos(a),0]); pr=lambda X:(627+(X@r-HEAD['cx'])/HEAD['spx'],627-(X[...,2]-HEAD['cz'])/HEAD['spx'],X@f)
    x,y,z=pr(M['tris']); _,_,Z=raster(np.stack([x,y],2)/2,None,np.zeros((len(x),3,1)),627,627,z); u,v,d=pr(M['P']); i=np.clip(v/2,0,626).astype(int); j=np.clip(u/2,0,626).astype(int)
    zz=Z.copy()
    for sy in(-1,0,1):
        for sx in(-1,0,1): zz=np.maximum(zz,np.where(np.roll(np.roll(Z,sy,0),sx,1)<1e8,np.roll(np.roll(Z,sy,0),sx,1),-1))
    return u,v,np.clip(-(M['N']@f),0,1),M['k']&(d<zz[i,j]+.0025)&(u>0)&(u<1254)&(v>0)&(v<1254)
# ---------------------------------------------------------------- plates without hair and eyes
yy,xx=np.mgrid[0:1254,0:1254].astype(np.float32); C=632.
el=lambda x,y,rx,ry,rot=0:((((xx-x)*np.cos(rot)+(yy-y)*np.sin(rot))/rx)**2+((-(xx-x)*np.sin(rot)+(yy-y)*np.cos(rot))/ry)**2)
two=lambda x,y,rx,ry,rot=0:np.minimum(el(C-x,y,rx,ry,-rot),el(C+x,y,rx,ry,rot))
def clean(im,prot,brow,eyes,zone,safe):
    """Fills over hair and eyeballs from the skin around them. `safe`: skin that never counts as hair, however dark."""
    lum=im.mean(2); red=im[...,0]-im[...,1]; local=blur(fill(im,((lum>.40)&(zone>.3)).astype(float)),14).mean(2)
    hair=(((lum<.84*local)&(red<.09))|(lum<.25)|((yy<415)&(lum<.54)))&~safe&~prot; bad=np.clip(blur(hair.astype(np.float32),3)*4,0,1); dens=blur((hair&(zone>.01)).astype(np.float32),12)
    w=(1-bad)*(1-ss(.30,.5,dens)*~safe)*np.maximum(zone>.3,prot&(zone>.02)); w[eyes]=0
    src=w*(~brow)*(blur((zone>.3).astype(np.float32),4)>.97); out=fill(im,np.maximum(w,0)); lo=blur(fill(im,src),10); t=np.clip(blur((w>.5).astype(np.float32),3)*2-1,0,1)[...,None]; t=np.maximum(t,(prot&~eyes&(w>.5))[...,None]); near=blur(eyes.astype(np.float32),6)[...,None]>.02
    out=np.where(near,out,out*t+lo*(1-t)); return out,zone*np.maximum(np.clip(blur((w>.5).astype(np.float32),7)*1.5-.25,0,1),np.clip(blur(prot.astype(np.float32),6)*2-.9,0,1))
ref=lambda n:img.load(REF+'/'+n)
calm=img.load(DATA+'/plate_neutral.png'); scr=ref('01_DancingLady_Head_Front.png'); side=ref('02_DancingLady_Head_Left_Profile.png')
def outline(rows,half,e=30): h=np.interp(yy[:,0],rows,half)[:,None]; return ss(0,1,np.clip((h-np.abs(xx-C))/e,0,1))
brow=(two(120,430,92,24,-.12)<1); prot=(two(130,484,74,34)<1)|brow
eyes=(two(134,482,58,20)<1)&(calm.mean(2)>.40)&((calm.max(2)-calm.min(2))<.12)
zc=outline([190,240,330,400,440,480,600,700,800,880,925,940,1000,1150,1180,1200],[0,40,110,170,215,240,262,258,225,165,122,120,124,130,120,0]); safe=outline([440,470,520,900,1200],[60,190,205,205,205],1)>.5
A,wa=clean(calm,prot,brow,eyes,zc,safe)
brow=(two(118,434,92,26,-.10)<1); prot=(two(130,482,76,38)<1)|brow; eyes=(two(134,480,60,22)<1)&(scr.mean(2)>.40)&((scr.max(2)-scr.min(2))<.12)
zs=outline([200,250,330,400,440,480,600,700,800,900,1000,1080,1130,1150],[0,40,110,170,215,240,264,262,240,205,165,118,70,0]); safe=outline([440,470,520,1200],[60,190,215,260],1)>.5
B,wb=clean(scr,prot,brow,eyes,zs,safe)
poly=np.interp(yy,[430,480,560,640,720,800,860,900,950],[600,560,440,400,390,390,410,430,480]); poly2=np.interp(yy,[430,500,560,600,700,760,850,900,950],[640,640,640,640,640,640,600,560,480]); ear=el(702,603,78,112,.12)
zd=ss(0,50,xx-poly)*ss(0,30,poly2-xx)*ss(440,500,yy)*ss(940,880,yy); zd=np.maximum(zd,ss(1.0,.8,ear)*(1-ss(40,75,xx-702+.35*(yy-603)))); no=np.zeros_like(zd)>1
D,wd=clean(side,ear<.85,no,no,zd,(yy>620)&(xx>420)); D2=D
img.save(REN+'/_clean.png',np.concatenate([A,B,D],1)); img.save(REN+'/_cleanw.png',np.concatenate([wa,wb,wd],1)[...,None]); lap('plates cleaned')
M0,M1=maps('Basis'),maps('Scream'); lap('maps')
SKIN=np.median(A[(el(C,690,170,40)<1)&(np.abs(xx-C)>90)],0); print('skin',SKIN)
sm3=ss; GAIN=np.array([.71,.68,.715])/SKIN
def paint(M,fr,wf,extra):
    acc=np.zeros((TH,TW,3)); ws=np.zeros((TH,TW)); u,v,f,vis=view(M,0); w=vis*sm3(.10,.55,f)*bil(wf[...,None],u,v)[...,0]; acc+=w[...,None]*bil(fr,u,v); ws+=w
    front=w.copy(); acc2=np.zeros_like(acc); w2=np.zeros_like(ws)
    for yaw,pl in((90,D),(-90,D2)):
        u,v,f,vis=view(M1,yaw); c=(u-113) if yaw==90 else (1254-u)-113
        if yaw==-90: c=627-(u-627)-113+2*HEAD['cx']/HEAD['spx']*0
        c=c+14*np.exp(-((c-690)/80)**2-((v-600)/110)**2)      # her ear sits this much further back in the plate
        w=vis*sm3(.20,.75,f)*bil(wd[...,None],c,v)[...,0]*ss(-.066,-.048,M['P'][...,1]); acc2+=w[...,None]*bil(pl,c,v); w2+=w
    # bring the profile plate to the front plate's tone where both see her
    both=(front>.12)&(w2>.10); gain=np.median((acc/np.maximum(ws,1e-6)[...,None])[both],0)/np.median((acc2/np.maximum(w2,1e-6)[...,None])[both],0) if both.sum()>4e9 else np.ones(3); print('profile gain',gain.round(3))
    k=(1-np.clip(front*1.25,0,1))*w2; acc+=(acc2/np.maximum(w2,1e-6)[...,None]*gain)*k[...,None]; ws+=k
    return acc,ws
def finish(acc,ws,M,name):
    k=M['k']; w=ss(.02,.6,ws)*k; c=acc/np.maximum(ws,1e-6)[...,None]; z=M['P'][...,2]
    dark=c.mean(2)<.42; base=blur(fill(np.where((w>.3)[...,None],c,SKIN),w*(w>.6)*(~dark)+1e-6),14); far=blur(w,50); fk=(far[...,None]*2).clip(0,1); base=base*fk+(SKIN*(1+.13*ss(1.592,1.612,z)*ss(-.02,-.05,M['P'][...,1]))[...,None])*(1-fk)
    o=c*w[...,None]+base*(1-w[...,None]); o=fill(o,k.astype(float))
    rg=np.random.default_rng(2); nz=blur(rg.normal(0,1,(TH,TW)),1)*2.2; o*=(1+.018*nz*(1-w))[...,None]; o=np.clip(o*GAIN,0,1); img.save(TEX+'/'+name,o); np.save(DATA+'/'+name[:-4]+'_w.npy',w.astype(np.float16)); return o
a0,w0=paint(M0,A,wa,None); a1,w1=paint(M1,B,wb,None)
calmT=finish(a0,w0,M0,'Lady_Face_Calm.png')
# below the jaw both pictures use the calm throat
z=M0['P'][...,2]; low=1-ss(1.435,1.455,z); a1=a1*(1-low[...,None])+a0*low[...,None]; w1=w1*(1-low)+w0*low; scrT=finish(a1,w1,M1,'Lady_Face_Scream.png'); lap('face painted')
np.savez_compressed(DATA+'/face_maps.npz',P=M0['P'].astype(np.float32),k=M0['k'])
exec(open(HERE+'/skin_body.py').read())
def texmat(name,c,nm,rough,spec=.35,ns=.5):
    m=mat(name,(.5,.5,.5),rough,spec); nt=m.node_tree
    for n in[n for n in nt.nodes if n.type in('TEX_IMAGE','NORMAL_MAP','MIX')]: nt.nodes.remove(n)
    I=lambda p,cs='sRGB':(lambda i:(i.reload(),setattr(i.colorspace_settings,'name',cs),i)[-1])(bpy.data.images.load(p,check_existing=True)); T=lambda p,cs='sRGB':(lambda x:(setattr(x,'image',I(p,cs)),x)[-1])(nt.nodes.new('ShaderNodeTexImage'))
    a=T(c[0])
    if len(c)>1: b=T(c[1]); x=nt.nodes.new('ShaderNodeMix'); x.data_type='RGBA'; x.name='scream'; x.inputs[0].default_value=0; nt.links.new(a.outputs[0],x.inputs[6]); nt.links.new(b.outputs[0],x.inputs[7]); nt.links.new(x.outputs[2],bsdf(m).inputs['Base Color'])
    else: nt.links.new(a.outputs[0],bsdf(m).inputs['Base Color'])
    n=T(nm,'Non-Color'); w=nt.nodes.new('ShaderNodeNormalMap'); w.inputs[0].default_value=ns; nt.links.new(n.outputs[0],w.inputs[1]); nt.links.new(w.outputs[0],bsdf(m).inputs['Normal']); return m
def nmap(im,k,name):
    l=im.mean(2); l=l-blur(l,6); gy,gx=np.gradient(l); n=np.stack([-gx*k,gy*k,np.ones_like(gx)],2); n/=np.linalg.norm(n,axis=2,keepdims=True); img.save(TEX+'/'+name,n*.5+.5)
nmap(scrT*.5+calmT*.5,9,'Lady_Face_Normal.png'); nmap(bodyT,7,'Lady_Body_Normal.png')
me.materials.clear(); me.materials.append(texmat('Lady face',[TEX+'/Lady_Face_Calm.png',TEX+'/Lady_Face_Scream.png'],TEX+'/Lady_Face_Normal.png',.52)); me.materials.append(texmat('Lady body',[TEX+'/Lady_Body.png'],TEX+'/Lady_Body_Normal.png',.58)); me.polygons.foreach_set('material_index',(~face).astype(int))
for o in(L1,L2): bpy.data.objects.remove(o)
hi.hide_render=True; bpy.ops.wm.save_as_mainfile(filepath=DATA+'/s4_skin.blend'); lap('saved')
exec(open(HERE+'/look_face.py').read())
