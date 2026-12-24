"""Stage 2: paint the head from the Bloodstained head plates by projection.
blender -b data/stage1_head.blend --python project_head.py -- ROOT"""
import bpy, sys, os, numpy as np
argv=sys.argv[sys.argv.index('--')+1:]; ROOT=argv[0]
sys.path.insert(0,os.path.join(ROOT,'scripts')); import projlib as PL
REF=os.path.join(os.path.dirname(ROOT),'ModelingReferences','Bloodstained')
TEX=os.path.join(ROOT,'textures')
rig=bpy.data.objects['DancingLadyRig']
if rig.animation_data:
    rig.animation_data.action=None
    for t in list(rig.animation_data.nla_tracks): t.mute=True
rig.data.pose_position='REST'
for pb in rig.pose.bones: pb.matrix_basis.identity()
bpy.context.view_layer.update()
HEAD=dict(spx=0.000277,cx=-0.0014,cz=1.5631)
def plate(name,mirror=False):
    a=PL.load_np(os.path.join(REF,name))[::-1].copy()    # top-down
    if mirror: a=a[:,::-1].copy()
    return a
def blur(m,r):
    for _ in range(r):
        m=(m+np.roll(m,1,0)+np.roll(m,-1,0)+np.roll(m,1,1)+np.roll(m,-1,1))/5
    return m
def hair_alpha(a,protect,grow=4,strict=False):
    rgb=a[...,:3]; lum=rgb.mean(2)
    bg=np.median(np.concatenate([rgb[:30].reshape(-1,3),rgb[:,:30].reshape(-1,3)]),0)
    isbg=np.abs(rgb-bg).sum(2)<0.06
    purple=(rgb[...,2]-rgb[...,1])>0.025          # bruises stay
    red=(rgb[...,0]-rgb[...,1])>0.05               # blood stays
    skinlike=((lum>0.42)|((lum>0.28)&(purple|red))) if strict else ((lum>0.30)|((lum>0.2)&(purple|red)))
    if strict: grow=7
    hair=(~skinlike)&~protect
    h=hair.astype(np.float32)
    for _ in range(grow): h=np.maximum.reduce([h,np.roll(h,1,0),np.roll(h,-1,0),np.roll(h,1,1),np.roll(h,-1,1)])
    al=1-np.clip(blur(h,3)*1.4,0,1)
    al*=1-blur(isbg.astype(np.float32),2)
    return al
H,W=1254,1254; yy,xx=np.mgrid[0:H,0:W]
def ell(cx,cy,rx,ry): return ((xx-cx)/rx)**2+((yy-cy)/ry)**2<1
# front plate: protect eyes, brows, nostrils, mouth corners
pf=plate('01_DancingLady_Head_Front.png')
prot=(ell(490,552,72,30)|ell(757,550,72,30)|ell(632,745,55,22)|ell(630,848,115,30))&(yy>468)
ha=hair_alpha(pf,prot)
# inpaint the hair strands that cross the face in image space, so bruises and blood continue under them
pf[...,:3]=PL.fill(pf[...,:3],ha>0.6,wts=np.clip((ha-0.6)/0.4,0,1)).astype(np.float32)
oval=np.clip((yy-500)/22,0,1)*blur(ell(627,770,250,320).astype(np.float32),30)
ring=(oval>0.5)&(oval<0.95); SKIN=np.median(pf[...,:3][ring&(pf[...,:3].mean(2)>0.45)],0)
print('[proj] plate edge skin',SKIN)
pf[...,:3]=pf[...,:3]*oval[...,None]+SKIN[None,None,:]*(1-oval[...,None]); pf[...,3]=1.0
ps=plate('02_DancingLady_Head_Left_Profile.png')
prot_s=ell(300,548,45,26)|ell(215,740,40,25)|ell(230,800,50,40)
ps[...,3]=hair_alpha(ps,prot_s,strict=True)*np.clip((yy-525)/10,0,1)
# right side: mirrored left profile, bruise and blood desaturated toward the skin tone
pr=ps[:,::-1].copy(); g=pr[...,:3].mean(2,keepdims=True); pr[...,:3]=g*np.array([0.985,0.985,1.02])
PL.save_np(pf[::-1],os.path.join(ROOT,'data','plate_head_front_alpha.png'))
views=[dict(name='front',img=pf,yaw=0,**HEAD,weight=1.0),
       dict(name='left',img=ps,yaw=90,**HEAD,weight=0.0),
       dict(name='right',img=pr,yaw=-90,**HEAD,weight=0.0)]
# right view framing: mirrored plate -> camera on -X; centre offset sign flips
views[2]['cx']=-HEAD['cx']
hide=('Layered hair',)
for v in views: v['posimg']=PL.render_posimg(v,hide=hide)
def paint(objname,uv,size,outname,power,fillskin=None):
    o=bpy.data.objects[objname]
    pos,nrm,mask=PL.bake_maps(o,uv,size)
    col,ws=PL.project(pos,nrm,mask,views,power=power)
    known=(ws>0.02)&mask
    PL.log(objname,'known',known.sum(),'of',mask.sum())
    out=PL.fill(col,known)
    # base skin for whatever no plate sees: the old texture's light/dark variation, tinted to the plate skin
    base=None
    if fillskin is not None:
        oldimg=[n.image for n in o.material_slots[0].material.node_tree.nodes if n.type=='TEX_IMAGE' and n.image and 'normal' not in n.image.name.lower()][0]
        old=PL.img_np(oldimg)[::-1][...,:3]
        if old.shape[0]!=size:
            ix=(np.arange(size)*old.shape[0]/size).astype(int); old=old[ix][:,ix]
        lum=old.mean(2); lm=np.median(lum[mask]) if mask.any() else 0.5
        skin=np.array(fillskin) if fillskin is not None and len(fillskin)==3 and objname!='Face and neck' else SKIN.astype(np.float64)
        PL.log('skin tone',skin)
        base=skin[None,None,:]*np.clip((lum/max(lm,1e-3))**0.12,0.9,1.06)[...,None]
        # seamless: carry the plate-minus-base difference smoothly into the unseen texels
        wk=np.clip(ws/0.12,0,1)*known
        diff=PL.fill(col-base,known,wts=wk)
        fade=PL.fill(np.ones_like(col),known,wts=wk)   # ~1 near known
        halo=wk.copy()
        for _ in range(40): halo=np.maximum(halo,PL._blur3(halo)*0.985)
        out=base+diff*halo[...,None]
        out=np.where(known[...,None],col*wk[...,None]+out*(1-wk[...,None]),out)
    rgba=np.concatenate([out,np.ones(out.shape[:2]+(1,))],2).astype(np.float32)
    path=os.path.join(TEX,outname); PL.save_np(rgba[::-1],path)
    np.save(os.path.join(ROOT,'data',outname.replace('.png','_known.npy')),known)
    return path
paint('Face and neck','UVMap',2048,'Lady_Face_Color.png',1.5,fillskin=[0.75,0.75,0.78])
paint('Eyes','UVMap',512,'Lady_Eyes_Color.png',1.0)
print('DONE')
