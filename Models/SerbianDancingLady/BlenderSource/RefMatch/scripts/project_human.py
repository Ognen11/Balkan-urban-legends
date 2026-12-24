"""Stage 7b: paint the new human head (human_head.py) from the Bloodstained head plates. Copy of
project_head.py; writes Lady_Face_Color_human.png and leaves the eyes alone (they are painted per vertex).
blender -b data/stage7_human.blend --python project_human.py -- ROOT"""
import bpy, sys, os, numpy as np
argv=sys.argv[sys.argv.index('--')+1:]; ROOT=argv[0]
sys.path.insert(0,os.path.join(ROOT,'scripts')); import projlib as PL
# bake on the graphics card when there is one (the 57k-vertex head takes minutes on the CPU)
try:
    cp=bpy.context.preferences.addons['cycles'].preferences
    for kind in ('OPTIX','CUDA'):
        try:
            cp.compute_device_type=kind; cp.get_devices()
            if any(d.type==kind for d in cp.devices):
                for d in cp.devices: d.use=(d.type==kind)
                os.environ['BUL_DEVICE']='GPU'; print('[proj] device',kind); break
        except TypeError: pass
except Exception as e: print('[proj] no GPU',e)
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
# her real brows, as tapered strokes: (column, row, half thickness)
def stroke(pts):
    c,q,t=np.array(pts,float).T; rr=np.interp(xx[0],c,q); tt=np.interp(xx[0],c,t,left=0,right=0)
    return np.where(tt>0,np.clip((tt+2-np.abs(yy-rr))/4,0,1),0)
brows=np.maximum(stroke([(412,492,1),(455,489,8),(500,493,11),(545,503,11),(580,513,1)]),
                 stroke([(684,513,1),(722,502,11),(765,494,11),(805,491,8),(848,494,1)]))
prot=(ell(490,552,72,30)|ell(757,550,72,30)|ell(632,745,55,22)|ell(630,848,115,30))&(yy>468)|(brows>0.3)
ha=hair_alpha(pf,prot)
# inpaint the hair strands that cross the face in image space, so bruises and blood continue under them
pf[...,:3]=PL.fill(pf[...,:3],ha>0.6,wts=np.clip((ha-0.6)/0.4,0,1)).astype(np.float32)
# where the photo is used: a little inside her outline, plus neck and brows; the fringe is left out
hw=np.interp(yy[:,0],[520,560,600,700,760,810,860,910,960,1000,1020],[150,205,220,228,226,218,203,182,140,90,40])
zone=((np.abs(xx-631)<hw[:,None])&(yy>520)&(yy<1020))|((yy>985)&(np.abs(xx-631)<150))|ell(495,530,82,40)|ell(767,530,82,40)
oval=blur(zone.astype(np.float32),260)
fringe=blur((1-ha)*np.clip((600-yy)/30,0,1)*~prot*(np.abs(xx-631)<62),20)      # ha is 1 on skin, 0 on hair
oval=np.maximum(oval*(1-np.clip(fringe*1.2,0,1)),blur(brows,10)*0.85); oval[:300]=0
SKIN=np.median(pf[...,:3][ell(631,720,190,120)&(pf[...,:3].mean(2)>0.45)],0)   # her lit cheeks, not the shaded rim
print('[proj] plate edge skin',SKIN)
pf[...,:3]=pf[...,:3]*oval[...,None]+SKIN[None,None,:]*(1-oval[...,None]); pf[...,3]=1.0
PL.save_np(pf[::-1],os.path.join(ROOT,'data','plate_head_front_alpha.png'))
if 'plate' in argv: sys.exit()
views=[dict(name='front',img=pf,yaw=0,**HEAD,weight=1.0)]
hide=('Layered hair','Hair cards','Scalp cap')
for v in views: v['posimg']=PL.render_posimg(v,hide=hide)
def paint(objname,uv,size,outname,power,fillskin=None):
    o=bpy.data.objects[objname]
    shown=[x for x in bpy.data.objects if x!=o and not x.hide_render]      # the hair makes every bake pass slow
    for x in shown: x.hide_render=True
    pos,nrm,mask=PL.bake_maps(o,uv,size)
    for x in shown: x.hide_render=False
    col,ws=PL.project(pos,nrm,mask,views,power=power)
    known=(ws>0.02)&mask
    PL.log(objname,'known',known.sum(),'of',mask.sum())
    out=PL.fill(col,known)
    # base skin for whatever no plate sees: the old texture's light/dark variation, tinted to the plate skin
    base=None
    if fillskin is not None:
        oldimg=[n.image for n in o.material_slots[0].material.node_tree.nodes if n.type=='TEX_IMAGE' and n.image and 'normal' not in n.image.name.lower()][0]
        old=np.ones((size,size,3))   # the old texture belongs to the old UVs
        if old.shape[0]!=size:
            ix=(np.arange(size)*old.shape[0]/size).astype(int); old=old[ix][:,ix]
        lum=old.mean(2); lm=np.median(lum[mask]) if mask.any() else 0.5
        skin=np.array(fillskin) if fillskin is not None and len(fillskin)==3 and objname!='Face and neck' else SKIN.astype(np.float64)
        PL.log('skin tone',skin)
        base=skin[None,None,:]*np.clip((lum/max(lm,1e-3))**0.12,0.9,1.06)[...,None]
        base=base*(1-0.25*np.clip(-nrm[...,2:3]*1.5,0,1))       # under the jaw no photo reaches: shade it like the photo's throat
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
paint('Face and neck','UVMap',2048,'Lady_Face_Color_human.png',1.5,fillskin=[0.75,0.75,0.78])
print('DONE')
