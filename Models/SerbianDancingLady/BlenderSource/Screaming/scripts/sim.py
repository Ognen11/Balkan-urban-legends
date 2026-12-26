"""Hair and skirt that follow the body: a small position-based solver, then bone turns fitted to it."""
from engine import *
SK=r['skirt']; NC,NR=SK.shape[:2]; HAIR=sorted(n[:-2] for n in NAMES if n.startswith('Hair') and n[4].isdigit() and n.endswith('.1')); NJ=sum(n.startswith(HAIR[0]+'.') for n in NAMES); HP=np.array([[H0[IX[f'{c}.{j}']] for j in range(1,NJ+1)]+[T0[IX[f'{c}.{NJ}']]] for c in HAIR]); G=np.array([0,0,-9.8])
NB=np.argsort(((HP[:,None,3,:2]-HP[None,:,3,:2])**2).sum(2),1)[:,1:4]; LOOSE=np.random.default_rng(8).uniform(.7,1.35,len(HAIR))
FRONT=(HP[:,3,1]<H0[IX['Head']][1]-.02)[:,None]      # these stay in front of her arms
SHEL=np.where(HP[:,3,1]<H0[IX["Head"]][1]-.02,.22,1)[:,None,None]      # her body shelters the locks on her chest
Z_=np.load(f'{DATA}/shell.npz'); SP,SN=Z_['p'],Z_['n']; SW=Z_['w'].copy()
for i_,n_ in enumerate(NAMES):
    if n_.startswith('Skirt'): SW[:,IX['Pelvis']]+=SW[:,i_]; SW[:,i_]=0
ARM=SW[:,[i for i,n in enumerate(NAMES) if n.startswith(('UpperArm','Forearm','Hand.','Clavicle'))]].sum(1)/SW.sum(1); rad_=unit((SP-[0,.01,0])*[1,1.6,0]+np.array([0,0,1])*np.maximum(SP[:,2:]-1.30,0)*1.6); ok=(ARM<.35)&(SP[:,2]<1.46)&((SN*rad_).sum(1)>.45)
for i_ in np.where(ok)[0]:      # belt and bow have inner layers: keep a point only if nothing lies further out beside it
    d_=SP-SP[i_]; o_=(d_*rad_[i_]).sum(1); ok[i_]&=not (ok&(o_>.012)&(o_<.09)&(np.linalg.norm(d_-o_[:,None]*rad_[i_],axis=1)<.018)).any()
slv=SW[:,[i for i,n in enumerate(NAMES) if n.startswith(('UpperArm','Forearm','Clavicle'))]].sum(1)/SW.sum(1)>.35; ok|=slv; SP,SN,SW,TORSO=SP[ok],SN[ok],SW[ok],np.where(~slv[ok])[0]      # chest, back, hips and sleeves; straight-out arms would lift the locks, so the dance leaves sleeves out
SB=np.where(SW.any(0))[0]; SW=SW[:,SB]/SW.sum(1,keepdims=True); CLEAR=np.where(FRONT,.030,.024)      # half the thickness of a lock
def shell(p,arms):
    """Her real outer surface in every frame: points and outward normals."""
    SP,SN,SW=(A if arms else A[TORSO] for A in(globals()['SP'],globals()['SN'],globals()['SW'])); Q=p.Q[:,SB]; t=p.P[:,SB]-np.einsum('tbij,bj->tbi',Q,H0[SB]); M=np.tensordot(Q,SW,(1,1)).transpose(0,3,1,2); return (np.einsum('tnij,nj->tni',M,SP)+np.tensordot(t,SW,(1,1)).transpose(0,2,1)).astype(np.float32),unit(np.einsum('tnij,nj->tni',M,SN)).astype(np.float32)
def push(y,P,N,k=4):
    """Moves hair joints, and the stretches between them, out of the surface."""
    a=y[:,2:]; m=(y[:,1:-1]+y[:,2:])/2; h=np.concatenate([a,m],1).reshape(-1,3).astype(np.float32); d=(h*h).sum(1)[:,None]+(P*P).sum(1)[None]-2*h@P.T; j=np.argpartition(d,k,1)[:,:k]; dj=np.take_along_axis(d,j,1); w=1/(dj+1e-4); w/=w.sum(1,keepdims=True); n=unit((N[j]*w[...,None]).sum(1)); s=(((h[:,None]-P[j])*N[j]).sum(2)*w).sum(1); c=np.broadcast_to(CLEAR,(len(y),a.shape[1])); c=np.concatenate([c,c],1).ravel()
    e=(np.where(dj.min(1)<.0144,np.maximum(c-s,0),0)[:,None]*n).reshape(len(y),-1,3); q=a.shape[1]; y=y.copy(); y[:,2:]+=e[:,:q]; g=np.maximum(np.linalg.norm(e[:,q:],axis=2)-np.minimum(np.linalg.norm(e[:,:q],axis=2),1),0)[...,None]*unit(e[:,q:]+1e-12)*.6; y[:,2:]+=g; y[:,2:-1]+=g[:,1:]; return y
def seg(p,a,b): d=b-a; t=np.clip(((p-a)*d).sum(-1)/np.maximum((d*d).sum(-1),1e-9),0,1)[...,None]; q=a+d*t; return p-q,t[...,0]
LEG=[(a+s,b+s,t,r0+(r1-r0)*t) for s in'LR' for a,b,r0,r1 in(('Thigh.','Shin.',.080,.058),('Shin.','Foot.',.060,.042)) for t in(.25,.5,.75,1.)]
def swept():
    """Hair for the chase, the grab and the throw: the front locks are blown back over her shoulders."""
    h=HP.copy(); l=np.linalg.norm(np.diff(HP,axis=1),axis=2)
    for c in np.where(FRONT[:,0])[0]:
        for j in range(1,NJ+1): t=np.array([np.sign(HP[c,0,0])*[.098,.104,.112,.115,.112,.108,.104][j-1],[.030,.085,.118,.128,.128,.125,.122][j-1],h[c,j-1,2]-.055]); h[c,j]=h[c,j-1]+unit(t-h[c,j-1])*l[c,j-1]
    return h,FRONT&False,SHEL*0+1
def hull(x,n,q,rad,k=.8):
    """How far out along n the legs reach at each cloth point's height. x,n (24,13,3), q leg samples."""
    return (np.einsum('crj,sj->crs',n,q)+rad-k*np.abs(x[...,2:3]-q[:,2])).max(2)
def run(p,loop,wind=(0,0,0),stiff=1.0,sub=4,it=6,arms=False):
    """p: a posed clip. Returns skirt points (n,24,13,3) and hair points (n,chains,6,3)."""
    HP,FRONT,SHEL=swept() if arms else [globals()[k] for k in('HP','FRONT','SHEL')]
    n=p.n; m=n-1; pre=(m*int(np.ceil(130/m)) if m<130 else 110) if loop else 50; order=[(k-pre)%m for k in range(pre+m+1)] if loop else [0]*pre+list(range(n)); wind=np.broadcast_to(np.asarray(wind,float),(n,3)); ip,ih,ic=IX['Pelvis'],IX['Head'],IX['Chest']; Qp,Pp,Qh,Ph,Qc,Pc=p.Q[:,ip],p.P[:,ip],p.Q[:,ih],p.P[:,ih],p.Q[:,ic],p.P[:,ic]
    J=lambda nm:p.P[:,IX[nm]]; toe=lambda s:p.at('Foot.'+s,H0[IX['Toes.'+s]]+[0,-.03,0])
    legq=np.stack([J(a)*(1-t)+J(b)*t for a,b,t,_ in LEG],1); rad=np.array([l[3] for l in LEG])+.036; q0=np.array([H0[IX[a]]*(1-t)+H0[IX[b]]*t for a,b,t,_ in LEG]); n0=unit((SK-[0,-.01,0])*[1,1,0]); over=np.maximum(0,hull(SK,n0,q0,rad)-(SK*n0).sum(2)); over[:,:2]=9
    hcap=[(J('UpperArm.L'),J('UpperArm.R'),.055,.055)]+[(J('UpperArm.'+s),J('Forearm.'+s),.050,.045) for s in'LR']; hc=Ph+ap(Qh,np.array([0,-.002,.092]))
    a0=lambda k:np.stack([np.einsum('ij,cj->ci',Qp[k],SK[:,0]-H0[ip])+Pp[k]]); x=np.einsum('ij,crj->cri',Qp[order[0]],SK-H0[ip])+Pp[order[0]]; v=np.zeros_like(x); y=np.einsum('ij,crj->cri',Qh[order[0]],HP-H0[ih])+Ph[order[0]]; w=np.zeros_like(y)
    lv=np.linalg.norm(np.diff(SK,axis=1),axis=2); lh=np.linalg.norm(np.roll(SK,-1,0)-SK,axis=2); lb=np.linalg.norm(SK[:,2:]-SK[:,:-2],axis=2); ly=np.linalg.norm(np.diff(HP,axis=1),axis=2); mem=np.interp(np.arange(NR),[0,1,2,4,8,12],[1,.35,.16,.045,.016,.010])[None,:,None]*stiff; hm=np.array([1,.30,.06,.018,.008,.004,.002,.001])[None,:,None]/LOOSE[:,None,None]; drag=np.linspace(.8,2.2,NJ+1)[None,:,None]*LOOSE[:,None,None]; bd=np.linalg.norm(HP[:,2:]-HP[:,:-2],axis=2)
    # clearances that the rest pose itself does not have are not asked for
    hr=[np.minimum(r0+.016,np.linalg.norm(seg(HP,H0[IX[a]],H0[IX[b]])[0],axis=2)) for a,b,r0 in [('UpperArm.L','UpperArm.R',.055)]+[('UpperArm.'+s,'Forearm.'+s,.048) for s in'LR']]; [np.maximum(R_,np.where(np.arange(NJ+1)>=3,.066,0)[None],out=R_) for R_ in hr[1:]]; hh=np.minimum(.100,np.linalg.norm(HP-H0[ih]-[0,-.002,.092],axis=2))
    SHP,SHN=shell(p,arms); dt=1/FPS/sub; X=np.zeros((len(order),)+x.shape); Y=np.zeros((len(order),)+y.shape); mix=lambda A,k0,k1,f:A[k0]*(1-f)+A[k1]*f; hs=np.array([.165,.125]); yy=(HP-H0[ic]-[0,-.022,0]); rest_e=np.sqrt((yy[...,0]/hs[0])**2+(yy[...,1]/hs[1])**2)
    for q,k in enumerate(order):
        kp=order[q-1] if q else k
        for sb in range(sub):
            f=(sb+1)/sub; qp,pp,qh,ph,qc,pc=[mix(A,kp,k,f) for A in(Qp,Pp,Qh,Ph,Qc,Pc)]; wd=mix(wind,kp,k,f)
            v+=G*dt+(wd-v)*(.9*dt*np.linspace(.3,1,NR)[None,:,None]); tm=q/FPS+f/FPS; gust=np.stack([np.sin(2.1*tm*LOOSE+HP[:,3,1]*30)+.6*np.sin(5.3*tm+HP[:,3,0]*40),np.sin(1.7*tm+HP[:,3,0]*26)+.6*np.sin(4.4*tm*LOOSE),0*LOOSE],1)[:,None]*np.linspace(0,1,NJ+1)[None,:,None]; w+=G*dt+(wd*SHEL+.22*gust-w)*(1.5*drag*dt); v*=1-1.6*dt; w*=1-(2.8+5*FRONT[:,None])*dt; x0,y0=x,y; x=x+v*dt; y=y+w*dt; tx=np.einsum('ij,crj->cri',qp,SK-H0[ip])+pp; ty=np.einsum('ij,crj->cri',qh,HP-H0[ih])+ph; lq=mix(legq,kp,k,f); nn=unit(np.einsum('ij,crj->cri',qp,n0)*[1,1,0]); hcc=[(mix(a,kp,k,f),mix(b,kp,k,f),r0,r1) for a,b,r0,r1 in hcap]; head=mix(hc,kp,k,f)
            x=x+(tx-x)*mem*(.35 if sub==4 else .5); seg_t=y[:,:-1]+np.einsum('ij,crj->cri',qh,np.diff(HP,axis=1)); y[:,1:]+=(seg_t-y[:,1:])*hm[:,1:]*.35
            for z in range(it):
                x[:,0]=tx[:,0]
                for o in(0,1):
                    d=x[:,o+1::2]-x[:,o:-1:2]; l=np.linalg.norm(d,axis=2); e=((l-lv[:,o::2])/np.maximum(l,1e-6))[...,None]*d; top=(np.arange(o,NR-1,2)==0)[None,:,None]; x[:,o:-1:2]+=e*np.where(top,0,.5); x[:,o+1::2]-=e*np.where(top,1,.5)
                for o in(0,1):
                    a=x[o::2]; b=np.roll(x,-1,0)[o::2]; d=b-a; l=np.linalg.norm(d,axis=2); lo,hi=lh[o::2]*.45,lh[o::2]*1.5; e=((l-np.clip(l,lo,hi))/np.maximum(l,1e-6))[...,None]*d*.5; e[:,0]=0; x[o::2]+=e; ii=(np.arange(o,NC,2)+1)%NC; x[ii]-=e
                d=x[:,2:]-x[:,:-2]; l=np.linalg.norm(d,axis=2); e=(np.minimum(l-lb*.93,0)/np.maximum(l,1e-6))[...,None]*d*.25; x[:,2:]-=e; x[:,1:-2]+=e[:,1:]
                gap=hull(x,nn,lq,rad)-over-(x*nn).sum(2); x=x+nn*(np.maximum(gap,0)*.7)[...,None]; x[...,2]=np.maximum(x[...,2],.015)
                y[:,0]=ty[:,0]
                for j in range(NJ):
                    d=y[:,j+1]-y[:,j]; l=np.linalg.norm(d,axis=1); e=((l-ly[:,j])/np.maximum(l,1e-6))[:,None]*d; 
                    if j==0: y[:,1]-=e
                    else: y[:,j]+=e*.45; y[:,j+1]-=e*.55
                dd=y[:,2:]-y[:,:-2]; l=np.linalg.norm(dd,axis=2); e=(np.minimum(l-bd*.93,0)/np.maximum(l,1e-6))[...,None]*dd*.4; y[:,2:]-=e; y[:,1:-2]+=e[:,1:]      # hair curves, it does not fold
                avg=(y[NB]-HP[NB]).mean(1)+HP; y[:,2:]+=(avg-y)[:,2:]*.012      # strands cling to their neighbours a little
                for (a,b,_,_),R in zip(hcc,hr):
                    e,t=seg(y,a,b); l=np.linalg.norm(e,axis=2); hit=l<R; hit[:,0]=False; y=np.where(hit[...,None],y+e/np.maximum(l,1e-6)[...,None]*(R-l)[...,None],y)
                e=y-head; l=np.linalg.norm(e,axis=2); hit=l<hh; hit[:,0]=False; y=np.where(hit[...,None],head+e/np.maximum(l,1e-6)[...,None]*hh[...,None],y)
                u=np.einsum('ji,crj->cri',qc,y-pc)-[0,-.022,0]; far=np.where(FRONT&(u[...,2]<.20),np.maximum(u[...,1]-np.maximum(yy[...,1],-.10)-.015,0),0); far[:,0]=0; u[...,1]-=far; y=y-far[...,None]*qc[:,1]; up=np.where(FRONT,np.maximum(u[:,1:,2]-u[:,:-1,2]+.72*ly,0),0)*.6; up[:,0]=0; up*=not arms; u[:,1:,2]-=up; y[:,1:]-=up[...,None]*qc[:,2]; e=np.sqrt((u[...,0]/hs[0])**2+(u[...,1]/hs[1])**2); lim=np.minimum(1.0,rest_e); hit=(e<lim)&(u[...,2]<.17)&(u[...,2]>-.30); hit[:,0]=False; s_=np.where(hit,lim/np.maximum(e,1e-3),1)[...,None]; u=np.concatenate([u[...,:2]*s_,u[...,2:]],2); y=np.where(hit[...,None],np.einsum('ij,crj->cri',qc,u+[0,-.022,0])+pc,y)
            if (sub-1-sb)%2==0: y=push(y,mix(SHP,kp,k,f),mix(SHN,kp,k,f))
            v=(x-x0)/dt; w=(y-y0)/dt; sp=np.linalg.norm(v,axis=2,keepdims=True); v*=np.minimum(1,14/np.maximum(sp,1e-6)); sp=np.linalg.norm(w,axis=2,keepdims=True); w*=np.minimum(1,14/np.maximum(sp,1e-6))
        X[q]=x; Y[q]=y
    G_=[(hull(X[i],unit(np.einsum('ij,crj->cri',Qp[k],n0)*[1,1,0]),legq[k],rad-.036)-over-(X[i]*unit(np.einsum('ij,crj->cri',Qp[k],n0)*[1,1,0])).sum(2)).max() for i,k in enumerate(order) if i>=pre]; print('leg outside skirt, worst cm %.1f, frames over 1 cm %d of %d'%(max(G_)*100,sum(g>.01 for g in G_),len(G_)))
    if not loop: return X[50:],Y[50:]
    def close(Z): e=min(20,m//2); a=Z[pre:pre+m+1].copy(); k=ss(0,e,np.arange(e+1)).reshape((-1,1,1,1)); a[m-e:]=a[m-e:]*(1-k)+Z[pre-e:pre+1]*k; return a
    return close(X),close(Y)
def fit(p,X,Y,arms=False):
    """Turns skirt and hair bones towards the simulated points."""
    def chain(nms,pts,base):
        q=p.Q[:,IX[base]]; o=p.P[:,PAR[IX[nms[0]]]]+ap(p.Q[:,PAR[IX[nms[0]]]],H0[IX[nms[0]]]-H0[PAR[IX[nms[0]]]])
        for j,nm in enumerate(nms): i=IX[nm]; d0=T0[i]-H0[i]; cur=ap(q,d0); q=between(cur,pts[:,j+1]-o)@q; p.world[nm]=q; o=o+ap(q,d0)
    for k in range(12): c=2*k; pt=X[:,c]*.5+X[:,(c+1)%NC]*.25+X[:,(c-1)%NC]*.25; r0=SK[c]*.5+SK[(c+1)%NC]*.25+SK[(c-1)%NC]*.25; chain([f'Skirt{k:02d}.{j}' for j in range(1,5)],pt[:,::3]+0*r0[0],'Pelvis')
    for _ in range(3): Y=np.concatenate([Y[:,:,:1],(Y[:,:,:-2]+2*Y[:,:,1:-1]+Y[:,:,2:])/4,Y[:,:,-1:]],2)      # rounds kinks between joints
    SHP,SHN=shell(p,arms)
    for t_ in range(p.n):
        for _ in range(3): Y[t_]=push(Y[t_],SHP[t_],SHN[t_])
    Y[1:-1]=(Y[:-2]+2*Y[1:-1]+Y[2:])/4
    for k,c in enumerate(HAIR): chain([f'{c}.{j}' for j in range(1,NJ+1)],Y[:,k],'Head')
    p.fk()
