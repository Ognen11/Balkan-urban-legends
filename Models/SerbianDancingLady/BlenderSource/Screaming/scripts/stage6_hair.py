"""Stage 6: waist-length black hair as strand cards, with bone chains for it. Outline from plates 01-05.
blender -b data/s5_dress.blend --python stage6_hair.py  -> data/s6_hair.blend"""
import sys,os,time; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from common import *
from raster import blur
from mathutils.bvhtree import BVHTree
from mathutils import Quaternion
import bmesh, json
T0=time.time(); lap=lambda *a:print('[%5.1f]'%(time.time()-T0),*a,flush=True); sc=bpy.context.scene; rig=bpy.data.objects['DancingLadyRig']; g=bpy.data.objects['Lady body']; dr=bpy.data.objects['Dress']; rng=np.random.default_rng(21)
if 'Hair' in bpy.data.objects: bpy.data.objects.remove(bpy.data.objects['Hair'])
# strand picture. Tiles 0-1: a few loose hairs, 2-3: pointed wisps, 4-7: full locks
NV=8; TH=2048; TW=2048; w=TW//NV
def paint(k):
    r=np.random.default_rng(100+k); v=np.arange(TH)/(TH-1); x=np.arange(w)+.5; al=np.zeros((TH,w)); lm=np.zeros((TH,w)); n=(4,8,15,15,105,105,105,105)[k]; nc=1 if k<4 else 3; cc=(np.arange(nc)+.5)/nc*w+r.uniform(-14,14,nc)
    for i in range(n):
        x0=r.uniform(.05,.95)*w; L=r.uniform(.55,1.0) if k<4 else r.uniform(.30,1.0)**.7; c=cc[np.argmin(np.abs(cc-x0))]; pull=(0,0,.93,.93)[k] if k<4 else r.uniform(.35,.9); t=np.clip(v/L,0,1); xc=x0+(c-x0)*pull*t**1.4+r.uniform(1,7 if k<2 else 4)*np.sin(v*r.uniform(1,3)*6.28+r.uniform(0,6.3))*np.minimum(v*4,1)
        wd=r.uniform(1.3,2.3)*(1-.45*t)*(1.0 if k>3 else 1.25); fade=np.clip((L-v)/.05,0,1)*np.clip((v-(0 if k<4 else r.uniform(0,.035)))/.01,0,1); a=np.clip(wd[:,None]+.6-np.abs(x[None]-xc[:,None]),0,1)*fade[:,None]; rnd=np.clip(1-((x[None]-xc[:,None])/(wd[:,None]+.6))**2,0,1)
        lum=(.38+1.5*r.beta(1.5,3.2))*(.72+.28*rnd)*(.92+.08*np.sin(v*r.uniform(2,6)+r.uniform(0,6.3)))[:,None]; lm=lm*(1-a)+lum*a; al=np.maximum(al,a)
    return al,lm/np.maximum(al,1e-3)
im=np.zeros((TH,TW,4),np.float32)
for k in range(NV): a_,l_=paint(k); im[:,k*w:(k+1)*w,:3]=np.array([.185,.172,.176])*np.clip(l_,0,1.7)[...,None]*np.interp(np.arange(TH)/TH,[0,.12],[.7,1])[:,None,None]; im[:,k*w:(k+1)*w,3]=a_
al=im[...,3]
from raster import fill
rgb=fill(im[...,:3],(al>.35).astype(np.float32)); img.save(TEX+'/Lady_Hair.png',np.concatenate([np.clip(rgb,0,1),al[...,None]],2)); lap('strands')
P=co(g); hf=[tuple(p.vertices) for p in g.data.polygons if P[p.vertices[0],2]>1.40]; skull=BVHTree.FromPolygons([Vector(p) for p in P],hf); bm=bmesh.new(); bm.from_mesh(g.data); bm.from_mesh(dr.data); allb=BVHTree.FromBMesh(bm); bm.free()
C=Vector((0,.018,1.60)); th_of=lambda p:math.degrees(math.atan2(p.x,-(p.y-C.y)))
line=lambda a:float(np.interp(abs(a),[0,15,30,50,65,80,95,110,130,180],[1.664,1.659,1.644,1.614,1.592,1.578,1.580,1.572,1.545,1.505]))
RX=lambda z:float(np.interp(z,[1.03,1.10,1.25,1.376,1.437,1.518,1.60,1.64],[.118,.135,.150,.158,.150,.135,.119,.108])); YB=lambda z:float(np.interp(z,[1.03,1.10,1.25,1.40,1.518,1.60,1.64],[.125,.140,.155,.172,.185,.176,.163]))
def on_skull(p,off):
    loc,n,_,_=skull.find_nearest(p); n=n if n.dot(p-C)>0 else -n; return loc+n*off,n
def out(p,clr):
    loc,n,_,d=allb.find_nearest(p,.12)
    if loc is None: return p
    ax=Vector((0,.0,loc.z)) if abs(loc.x)<.13 else Vector((loc.x*.8,0,loc.z)); n=n if n.dot(loc-ax)>0 else -n; e=(p-loc).dot(n); return p+n*(clr-e) if e<clr else p
def comb(p,sg):
    """Away from the centre part, back over the top of the ear, then down behind it."""
    side=float(ss(.02,.075,abs(p.x))); bk=float(ss(.075,.045,p.y)); v=Vector((sg*(1.0-.8*side),(.55+1.15*side)*bk+.25*(1-side)+.12,-.20-.62*side-1.3*side*(1-bk)))
    if p.z<1.625 and p.y<.055 and side>.5: v.z=max(v.z,-.5)*float(ss(1.598,1.622,p.z))
    return v.normalized()
CARDS=[]
def grow(root,depth,zend,front,wav=1.0,sg=0,frame=False,base=0.):
    """depth 0 = against the head, 1 = outer layer. front: falls before the shoulder."""
    sg=sg or (1 if root.x>=0 else -1); lift=.0035+.024*depth; p,n=on_skull(root,.002+base); pts=[p.copy()]; d=comb(p,sg); step=.011; free=False; ph=rng.uniform(0,6.3,3); sl=0; k0=None; jx=rng.uniform(-1,1); lim=rng.uniform(.80,1.02)
    while p.z>zend and len(pts)<160:
        sl+=step
        if not free:
            c=comb(p,sg)
            if frame: c=Vector((sg*.55*(1-ss(.05,.075,abs(p.x))),.10+.35*ss(-.02,-.06,p.y),-1)).normalized()
            if frame=='curtain': k_=float(ss(.040,.064,abs(p.x))); c=Vector((sg*(1-k_),.12,-(.42+.58*k_))).normalized()
            d=d*.6+c*.4; d=(d-n*d.dot(n)).normalized(); q,n=on_skull(p+d*step,.0035+base+(lift-.0035)*min(1,sl/.07)); a=abs(th_of(q)); d=(q-p).normalized(); p=q
            if (frame and p.z<1.60) or (p.y>.062 and p.z<1.625) or p.z<1.57 or sl>.42: free=True; k0=len(pts); az=math.radians(th_of(p)+rng.normal(0,9)); z0=p.z; x0,y0=p.x,p.y
        else:
            z=p.z-step*.97; f=float(ss(0,.16,z0-z)); wv=wav*(.0035*math.sin(z*34+ph[0])+.0022*math.sin(z*71+ph[1]))*f
            if front: h_=float(ss(1.50,1.36,z)); tx=sg*(.082+.068*depth+.022*jx); ty=.074*(1-h_)-.070*h_; e_=float(ss(1.49,1.53,z)); tx+=(sg*(.068+.028*depth)-tx)*e_
            if front and frame: h_=float(ss(1.46,1.37,z)); tx=sg*(.067+.030*depth+.006*jx+.055*h_*(.5+.5*jx)); ty=(-.010+.012*jx)*(1-h_)-.078*h_; f=max(float(ss(0,.10,z0-z)),h_); f=max(f,h_)
            else:
                a=abs(az); a=max(a,math.radians(112)); r=(.62+.38*depth)*lim; tx=sg*RX(z)*r*math.sin(a)*1.02; ty=.02+(YB(z)-.02)*r*max(-math.cos(a),0)**.8+.006+.034*float(ss(1.24,1.15,z))*math.exp(-(tx/.09)**2)
            q=Vector((x0+(tx-x0)*f+wv,y0+(ty-y0)*f+wv*.6*math.cos(ph[2]),z)); q=out(q,.007+.011*depth); m=q-p
            if m.length>step*1.6: q=p+m.normalized()*step*1.6
            p=q
        pts.append(p.copy())
    A=np.array([q[:] for q in pts])
    for _ in range(18): A[1:-1]=(A[:-2]+2*A[1:-1]+A[2:])/4
    pts=[out(Vector(q),.0025+.006*depth) for q in A]; return pts,(k0 or len(pts)-1)
def card(pts,k0,w,var,front,point=False,tw=0.,seg=.036,free=1.0):
    if len(pts)<3: return
    L=np.r_[0,np.cumsum([(b-a).length for a,b in zip(pts,pts[1:])])]; n1=max(2,int(min(L[-1],.17)/(.021*seg/.036))); n2=int(max(0,L[-1]-.17)/.04); s=np.r_[np.linspace(0,min(L[-1],.17),n1+1),np.linspace(min(L[-1],.17),L[-1],n2+1)[1:]]; ns=len(s)-1; A=np.array([p[:] for p in pts]); Q=np.stack([np.interp(s,L,A[:,i]) for i in range(3)],1); rel=L[min(k0,len(L)-1)]; V=[];U=[]
    for i,q in enumerate(Q):
        t=Vector(Q[min(i+1,ns)]-Q[max(i-1,0)]).normalized(); q=Vector(q); o=Vector((q.x,q.y-.03,0)); o=o.normalized() if o.length>1e-4 else Vector((0,-1,0)); loc,n,_,dd=skull.find_nearest(q)
        if dd<.035: n=n if n.dot(q-C)>0 else -n; k=min(1,(.035-dd)/.012); o=(o*(1-k)+n*k).normalized()
        o=Quaternion(t,tw)@o; b=t.cross(o).normalized(); f=s[i]/L[-1]; ww=w*((1-.6*f**1.6) if point else (1-.72*max(0,(f-.62)/.38)**1.4)*(.8+.2*min(1,f*7))); V+=[q-b*ww/2,q+b*ww/2]; U+=[((var+.03)/NV,1-f*.985),((var+.97)/NV,1-f*.985)]
    CARDS.append(dict(V=np.array([v[:] for v in V]),U=np.array(U),s=np.repeat(s-rel,2),front=front,x=float(Q[-1][0]),az=math.atan2(Q[-1][0],Q[-1][1]-.03) if not front else 0,free=free))
def hit(d):
    h=skull.ray_cast(C+Vector(d).normalized()*.4,-Vector(d).normalized()); return h[0]
roots=[]; M=1150
for i in range(M):
    zz=1-(i+.5)/M*1.6; r=math.sqrt(max(0,1-zz*zz)); a=i*math.pi*(3-math.sqrt(5)); p=hit((r*math.cos(a),r*math.sin(a),zz))
    if p is not None and p.z>line(th_of(p)): roots.append(p)
print('roots',len(roots))
for i,p in enumerate(roots):
    a=abs(th_of(p)); dp=float(np.clip((p.z-1.52)/.17,0,1)*rng.uniform(.35,1.05)); fr=rng.random()<np.interp(a,[0,60,100,125,140],[.62,.62,.5,.35,0]); z=rng.uniform(1.04,1.20) if fr else rng.uniform(.99,1.17); z+=(rng.random()<.25)*rng.uniform(0,.14)
    pts,k=grow(p,dp,z,fr); card(pts,k,rng.uniform(.017,.027)*(1.1-.2*fr),int(rng.integers(4,NV)),fr,tw=rng.normal(0,.22))
    if 24<a<88 and rng.random()<.62: pts,k=grow(p,dp*.7,rng.uniform(1.05,1.24),True,frame=True); card(pts,k,rng.uniform(.013,.022),int(rng.integers(3,NV)),True,tw=rng.normal(0,.22))
    if rng.random()<.45: pts,k=grow(p+Vector(rng.normal(0,.004,3)),min(1.05,dp+.15),z+rng.uniform(-.02,.08),fr,1.6); card(pts,k,rng.uniform(.012,.020),int(rng.integers(0,4)),fr,tw=rng.normal(0,.5))
lap('long locks',len(CARDS))
# curtain: from the front of the part across the temples, then down beside the cheeks (plate 01)
for k in range(150):
    sg=1 if k%2 else -1; a=rng.uniform(1,34); r_=math.radians(a); zt=line(a)+rng.uniform(-.002,.022); lo,hi=0.,1.5
    for _ in range(18):
        mi=(lo+hi)/2; p=hit((sg*math.sin(r_)*math.cos(mi),-math.cos(r_)*math.cos(mi),math.sin(mi)))
        if p is not None and p.z<zt: lo=mi
        else: hi=mi
    if p is None: continue
    pts,kk=grow(p,rng.uniform(.05,.55),rng.uniform(1.12,1.36) if rng.random()<.7 else rng.uniform(1.42,1.54),True,sg=sg,frame='curtain'); card(pts,kk,rng.uniform(.011,.019),int(rng.integers(2,NV)),True,tw=rng.normal(0,.15))
# short flat locks close the crown and lie across the part
for k in range(620):
    sg=rng.choice([-1,1]); part=k<260; y=rng.uniform(-.085,.13) if part else rng.uniform(-.075,.13); x=-sg*rng.uniform(-.004,.006) if part else sg*rng.uniform(.004,.085); h=skull.ray_cast(Vector((x,y,2)),Vector((0,0,-1)))[0]
    if h is None or h.z<line(th_of(h))-.001 or (abs(th_of(h))<30 and h.z<1.668): continue
    pts,kk=grow(h,rng.uniform(.0,.35),h.z-rng.uniform(.06,.13),False,sg=sg,base=rng.uniform(.004,.012) if part else 0.); card(pts,kk,rng.uniform(.010,.016) if part else rng.uniform(.016,.026),int(rng.integers(2,NV)),False,free=0)
# wisps over the forehead and temples, as in plate 01
for sg in(1,-1):
    for k in range(11):
        a=rng.uniform(5,40); p=hit((sg*math.sin(math.radians(a))*.62,-math.cos(math.radians(a))*.62,.80))
        if p is None: continue
        pts=[]; q,n=on_skull(p,.003); d=Vector((sg*rng.uniform(.10,.5),-.9,-.4)).normalized(); ze=rng.uniform(1.575,1.612) if rng.random()<.6 else rng.uniform(1.50,1.56); dr_=sg*rng.uniform(.10,.55)
        for i in range(60):
            pts.append(q.copy())
            if q.z<ze: break
            d=(d*.72+Vector((dr_*(1 if q.z>1.585 else -.05),0,-1))*.28); d=(d-n*max(0,-1)*0).normalized(); q2=q+d*.007; r,n=on_skull(q2,.003+.004*min(1,i/8)); q=r if (q2-r).dot(n)<.004 or q2.z>1.60 else q2
        card(pts,len(pts),rng.uniform(.006,.012),int(rng.integers(1,4)),False,point=True,free=0,seg=.012)
# fine baby hairs soften the hairline
for k in range(420):
    a=rng.uniform(6,100)*rng.choice([-1,1]); zt=line(a)+rng.uniform(-.004,.006); lo,hi=0.,1.4; r_=math.radians(a)
    for _ in range(18):
        mi=(lo+hi)/2; p=hit((math.sin(r_)*math.cos(mi),-math.cos(r_)*math.cos(mi),math.sin(mi)))
        if p is not None and p.z<zt: lo=mi
        else: hi=mi
    if p is None or (abs(p.x)>.068 and p.y>-.012 and p.z<1.60): continue
    pts,kk=grow(p,rng.uniform(.05,.3),p.z-.10,False); pts=pts[:int(rng.integers(5,12))]; card(pts,len(pts),rng.uniform(.010,.018),int(rng.integers(1,4)),False,free=0,point=True,seg=.02)
# flyaways break the outline
for k in range(230):
    p=roots[int(rng.integers(len(roots)))]; fr=abs(th_of(p))<90 and rng.random()<.5; pts,kk=grow(p,rng.uniform(.9,1.25),rng.uniform(1.10,1.40),fr,rng.uniform(2.5,5)); a=rng.uniform(0,6.28); amp=rng.uniform(.006,.022); nn=len(pts); ph=rng.uniform(0,6.28)
    for i,q in enumerate(pts): f=(i/nn)**1.4; o=Vector((q.x,q.y-.03,0)).normalized(); q+=o*amp*f*(.6+.6*math.sin(f*7+ph))+Vector((math.cos(a),math.sin(a),0))*amp*.5*f*math.sin(f*9+ph)
    card(pts,kk,rng.uniform(.012,.022),int(rng.integers(2)),fr,tw=rng.uniform(-1,1))
lap('cards',len(CARDS))
# ---------------------------------------------------------------- bone chains
ZB=[1.545,1.44,1.335,1.23,1.125,1.03]; NB=5
CH={'HairF.L':(1,1,None),'HairF.R':(1,-1,None)}|{n:(0,0,math.radians(a)) for n,a in(('HairS.L',72),('HairM.L',36),('HairB.C',0),('HairM.R',-36),('HairS.R',-72))}; names=list(CH); azs=[72,36,0,-36,-72]
def cw(c):
    """Chain weights of a card."""
    if c['front']: return {'HairF.L' if c['x']>0 else 'HairF.R':1.0}
    a=float(np.clip(math.degrees(c['az']),-72,72)); i=min(int((72-a)//36),3); f=((72-a)-36*i)/36; return {names[2+i]:1-f,names[3+i]:f}
path={}
for n in names:
    pt=[]
    for z in ZB:
        s_=0;A=np.zeros(3)
        for c in CARDS:
            w=cw(c).get(n,0) if c['free'] else 0
            if w<.3: continue
            i=np.argmin(np.abs(c['V'][:,2]-z)); 
            if abs(c['V'][i,2]-z)<.03: A+=w*c['V'][i]; s_+=w
        pt.append(np.r_[(A/max(s_,1e-6))[:2],z] if s_>.5 else np.r_[pt[-1][:2],z])
    path[n]=np.array(pt)
bpy.context.view_layer.objects.active=rig; rig.hide_set(False); bpy.ops.object.mode_set(mode='EDIT'); eb=rig.data.edit_bones
for b in [b for b in eb if b.name[:5] in('HairF','HairS','HairM','HairB') and b.name[-1].isdigit()]: eb.remove(b)
for n in names:
    pr=eb['Head']
    for i in range(NB): b=eb.new(f'{n}.{i+1}'); b.head=path[n][i]; b.tail=path[n][i+1]; b.parent=pr; b.use_connect=i>0; pr=b
bpy.ops.object.mode_set(mode='OBJECT')
V=np.concatenate([c['V'] for c in CARDS]); U=np.concatenate([c['U'] for c in CARDS]); F=[];k=0; W={'Head':np.zeros(len(V))}|{f'{n}.{i+1}':np.zeros(len(V)) for n in names for i in range(NB)}
for c in CARDS:
    m=len(c['V']); F+=[(k+i,k+i+1,k+i+3,k+i+2)[::(1 if np.cross(c['V'][i+1]-c['V'][i],c['V'][i+2]-c['V'][i])@(c['V'][i]-[0,.03,min(c['V'][i,2],1.6)])>0 else -1)] for i in range(0,m-2,2)]; r=np.arange(k,k+m); fr=ss(-.01,.055,c['s'])*c['free']; W['Head'][r]=1-fr; z=c['V'][:,2]; t=np.clip((ZB[0]-z)/.105-.5,0,NB-1); i0=np.minimum(t.astype(int),NB-2); f=ss(0,1,t-i0)
    for n,wn in cw(c).items():
        for j in range(NB): W[f'{n}.{j+1}'][r]+=wn*fr*np.where(i0==j,1-f,np.where(i0+1==j,f,0))
    k+=m
me=bpy.data.meshes.new('Hair'); me.from_pydata(V.tolist(),[],F); o=bpy.data.objects.new('Hair',me); sc.collection.objects.link(o); lv=np.empty(len(me.loops),int); me.loops.foreach_get('vertex_index',lv); me.uv_layers.new(name='UVMap').data.foreach_set('uv',U[lv].ravel()); me.polygons.foreach_set('use_smooth',np.ones(len(F),bool)); nm=list(W); set_weights(o,np.stack([W[n] for n in nm],1),nm,4); o.parent=rig; o.modifiers.new('Armature','ARMATURE').object=rig
# soft normals: hair is lit as one round mass, not as separate cards
c_=np.array([0,.03,0]); N_=V-np.array(C); low=ss(1.60,1.50,V[:,2])[:,None]; N_=N_*(1-low)+(V-[0,.02,0])*[1,1,0]*low*2; N_/=np.linalg.norm(N_,axis=1,keepdims=True); N_=N_+rng.normal(0,.10,N_.shape); N_/=np.linalg.norm(N_,axis=1,keepdims=True); me.normals_split_custom_set_from_vertices(N_.tolist())
m=mat('Lady hair',(.05,.05,.05),.5,.10); nt=m.node_tree
for n in[n for n in nt.nodes if n.type in('TEX_IMAGE','MATH')]: nt.nodes.remove(n)
t=nt.nodes.new('ShaderNodeTexImage'); t.image=bpy.data.images.load(TEX+'/Lady_Hair.png',check_existing=True); t.image.reload(); nt.links.new(t.outputs[0],bsdf(m).inputs['Base Color']); q=nt.nodes.new('ShaderNodeMath'); q.operation='GREATER_THAN'; q.inputs[1].default_value=.38; nt.links.new(t.outputs[1],q.inputs[0]); nt.links.new(q.outputs[0],bsdf(m).inputs['Alpha']); m.surface_render_method='DITHERED'; m.use_backface_culling=False; me.materials.append(m); print('hair',len(V),'verts',2*len(F),'tris',len(rig.data.bones),'bones')
o.visible_shadow=False   # light leaking between cards reads as white dashes
# scalp painted dark under the hair
z=np.load(DATA+'/face_maps.npz'); X=z['P']; az=np.degrees(np.arctan2(np.abs(X[...,0]),-(X[...,1]-C.y))); hl=np.interp(az,[0,15,30,50,65,80,95,110,130,180],[1.664,1.659,1.644,1.614,1.592,1.578,1.580,1.572,1.545,1.505]); r=np.random.default_rng(3); nz=blur(r.normal(0,1,X.shape[:2]),2)*4; dk=ss(-.007,.010,X[...,2]-hl+.0022*nz)*z['k']; ear=(np.abs(X[...,0])>.070)&(X[...,2]<1.605)&(X[...,1]>-.02)&(X[...,1]<.055); dk=blur(np.where(ear,0,dk),1)[...,None]
# leftovers of the plates (stray hairs, moles, a hard edge on the neck) sink into the plain skin tone
xa,ya,za=np.abs(X[...,0]),X[...,1],X[...,2]; earm=(xa>.068)&(ya>-.004)&(za>1.525); reg=np.maximum.reduce([ss(-.066,-.052,ya)*ss(.040,.050,xa)*ss(1.44,1.46,za)*ss(1.63,1.60,za),ss(1.612,1.622,za)*ss(-.03,-.05,ya),ss(1.468,1.458,za)*ss(.10,.05,ya)*(za>1.2)])*~earm; reg=blur(reg*(z['k']>0),2)
def calm_down(a):
    tone=np.median(a[(za>1.62)&(ya>.0)&(z['k']>0)],0); lf=blur(a,18); hp=np.clip(a-blur(a,7),-.012,.02); neck=ss(1.468,1.44,za)*ss(.03,-.05,ya); base=(tone*.72+lf*.28)*(1-.10*neck[...,None]); m=reg[...,None]; return a*(1-m)+(base+hp)*m
for f in('Calm','Scream'):
    a=img.load(TEX+f'/Lady_Face_{f}.png')[...,:3]; a=calm_down(a); a=a*(1-dk)+np.array([.085,.078,.082])*(1+.12*nz[...,None])*dk; img.save(TEX+f'/Lady_Face_{f}_Hair.png',a)
fm=bpy.data.materials['Lady face']
for n in fm.node_tree.nodes:
    if n.type=='TEX_IMAGE' and '_Hair' not in n.image.filepath and 'Normal' not in n.image.filepath: f='Calm' if 'Calm' in n.image.filepath else 'Scream'; n.image=bpy.data.images.load(TEX+f'/Lady_Face_{f}_Hair.png',check_existing=True); n.image.reload()
bpy.ops.wm.save_as_mainfile(filepath=DATA+'/s6_hair.blend'); lap('saved')
if '--' not in sys.argv: exec(open(HERE+'/look_body.py').read())
exec(open(HERE+'/look_face.py').read())
