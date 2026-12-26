"""Stage 2: her face. Neutral fitted to plate 08, the snarl to its middle face, the scream to plates 01 and 02.
blender -b data/s1_body.blend --python stage2_face.py [-- fast]  -> data/s2_face.blend
Shape keys: Snarl and Scream. They are correctives on top of the Jaw bone, so jaw and shape have to be keyed together."""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from common import *
from mathutils.bvhtree import BVHTree
import json
fast='fast' in sys.argv
hi=bpy.data.objects['Body L2']; rig=bpy.data.objects['DancingLadyRig']; me=hi.data
# the base mouth is a shallow pocket: cut it out and keep its rim, a deeper one is built from the rim below
import bmesh
uv=me.uv_layers[0].data; cen=np.array([np.mean([uv[l].uv[:] for l in p.loop_indices],0) for p in me.polygons]); tile=np.floor(cen[:,0])+10*np.floor(cen[:,1])
bm=bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table(); mf=[bm.faces[i] for i in np.where(np.isin(tile,(1,21)))[0]]
bmesh.ops.delete(bm,geom=mf,context='FACES'); bmesh.ops.delete(bm,geom=[v for v in bm.verts if not v.link_faces],context='VERTS'); bm.verts.index_update()
be=[e for e in bm.edges if e.is_boundary]; nx={}
for e in be:
    a,b=[v.index for v in e.verts]; nx.setdefault(a,[]).append(b); nx.setdefault(b,[]).append(a)
RIM=[be[0].verts[0].index]; prev=None
while True:
    n=[q for q in nx[RIM[-1]] if q!=prev]; prev=RIM[-1]
    if n[0]==RIM[0] or len(RIM)>len(nx): break
    RIM.append(n[0])
print('mouth rim',len(RIM),'of',len(nx)); bm.to_mesh(me); bm.free(); RIM=np.array(RIM)
P=co(hi); W,N=weights(hi); W0=W.copy()
EYE={s:np.array(bpy.data.objects['EyeTmp.'+s].location) for s in'LR'}; ER=.0129*1.1366
F=[tuple(p.vertices) for p in me.polygons]
sm=Smooth(me); M=632
e_=np.exp(-((P[:,1]-.028)/.03)**2-((P[:,2]-1.555)/.045)**2)*ss(.062,.078,np.abs(P[:,0])); P[:,1]+=.010*e_      # the plates' ears sit further back
px=lambda off,row:px2w([(M+off,row)])[0]
ycol=lambda c:(c-627)*HEAD['spx']+HEAD['cx']          # profile plate column -> y
hd=np.where(P[:,2]>1.36)[0]; hd=hd[np.abs(P[hd,0])<.16]
def pick(P,pts):
    """Front-most vertex at each (offset,row)."""
    out=[]
    for off,row in pts:
        d=np.linalg.norm(P[hd][:,[0,2]]-px(off,row),axis=1)+.25*np.maximum(P[hd,1],-.3); r=np.linalg.norm(P[hd][:,[0,2]]-px(off,row),axis=1)
        out.append(hd[np.argmin(np.where(r<max(.0018,r.min()+.0006),d,9))])
    return np.array(out)
def rbf(S,D,X,c=.006):
    k=lambda A,B:np.sqrt(((A[:,None]-B[None])**2).sum(2)+c*c)
    n=len(S);Q=np.c_[np.ones(n),S];A=np.block([[k(S,S)-1e-5*np.eye(n)*0,Q],[Q.T,np.zeros((4,4))]]);C=np.linalg.lstsq(A,np.r_[D,np.zeros((4,D.shape[1]))],rcond=None)[0]
    out=np.zeros((len(X),D.shape[1]))
    for i in range(0,len(X),20000): out[i:i+20000]=k(X[i:i+20000],S)@C[:n]+np.c_[np.ones(len(X[i:i+20000])),X[i:i+20000]]@C[n:]
    return out
def both(L): return L+[tuple([(-a[0],*a[1:]) if isinstance(a,tuple) else a for a in p]) for p in L if p[0][0]]
rng=np.random.default_rng(3)
def fit(P,L,anchor,gain=1.0,ygain=1.0,ref=None):
    """L: ((off,row) on `ref`, (off,row[,profile col]) wanted). anchor: indices that stay."""
    L=both(L); R=P if ref is None else ref; idx=pick(R,[l[0] for l in L]) if len(L[0])<3 else np.array([l[2] for l in L])
    A=np.r_[idx,anchor]; T=P[A].copy(); has=np.ones(len(A),bool)
    for i,l in enumerate(L):
        d=px(*l[1][:2])-px(*l[0]) + (R[idx[i]][[0,2]]-0) - 0 if False else px(*l[1][:2])+(R[idx[i]][[0,2]]-px(*l[0]))
        T[i,[0,2]]=d
        if len(l[1])>2: T[i,1]=P[idx[i],1]+(ycol(l[1][2])-P[idx[i],1])*ygain
        else: has[i]=False
    _,u=np.unique(A,return_index=True); Q=P.copy()
    d=rbf(P[A[u]],(T-P[A])[u][:,[0,2]],P[hd]); Q[hd,0]+=d[:,0]*gain; Q[hd,2]+=d[:,1]*gain
    v=u[has[u]]; Q[hd,1]+=rbf(P[A[v]],(T-P[A])[v][:,[1]],P[hd])[:,0]*gain
    return Q
def lids(P0,Q):
    """Lids slide over the eyeball at the distance they had."""
    for c in EYE.values():
        d0=np.linalg.norm(P0-c,axis=1); w=(1-ss(ER+.003,ER+.010,d0))*(P0[:,1]<c[1]+.004); v=Q-c; r=np.linalg.norm(v,axis=1); Q=Q+v*((np.maximum(d0,ER+.0004)/np.maximum(r,1e-6)-1)*w)[:,None]
    return Q
# anchors: skull, nape, lower neck and shoulders
anc=lambda P:hd[((P[hd,2]>1.655)|(P[hd,1]>.055)|(P[hd,2]<1.40))]
def some(i,n): return rng.choice(i,min(n,len(i)),replace=False)
# ---------------------------------------------------------------- neutral
EY=[((74,497),(64,501)),((197,488),(199,489)),((141,458),(131,460)),((141,445),(131,449)),((143,505),(134,506)),((105,466),(97,470)),((172,464),(168,466)),((105,503),(98,506)),((175,500),(168,502))]
LN=EY+[((0,640),(0,664)),((0,605),(0,618)),((71,630),(70,642)),((38,643),(33,664)),((58,660),(56,680)),((0,735),(0,745)),((30,733),(28,739)),((0,757),(0,770)),((50,758),(52,768)),((96,765),(103,775)),
    ((0,796),(0,812)),((50,790),(52,806)),((0,850),(0,872)),((0,905),(0,936)),((90,890),(90,918)),((160,860),(160,880)),((218,815),(222,822)),((255,750),(255,750)),((270,690),(268,690)),((262,600),(262,600)),
    ((150,700),(150,705)),((0,480),(0,480)),((0,400),(0,400)),((120,400),(120,400)),((230,400),(230,400)),((0,300),(0,300)),((150,300),(150,300)),((160,580),(160,580))]
ear=hd[(np.abs(P[hd,0])>.075)&(P[hd,2]>1.52)&(P[hd,2]<1.60)]
Nn=lids(P,fit(P,LN,some(anc(P),160)))
# mouth: upper and lower lip, the bag inside follows whichever it hangs from
line=lambda x:np.interp(np.abs(x)/HEAD['spx'],[0,52,103,140],[EYE_Z-(r-483)*HEAD['spx'] for r in(770,768,775,790)])
lipz=line(Nn[:,0]); dz=Nn[:,2]-lipz; ax=np.abs(Nn[:,0])/HEAD['spx']
tree=BVHTree.FromPolygons([Vector(p) for p in Nn],F)
front=np.zeros(len(P),bool)
box=hd[(ax[hd]<150)&(np.abs(dz[hd])<.03)&(Nn[hd,1]<-.03)]
for i in box:
    q=Vector(Nn[i])+Vector((0,-.0008,0)); front[i]=tree.ray_cast(q,Vector((0,-1,0)),.2)[0] is None
tmj=np.array([.016,1.553])
# jaw weight: 1 on the chin, 0 above the line from the lip corner to the ear, free in between
z_top=EYE_Z-(700-483)*HEAD['spx']; y=Nn[:,1]; z=Nn[:,2]
inbag=np.zeros(len(P),bool); inbag[box]=~front[box]
edge_line=np.interp(y,[-.08,-.045,.016],[EYE_Z-(775-483)*HEAD['spx'],EYE_Z-(775-483)*HEAD['spx'],1.548])
Jw=np.full(len(P),np.nan)
face=np.zeros(len(P),bool); face[hd]=True; face&=~inbag
Jw[~face&~inbag]=0
Jw[face&(z>edge_line+np.interp(ax,[0,80,103,150,260],[.0006,.001,.012,.022,.022]))]=0
low=face&(z<edge_line-np.interp(ax,[0,80,103,150,260],[.0006,.001,.012,.024,.03]))
jawbone=low&(y<.02)&(z>np.interp(y,[-.08,-.03,.02],[1.452,1.462,1.505]))
Jw[jawbone]=1
Jw[face&(z<1.425)]=0; Jw[(y>.045)&~inbag]=0
rx=Nn[RIM,0]; a,b=int(np.argmax(rx)),int(np.argmin(rx)); n=len(RIM); k=np.arange(n); half=(k-a)%n<=(b-a)%n; up=half if Nn[RIM[half],2].mean()>Nn[RIM[~half],2].mean() else ~half
print('rim x',rx.min(),rx.max(),'z up/low',Nn[RIM[up],2].mean(),Nn[RIM[~up],2].mean(),'y',Nn[RIM,1].min(),Nn[RIM,1].max())
Jw[RIM]=np.where(up,0.,1.); ends=np.abs(rx)>np.abs(rx).max()-.004; Jw[RIM[ends]]=np.nan
ring=np.full(len(P),99); ring[RIM]=0; side=np.zeros(len(P)); side[RIM]=np.where(up,1,-1); E_=np.r_[edges(me),edges(me)[:,::-1]]
for r in range(1,26):
    m_=(ring[E_[:,0]]==r-1)&(ring[E_[:,1]]==99); acc=np.bincount(E_[m_,1],side[E_[m_,0]],len(P)); nw=np.unique(E_[m_,1]); ring[nw]=r; side[nw]=np.where(acc[nw]>=0,1,-1)
lipz_=(ring<8)&(ax<92); Jw[lipz_]=np.where(side[lipz_]>0,0.,1.)
free=np.isnan(Jw); Jw[free]=.4
Jw=sm(Jw,120 if fast else 700,free); Jw=np.where(free|inbag,Jw,sm(Jw,2)); Jw=np.clip(Jw,0,1)
print('jaw verts',(Jw>.5).sum(),'bag',inbag.sum(),'free',free.sum())
# close the lips: the lowest upper-lip point meets the highest lower-lip point at every x
def lip_edge(Q,sd,x,w=.0016):
    c=np.where((ring<14)&(side==sd)&(np.abs(Q[:,0]-x)<w))[0]; return c[np.argmin(Q[c,2]*sd)]
xs=np.linspace(-98,98,29)*HEAD['spx']
for it in range(3):
    U=np.array([Nn[lip_edge(Nn,1,x),2] for x in xs]); L_=np.array([Nn[lip_edge(Nn,-1,x),2] for x in xs]); g_=U-L_; print('lip gap mm',(g_[::4]*1000).round(2))
    if it==2: break
    tgt=line(xs); mu=np.convolve(np.pad(tgt-U,2,'edge'),np.ones(5)/5,'valid'); ml=np.convolve(np.pad(tgt-L_,2,'edge'),np.ones(5)/5,'valid'); f_=np.exp(-(ring/11.)**2); f_[ring>25]=0
    Nn[:,2]+=f_*np.where(side>0,np.interp(Nn[:,0],xs,mu)-.0002,np.interp(Nn[:,0],xs,ml)+.0002)*(side!=0)
# ---------------------------------------------------------------- jaw bone poses
JB=np.array(rig.data.bones['Jaw'].head_local)
def jaw(deg,t):
    a=np.radians(deg); R=np.array([[1,0,0],[0,np.cos(a),-np.sin(a)],[0,np.sin(a),np.cos(a)]]); return R,JB-R@JB+np.array(t)
def skin(P,R,t): return P+Jw[:,None]*((P@R.T+t)-P)
JAW={'Snarl':(6.5,(0,-.001,-.003)),'Scream':(33,(0,-.004,-.010))}
def corrective(T,R,t):
    A=(1-Jw)[:,None,None]*np.eye(3)+Jw[:,None,None]*R; return np.linalg.solve(A,(T-Jw[:,None]*t)[...,None])[...,0]
def ridge(Q,curve,amp,wid,side=0):
    """Raise (or cut) the skin along a front-plate polyline [(off,row)]."""
    nr=np.zeros((len(me.polygons)*3,)); m2=me; setco(hi,Q); nn=np.empty(len(Q)*3); me.vertices.foreach_get('normal',nn); nn=nn.reshape(-1,3)
    C=np.array(curve,float); t=np.linspace(0,1,60); s=np.linspace(0,1,len(C)); C=np.c_[np.interp(t,s,C[:,0]),np.interp(t,s,C[:,1])]; fade=np.sin(np.pi*np.clip(t,.02,.98))**.6
    q=w2px(Q[:,[0,2]])-[M,0]; out=Q.copy()
    for sg in(1,-1):
        d=np.linalg.norm(q[hd][:,None]*[sg,1]-C[None],axis=2); j=d.argmin(1); w=np.zeros(len(Q)); w[hd]=np.exp(-(d.min(1)/wid)**2)*fade[j]*ss(0,.35,-nn[hd,1])*front_face[hd]
        out+=nn*(amp*sm(w,12 if wid>20 else 2))[:,None]
    return out
front_face=~inbag&(Nn[:,1]<.03)
def mir(i):
    q=Nn[i]*[-1,1,1]; c=hd[np.abs(Jw[hd]-Jw[i])<.3]; return c[np.argmin(((Nn[c]-q)**2).sum(1))]
LO_=np.array([0,16,32,48,64,78,90]); UP=[lip_edge(Nn,1,px(o,770)[0]) for o in LO_]; LO=[lip_edge(Nn,-1,px(o,770)[0]) for o in LO_]
def oval(U,C,D):
    """Spline through upper edge, corner, lower edge; targets for the lip points above and below."""
    K=np.array([(-U[1][0],U[1][1])]+[u[:2] for u in U]+[C]+[d[:2] for d in D[::-1]]+[(-D[1][0],D[1][1])],float); t=np.r_[-34,0,34,66,87,103,119,140,172,206,240]
    def f(x):
        i=int(np.clip(np.searchsorted(t,x)-1,1,len(t)-3)); h=(x-t[i])/(t[i+1]-t[i]); m0=(K[i+1]-K[i-1])/(t[i+1]-t[i-1])*(t[i+1]-t[i]); m1=(K[i+2]-K[i])/(t[i+2]-t[i])*(t[i+1]-t[i])
        return (2*h**3-3*h*h+1)*K[i]+(h**3-2*h*h+h)*m0+(-2*h**3+3*h*h)*K[i+1]+(h**3-h*h)*m1
    a=[tuple(f(o)) for o in LO_]; b=[tuple(f(206-o)) for o in LO_]
    if len(U[0])>2: a[0]+=(U[0][2],)
    if len(D[0])>2: b[0]+=(D[0][2],)
    return a,b
def shape(name,L,U,D,ygain):
    R,t=jaw(*JAW[name]); T0=skin(Nn,R,t)
    idx=pick(Nn,[l[0] for l in L]); LL=[]; lips=set(UP)|set(LO)
    for l,i in zip(L,idx):
        if i in lips: print('  dropped',l)
        else: LL.append((i,l[1]))
    LL+=list(zip(UP,U))+list(zip(LO,D)); full=[]
    for i,g in LL:
        full.append((i,g))
        if abs(g[0])>0: full.append((mir(i),(-g[0],*g[1:])))
    A=[];TT=[];has=[]
    for i,g in full:
        q=T0[i].copy(); q[[0,2]]=px(*g[:2]); has.append(len(g)>2)
        if len(g)>2: q[1]+= (ycol(g[2])-q[1])*ygain
        A.append(i);TT.append(q)
    an=some(hd[(z[hd]>1.655)|(y[hd]>.06)|((z[hd]<1.415)&(y[hd]>-.1))],200); A=np.r_[A,an]; TT=np.r_[np.array(TT),T0[an]]; has=np.r_[has,np.ones(len(an),bool)]
    _,u=np.unique(A,return_index=True); Q=T0.copy(); S=T0[A]
    d=rbf(S[u],(TT-S)[u][:,[0,2]],T0[hd]); v=u[has[u]]; Q[hd,1]+=rbf(S[v],(TT-S)[v][:,[1]],T0[hd])[:,0]; Q[hd,0]+=d[:,0];Q[hd,2]+=d[:,1]
    k_=np.zeros(len(P)); k_[hd]=1; k_=sm(k_*ss(12,24,ring)*ss(EYE_Z-.07,EYE_Z-.10,z)*ss(1.40,1.42,z),6); mv=Q-Nn; Q=Q+(sm(mv,40)-mv)*k_[:,None]      # no steps under the chin
    Q=lids(Nn,Q)
    err=np.linalg.norm(w2px(Q[np.array([i for i,_ in full])][:,[0,2]])-np.array([(M+g[0],g[1]) for _,g in full]),axis=1); print(name,'landmark error px',err.max().round(2),full[int(err.argmax())][1])
    return Q,R,t
LS=[((64,501),(68,498)),((199,489),(205,488)),((131,460),(134,457)),((131,449),(134,446)),((134,506),(136,506)),((97,470),(100,468)),((168,466),(171,463)),((98,506),(101,505)),((168,502),(172,502)),
    ((0,664),(0,640,262)),((0,618),(0,608,247)),((70,642),(80,628)),((33,664),(40,632)),((56,680),(68,655)),((0,700),(0,672)),
    ((0,745),(0,697,303)),((28,739),(30,696)),((60,749),(68,704)),((85,760),(97,730)),((103,775),(116,860,447)),
    ((0,812),(0,1046,366)),((52,806),(60,1034)),((82,795),(100,975)),((0,872),(0,1080,388)),((0,930),(0,1130,420)),((60,925),(56,1125)),((100,910),(98,1097)),((160,880),(150,1040)),((205,840),(190,970)),((235,800),(228,880)),((258,740),(258,770)),((268,690),(270,700)),
    ((179,750),(196,795)),((150,700),(155,725)),((130,790),(135,880)),((160,580),(158,570)),((262,600),(265,600)),
    ((0,480),(0,478,335)),((60,440),(55,436)),((130,420),(130,418)),((0,400),(0,400,342)),((0,300),(0,300,364)),((150,300),(150,300)),((230,400),(230,400))]
SU=[(0,722,309),(34,724),(70,733),(94,762)]; SD=[(0,1006,372),(34,1004),(66,990),(90,955)]
Sc,Rs,ts=shape('Scream',LS,*oval(SU,(116,860),SD),.8)
LM=[((64,501),(66,500)),((199,489),(203,489)),((131,460),(133,460)),((131,449),(133,449)),((134,506),(135,506)),((97,470),(99,470)),((168,466),(170,465)),((98,506),(100,506)),((168,502),(170,502)),
    ((0,664),(0,656)),((0,618),(0,612)),((70,642),(75,642)),((33,664),(36,652)),((56,680),(62,668)),((0,700),(0,688)),
    ((0,745),(0,712)),((28,739),(30,707)),((60,749),(64,722)),((103,775),(114,795)),((0,812),(0,868)),((52,806),(58,855)),((0,872),(0,918)),((0,930),(0,982)),((60,925),(60,972)),((100,910),(98,955)),((160,880),(162,900)),((222,822),(224,832)),((255,750),(256,752)),((268,690),(268,690)),
    ((179,750),(194,770)),((150,700),(154,706)),((0,480),(0,480)),((60,440),(56,438)),((130,420),(130,420)),((0,400),(0,400)),((0,300),(0,300)),((150,300),(150,300)),((230,400),(230,400)),((160,580),(160,575)),((262,600),(263,600))]
Sn,Rm,tm=shape('Snarl',LM,*oval([(0,744),(34,746),(66,762),(92,780)],(110,795),[(0,826),(34,824),(66,814),(98,806)]),0)
# creases the plates show
fold=[(66,585),(92,640),(118,690),(130,760),(134,850)]; foldo=[(84,585),(112,640),(138,690),(150,760),(152,850)]
for a,k in(('Sc',1.0),('Sn',.6)):
    Q=Sc if a=='Sc' else Sn
    Q=ridge(Q,fold,-.0022*k,9); Q=ridge(Q,foldo,.0024*k,14); Q=ridge(Q,[(30,455),(26,425),(38,395)],.0022*k,11); Q=ridge(Q,[(10,455),(8,425),(14,400)],-.0016*k,7)
    Q=ridge(Q,[(60,440),(100,428),(150,418)],.0026*k,13); Q=ridge(Q,[(0,462),(26,464)],.0018*k,8)
    if a=='Sc': Q=ridge(Q,[(185,690),(205,740),(200,820)],-.0045,34); Q=ridge(Q,[(170,610),(225,630)],.003,28); Sc=Q
    else: Sn=Q
Nn=ridge(Nn,[(185,660),(195,740)],-.0028,34)
# the thin neck of the plates and its tendons
setco(hi,Nn)
hi.shape_key_add(name='Basis'); 
for n,Q,R,t in(('Snarl',Sn,Rm,tm),('Scream',Sc,Rs,ts)):
    D=corrective(Q,R,t); k=hi.shape_key_add(name=n); setco(hi,D,n); k.value=0; d=np.linalg.norm(D-Nn,axis=1); print(n,'corrective mm max',d.max()*1000)
names=N+['Jaw']; h=N.index('Head'); W=np.c_[W0,np.zeros(len(P))]; nonj=1-Jw; W[:,:-1]*=nonj[:,None]; W[:,-1]=Jw
set_weights(hi,W,names,5)
arm=hi.modifiers.new('Armature','ARMATURE'); arm.object=rig; hi.parent=rig
rig['jaw_poses']=json.dumps(JAW); np.save(DATA+'/jaw_weight.npy',Jw); np.save(DATA+'/rim.npy',RIM)
m=mat('Lady skin',(.62,.6,.62),.6); me.materials.clear(); me.materials.append(m)
for p in me.polygons: p.material_index=0; p.use_smooth=True
# ---------------------------------------------------------------- the inside of the mouth
KB={'Basis':Nn,'Snarl':Sn,'Scream':Sc}; n=len(RIM); cz=EYE_Z-(772-483)*HEAD['spx']
depth=[0,.004,.010,.022,.045,.075,.095]; wx=[0,.45,1,1.05,1,.75,.25]; ux=Nn[RIM,0]/np.abs(Nn[RIM,0]).max(); ang=np.where(up,1,-1)*np.arccos(np.clip(ux,-1,1))
rings=[]
for d,w in zip(depth,wx):
    t=np.stack([.034*np.cos(ang),Nn[RIM,1].mean()+d+.02*(1-np.abs(np.sin(ang)))*0,cz+.027*np.sin(ang)],1); r=Nn[RIM]+[0,d,0]
    rings.append(r+(t-r)*(w if d<.05 else 1)*[1,0,1]*(1 if d<.05 else 1)); 
    if d>.05: c=np.array([0,0,cz-.004]); rings[-1][:,[0,2]]=c[[0,2]]+(t-c)[:,[0,2]]*w
V=np.concatenate(rings); m0=bpy.data.meshes.new('Mouth inside'); K=len(rings)
faces=[(k*n+i,k*n+(i+1)%n,(k+1)*n+(i+1)%n,(k+1)*n+i) for k in range(K-1) for i in range(n)]+[tuple((K-1)*n+i for i in range(n))]
m0.from_pydata(V.tolist(),[],faces); mo=bpy.data.objects.new('Mouth inside',m0); bpy.context.scene.collection.objects.link(mo); mo.parent=rig
bm=bmesh.new(); bm.from_mesh(m0); bmesh.ops.recalc_face_normals(bm,faces=bm.faces); bm.faces.ensure_lookup_table()
if bm.faces[len(faces)-1].normal.y>0: bmesh.ops.reverse_faces(bm,faces=bm.faces)
bm.to_mesh(m0); bm.free()
u_=m0.uv_layers.new(name='UVMap')
for p in m0.polygons:
    p.use_smooth=True
    for l in p.loop_indices: v=m0.loops[l].vertex_index; u_.data[l].uv=((v%n)/n,1-(v//n)/(K-1))
jr=np.tile(Jw[RIM],K); back=np.repeat(ss(.05,.095,np.array(depth)),n); jr=jr*(1-back)+.45*back
mo.shape_key_add(name='Basis')
for nm in('Snarl','Scream'):
    R,t=jaw(*JAW[nm]); T=[]
    for k in range(K):
        o=rings[k]-Nn[RIM]; j=jr[k*n:(k+1)*n][:,None]; T.append(KB[nm][RIM]*(1-back[k*n])+(rings[k]+j*(rings[k]@R.T+t-rings[k]))*back[k*n]+((1-j)*o+j*(o@R.T))*(1-back[k*n]))
    T=np.concatenate(T); A=(1-jr)[:,None,None]*np.eye(3)+jr[:,None,None]*R; D=np.linalg.solve(A,(T-jr[:,None]*t)[...,None])[...,0]
    key=mo.shape_key_add(name=nm); key.data.foreach_set('co',D.astype(np.float32).ravel()); key.value=0
set_weights(mo,np.stack([1-jr,jr],1),['Head','Jaw']); mo.modifiers.new('Armature','ARMATURE').object=rig
g=np.zeros((128,256,3)); v=np.linspace(0,1,128)[:,None,None]; ns=np.random.default_rng(5).normal(0,1,(128,256)); 
for _ in range(3): ns=(ns+np.roll(ns,1,0)+np.roll(ns,-1,0)+np.roll(ns,1,1)+np.roll(ns,-1,1))/3
g[:]=np.array([.36,.09,.11])*(1-ss(.3,.92,v))+np.array([.012,.004,.005]); g*=1+.10*ns[...,None]; img.save(TEX+'/Lady_Mouth.png',g)
mi=mat('Lady mouth',(.1,.02,.02),.7,.12); nt=mi.node_tree; tx=nt.nodes.new('ShaderNodeTexImage'); tx.image=bpy.data.images.load(TEX+'/Lady_Mouth.png'); nt.links.new(tx.outputs[0],bsdf(mi).inputs['Base Color']); m0.materials.append(mi)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(DATA,'s2_face.blend'))
exec(open(os.path.join(HERE,'look_face.py')).read())
