"""Body skin, exec'd by stage 4: made from plate 03's tone; bruised wrists and ankles, veins, dark nails, dirty soles."""
BS_=2048; bq=q[~face]; bl=(~face)&(t<20); bq=q[bl]; bt=np.concatenate([bq[:,[0,1,2]],bq[:,[0,2,3]]]); bu=nu[bl]; bu=np.concatenate([bu[:,[0,1,2]],bu[:,[0,2,3]]])*[BS_,-BS_]+[0,BS_]
Nr=normals(S['Basis'],q); m,k=raster(bu,bt,np.concatenate([S['Basis'],Nr],1)[bt],BS_,BS_,grow=1.5); X=m[...,:3]; Nn_=m[...,3:]
def noise3(X,s,seed):
    """Value noise in space, so it has no seams."""
    r=np.random.default_rng(seed).random((64,64,64)).astype(np.float32); p=X*s+100; i=np.floor(p).astype(int); f=(p-i).astype(np.float32); f=f*f*(3-2*f); i%=64; j=(i+1)%64; o=0
    for a in(0,1):
        for b in(0,1):
            for c in(0,1): o=o+(f[...,0] if a else 1-f[...,0])*(f[...,1] if b else 1-f[...,1])*(f[...,2] if c else 1-f[...,2])*r[(j if a else i)[...,0],(j if b else i)[...,1],(j if c else i)[...,2]]
    return o*2-1
b3=ref('03_DancingLady_Body_Front.png'); hs=b3[630:690,380:410].reshape(-1,3); HAND=np.median(hs[hs.mean(1)>.6],0); print('hand tone',HAND)
z=X[...,2]; n1=noise3(X,38,1); n2=noise3(X,110,2); n3=noise3(X,420,3); n4=noise3(X,1100,4)
c=SKIN*GAIN*(1+.035*n1+.03*n2+.025*n3+.02*n4)[...,None]; mix=lambda c,col,w:c*(1-np.clip(w,0,1)[...,None])+np.array(col)*np.clip(w,0,1)[...,None]
bone=lambda n:np.array(rig.data.bones[n].head_local); wr=bone('Hand.R'); an=bone('Foot.R'); fa=bone('Forearm.R'); along=((X-wr)@((wr-fa)/np.linalg.norm(wr-fa)))
arm=X[...,2]>.74
br=np.exp(-((along+.012)/.022)**2)*arm*(np.abs(X[...,0])>.19); c=mix(c,[.50,.42,.56],br*(.42+.3*n1+.25*n2)); an_=np.exp(-((z-.095)/.030)**2)*(z<.2); c=mix(c,[.52,.44,.57],an_*(.25+.3*n1+.2*n2))
v=1-np.abs(noise3(X*[1,1,.45]+.03*n1[...,None],62,7)); c=mix(c,[.50,.52,.60],ss(.93,.995,v)*.22*((z<.62)|(arm&(along>-.16))))      # veins
kn=np.exp(-(((X-(bone('Shin.R')+[0,-.045,0]))/[.05,.04,.055])**2).sum(-1)); c=mix(c,[.55,.44,.52],kn*(.35+.3*n2))
tipd=np.min([np.linalg.norm(X-np.array(b_.tail_local),axis=-1) for b_ in rig.data.bones if b_.name.endswith('3.R') and ('Finger' in b_.name or 'Thumb' in b_.name or 'Index' in b_.name or 'Middle' in b_.name or 'Ring' in b_.name or 'Pinky' in b_.name)] or [np.full(z.shape,9.)],0); c=mix(c,[.46,.33,.38],np.exp(-(tipd/.011)**2)*.55)
c=mix(c,[.33,.27,.25],(z<.045)*ss(-.2,-.9,Nn_[...,2])*(.75+.3*n2)); c=mix(c,[.42,.35,.33],(z<.12)*ss(.10,.035,z)*np.clip(.18+.5*n1+.3*n3,0,.6)); c=mix(c,[.60,.42,.46],(z<.06)*ss(-.10,-.15,X[...,1])*.4)
fl=ss(.45,.9,noise3(X,150,9)+.4*n3)*(arm&(along>-.05)); c=mix(c,[.30,.05,.05],fl*.55*ss(.0,.5,n1+.35))      # dried blood on the hands
bodyT=fill(np.where(k[...,None],c,0),k.astype(float)); img.save(TEX+'/Lady_Body.png',bodyT); lap('body painted')
