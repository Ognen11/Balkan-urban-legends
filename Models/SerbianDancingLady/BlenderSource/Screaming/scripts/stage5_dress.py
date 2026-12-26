"""Stage 5: the white wrap dress over the real body. Measures come from plates 03, 04 and 05.
blender -b data/s4_skin.blend --python stage5_dress.py  -> data/s5_dress.blend + textures/Lady_Dress*.png"""
import sys,os,time; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from common import *
from raster import *
from mathutils.bvhtree import BVHTree
import bmesh
T0=time.time(); lap=lambda *a:print('[%5.1f]'%(time.time()-T0),*a,flush=True); sc=bpy.context.scene; rig=bpy.data.objects['DancingLadyRig']; g=bpy.data.objects['Lady body']; rng=np.random.default_rng(5)
for n in('Dress',):
    if n in bpy.data.objects: bpy.data.objects.remove(bpy.data.objects[n])
row=lambda r:BODY['cz']-(r-627)*BODY['spx']; col=lambda c:(c-627)*BODY['spx']; bone=lambda n,e='head_local':np.array(getattr(rig.data.bones[n],e))
WZ0,WZ1=row(461),row(436); HEM=row(1122); print('waist',WZ0,WZ1,'hem',HEM)
with bpy.data.libraries.load(DATA+'/s1_body.blend') as (a,b): b.objects=['Body L1']
L=b.objects[0]; me=L.data; P=co(L); W,N=weights(L); uv=np.empty(len(me.loops)*2); me.uv_layers[0].data.foreach_get('uv',uv); uv=uv.reshape(-1,4,2); q=np.array([p.vertices[:] for p in me.polygons]); t=np.floor(uv.mean(1)); t=(t[:,0]+10*t[:,1]).astype(int)
# the plates' shoulders are narrower: arms and their bones move in
IN=.024
bpy.context.view_layer.objects.active=rig; rig.hide_set(False); bpy.ops.object.mode_set(mode='EDIT')
for s in'LR':
    g_=1 if s=='L' else -1; eb=rig.data.edit_bones; mv=[eb['UpperArm.'+s]]+list(eb['UpperArm.'+s].children_recursive); con=[(b,b.use_connect) for b in mv]
    for b in mv: b.use_connect=False
    for b in mv: b.head.x-=IN*g_; b.tail.x-=IN*g_
    eb['Clavicle.'+s].tail=eb['UpperArm.'+s].head
bpy.ops.object.mode_set(mode='OBJECT')
# the plates' waist, hips and arms are thinner than the free body's
def slim(P,W,N):
    z=P[:,2]; j=lambda *n:sum(W[:,N.index(x)] for x in n if x in N); a=np.clip(j('UpperArm.L','UpperArm.R','Forearm.L','Forearm.R','Hand.L','Hand.R')*1.3-.15,0,1); fx=np.interp(z,[.62,.80,.95,1.05,1.12,1.20,1.29,1.40,1.46],[1,.95,.87,.83,.82,.87,.92,.96,1]); fy=np.interp(z,[.62,.80,.95,1.05,1.12,1.20,1.29,1.40],[1,.94,.84,.84,.86,.84,.82,1]); Q=P.copy(); Q[:,0]=P[:,0]*(fx*(1-a)+a); Q[:,1]=-.025+(P[:,1]+.025)*(fy*(1-a)+a); Q[:,0]-=np.sign(P[:,0])*IN*np.maximum(a,.8*ss(.09,.17,np.abs(P[:,0]))*ss(1.20,1.30,z))
    for s in'LR':
        i=(P[:,0]>0)==(s=='L'); h=bone('UpperArm.'+s); e=bone('Forearm.'+s); w_=bone('Hand.'+s)
        for p0,p1 in((h,e),(e,w_)):
            d=p1-p0; l=np.linalg.norm(d); d/=l; t_=(Q-p0)@d; k_=i*a*ss(-.02,.05,t_)*ss(l+.03,l-.03,t_)*(.24 if p0 is h else .16); ax_=p0+np.outer(t_,d); Q=Q+(ax_-Q)*k_[:,None]
    return Q
P=slim(P,W,N); gw,gn=weights(g); g0=co(g); g1=slim(g0,gw,gn)
for kb in g.data.shape_keys.key_blocks: c_=co(g,kb.name); kb.data.foreach_set('co',(c_+g1-g0).astype(np.float32).ravel())
g.data.vertices.foreach_set('co',g1.astype(np.float32).ravel())
# ---------------------------------------------------------------- bodice and sleeves: the body's own surface, loosened
wr={s:bone('Hand.'+s) for s in'LR'}; el={s:bone('Forearm.'+s) for s in'LR'}; sh={s:bone('UpperArm.'+s) for s in'LR'}
cen=P[q].mean(1); arm=np.isin(t,(3,23)); tor=np.isin(t,(10,11,12,30,31,32)); hd=np.isin(t,(0,20))&(cen[:,2]<1.44)&(np.abs(cen[:,0])>.045)
fore=np.isin(t,(2,22))&(cen[:,2]>min(wr['L'][2],wr['R'][2])-.05)&(W[:,[i for i,x in enumerate(N) if x.split('.')[0][-1] in '123' or 'Thumb' in x]].sum(1)[q].max(1)<.12); k=(arm|fore|(tor&(cen[:,2]>WZ0-.012))|hd); f=q[k]; vs,inv=np.unique(f,return_inverse=True); f=inv.reshape(-1,4); V=P[vs]; w=W[vs]; u=uv[k]; tt=t[k]
m=bpy.data.meshes.new('Dress'); m.from_pydata(V.tolist(),[],f.tolist()); sm=Smooth(m); body=BVHTree.FromPolygons([Vector(p) for p in P],q.tolist())
def norm(V,f):
    n=np.cross(V[f[:,2]]-V[f[:,0]],V[f[:,3]]-V[f[:,1]]); o=np.zeros_like(V)
    for i in range(4): np.add.at(o,f[:,i],n)
    return o/np.maximum(np.linalg.norm(o,axis=1,keepdims=True),1e-12)
side=np.where(V[:,0]>0,'L','R'); along=np.zeros(len(V)); axis=np.zeros_like(V); armv=np.zeros(len(V)); armv[np.unique(f[np.isin(tt,(2,3,22,23))])]=1
for s in'LR':
    i=side==s; d=wr[s]-el[s]; ln=np.linalg.norm(d); d/=ln; a_=(V[i]-el[s])@d; d2=el[s]-sh[s]; l2=np.linalg.norm(d2); d2/=l2; up=a_<0; b_=(V[i]-sh[s])@d2; along[i]=np.where(up,np.clip(b_/l2,0,1),1+a_/ln); axis[i]=np.where(up[:,None],sh[s]+np.outer(np.clip(b_,0,l2),d2),el[s]+np.outer(np.maximum(a_,0),d))
along=along*sm(armv,4)
S=V.copy()
S=sm(S,16); sh_=np.exp(-((V[:,2]-1.36)/.07)**2)*ss(.09,.14,np.abs(V[:,0])); S+=(sm(S,40)-S)*sh_[:,None]; tm=ss(1.43,1.38,V[:,2])*ss(WZ1-.01,WZ1+.04,V[:,2])*(along<.02)*ss(.14,.11,np.abs(V[:,0])); S+=(sm(S,130)-S)*(.92*tm)[:,None]
n=norm(V,f); S=S+norm(S,f)*0
blouse=np.exp(-((V[:,2]-WZ1-.035)/.022)**2)*(along<.02); chest=np.exp(-((V[:,2]-1.29)/.07)**2)*(V[:,1]<0); off=.006+.004*chest+.012*np.exp(-((V[:,2]-WZ1)/.03)**2)*(armv<.5)*0+.008*blouse; S=S+norm(S,f)*off[:,None]
for i in range(len(S)):       # never inside her skin
    loc,nn,_,d=body.find_nearest(Vector(S[i])); d=(Vector(S[i])-loc).dot(nn)
    if d<.0045: S[i]=np.array(loc+nn*.0045)
S=sm(S,2)
# sleeves: a loose straight cone from the shoulder that opens into a bell
axis=sm(axis,10)*(along>.05)[:,None]+axis*(along<=.05)[:,None]
r=S-axis; bell=np.interp(along,[0,.25,.8,1.1,1.55,1.80,2.0],[1.0,1.06,1.16,1.28,1.75,2.30,2.7]); sl=ss(.02,.25,along); rl=np.linalg.norm(r,axis=1); Rt=np.interp(along,[0,.3,.8,1.1,1.5,1.8,2.05],[.045,.044,.043,.046,.054,.065,.078]); rn=np.maximum(rl+.003,rl*.12+Rt*.88); S=np.where((armv>0)[:,None]|(along[:,None]>.02),axis+r/np.maximum(rl,1e-4)[:,None]*(rl+(rn-rl)*sl)[:,None],S); S=sm(S,3)
S[:,2]-=.020*ss(1.2,1.95,along)*ss(0,-.03,r[:,2])+.010*ss(1.3,1.95,along)
# gather at the waist
low=ss(WZ1+.10,WZ1,V[:,2])*(along<.02); th=np.arctan2(S[:,0],-S[:,1]); S[:,:2]*=(1+low*.030*np.sin(th*31+1.3*np.sin(3*th)))[:,None]
# creases on the sleeves and the wrap
ph=along*34+2.4*np.sin(np.arctan2(r[:,1],r[:,0])*1+along*5); S+=norm(S,f)*(.0014*np.sin(ph)*np.exp(-((along-1.02)/.22)**2)*(along>0)+.0005*np.sin(ph*.7+2)*(along>.2))[:,None]
# her right panel is pulled across to the left waist: soft creases run with it
dv=np.array([col(700)-col(572),WZ1-row(250)]); dv/=np.linalg.norm(dv); qx=(S[:,0]-col(572))*dv[1]-(S[:,2]-row(250))*dv[0]; qy=(S[:,0]-col(572))*dv[0]+(S[:,2]-row(250))*dv[1]; fr_=ss(.0,-.03,S[:,1]+.03)*(along<.02)*ss(WZ1-.01,WZ1+.02,S[:,2])*ss(1.40,1.34,S[:,2]); S+=norm(S,f)*(fr_*(.0020*np.sin(qx*330+9*np.sin(qy*9))+.0014*np.sin(qx*610+2+7*np.sin(qy*13)))*(.35+.65*ss(.05,.25,qy)))[:,None]
setco_=lambda:m.vertices.foreach_set('co',S.astype(np.float32).ravel()); setco_()
BOX={12:(2.02,1.02,.42,.38),32:(3.02,1.02,.42,.38),2:(2.02,1.44,.62,.54),22:(3.02,1.44,.62,.54),0:(2.68,1.62,.30,.34),20:(3.68,1.62,.30,.34)}
CELL={10:(0,0),30:(1,0),11:(2,0),31:(3,0),3:(0,1),23:(1,1),12:(2,1),32:(3,1),0:(2.70,1.62),20:(3.70,1.62)}
nu=np.empty_like(u)
for x in np.unique(tt):
    cx,cy=CELL.get(x,(0,0)); i=tt==x; z=u[i]-np.floor(u[i].mean(1))[:,None]
    if x in BOX: bx=BOX[x]; pt=np.ptp(z.reshape(-1,2),0); z=(z-z.reshape(-1,2).min(0))*min(bx[2]/pt[0],bx[3]/pt[1]); cx,cy=bx[:2]
    nu[i]=(z+[cx,cy])/4
nu[...,1]=.5+nu[...,1]
m.uv_layers.new(name='UVMap').data.foreach_set('uv',nu.ravel())
ob=bpy.data.objects.new('Dress',m); sc.collection.objects.link(ob); set_weights(ob,w,N,4)
bm=bmesh.new(); bm.from_mesh(m)
sub=[e for e in bm.edges if (e.verts[0].co.z>WZ0-.02)]; bmesh.ops.subdivide_edges(bm,edges=sub,cuts=1,use_grid_fill=True,smooth=.6)
def cut(co_,no,keep):
    """Split along a plane, then drop faces on its positive side where keep says so."""
    gm=[x for x in bm.faces if keep(x.calc_center_median())]; gm=list({e for x in gm for e in x.edges}|{v for x in gm for v in x.verts})+gm
    bmesh.ops.bisect_plane(bm,geom=gm,plane_co=co_,plane_no=no,dist=1e-5)
# neckline: two lines meet under the breastbone, then round behind the neck
A1=(col(572),row(250)); A2=(col(684),row(250)); VB=(col(626),row(332)); front=lambda c:c.y<.012 and abs(c.x)<.14 and c.z>1.24
for A in(A1,A2):
    d=Vector((A[0]-VB[0],0,A[1]-VB[1])); cut(Vector((VB[0],0,VB[1])),Vector((-d.z,0,d.x)),front)
back=lambda c:c.y>=-.012 and abs(c.x)<.14 and c.z>1.33; cut(Vector((0,0,1.418)),Vector((0,-.42,1)),back)
def open_(c):
    if c.y<0 and c.z>VB[1] and abs(c.x)<.13:
        a=(c.z-VB[1])/(A1[1]-VB[1]); return VB[0]+(A1[0]-VB[0])*a<c.x<VB[0]+(A2[0]-VB[0])*a
    return c.y>=0 and c.z-.42*c.y>1.418 and abs(c.x)<.092
bmesh.ops.delete(bm,geom=[x for x in bm.faces if open_(x.calc_center_median())],context='FACES')
# even out the cut edge over the shoulders and behind the neck
bm.verts.ensure_lookup_table(); bd=[v for v in bm.verts if v.is_boundary and v.co.y>-.05 and v.co.z>1.33 and abs(v.co.x)<.15]
for _ in range(25):
    nw={v:sum((e.other_vert(v).co for e in v.link_edges if e.is_boundary),Vector())/2 for v in bd if sum(e.is_boundary for e in v.link_edges)==2}
    for v,c in nw.items(): v.co=v.co*.5+c*.5
# sleeve ends
for s in'LR':
    d=Vector(wr[s]-el[s]).normalized(); c=Vector(wr[s])+d*.010; sg=1 if s=='L' else -1; no=(d+Vector((0,0,-.8))).normalized(); near=lambda x,sg=sg:x.x*sg>.105 and x.z<1.2
    cut(c,no,near); bmesh.ops.delete(bm,geom=[x for x in bm.faces if near(x.calc_center_median()) and (x.calc_center_median()-c).dot(no)>0],context='FACES')
cut(Vector((0,0,WZ0+.006)),Vector((0,0,1)),lambda c:abs(c.x)<.17); bmesh.ops.delete(bm,geom=[x for x in bm.faces if x.calc_center_median().z<WZ0+.006 and abs(x.calc_center_median().x)<.17 and x.calc_center_median().z>.95 and np.hypot(x.calc_center_median().x,x.calc_center_median().y+.03)<.19 and abs(x.calc_center_median().x)<.15],context='FACES')
bmesh.ops.delete(bm,geom=[v for v in bm.verts if not v.link_faces],context='VERTS')
bmesh.ops.triangulate(bm,faces=[x for x in bm.faces if len(x.verts)>4]); bm.to_mesh(m); bm.free(); print('bodice',len(m.vertices),'verts',len(m.polygons),'faces'); lap('bodice')
Bv=co(ob); top=Bv[(Bv[:,2]<WZ0+.02)&(np.abs(Bv[:,0])<.125)&(np.abs(Bv[:,1]+.03)<.12)]
# ---------------------------------------------------------------- skirt, sash, bow and edge bands as grids
UP={x.name:x.index for x in ob.vertex_groups}; GV=[];GF=[];GU=[];GW=[]
def grid(X,U,Wt,close=False,flip=False):
    """X (rows,cols,3), U (rows,cols,2), Wt(rows,cols)->dict of weights arrays."""
    k=sum(len(x) for x in GV); R,C=X.shape[:2]; GV.append(X.reshape(-1,3)); GU.append(U.reshape(-1,2)); GW.append({n:np.broadcast_to(v,(R,C)).ravel() for n,v in Wt.items()})
    for i in range(R-1):
        for j in range(C-1): a=k+i*C+j; f=(a,a+1,a+C+1,a+C); GF.append(f[::-1] if flip else f)
def ell(z,th):
    """Waist and hem ovals; y runs from front (-) to back (+)."""
    zz=[HEM,row(1000),row(850),row(700),row(560),row(500),WZ0,WZ1]; hx=np.interp(z,zz[0:],[.236,.222,.206,.190,.165,.142,.108,.108]); yf=np.interp(z,zz,[-.180,-.172,-.160,-.150,-.140,-.130,-.112,-.112]); yb=np.interp(z,zz,[.158,.150,.140,.130,.112,.094,.050,.050]); c=(yf+yb)/2; return hx*np.sin(th),c-(yb-yf)/2*np.cos(th)
# fit the waist oval to the bodice
wb=[]
for x in np.linspace(-np.pi,np.pi,73)[:-1]:
    a_=np.arctan2(top[:,0]/.108,-(top[:,1]+.031)/.081); d=np.abs(np.angle(np.exp(1j*(a_-x)))); i=np.argsort(d)[:6]; wb.append(np.hypot(top[i,0]/.108,(top[i,1]+.031)/.081).max())
wb=np.array(wb); wb=np.convolve(np.r_[wb[-8:],wb,wb[:8]],np.hanning(17)/np.hanning(17).sum(),'valid')*1.02; print('bodice against waist oval',np.round([min(wb),max(wb)],2)); wf=lambda th:np.interp(np.mod(th+np.pi,2*np.pi),np.linspace(0,2*np.pi,73),np.r_[wb,wb[0]])
C=193; R=44; th=np.linspace(0,2*np.pi,C)+np.pi; zr=WZ0+.008-(WZ0+.008-HEM)*np.linspace(0,1,R)**1.0; X=np.zeros((R,C,3)); fr=[(23,.9),(31,2.1),(14,.3),(9,4.)]
warp=th+.05*np.sin(3*th+1)+.03*np.sin(5*th); folds=sum(a*np.cos(k*warp+p) for (k,p),a in zip(fr,(.52,.30,.34,.22))); folds=np.sign(folds)*np.abs(folds)**.8
for i,z in enumerate(zr):
    x,y=ell(z,th); s=(WZ0-z)/(WZ0-HEM); nx=np.stack([np.sin(th),-np.cos(th)],1); mw=1+(wf(th)*1.035-1)*ss(.20,0,s); amp=.0030+.0105*ss(0,.55,s)+.004*s; x,y=x*mw,(y+.031*0)*1; yy=y; c0=-.031
    if s<.2: yy=c0+(y-c0)*mw
    o=folds*amp; X[i]=np.stack([x+nx[:,0]*o,yy+nx[:,1]*o,np.full(C,z)+.004*np.sin(3*th+2)*s+.003*np.sin(11*th)*s**4],1)
for i in range(3,R):       # skirt clears her hips and thighs
    for j in range(C):
        loc,nn,_,d=body.find_nearest(Vector(X[i,j]),.08)
        if loc is not None:
            d=(Vector(X[i,j])-loc).dot(nn)
            if d<.010: v=np.array([np.sin(th[j]),-np.cos(th[j]),0]); X[i,j]+=v*(.010-d)
X[:,-1]=X[:,0]; SU=np.stack(np.broadcast_arrays(np.linspace(.002,.998,C)[None],(.466*(1-np.linspace(0,1,R)))[:,None]),2); np.savez(DATA+'/skirt_grid.npz',X=X,z=zr,th=th)
grid(X,SU,{'Pelvis':1.0},flip=False); nsk=R*C
Z=X[-1:].copy(); H=np.concatenate([X[-1:],Z+[0,0,-.004],Z*[.985,.985,1]+[0,-.0005,-.003],Z*[.985,.985,1]+[0,0,.012]]); grid(H,np.stack(np.broadcast_arrays(np.linspace(.002,.998,C)[None],np.array([.0,.004,.003,.012])[:,None]),2),{'Pelvis':1.0})
def ringband(z0,z1,o,rows,v0,v1,twist):
    A=[]
    for a in np.linspace(0,1,rows): z=z0+(z1-z0)*a; x,y=ell(WZ0,th); mw=wf(th)*1.035; e=o*np.sin(np.pi*np.clip(a,.03,.97))**.4; mm=mw+e/.1; A.append(np.stack([x*mm,-.031+(y+.031)*mm,z+.0025*np.sin(2*th+1)+twist*np.sin(5*th+a*4)*.001],1)); 
    A=np.array(A); A[1:-1,:,:2]*=(1+.013*np.abs(np.sin(np.arange(1,rows-1)*.80+.5)))[:,None,None]; return A
B=ringband(WZ0-.004,WZ1+.004,.0045,13,0,1,1); grid(B[::-1],np.stack(np.broadcast_arrays(np.linspace(0,1,C)[None],np.linspace(.496,.4825,13)[:,None]),2),{'Spine':.6,'Pelvis':.4} if 'Spine' in UP else {'Pelvis':1.})
def strip(path,wid,side,v0=.470,v1=.481,wt=None,puff=0.):
    path=np.array(path,float); L_=np.r_[0,np.cumsum(np.linalg.norm(np.diff(path,axis=0),axis=1))]; s=np.linspace(0,L_[-1],max(6,int(L_[-1]/.007))); p=np.stack([np.interp(s,L_,path[:,i]) for i in range(3)],1)
    for _ in range(3): p[1:-1]=(p[:-2]+2*p[1:-1]+p[2:])/4
    wd=np.interp(s/L_[-1],np.linspace(0,1,len(wid)),wid); sd=np.stack([np.interp(s,L_,np.array(side,float)[:,i]) for i in range(3)],1); sd/=np.linalg.norm(sd,axis=1,keepdims=True); tg=np.gradient(p,axis=0); nn=np.cross(tg,sd); nn/=np.maximum(np.linalg.norm(nn,axis=1,keepdims=True),1e-9)
    a=np.array([-.5,-.25,0,.25,.5]); X_=p[:,None]+sd[:,None]*(wd[:,None]*a)[...,None]+nn[:,None]*(puff*np.cos(a*np.pi)[None]*np.sin(np.linspace(0,9,len(s)))[:,None]*1.)[...,None]; U=np.stack(np.broadcast_arrays((s/1.4)[:,None],v0+(v1-v0)*(a+.5)[None]),2); grid(X_,U,wt or {'Pelvis':1.0})
yb=B[4,:,1].max()+.006; zb=(WZ0+WZ1)/2; up=[0,0,1]
for sg in(1,-1):
    loop=[(0,yb,zb),(sg*.026,yb+.020,zb+.014),(sg*.062,yb+.030,zb+.004),(sg*.082,yb+.020,zb-.022),(sg*.062,yb+.006,zb-.030),(sg*.024,yb+.004,zb-.008),(0,yb+.002,zb)]; strip(loop,[.014,.032,.044,.046,.042,.028,.014],[up]*7,puff=.0015)
    sy=lambda x,z:X[int(np.argmin(np.abs(zr-z)))][np.argmin(np.abs(X[int(np.argmin(np.abs(zr-z)))][:,0]-x)+9*(X[int(np.argmin(np.abs(zr-z)))][:,1]<0)),1]+.012; tz=[-.002,-.03,-.08,-.14,-.20,-.27 if sg>0 else -.235]; tx=[0,sg*.012,sg*.024,sg*.034,sg*.036,sg*.046]; tail=[(x_,max(sy(x_,zb+z_),yb+.003),zb+z_) for x_,z_ in zip(tx,tz)]; strip(tail,[.010,.024,.030,.032,.034],[(1,0,0),(1,.2*sg,0),(1,.3*sg,.1),(1,.2*sg,.1),(1,.1,.1),(1,0,.25*sg)],puff=.002)
kt=[(.010*np.cos(a),yb+.006+.008*np.sin(a),zb) for a in np.linspace(-np.pi,np.pi,9)]; strip(kt,[.022]*3,[up]*9)
# raised edges of the wrap: her right panel lies over the left one, down to the sash
sb=BVHTree.FromObject(ob,bpy.context.evaluated_depsgraph_get())
def edge(p0,p1,wd,lift,n=24):
    pts=[];sd=[]; d=np.array([p1[0]-p0[0],0,p1[1]-p0[1]]); d/=np.linalg.norm(d); ac=np.array([-d[2],0,d[0]])
    for a in np.linspace(0,1,n):
        x=p0[0]+(p1[0]-p0[0])*a; z=p0[1]+(p1[1]-p0[1])*a; loc,nn,_,_=sb.ray_cast(Vector((x+ac[0]*.003,-.5,z+ac[2]*.003)),Vector((0,1,0)))
        if loc is None: continue
        nn=nn if nn.y<0 else -nn; pts.append(loc+nn*lift); s=Vector(ac)-nn*Vector(ac).dot(nn); sd.append(s.normalized())
    strip(pts,[wd]*3,sd,v0=.4672,v1=.4694,wt={'Chest':1.0},puff=0)
edge((A1[0]+.002,A1[1]-.002),(col(700),WZ1),.012,.0050); edge((A2[0]-.002,A2[1]-.002),(VB[0]+.004,VB[1]+.004),.010,.0022)
G=np.concatenate(GV); Ug=np.concatenate(GU); m2=bpy.data.meshes.new('grids'); m2.from_pydata(G.tolist(),[],GF); m2.uv_layers.new(name='UVMap'); lv=np.empty(len(m2.loops),int); m2.loops.foreach_get('vertex_index',lv); m2.uv_layers[0].data.foreach_set('uv',Ug[lv].ravel()); o2=bpy.data.objects.new('grids',m2); sc.collection.objects.link(o2)
for n in{n for d in GW for n in d}:
    vg=o2.vertex_groups.new(name=n); k=0
    for d in GW:
        ln=len(next(iter(d.values())))
        if n in d:
            for i,v in enumerate(d[n]):
                if v>.003: vg.add([k+i],float(v),'REPLACE')
        k+=ln
# bands ride on the bodice: copy its weights
from mathutils.kdtree import KDTree
bw,bn=weights(ob); kd=KDTree(len(Bv)); [kd.insert(p,i) for i,p in enumerate(Bv)]; kd.balance(); Wg,ng=weights(o2)
bpy.ops.object.select_all(action='DESELECT'); o2.select_set(True); ob.select_set(True); bpy.context.view_layer.objects.active=ob; bpy.ops.object.join(); ob=bpy.data.objects['Dress']; W_,N_=weights(ob); D=co(ob); nb=len(Bv); full=np.zeros((len(D),len(N_)))
for i in range(len(D)):
    if i>=nb and W_[i,N_.index('Chest')]>.9: 
        for p,j,_ in kd.find_n(D[i],3): full[i,[N_.index(x) for x in bn]]+=bw[j]/3
    else: full[i]=W_[i]
# the dress hangs from her chest, not her neck, and the cuffs from the forearms
def give(a,b,k=1.0):
    if a in N_ and b in N_: full[:,N_.index(b)]+=full[:,N_.index(a)]*k; full[:,N_.index(a)]*=1-k
for n_ in('Neck','Head'): give(n_,'Chest')
for s_ in'LR':
    if 'Cuff.'+s_ not in N_: N_=list(N_)+['Cuff.'+s_]; full=np.c_[full,np.zeros(len(full))]
    for n_ in[n for n in N_ if n.endswith('.'+s_) and n[:4] in('Hand','Thum','Inde','Midd','Ring','Litt')]: give(n_,'Forearm.'+s_)
    t_=((D-el[s_])@(wr[s_]-el[s_]))/np.sum((wr[s_]-el[s_])**2); i_=(D[:,0]*(1 if s_=='L' else -1)>.105)*(D[:,2]>.8)*(D[:,2]<1.25); k_=ss(.45,1.0,t_)*i_; full[:,N_.index('Cuff.'+s_)]=full[:,N_.index('Forearm.'+s_)]*k_; full[:,N_.index('Forearm.'+s_)]*=1-k_
# bodice hem and sash move together
z=D[:,2]; hipm=ss(WZ1+.06,WZ0,z)*(np.abs(D[:,0])<.16)*(z>WZ0-.03)
set_weights(ob,full,N_,4); ob.parent=rig; ob.modifiers.new('Armature','ARMATURE').object=rig; ob.data.polygons.foreach_set('use_smooth',np.ones(len(ob.data.polygons),bool)); print('dress',len(D),'verts',sum(len(p.vertices)-2 for p in ob.data.polygons),'tris'); lap('dress mesh')
ob['skirt_start']=nb; ob['skirt_count']=nsk
bpy.data.objects.remove(L)
# skin nobody can see under the cloth goes away
bm=bmesh.new(); bm.from_mesh(g.data); dv=bm.verts.layers.deform.verify(); gi={v.name:v.index for v in g.vertex_groups}
def hidden(f):
    c=f.calc_center_median(); aw=sum(v[dv].get(gi[n],0) for v in f.verts for n in('UpperArm.L','UpperArm.R','Forearm.L','Forearm.R','Hand.L','Hand.R') if n in gi)/len(f.verts)
    if c.z<.86 or c.z>1.43: return False
    if aw>.5:
        s_='L' if c.x>0 else 'R'; e=Vector(el[s_]); w_=Vector(wr[s_]); return (c-e).dot((w_-e).normalized())<(w_-e).length*.52
    if abs(c.x)>.15 and c.z<1.12: return False
    if c.y<0 and c.z>1.255 and abs(c.x)<.105*(c.z-1.23)/.17+.012: return False
    return not(c.z>1.355 and abs(c.x)<.118)
dl=[f for f in bm.faces if hidden(f)]; bmesh.ops.delete(bm,geom=dl,context='FACES'); bmesh.ops.delete(bm,geom=[v for v in bm.verts if not v.link_faces],context='VERTS'); bm.to_mesh(g.data); bm.free(); print('hidden skin removed',len(dl),'left',len(g.data.polygons))
exec(open(HERE+'/paint_dress.py').read())
bpy.ops.wm.save_as_mainfile(filepath=DATA+'/s5_dress.blend'); lap('saved')
print([x.name for x in rig.data.bones if x.name.endswith('.R')]); ('--' in sys.argv) or exec(open(HERE+'/look_body.py').read())
