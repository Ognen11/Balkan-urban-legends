"""Stage 3: teeth, gums, tongue and eyes. Teeth are the CC0 jaw from the Blender Studio bundle, set to plates 01, 02 and 06.
blender -b data/s2_face.blend --python stage3_mouth.py  -> data/s3_mouth.blend"""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from common import *
import bmesh, json
hi=bpy.data.objects['Body L2']; rig=bpy.data.objects['DancingLadyRig']; J=json.loads(rig['jaw_poses']); rng=np.random.default_rng(11); sc=bpy.context.scene
for n in('Teeth upper','Teeth lower','Tongue','Eyes'):
    if n in bpy.data.objects: bpy.data.objects.remove(bpy.data.objects[n])
with bpy.data.libraries.load(BUNDLE) as (a,b): b.objects=['Jaw - Realistic']
jo=b.objects[0]; P=co(jo); Fc=[tuple(p.vertices) for p in jo.data.polygons]; E=edges(jo.data); lab=np.arange(len(P))
while True:
    n=lab.copy(); np.minimum.at(n,E[:,0],lab[E[:,1]]); np.minimum.at(n,E[:,1],lab[E[:,0]])
    if (n==lab).all(): break
    lab=n
teeth=[l for l in np.unique(lab) if l]; isup={l:P[lab==l][:,2].max()>.0056 for l in teeth}
row2z=lambda r:EYE_Z-(r-483)*HEAD['spx']; col2y=lambda c:(c-627)*HEAD['spx']+HEAD['cx']
S=np.array([1.02,.98,1.0]); X0=(632-627)*HEAD['spx']+HEAD['cx']
up0=np.array([X0,col2y(312)+.0336*S[1],row2z(781)+.0019*S[2]])
# the lower row is placed where the scream needs it and carried back through the jaw
d,t=J['Scream']; a=np.radians(d); R=np.array([[1,0,0],[0,np.cos(a),-np.sin(a)],[0,np.sin(a),np.cos(a)]]); jb=np.array(rig.data.bones['Jaw'].head_local); T=jb-R@jb+np.array(t)
want=np.array([X0,col2y(372),row2z(970)]); back=R.T@(want-T); lo0=back-np.array([0,-.0307,-.001])*S
print('upper origin',up0.round(4),'lower origin',lo0.round(4),'difference mm',((lo0-up0)*1000).round(1))
lo0[1]+=.0022; lo0[2]=min(lo0[2],up0[2]+.0032)
print('lower origin used',lo0.round(4))
Q=P*S; Q[P[:,2]>.0056,0]*=.95; out={True:dict(v=[],f=[],uv=[],c=[]),False:dict(v=[],f=[],uv=[],c=[])}
def add(D,V,F,UV):
    k=len(D['v']); D['v']+=V.tolist(); D['f']+=[tuple(i+k for i in f) for f in F]; D['uv']+=UV.tolist()
def subd(V,F,n=1):
    m=bpy.data.meshes.new('t'); m.from_pydata(V.tolist(),[],F); o=bpy.data.objects.new('t',m); sc.collection.objects.link(o); s=o.modifiers.new('s','SUBSURF'); s.levels=n; dg=bpy.context.evaluated_depsgraph_get(); e=o.evaluated_get(dg).to_mesh()
    a=np.empty(len(e.vertices)*3); e.vertices.foreach_get('co',a); f=[tuple(p.vertices) for p in e.polygons]; o.evaluated_get(dg).to_mesh_clear(); bpy.data.objects.remove(o); return a.reshape(-1,3),f
for k,l in enumerate(teeth):
    i=np.where(lab==l)[0]; m={v:q for q,v in enumerate(i)}; V=Q[i].copy(); F=[tuple(m[v] for v in f) for f in Fc if f[0] in m]; c=V.mean(0); u=isup[l]
    if abs(c[0])<.027: V,F=subd(V*1.0,F); V=c+(V-c)*[1.05,1.05,1.03]
    th=np.arctan2(c[0],.030-c[1]); tx=np.array([np.cos(th),np.sin(th),0]); ty=np.array([-np.sin(th),np.cos(th),0]); L=(V-c)@np.stack([tx,ty,[0,0,1]],1)
    w=.35 if abs(c[0])<.006 else .8       # crooked, the middle pair least
    r=np.radians(rng.normal(0,[4*w,5*w,3.5*w])); L=L*(1+rng.normal(0,.035,3)*[1,1,1.4])
    for ax,an in zip((0,2,1),r):
        q=[j for j in range(3) if j!=ax]; L[:,q]=L[:,q]@np.array([[np.cos(an),np.sin(an)],[-np.sin(an),np.cos(an)]])
    V=c+L@np.stack([tx,ty,[0,0,1]])+rng.normal(0,[.0002,.0004,.0004])*w
    h=(L[:,2]-L[:,2].min())/np.ptp(L[:,2]); h=h if u else 1-h; uu=.5+np.clip(L[:,0]/np.ptp(L[:,0]),-.5,.5)*.86
    cell=k%14; UV=np.stack([(cell+uu)/14,.5+.25*(k//14)+.25*(.05+.9*h)],1); add(out[u],V,F,UV)
# gums and palate, cut into an upper and a lower part
sh=np.where(lab==0)[0]; cen=np.array([Q[list(f)].mean(0) if f[0] in set(sh[:0]) or lab[f[0]]==0 else [9,9,9] for f in Fc]); mid=lambda y:np.interp(y,[-.034,.01,.03],[.0005,.0042,.011])
for u in(True,False):
    s_=(cen[:,0]<8)&((cen[:,2]>mid(cen[:,1])) if u else (cen[:,2]<mid(cen[:,1])))&(cen[:,1]<.030); F=[Fc[i] for i in np.where(s_)[0]]; i=np.unique(np.concatenate(F)); m={v:q for q,v in enumerate(i)}; V=Q[i]; F=[tuple(m[v] for v in f) for f in F]
    if not u: V[:,2]-=.008*ss(.0045,.009,V[:,1]+.0345-.0011*(np.abs(V[:,0])/.01)**2)*(V[:,2]>-.02)*(np.abs(V[:,0])<.019)      # floor of the mouth, under the tongue
    V,F=subd(V,F); UV=np.stack([.02+.46*(V[:,0]+.04)/.08,.02+.46*(V[:,1]+.036)/.08],1); 
    side=ss(.004,.012,np.abs(V[:,2]-mid(V[:,1])))*0; add(out[u],V,F,UV)
# tongue: rests behind the lower row and rises to the throat
nu,nv=21,18; g=[]; uv=[]
for j in range(nv):
    v=j/(nv-1); y=-.0245+.050*v; w=.0205*np.sqrt(np.clip(1-(1-min(v/.45,1))**2.4,0.0,1))+.0008; top=-.0005+.0075*ss(0,.35,v)+.012*v**1.6-.003*(1-ss(0,.12,v))
    for q in range(nu):
        th=np.pi*q/(nu-1); x=-np.cos(th); zc=np.sin(th)**.75; g.append([w*x,y,top-.013*(1-zc)-.0018*np.exp(-(x/.12)**2)*ss(.05,.3,v)]); uv.append([.52+.46*q/(nu-1),.02+.46*v])
g=np.array(g); g[:,:]+=rng.normal(0,.00012,g.shape); F=[(j*nu+q,j*nu+q+1,(j+1)*nu+q+1,(j+1)*nu+q) for j in range(nv-1) for q in range(nu-1)]; tv,_=g,None
F.append(tuple(range(nu-1,-1,-1))); add(out[False],g*S,F,np.array(uv))
# one picture for teeth, gums and tongue
N=1024; Y,X=np.mgrid[0:N,0:N]; V_=1-(Y+.5)/N; U_=(X+.5)/N
def noise(sx,sy,seed,amp=1):
    r=np.random.default_rng(seed).normal(0,1,(N//sy+3,N//sx+3)); fy=Y/sy; fx=X/sx; iy=fy.astype(int); ix=fx.astype(int); ty=fy-iy; tx=fx-ix; tx=tx*tx*(3-2*tx); ty=ty*ty*(3-2*ty)
    return amp*((r[iy,ix]*(1-tx)+r[iy,ix+1]*tx)*(1-ty)+(r[iy+1,ix]*(1-tx)+r[iy+1,ix+1]*tx)*ty)
h=((V_-.5)%.25)/.25; h=np.clip((h-.05)/.9,0,1); cell=(U_*14).astype(int)+14*(V_>.75); tint=np.random.default_rng(4).normal(0,1,28)[cell]
base=np.array([.60,.53,.44]); root=np.array([.44,.31,.19]); tipc=np.array([.60,.56,.49]); q=ss(.45,1,h)[...,None]; tc=base*(1-q)+root*q; q=ss(.22,0,h)[...,None]*.6; tc=tc*(1-q)+tipc*q; tc*=(1+.06*tint+.05*noise(5,60,1)+.05*noise(24,24,2))[...,None]
sp=ss(1.0,2.6,noise(3,14,3)+.8*noise(18,40,4)+.6*h)[...,None]*.5; tc=tc*(1-sp)+np.array([.30,.17,.08])*sp; cr=ss(1.6,2.6,np.abs(noise(2,90,6)))[...,None]*.3; tc*=1-cr
gum=np.array([.30,.095,.115])*(1+.16*noise(40,40,7)+.10*noise(9,9,8))[...,None]; gum=gum*(1-.35*ss(.8,2,noise(16,16,9))[...,None])*(1-.93*ss(.14,.33,V_)[...,None])
ton=np.array([.30,.125,.145])*(1+.10*noise(50,50,10)+.16*noise(4,4,12))[...,None]*(1-.9*ss(.10,.42,V_)[...,None])
col=np.where((V_>.5)[...,None],tc,np.where((U_<.5)[...,None],gum,ton)); hgt=np.where(V_>.5,.25*noise(5,60,1)+.3*sp[...,0],np.where(U_<.5,.8*noise(9,9,8)+.6*noise(40,40,7),1.3*noise(4,4,12)))
gy,gx=np.gradient(hgt); nrm=np.stack([-gx,gy,np.full_like(gx,1.6)],2); nrm/=np.linalg.norm(nrm,axis=2,keepdims=True)
img.save(TEX+'/Lady_Teeth.png',np.clip(col*.9,0,1)); img.save(TEX+'/Lady_Teeth_Normal.png',nrm*.5+.5)
def texmat(name,c,nm=None,rough=.3,spec=.5,ns=.6):
    m=mat(name,(.5,.5,.5),rough,spec); nt=m.node_tree
    for n in[n for n in nt.nodes if n.type in('TEX_IMAGE','NORMAL_MAP')]: nt.nodes.remove(n)
    t=nt.nodes.new('ShaderNodeTexImage'); t.image=bpy.data.images.load(c,check_existing=True); t.image.reload(); nt.links.new(t.outputs[0],bsdf(m).inputs['Base Color'])
    if nm:
        t=nt.nodes.new('ShaderNodeTexImage'); t.image=bpy.data.images.load(nm,check_existing=True); t.image.reload(); t.image.colorspace_settings.name='Non-Color'; q=nt.nodes.new('ShaderNodeNormalMap'); q.inputs[0].default_value=ns; nt.links.new(t.outputs[0],q.inputs[1]); nt.links.new(q.outputs[0],bsdf(m).inputs['Normal'])
    return m
mt=texmat('Lady teeth',TEX+'/Lady_Teeth.png',TEX+'/Lady_Teeth_Normal.png',.3,.4)
def build(name,V,F,UV,m,bone):
    me=bpy.data.meshes.new(name); me.from_pydata(np.asarray(V).tolist(),[],F); o=bpy.data.objects.new(name,me); sc.collection.objects.link(o); l=me.uv_layers.new(name='UVMap')
    for i,lp in enumerate(me.loops): l.data[i].uv=UV[lp.vertex_index]
    for p in me.polygons: p.use_smooth=True
    me.materials.append(m); o.parent=rig; g=o.vertex_groups.new(name=bone); g.add(range(len(V)),1.0,'REPLACE'); o.modifiers.new('Armature','ARMATURE').object=rig; print(name,len(V),'verts',sum(len(f)-2 for f in F),'tris'); return o
build('Teeth upper',np.array(out[True]['v'])+up0,out[True]['f'],out[True]['uv'],mt,'Head'); build('Teeth lower',np.array(out[False]['v'])+lo0,out[False]['f'],out[False]['uv'],mt,'Jaw')
# ---------------------------------------------------------------- eyes: milky, no iris, thin veins at the rim
N=512; yy,xx=np.mgrid[0:N,0:N]; u=(xx+.5)/N*2-1; v=1-(yy+.5)/N*2; r=np.hypot(u,v); Y,X=yy,xx
eye=np.array([.62,.64,.67])*np.ones((N,N,1)); q=ss(.30,.75,r)[...,None]; eye=eye*(1-q)+np.array([.60,.56,.56])*q; q=ss(.62,.95,r)[...,None]; eye=eye*(1-q)+np.array([.42,.24,.25])*q
eye*=(1+.045*noise(60,60,21)+.025*noise(20,20,22))[...,None]; eye+=.05*np.exp(-((r-.30)/.07)**2)[...,None]*np.array([.6,.8,1.]); vein=np.zeros((N,N)); rg=np.random.default_rng(8)
for k in range(46):
    an=rg.uniform(0,2*np.pi); rr=rg.uniform(.9,1.0); a=an; w=rg.uniform(.5,1.2)
    while rr>rg.uniform(.42,.62):
        x=int((rr*np.cos(a)+1)/2*N); y=int((1-rr*np.sin(a))/2*N); a+=rg.normal(0,.035); rr-=.006
        if 1<x<N-2 and 1<y<N-2: vein[y-1:y+2,x-1:x+2]=np.maximum(vein[y-1:y+2,x-1:x+2],w*(.25+.75*(rr-.4)/.6)*np.array([[.3,.6,.3],[.6,1,.6],[.3,.6,.3]]))
q=np.clip(vein,0,1)[...,None]*.6; eye=eye*(1-q)+np.array([.40,.07,.08])*q; eye*=(1-.62*ss(.10,.50,v)-.22*ss(-.22,-.5,v))[...,None]*(1-.45*ss(.45,.85,np.abs(u)))[...,None]; img.save(TEX+'/Lady_Eye.png',np.clip(eye*1.02,0,1))      # shade from the lids
me_=texmat('Lady eyes',TEX+'/Lady_Eye.png',None,.12,.5); V=[];F=[];UV=[]; ER=.0129*1.1366
for s in'LR':
    e=bpy.data.objects['EyeTmp.'+s]; c=np.array(e.location); e.hide_render=True; k=len(V); ns_,nr=28,12
    V.append(c+[0,-ER,0]); UV.append([.5,.5])
    for i in range(1,nr+1):
        ph=np.pi*.62*i/nr
        for j in range(ns_): t_=2*np.pi*j/ns_; V.append(c+ER*np.array([np.sin(ph)*np.cos(t_),-np.cos(ph),np.sin(ph)*np.sin(t_)])); rr=min(ph/(np.pi/2),1)*.97; UV.append([.5+.5*rr*np.cos(t_)*(1 if s=='L' else -1),.5+.5*rr*np.sin(t_)])
    F+=[(k,k+1+j,k+1+(j+1)%ns_) for j in range(ns_)]+[(k+1+(i-1)*ns_+j,k+1+i*ns_+j,k+1+i*ns_+(j+1)%ns_,k+1+(i-1)*ns_+(j+1)%ns_) for i in range(1,nr) for j in range(ns_)]
o=build('Eyes',V,F,UV,me_,'Head'); bm=bmesh.new(); bm.from_mesh(o.data)
for f in bm.faces:
    c=f.calc_center_median(); s='L' if c.x>0 else 'R'
    if f.normal.dot(c-bpy.data.objects['EyeTmp.'+s].location)<0: f.normal_flip()
bm.to_mesh(o.data); bm.free()
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(DATA,'s3_mouth.blend'))
exec(open(os.path.join(HERE,'look_face.py')).read())
