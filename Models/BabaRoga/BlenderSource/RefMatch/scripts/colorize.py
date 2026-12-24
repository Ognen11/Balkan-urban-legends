import numpy as np, sys, json
from scipy import ndimage as ndi, sparse
from PIL import Image
P=json.loads(sys.argv[1]) if len(sys.argv)>1 else {}
S=P.get('scale',0.00024); VB=P.get('vbase',1165.0); C=627
V=np.load('mc_verts.npy').astype(np.float64); F=np.load('mc_faces.npy')
occ=np.load('occ.npy').astype(np.float32); g=np.load('grid.npy'); x0,y0,v0,st=g
n=len(V)
# adjacency
i=np.concatenate([F[:,0],F[:,1],F[:,2],F[:,1],F[:,2],F[:,0]]); j=np.concatenate([F[:,1],F[:,2],F[:,0],F[:,0],F[:,1],F[:,2]])
A=sparse.csr_matrix((np.ones(len(i)),(i,j)),shape=(n,n)); A.data[:]=1
deg=np.asarray(A.sum(1)).ravel(); Dinv=sparse.diags(1/np.maximum(deg,1))
L=Dinv@A
def taubin(X,it=6,lam=0.5,mu=-0.53):
    for _ in range(it):
        X=X+lam*(L@X-X); X=X+mu*(L@X-X)
    return X
V=taubin(V,P.get('smooth',8))
# extra smoothing on the back/top of the skull where the silhouette rows leave ripples
wback=np.clip((V[:,1]-P.get('back_y0',20))/60.0,0,1)[:,None]
wtop=np.clip((260-V[:,2])/120.0,0,1)[:,None]*np.clip((V[:,1]+150)/100.0,0,1)[:,None]
wr=np.maximum(wback,wtop)*(V[:,2]<1100)[:,None]
wr=np.maximum(wr,np.clip((V[:,2]-1150)/40.0,0,1)[:,None]*0.6)
for _ in range(P.get('backsmooth',40)):
    V=V+wr*0.5*(L@V-V); V=V-wr*0.53*(L@V-V)
EYEC=np.zeros(len(V),bool); EYEZ=np.zeros(len(V),bool); WALL=np.zeros(len(V),bool); INNER=np.zeros(len(V),bool)
if P.get('reshape',1):
    # match the side silhouette at the chin/lower lip and bring the eyeballs forward (user review 2026-12-13)
    X_,Y_,V_=V[:,0],V[:,1],V[:,2]
    bx=np.round(X_/4).astype(int)+130; bv=np.round(V_/4).astype(int)+20
    G=np.full((bx.max()+2,bv.max()+2),1e9); np.minimum.at(G,(bx,bv),Y_)
    depth=Y_-G[bx,bv]
    sm=np.load('side_mask.npy')
    ref=np.array([np.where(sm[r])[0].min()-C if sm[r].any() else 1e9 for r in range(sm.shape[0])],float)
    mid=np.abs(X_)<40; rv=np.round(V_).astype(int)
    mod=np.full(sm.shape[0],1e9); np.minimum.at(mod,np.clip(rv[mid],0,sm.shape[0]-1),Y_[mid])
    R0,R1=P.get('chin_rows',[858,1057])
    gap=np.zeros(sm.shape[0]); rr=np.arange(R0,R1+1); ok=(ref[rr]<1e8)&(mod[rr]<1e8)
    gap[rr[ok]]=np.clip(mod[rr[ok]]-ref[rr[ok]],0,P.get('chin_max',65.0))
    gap=ndi.gaussian_filter1d(gap,P.get('chin_sig',3.0))*P.get('chin_k',1.0)
    gap[R1+P.get('chin_tail',4):]=0
    wx=1.0/(1.0+(X_/P.get('chin_w',90.0))**4)
    modc=mod.copy(); modc[R1+1:]=mod[R1]
    yfr=np.interp(V_,np.arange(len(modc)),np.where(modc<1e8,modc,0))
    wd=np.clip(1-np.maximum(depth,Y_-yfr)/P.get('chin_d',140.0),0,1)
    dY=np.interp(V_,np.arange(len(gap)),gap)*wx*wd
    print('chin: max shift px',dY.max(),'verts moved',(dY>0.5).sum())
    V[:,1]-=dY
    Y_=V[:,1]
    X_,Y_,V_=V[:,0],V[:,1],V[:,2]
    cols=np.arange(C-440,C-290); vref=np.full(len(cols),np.nan)
    for k,c in enumerate(cols):
        colm=sm[980:1100,c]; on=np.where(colm)[0]
        if len(on)==0: continue
        run=on[0]
        while run+1<len(colm) and colm[run+1]: run+=1
        vref[k]=980+run
    ys=cols-C
    selm=(np.abs(X_)<P.get('chinb_xsel',110))&(V_>980)&(V_<1100)&(Y_<-290)
    yb=np.round(Y_[selm]).astype(int); vmod=np.full(len(cols),np.nan)
    for k,yy in enumerate(ys):
        mm=np.abs(yb-yy)<=2
        if mm.any(): vmod[k]=V_[selm][mm].max()
    dvb=np.where(np.isfinite(vref)&np.isfinite(vmod),np.clip(vref-vmod,0,P.get('chinb_max',40.0)),0)
    dvb=ndi.gaussian_filter1d(dvb,4.0)
    vm_i=np.interp(Y_,ys,np.where(np.isfinite(vmod),vmod,0)); dv_i=np.interp(Y_,ys,dvb,left=0,right=0)
    wyb=np.clip((P.get('chinb_y1',-285)-Y_)/20.0,0,1); wvb=np.clip(1-(vm_i-V_)/40.0,0,1)*(V_>990)
    wxb=1.0/(1.0+(X_/P.get('chin_w',90.0))**4)
    dVb=dv_i*wyb*wvb*wxb
    print('chin bottom: max drop px',dVb.max())
    V[:,2]+=dVb
    wc=(np.clip(1-np.abs(V[:,2]-1058)/26.0,0,1)*np.clip(1-np.abs(V[:,0])/140.0,0,1)*(V[:,1]<-120))[:,None]
    for _ in range(P.get('chin_round',40)):
        V=V+wc*0.5*(L@V-V); V=V-wc*0.53*(L@V-V)
    wc2=(np.clip(1-np.abs(V[:,2]-P.get('fin_v',1062))/22.0,0,1)*np.clip(1-np.abs(V[:,0])/130.0,0,1)*(V[:,1]<-270)*(V[:,1]>-400))[:,None]
    for _ in range(P.get('fin_iters',30)):
        V=V+wc2*0.5*(L@V-V); V=V-wc2*0.53*(L@V-V)
    Y_=V[:,1]
    EB=P.get('eyeballs',[[-158,502,-210,45,45,-159,502,39,25],[148,502,-210,45,57,145,502,55,25]])
    yy=V[:,1].copy()
    for xc,vc,yc,R,Rx,ox,ov,hw,hh in EB:
        X_,V_=V[:,0],V[:,2]
        dx=X_-xc; dv=V_-vc; rn=np.sqrt((dx/Rx)**2+(dv/R)**2)
        Ys=yc-R*np.sqrt(np.clip(1-rn*rn,0,None))
        e=np.sqrt(((X_-ox)/hw)**2+((V_-ov)/hh)**2)
        near=(depth<70)&(rn<1+40.0/R)
        inner=near&(e<0.92)&(rn<1-3.0/R)
        lid=near&~inner&(rn<1+2.0/R)
        wr=np.clip(1-(rn-1)*R/40.0,0,1)*near*(~inner)
        for it in range(P.get('eye_iters',8)):
            yy=np.where(lid,np.minimum(yy,Ys-3),yy)
            for _ in range(3):
                yy=yy+wr*0.5*(L@yy-yy); yy=yy-wr*0.53*(L@yy-yy)
        yy=np.where(lid,np.minimum(yy,Ys-3),yy)
        # lid margin hugs the eyeball near the opening, so there is no deep wall in front of it
        rim=near&~inner&(e<1.35)&(rn<1-1.0/R)
        gap0=np.where(rim,(Ys-3)-yy,0)
        print('eye',xc,'rim gap before: mean',round(gap0[rim].mean(),1),'max',round(gap0[rim].max(),1))
        wh=np.clip((1.35-e)/0.43,0,1)*P.get('lid_hug',0.6)*rim
        yy=yy+wh*np.clip((Ys-3)-yy,0,None)
        for _ in range(3):
            yy=yy+wr*0.5*(L@yy-yy); yy=yy-wr*0.53*(L@yy-yy)
        yy=np.where(lid,np.minimum(yy,Ys-3),yy)
        yy=np.where(inner,np.maximum(yy,Ys+4),yy)
        INNER|=inner
        EYEZ|=(rn<1.8)
        EYEC|=near&(e<1.0)&~inner       # opening corners the eyeball does not cover: paint as lid, not eye white
        print('eye',xc,'lid verts',lid.sum(),'max lid pull',(V[:,1]-yy)[lid].max(),'opening verts pushed back',inner.sum(),'corner verts',(near&(e<1.0)&~inner).sum())
    V[:,1]=yy
def refine(V,F,maxlen,f_or,f_and,iters=10):
    # split stretched edges (eye walls) so they get their own projection weights instead of smearing
    for it in range(iters):
        E=np.stack([F[:,[0,1]],F[:,[1,2]],F[:,[2,0]]],1)            # (nf,3,2)
        ln=np.linalg.norm(V[E[...,0]]-V[E[...,1]],axis=2)
        lg=ln>maxlen
        if not lg.any(): break
        a=np.minimum(E[...,0],E[...,1]).astype(np.int64); b=np.maximum(E[...,0],E[...,1]).astype(np.int64)
        key=a*len(V)+b
        uk=np.unique(key[lg]); nv0=len(V)
        ua=uk//nv0; ub=uk%nv0
        V=np.concatenate([V,0.5*(V[ua]+V[ub])])
        f_or=[np.concatenate([f,f[ua]|f[ub]]) for f in f_or]
        f_and=[np.concatenate([f,f[ua]&f[ub]]) for f in f_and]
        pos=np.searchsorted(uk,key); pos=np.clip(pos,0,len(uk)-1)
        hit=(uk[pos]==key)
        M=np.where(hit,nv0+pos,-1)                                    # midpoint per face edge
        cnt=hit.sum(1)
        out=[F[cnt==0]]
        # rotate so the split pattern is canonical
        for c in (1,2,3):
            idx=np.where(cnt==c)[0]
            if len(idx)==0: continue
            f=F[idx]; m=M[idx]; h=hit[idx]
            if c==1: r=np.argmax(h,1)                                   # split edge -> edge 0
            elif c==2: r=np.argmin(h,1); r=(r+1)%3                      # unsplit edge -> edge 2
            else: r=np.zeros(len(idx),int)
            rr=(np.arange(3)[None,:]+r[:,None])%3
            f=np.take_along_axis(f,rr,1); m=np.take_along_axis(m,rr,1)
            A_,B_,C_=f[:,0],f[:,1],f[:,2]; m01,m12,m20=m[:,0],m[:,1],m[:,2]
            if c==1: out+= [np.stack([A_,m01,C_],1),np.stack([m01,B_,C_],1)]
            elif c==2: out+= [np.stack([A_,m01,C_],1),np.stack([m01,B_,m12],1),np.stack([m01,m12,C_],1)]
            else: out+= [np.stack([A_,m01,m20],1),np.stack([m01,B_,m12],1),np.stack([m20,m12,C_],1),np.stack([m01,m12,m20],1)]
        F=np.concatenate(out).astype(F.dtype)
        print('refine',it,'split edges',len(uk),'verts',len(V),'faces',len(F))
    return V,F,f_or,f_and
if P.get('refine',1):
    V,F,(EYEZ,),(EYEC,INNER)=refine(V,F,P.get('maxlen',4.5),[EYEZ],[EYEC,INNER])
    WALL=np.zeros(len(V),bool)
    n=len(V)
    i=np.concatenate([F[:,0],F[:,1],F[:,2],F[:,1],F[:,2],F[:,0]]); j=np.concatenate([F[:,1],F[:,2],F[:,0],F[:,0],F[:,1],F[:,2]])
    A=sparse.csr_matrix((np.ones(len(i)),(i,j)),shape=(n,n)); A.data[:]=1
    deg=np.asarray(A.sum(1)).ravel(); Dinv=sparse.diags(1/np.maximum(deg,1)); L=Dinv@A
def vnormals(V,F):
    fn=np.cross(V[F[:,1]]-V[F[:,0]],V[F[:,2]]-V[F[:,0]])
    N=np.zeros_like(V)
    for k in range(3): np.add.at(N,F[:,k],fn)
    return N/(np.linalg.norm(N,axis=1,keepdims=True)+1e-12)
N=vnormals(V,F)
# marching cubes winding: ensure normals point outward (compare with centroid)
c=V.mean(0); out=((V-c)*N).sum(1)
if out.mean()<0: N=-N; F=F[:,[0,2,1]]
# visibility maps from occupancy
m=occ>0.5
nx,ny,nv=m.shape
hitF=np.where(m.any(1), y0+np.argmax(m,1)*st, 1e9)          # (x,v) -> first Y
hitSp=np.where(m.any(0), x0+(nx-1-np.argmax(m[::-1],0))*st, -1e9)  # (y,v) -> max X
hitSn=np.where(m.any(0), x0+np.argmax(m,0)*st, 1e9)         # (y,v) -> min X
def samp2(arr,a,b,o0,o1):
    return ndi.map_coordinates(arr,[(a-o0)/st,(b-o1)/st],order=1,mode='nearest')
X,Y,Vv=V[:,0],V[:,1],V[:,2]
TOL=P.get('tol',6.0)
# visibility from the final (reshaped) surface: 2 px height maps built from the vertices themselves
def hmap(a,b,val,fn,init):
    ia=np.round(a/2).astype(int); ib=np.round(b/2).astype(int); ia-=ia.min(); ib-=ib.min()
    G=np.full((ia.max()+1,ib.max()+1),init); fn.at(G,(ia,ib),val)
    return G[ia,ib]
# eye region: true z-buffer visibility of the reshaped surface, with the eyeballs as occluders
def zraster(a,b,z,fsel,fn,init,box):
    a0,b0,a1,b1=box; Wd=int(a1-a0)+1; Hd=int(b1-b0)+1
    G=np.full((Wd,Hd),init)
    FA=a[F[fsel]]-a0; FB=b[F[fsel]]-b0; FZ=z[F[fsel]]
    L_=np.maximum.reduce([np.hypot(FA[:,i]-FA[:,(i+1)%3],FB[:,i]-FB[:,(i+1)%3]) for i in range(3)])
    nseg=np.clip(np.ceil(L_*1.5).astype(int)+1,2,400)
    for n in np.unique(nseg):
        k=np.where(nseg==n)[0]
        ii,jj=np.meshgrid(np.arange(n+1),np.arange(n+1)); m=(ii+jj)<=n
        l0=(ii[m]/n)[None,:]; l1=(jj[m]/n)[None,:]; l2=1-l0-l1
        pa=FA[k,0:1]*l0+FA[k,1:2]*l1+FA[k,2:3]*l2; pb=FB[k,0:1]*l0+FB[k,1:2]*l1+FB[k,2:3]*l2; pz=FZ[k,0:1]*l0+FZ[k,1:2]*l1+FZ[k,2:3]*l2
        ia=np.clip(np.round(pa).astype(int),0,Wd-1); ib=np.clip(np.round(pb).astype(int),0,Hd-1)
        fn.at(G,(ia.ravel(),ib.ravel()),pz.ravel())
    return G
visF=(Y-samp2(hitF,X,Vv,x0,v0))<TOL
visSp=(samp2(hitSp,Y,Vv,y0,v0)-X)<TOL
visSn=(X-samp2(hitSn,Y,Vv,y0,v0))<TOL
if EYEZ.any() and P.get('zvis',1):
    EBp=P.get('eyeballs',[[-158,502,-210,45,45,-159,502,39,25],[148,502,-210,45,57,145,502,55,25]])
    ez=np.where(EYEZ)[0]
    bx=(X[ez].min()-12,Vv[ez].min()-12,X[ez].max()+12,Vv[ez].max()+12)
    by=(Y[ez].min()-12,Vv[ez].min()-12,Y[ez].max()+12,Vv[ez].max()+12)
    fF=np.where((X[F].min(1)<bx[2])&(X[F].max(1)>bx[0])&(Vv[F].min(1)<bx[3])&(Vv[F].max(1)>bx[1]))[0]
    fS=np.where((Y[F].min(1)<by[2])&(Y[F].max(1)>by[0])&(Vv[F].min(1)<by[3])&(Vv[F].max(1)>by[1]))[0]
    ZF=zraster(X,Vv,Y,fF,np.minimum,1e9,bx)
    ZP=zraster(Y,Vv,X,fS[X[F[fS]].mean(1)>0],np.maximum,-1e9,by)
    ZN=zraster(Y,Vv,X,fS[X[F[fS]].mean(1)<0],np.minimum,1e9,by)
    ga,gb=np.mgrid[0:ZF.shape[0],0:ZF.shape[1]]; gx=ga+bx[0]; gv=gb+bx[1]
    sa,sb=np.mgrid[0:ZP.shape[0],0:ZP.shape[1]]; sy=sa+by[0]; sv=sb+by[1]
    for xc,vc,yc,R,Rx,*_ in EBp:
        q=1-((gx-xc)/Rx)**2-((gv-vc)/R)**2
        ZF=np.where(q>0,np.minimum(ZF,yc-R*np.sqrt(np.clip(q,0,None))),ZF)
        q=1-((sy-yc)/R)**2-((sv-vc)/R)**2
        xs=Rx*np.sqrt(np.clip(q,0,None))
        if xc>0: ZP=np.where(q>0,np.maximum(ZP,xc+xs),ZP)
        else: ZN=np.where(q>0,np.minimum(ZN,xc-xs),ZN)
    def look(G,a,b,box):
        return G[np.clip(np.round(a-box[0]).astype(int),0,G.shape[0]-1),np.clip(np.round(b-box[1]).astype(int),0,G.shape[1]-1)]
    vF=(Y[ez]-look(ZF,X[ez],Vv[ez],bx))<TOL
    vP=(look(ZP,Y[ez],Vv[ez],by)-X[ez])<TOL
    vN=(X[ez]-look(ZN,Y[ez],Vv[ez],by))<TOL
    visF[ez]=vF; visSp[ez]=vP; visSn[ez]=vN
    print('eye zone z-buffer visibility: front',vF.mean().round(3),'side+',vP.mean().round(3),'side-',vN.mean().round(3))
    HID=np.zeros(len(X),bool); HID[ez]=~(vF|vP|vN)
else:
    HID=np.zeros(len(X),bool)
fimg=np.asarray(Image.open('front.png').convert('RGB')).astype(np.float32)
simg=np.asarray(Image.open('side.png').convert('RGB')).astype(np.float32)
def sampimg(img,u,v):
    return np.stack([ndi.map_coordinates(img[...,k],[v,u],order=1,mode='nearest') for k in range(3)],1)
colF=sampimg(fimg,X+C,Vv); colS=sampimg(simg,Y+C,Vv)
fm=np.load('front_mask.npy'); smk=np.load('side_mask.npy')
fm=ndi.binary_erosion(fm,iterations=2); smk=ndi.binary_erosion(smk,iterations=2)
rI=np.clip(np.round(Vv).astype(int),0,1253)
inF=fm[rI,np.clip(np.round(X+C).astype(int),0,1253)]; inS=smk[rI,np.clip(np.round(Y+C).astype(int),0,1253)]
PW=P.get('pw',3.0)
wF=visF*np.clip(-N[:,1],0,1)**PW
wS=(visSp*np.clip(N[:,0],0,1)**PW+visSn*np.clip(-N[:,0],0,1)**PW)
back=np.clip(N[:,1],0,1)**PW*0.6   # back-facing: use side image (hair)
wS=wS+back*(Y>0)*P.get('backside',1.0)
wF=wF*np.where(Vv<1176,inF,1); wS=wS*np.where(Vv<1176,inS,1)
# face zone: prefer the front photo where it clearly shows the face
fz=((X/P.get('fzr',[250,430])[0])**2+((Vv-640)/P.get('fzr',[250,430])[1])**2)<1
visF2=(Y-samp2(hitF,X,Vv,x0,v0))<P.get('tol2',16.0)
fzone=fz&visF2&(N[:,1]<np.where(EYEZ,P.get('fz_ny_eye',-0.75),P.get('fz_ny',-0.45)))&(Y<-60)
wF=np.where(fzone,np.maximum(wF,0.35),wF); wS=np.where(fzone,wS*0.08,wS)
# back projection (hair texture seen from behind)
wB=np.clip(N[:,1],0,1)**2*(Y>-50)*P.get('backw',1.0)
wsum=wF+wS
col=(colF*wF[:,None]+colS*wS[:,None])/np.maximum(wsum,1e-6)[:,None]
known=(wsum>P.get('wmin',0.02))&(Vv<P.get('neck_known_max',1176))
print('known frac',known.mean(), 'visF',visF.mean(),'visS',(visSp|visSn).mean())
if P.get('dbg'): np.savez('/tmp/work/dbg.npz',X=X,Y=Y,V=Vv,N=N,visF=visF,visSp=visSp,visSn=visSn,wF=wF,wS=wS,known=known,inS=inS,inF=inF,fzone=fzone,EYEZ=EYEZ,WALL=WALL)
# diffuse fill unknown
cc=np.where(known[:,None],col,0.0); kk=known.astype(np.float64)
for it in range(400):
    s1=A@cc; s2=A@kk
    upd=(~known)&(s2>0)
    cc[upd]=s1[upd]/s2[upd][:,None]
    kk=np.where(upd,1.0,kk)
    known2=known|upd
    if it%50==0: print('fill',it,(~known2).sum())
    known=known2
    if known.all(): break
EYEC&=(N[:,1]<-0.35)
cc[EYEC]=P.get('lid_col',[92,58,48])
# opening verts sit behind the eyeball; give them a dark socket colour so stretched rim triangles shade dark instead of smearing the photo's eye white
INNER&=HID
cc[INNER]=P.get('socket_col',[58,40,32])
print('socket verts',INNER.sum())
col=np.clip(cc,0,255).astype(np.uint8)
# projection weights for the shader (smoothed over the mesh), front/side image UVs
wsum0=wF+wS+wB
wf_n=np.where(wsum0>1e-6,wF/np.maximum(wsum0,1e-6),0.0)
wb_n=np.where(wsum0>1e-6,wB/np.maximum(wsum0,1e-6),0.0)
kn=((wsum0>P.get('wmin',0.02))&(Vv<P.get('neck_known_max',1176))&~EYEC&~INNER).astype(np.float64)
for _ in range(P.get('wsmooth',6)):
    wf_n=0.5*wf_n+0.5*(L@wf_n); wb_n=0.5*wb_n+0.5*(L@wb_n); kn=0.5*kn+0.5*(L@kn)
uvF=np.stack([(X+C)/1254.0,1.0-Vv/1254.0],1); uvS=np.stack([(Y+C)/1254.0,1.0-Vv/1254.0],1)
# write binary ply in meters: blender X=X*S, Y=Y*S, Z=(VB-V)*S
Pm=np.stack([X*S,Y*S,(VB-Vv)*S],1).astype(np.float32)
Nm=np.stack([N[:,0],N[:,1],-N[:,2]],1).astype(np.float32)
# flipping V axis to Z mirrors orientation -> flip winding
Fw=F[:,[0,2,1]].astype(np.int32)
out=P.get('out','baba_head_hi.ply')
with open(out,'wb') as f:
    f.write(('ply\nformat binary_little_endian 1.0\nelement vertex %d\nproperty float x\nproperty float y\nproperty float z\nproperty float nx\nproperty float ny\nproperty float nz\nproperty uchar red\nproperty uchar green\nproperty uchar blue\nelement face %d\nproperty list uchar int vertex_indices\nend_header\n'%(len(Pm),len(Fw))).encode())
    vd=np.zeros(len(Pm),dtype=[('p','<f4',3),('n','<f4',3),('c','u1',3)]); vd['p']=Pm; vd['n']=Nm; vd['c']=col
    f.write(vd.tobytes())
    fd=np.zeros(len(Fw),dtype=[('k','u1'),('i','<i4',3)]); fd['k']=3; fd['i']=Fw
    f.write(fd.tobytes())
np.savez_compressed(out.replace('.ply','.npz'),verts=Pm,faces=Fw,normals=Nm,col=col,wf=wf_n.astype(np.float32),wb=wb_n.astype(np.float32),known=kn.astype(np.float32),uvF=uvF.astype(np.float32),uvS=uvS.astype(np.float32),scale=S,vbase=VB)
print('wrote',out,len(Pm),len(Fw), 'bbox m', Pm.min(0), Pm.max(0))
