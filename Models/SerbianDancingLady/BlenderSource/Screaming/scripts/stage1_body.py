"""Stage 1: the CC0 realistic female body, moved onto the skeleton the game already uses.
blender -b RefMatch/data/stage8_human_mouth.blend --python stage1_body.py  -> data/s1_body.blend
The old skeleton keeps its names and rest pose (every clip and cutscene depends on them); fingers and toes are added."""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from common import *
from mathutils.kdtree import KDTree
rig=bpy.data.objects['DancingLadyRig']; rig.data.pose_position='REST'
oe=bpy.data.objects['Eyes']; E_=co(oe); old_eye={s:E_[E_[:,0]*sg>0].mean(0) for s,sg in(('L',1),('R',-1))}
print('old eyes',old_eye)
keep={'DancingLadyRig','Lady dress','Face and neck'}
for o in list(bpy.data.objects):
    if o.name not in keep: bpy.data.objects.remove(o)
B='GEO-body_female_realistic'
with bpy.data.libraries.load(BUNDLE,link=False) as (s,d): d.objects=[n for n in s.objects if n in(B,B+'.eye.L',B+'.eye.R')]
for o in d.objects: bpy.context.scene.collection.objects.link(o)
src=bpy.data.objects[B]; src.location=(0,0,0); bpy.context.view_layer.update()
def level(l,name):
    m=next(m for m in src.modifiers if m.type=='MULTIRES'); m.levels=m.render_levels=l
    me=bpy.data.meshes.new_from_object(src.evaluated_get(bpy.context.evaluated_depsgraph_get())); o=bpy.data.objects.new(name,me); bpy.context.scene.collection.objects.link(o); return o
lo=level(1,'Body L1'); hi=level(2,'Body L2')
S,Eb,Wr,H,K,A=[np.array(p) for p in((.175,.012,1.335),(.280,.030,1.020),(.375,-.025,.800),(.09,.01,.89),(.105,-.01,.48),(.12,.04,.085))]
J={'Pelvis':((0,.015,.93),(0,.015,1.04)),'Spine':((0,.015,1.04),(0,.01,1.19)),'Chest':((0,.01,1.19),(0,.005,1.36)),
   'Neck':((0,0,1.37),(0,-.025,1.465)),'Head':((0,-.025,1.465),(0,-.025,1.64))}
par={'Pelvis':None,'Spine':'Pelvis','Chest':'Spine','Neck':'Chest','Head':'Neck'}
P0=co(lo)
def tips(sg):
    f=np.array([sg,1,1]); w,e=Wr*f,Eb*f; d=(w-e)/np.linalg.norm(w-e); al=(P0-w)@d; h=(P0[:,0]*sg>.25)&(al>-.05); return w,d,al,h
FN=('Thumb','Index','Middle','Ring','Little')
for s,sg in(('L',1),('R',-1)):
    f=np.array([sg,1,1])
    J['Clavicle.'+s]=((sg*.02,-.005,1.355),S*f); J['UpperArm.'+s]=(S*f,Eb*f); J['Forearm.'+s]=(Eb*f,Wr*f)
    J['Thigh.'+s]=(H*f,K*f); J['Shin.'+s]=(K*f,A*f); J['Foot.'+s]=(A*f,(sg*.135,-.075,.022)); J['Toes.'+s]=((sg*.135,-.075,.022),(sg*.138,-.135,.018))
    par.update({'Clavicle.'+s:'Chest','UpperArm.'+s:'Clavicle.'+s,'Forearm.'+s:'UpperArm.'+s,'Hand.'+s:'Forearm.'+s,'Thigh.'+s:'Pelvis','Shin.'+s:'Thigh.'+s,'Foot.'+s:'Shin.'+s,'Toes.'+s:'Foot.'+s})
    # fingertips: farthest points along the surface from the wrist, one per finger
    w,d,al,h=tips(sg); E2=edges(lo.data); nb=[[] for _ in P0]
    for a,b in E2: nb[a].append(b); nb[b].append(a)
    import heapq
    def geo(seeds):
        D=np.full(len(P0),np.inf); q=[(0.0,i) for i in seeds]; D[seeds]=0; heapq.heapify(q)
        while q:
            x,i=heapq.heappop(q)
            if x>D[i]: continue
            for j in nb[i]:
                if h[j]:
                    y=x+np.linalg.norm(P0[i]-P0[j])
                    if y<D[j]: D[j]=y; heapq.heappush(q,(y,j))
        return D
    # fingertips measured on the base hand
    tp0=np.array([(.353,-.143,.793),(.405,-.131,.722),(.418,-.106,.700),(.411,-.074,.696),(.405,-.029,.707)])*f
    T=[int(np.argmin(np.linalg.norm(P0-t,axis=1))) for t in tp0]; tp=P0[T]; print(s,'tips',tp.round(3).tolist())
    kn=[]
    for i,n in enumerate(FN):
        g=geo([T[i]]); t=tp[i]; L=.070 if n!='Thumb' else .060
        mid=lambda r:P0[(np.abs(g-r)<.0075)].mean(0)
        L3=[.022,.044,.078] if n!='Thumb' else [.026,.056,.090]
        if n=='Little': L3=[.018,.035,.062]
        a3,a2,a1=[mid(r) for r in L3]
        J[f'{n}1.{s}']=(a1,a2);J[f'{n}2.{s}']=(a2,a3);J[f'{n}3.{s}']=(a3,t); kn.append(a1)
        par.update({f'{n}1.{s}':'Hand.'+s,f'{n}2.{s}':f'{n}1.{s}',f'{n}3.{s}':f'{n}2.{s}'})
    J['Hand.'+s]=(w,np.mean(kn[1:],0))
# bind on the base pose: nearest bone, then softened along the skin (heat weighting takes over ten minutes here)
N=list(J); seg=np.array([J[n] for n in N],float); D=np.zeros((len(P0),len(N)))
for i,n in enumerate(N):
    a,b=seg[i]; t=np.clip(((P0-a)@(b-a))/((b-a)@(b-a)),0,1); D[:,i]=np.linalg.norm(P0-a-t[:,None]*(b-a),axis=1)
    if n.endswith('.L'): D[P0[:,0]<-.01,i]=9
    if n.endswith('.R'): D[P0[:,0]>.01,i]=9
    r={'Chest':.10,'Spine':.09,'Pelvis':.09,'Thigh':.06,'Clavicle':.0,'UpperArm':.03}.get(n.split('.')[0],0); D[:,i]=np.maximum(D[:,i]-r,0)+D[:,i]*.01
assert np.isfinite(D).all(); W=np.eye(len(N))[np.argmin(D,1)]; sm=Smooth(lo.data); far=np.array([n[:5] in('Thumb','Index','Middl','Ring1','Ring2','Ring3','Littl') for n in N])
hand=W[:,far].sum(1)>.5; W=np.where(hand[:,None],sm(W,3),sm(W,9)); W=sm(W,1); ix={n:i for i,n in enumerate(N)}
# neck and head by height, so the head stays rigid above the jaw line
def neckfix(P,W):
    z=P[:,2]-.55*(P[:,1]+.02)*0; hd=ss(1.425,1.475,z+.35*(-P[:,1]-.05).clip(0,.1)*0); nk=ss(1.355,1.43,z)*(np.abs(P[:,0])<.2)
    body=[ix[n] for n in N if n not in('Neck','Head')]; W=W.copy(); t=W[:,body].sum(1)
    W[t<1e-6,ix['Chest']]=1; W[:,body]/=np.maximum(W[:,body].sum(1,keepdims=True),1e-9); W[:,body]*=(1-nk)[:,None]; W[:,ix['Neck']]=nk*(1-hd); W[:,ix['Head']]=nk*hd; return W
W=neckfix(P0,W); W=np.where(W.sum(1,keepdims=True)>0,W/W.sum(1,keepdims=True),W)
# ---- old skeleton as the target
RB=rig.data.bones; tgt={n:(np.array(RB[n].head_local),np.array(RB[n].tail_local)) for n in J if n in RB}
eyes=[co(bpy.data.objects[B+s]) for s in('.eye.L','.eye.R')]
off=np.array(bpy.data.objects[B+'.eye.L'].matrix_local.translation)
ec=[e.mean(0) for e in eyes]; print('base eyes raw',ec,off)
EB=[np.array([.0329,-.1216,1.5344]),np.array([-.0329,-.1216,1.5344])]
sep=270*HEAD['spx']; sH=sep/(EB[0][0]*2); eye_y=(old_eye['L'][1]+old_eye['R'][1])/2
def aff(R,sc,a,b): M=np.eye(4); M[:3,:3]=R*sc if np.isscalar(sc) else R@np.diag(sc); M[:3,3]=b-M[:3,:3]@a; return M
def rot(u,v): return np.array(Vector(u).rotation_difference(Vector(v)).to_matrix())
M={}
sB=1.04
mid=np.array([0,-.1216,1.5344]); M['Head']=aff(np.eye(3),sH,mid,np.array([0,eye_y,EYE_Z]))
M['Chest']=aff(np.eye(3),np.array([.97,.95,1.04]),np.array([0,.005,1.335]),np.array([0,.012,1.386]))
nk=np.array([0,-.012,1.42]); a=M['Head'][:3,:3]@nk+M['Head'][:3,3]; b=M['Chest'][:3,:3]@nk+M['Chest'][:3,3]
M['Neck']=aff(np.eye(3),np.array([1.03,1.03,1.05]),nk,(a+b)/2)
for n in('Pelvis','Spine'): M[n]=aff(np.eye(3),np.array([.95,.95,1.0]),np.array(J[n][0]),tgt[n][0])
wid={'UpperArm':.86,'Forearm':.90,'Hand':1.02,'Thigh':.86,'Shin':.90,'Foot':1.0}
for n in N:
    if n in M: continue
    base=n.split('.')[0]; s=n[-1]
    if base=='Clavicle': M[n]=M['Chest']; continue
    if base in wid:
        a0,a1=[np.array(p) for p in J[n]]; b0,b1=tgt[n]; u=(a1-a0);v=(b1-b0); R=rot(u,v); l=np.linalg.norm(v)/np.linalg.norm(u)
        if base in('Hand','Foot'): l=wid[base]
        if base=='Foot': R=np.eye(3)
        uu=u/np.linalg.norm(u); Sm=np.eye(3)*wid[base]+np.outer(uu,uu)*(l-wid[base]); X=np.eye(4); X[:3,:3]=R@Sm; X[:3,3]=b0-X[:3,:3]@a0; M[n]=X
for s in'LR':
    M['Toes.'+s]=M['Foot.'+s]
    for f in FN:
        for k in'123': M[f'{f}{k}.{s}']=M['Hand.'+s]
Ms=np.stack([M[n] for n in N])
def fit(P,W): return np.einsum('vb,bij,vj->vi',W,Ms[:,:3],np.c_[P,np.ones(len(P))])
Q0=fit(P0,W); setco(lo,Q0)
kd=KDTree(len(P0)); [kd.insert(p,i) for i,p in enumerate(P0)]; kd.balance()
P2=co(hi); W2=np.zeros((len(P2),len(N)))
for i,p in enumerate(P2):
    r=kd.find_n(p,4); w=np.array([1/(q[2]+1e-5) for q in r]); W2[i]=(W[[q[1] for q in r]]*w[:,None]).sum(0)/w.sum()
W2=neckfix(P2,W2); W2/=W2.sum(1,keepdims=True); Q2=fit(P2,W2); setco(hi,Q2)
for o in(lo,hi):
    o.modifiers.clear(); o.parent=None; o.matrix_world=Matrix()
set_weights(lo,W,N); set_weights(hi,W2,N)
np.savez(os.path.join(DATA,'base_rest.npz'),P1=P0,P2=P2)
# ---- fingers and toes on the game skeleton
bpy.context.view_layer.objects.active=rig; rig.hide_set(False); bpy.ops.object.mode_set(mode='EDIT'); eb=rig.data.edit_bones
for n in J:
    if n in eb: continue
    b=eb.new(n); X=M[n]; b.head,b.tail=[Vector(X[:3,:3]@np.array(p)+X[:3,3]) for p in J[n]]
    b.parent=eb[par[n]]; b.align_roll(Vector((0,-1,0)))
bpy.ops.object.mode_set(mode='OBJECT')
for o in list(bpy.data.objects):
    if o.name.startswith(B) or o.name=='src': bpy.data.objects.remove(o)
r_=.0129*sH
for s,sg in(('L',1),('R',-1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32,ring_count=24,radius=r_,location=(sg*sep/2,eye_y,EYE_Z)); bpy.context.object.name='EyeTmp.'+s
print('eye y',eye_y,'scale',sH,'bones',len(rig.data.bones))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(DATA,'s1_body.blend'))
bpy.data.objects['Lady dress'].hide_render=True; bpy.data.objects['Face and neck'].hide_render=True; lo.hide_render=True
studio(); shot(REN+'/s1_body_f.png',BODY); shot(REN+'/s1_body_s.png',BODY,90); shot(REN+'/s1_head_f.png'); shot(REN+'/s1_head_s.png',HEAD,90)
for n,x0 in(('01_DancingLady_Head_Front','f'),('02_DancingLady_Head_Left_Profile','s')):
    a=img.load(f'{REF}/{n}.png'); b=img.load(f'{REN}/s1_head_{x0}.png'); img.save(f'{REN}/s1_cmp_{x0}.png',img.hstack(img.grid(a,0,0,1,100),img.grid(b,0,0,1,100)))
print('DONE')
