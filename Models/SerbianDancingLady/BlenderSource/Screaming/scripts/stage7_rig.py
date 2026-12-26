"""Stage 7: skirt bone chains, and the rest skeleton written out for motion.py.
blender -b data/s6_hair.blend --python stage7_rig.py  -> data/s7_rig.blend, data/rest.npz"""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from common import *
from jaw import jawline
import json
rig=bpy.data.objects['DancingLadyRig']; d=bpy.data.objects['Dress']; g=np.load(DATA+'/skirt_grid.npz'); X,zr=g['X'],g['z']; K=12; NB=4; C=X.shape[1]-1; ZJ=np.array([1.085,.875,.655,.42,.185])
# mean surface without the pleats: one path per chain, column 0 is her back, going round over her right side
th=np.linspace(0,2*np.pi,K+1)[:-1]; col_=np.arange(C)/C*2*np.pi; J=np.zeros((K,NB+1,3)); S=np.zeros((24,13,3)); zs=np.interp(np.arange(13)/3,np.arange(5),ZJ)
def ring(a,z,wd):
    w=np.maximum(0,np.cos(np.clip((np.angle(np.exp(1j*(col_-a))))/wd,-np.pi/2,np.pi/2))); w/=w.sum(); m=(X[:,:C]*w[None,:,None]).sum(1); return np.array([np.interp(-z,-zr,m[:,i]) for i in range(2)]+[z])
for k in range(K):
    for j in range(NB+1): J[k,j]=ring(th[k],ZJ[j],.5)
for k in range(24):
    for j in range(13): S[k,j]=ring(k/24*2*np.pi,zs[j],.35)
bpy.context.view_layer.objects.active=rig; rig.hide_set(False); bpy.ops.object.mode_set(mode='EDIT'); eb=rig.data.edit_bones
for b in [b for b in eb if b.name.startswith('Skirt') and b.name[5:6].isdigit()]: eb.remove(b)
for k in range(K):
    p=eb['Pelvis']
    for j in range(NB): b=eb.new(f'Skirt{k:02d}.{j+1}'); b.head=J[k,j]; b.tail=J[k,j+1]; b.parent=p; b.use_connect=j>0; p=b
# hair: every lock (a run of joined cards) follows the nearest few of 20 chains, so neighbours part and overlap like hair
hr=bpy.data.objects['Hair']; Ph=co(hr); Wh,Nh=weights(hr); ZH=np.array([1.575,1.51,1.44,1.365,1.285,1.20,1.115,1.03]); NJ=len(ZH)-1; KH=20
E_=edges(hr.data); lab=np.arange(len(Ph))
while True:
    m=np.minimum(lab[E_[:,0]],lab[E_[:,1]]); new=lab.copy(); np.minimum.at(new,E_[:,0],m); np.minimum.at(new,E_[:,1],m); new=new[new]
    if (new==lab).all(): break
    lab=new
_,lab=np.unique(lab,return_inverse=True); nl=lab.max()+1; lowv=(Ph[:,2]<1.44)&(Ph[:,2]>1.12); cnt=np.bincount(lab[lowv],minlength=nl); allc=np.bincount(lab,minlength=nl)
C_=np.stack([np.where(cnt>0,np.bincount(lab[lowv],Ph[lowv,i],nl)/np.maximum(cnt,1),np.bincount(lab,Ph[:,i],nl)/allc) for i in(0,1)],1); long_=np.where(cnt>3)[0]; print('hair locks',nl,'long',len(long_))
rg=np.random.default_rng(4); X_=C_[long_]; wt=cnt[long_]; K_=[X_[wt.argmax()]]
for _ in range(KH-1): K_.append(X_[np.argmax(np.min([((X_-k)**2).sum(1) for k in K_],0))])   # spread the chains evenly over the whole fall
K_=np.array(K_)
for _ in range(8): j=((X_[:,None]-K_[None])**2).sum(2).argmin(1); K_=np.array([np.average(X_[j==k],axis=0,weights=wt[j==k]) if (j==k).any() else K_[k] for k in range(KH)])
own=np.zeros(nl,int)-1; own[long_]=j; vo=own[lab]; bpy.context.view_layer.update()
for b_ in [b_ for b_ in eb if b_.name.startswith('Hair')]: eb.remove(b_)
for k in range(KH):
    pt=[]
    for z in ZH: m=(vo==k)&(np.abs(Ph[:,2]-z)<.03); pt.append(np.r_[np.median(Ph[m],axis=0)[:2] if m.sum()>4 else (pt[-1][:2] if pt else K_[k]),z])
    pt=np.array(pt); pt[1:-1,:2]=(pt[:-2,:2]+2*pt[1:-1,:2]+pt[2:,:2])/4; p=eb['Head']
    for i in range(NJ): b_=eb.new(f'Hair{k:02d}.{i+1}'); b_.head=pt[i]; b_.tail=pt[i+1]; b_.parent=p; p=b_
d2=np.sqrt(((C_[:,None]-K_[None])**2).sum(2)); near=np.argsort(d2,1)[:,:2]; dn=np.take_along_axis(d2,near,1)+.004; wl=(1/dn**2); wl/=wl.sum(1,keepdims=True)
names_h=['Head']+[f'Hair{k:02d}.{i+1}' for k in range(KH) for i in range(NJ)]; Fh=np.zeros((len(Ph),len(names_h))); on=ss(1.575,1.52,Ph[:,2]); Fh[:,0]=1-on; tt=np.clip(np.interp(-Ph[:,2],-ZH,np.arange(NJ+1))-.5,0,NJ-1); i0_=np.minimum(tt.astype(int),NJ-2); hh_=tt-i0_; r_=np.arange(len(Ph))
for q in(0,1):
    for o_,w_ in((0,1-hh_),(1,hh_)): np.add.at(Fh,(r_,1+near[lab,q]*NJ+i0_+o_),on*wl[lab,q]*w_)
bpy.ops.object.mode_set(mode='OBJECT'); set_weights(hr,Fh,names_h,4)
P=co(d); W,N=weights(d); i0=d['skirt_start']; nm=N+[f'Skirt{k:02d}.{j+1}' for k in range(K) for j in range(NB)]; F=np.c_[W,np.zeros((len(P),K*NB))]; idx=np.arange(len(P)); low=(idx>=i0)&(P[:,2]<1.092); ns=d['skirt_count']; ang=np.zeros(len(P)); ang[i0:i0+ns]=np.tile(np.arange(C+1)/C*2*np.pi,X.shape[0]); rest=low&(idx>=i0+ns); ang[rest]=np.mod(np.arctan2(P[rest,0],-(P[rest,1]+.01))-np.pi,2*np.pi)
fr=ss(1.092,1.02,P[:,2])*low; u=np.mod(ang/(2*np.pi)*K,K); k0=np.floor(u).astype(int)%K; f=u-np.floor(u); t=np.clip(np.interp(-P[:,2],-ZJ,np.arange(NB+1))-.5,0,NB-1); j0=np.minimum(t.astype(int),NB-2); h=ss(0,1,t-j0)
F[:,:len(N)]*=(1-fr)[:,None]
for ko,wk in((0,1-f),(1,f)):
    for jo,wj in((0,1-h),(1,h)): np.add.at(F,(idx,len(N)+((k0+ko)%K)*NB+j0+jo),fr*wk*wj)
# elbows: a wide bend, and cloth that bunches there and winds round the forearm
B_=rig.data.bones; V=co(d); Nv=np.zeros(len(V)*3); d.data.vertices.foreach_get('normal',Nv); Nv=Nv.reshape(-1,3); j_=lambda n:nm.index(n)
for sd in'LR':
    g_=1 if sd=='L' else -1; e=np.array(B_['Forearm.'+sd].head_local); u=np.array(B_['UpperArm.'+sd].head_local); w=np.array(B_['Hand.'+sd].head_local); ax=(w-u)/np.linalg.norm(w-u); t=(V-e)@ax; ru,rf=j_('UpperArm.'+sd),j_('Forearm.'+sd); arm=(F[:,ru]+F[:,rf]+F[:,j_('Cuff.'+sd)])*(V[:,0]*g_>0); k=ss(-.085,.085,t); near=ss(.6,.95,arm)*(np.abs(t)<.12); two=F[:,ru]+F[:,rf]; F[:,ru]=F[:,ru]*(1-near)+two*(1-k)*near; F[:,rf]=F[:,rf]*(1-near)+two*k*near
    c=V-e-np.outer(t,ax); a=np.arctan2(c[:,1],c[:,0]*g_); on=ss(.6,.95,arm); bend=np.exp(-(t/.055)**2); fold=lambda f,m,ph:(np.maximum(np.sin(f*t+m*a+ph),-.35)); br=.45+.55*np.sin(31*t+1.7*a+g_)*np.sin(2*a-17*t+.6); h=.0046*bend*fold(150,2,0)*br+.0032*ss(-.02,.05,t)*ss(.21,.13,t)*fold(88,3,1.1)*br+.0016*ss(-.20,-.13,t)*ss(-.02,-.07,t)*fold(70,-3,.4)*br-.007*bend; V+=Nv*(h*on)[:,None]
d.data.vertices.foreach_set('co',V.ravel()); set_weights(d,F,nm,5)
jawline(bpy.data.objects['Lady body'],rig)
# leg skin that the closed skirt always covers
bd=bpy.data.objects['Lady body']; Wb,Nb=weights(bd); leg=Wb[:,[i for i,n in enumerate(Nb) if n.split('.')[0] in('Thigh','Shin','Pelvis')]].sum(1)>.5; PB=co(bd); hid=(leg&(PB[:,2]>.33))|((np.abs(PB[:,0])>.10)&(np.abs(PB[:,0])<.21)&(PB[:,2]>1.15)&(PB[:,2]<1.375))
import bmesh; bm=bmesh.new(); bm.from_mesh(bd.data); bm.verts.ensure_lookup_table(); n0=len(bm.faces); bmesh.ops.delete(bm,geom=[f for f in bm.faces if all(hid[v.index] for v in f.verts)],context='FACES'); print('leg faces removed',n0-len(bm.faces)); bm.to_mesh(bd.data); bm.free()
# a slightly smaller head: skin, face shapes, eyes, teeth, hair and bones shrink together about the top of the neck
HS=.92; PV=np.array(rig.data.bones['Head'].head_local); shr=lambda P,f:PV+(P-PV)*(1-(1-HS)*f)[:,None]; hf=lambda P:ss(1.36,1.54,P[:,2])
for o in [o for o in bpy.data.objects if o.type=='MESH' and len(o.vertex_groups)]:
    W_,N_=weights(o); at=[i for i,n in enumerate(N_) if n in('Head','Jaw') or n.startswith('Cheek')]; f_=hf(co(o)) if o.name=='Hair' else W_[:,at].sum(1)/np.maximum(W_.sum(1),1e-9)
    if f_.max()<.01: continue
    if o.data.shape_keys:
        for b in o.data.shape_keys.key_blocks: setco(o,shr(co(o,b.name),f_),b.name)
    setco(o,shr(co(o),f_)); print('head scale:',o.name,'top',co(o)[:,2].max().round(3))
bpy.context.view_layer.objects.active=rig; bpy.ops.object.mode_set(mode='EDIT')
for b in rig.data.edit_bones:
    if b.name in('Head','Jaw') or b.name.startswith(('Cheek','Hair')):
        E2=np.array([b.head[:],b.tail[:]]); E2=shr(E2,hf(E2) if b.name.startswith('Hair') else np.ones(2)); b.head,b.tail=E2[0].tolist(),E2[1].tolist()
bpy.ops.object.mode_set(mode='OBJECT'); rig['jaw_poses']=json.dumps({n:[a,(np.array(t)*HS).tolist()] for n,(a,t) in json.loads(rig['jaw_poses']).items()})
B=rig.data.bones; names=[b.name for b in B]; np.savez(DATA+'/rest.npz',names=np.array(names),parent=np.array([names.index(b.parent.name) if b.parent else -1 for b in B]),R=np.array([np.array(b.matrix_local.to_3x3()) for b in B]),head=np.array([b.head_local[:] for b in B]),tail=np.array([b.tail_local[:] for b in B]),skirt=S,jaw=np.array(rig['jaw_poses']))
print(len(names),'bones'); bpy.ops.wm.save_as_mainfile(filepath=DATA+'/s7_rig.blend')
