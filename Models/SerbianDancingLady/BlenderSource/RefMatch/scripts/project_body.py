"""Stage 5: paint the new dress and the hands/feet from the Bloodstained body plates by projection.
blender -b data/stage4_dress.blend --python project_body.py -- ROOT"""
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
BODY=dict(spx=0.001408,cx=0.0,cz=0.873)
rng=np.random.default_rng(5)
def plate(name):
    return PL.load_np(os.path.join(REF,name))[::-1].copy()
def blur(m,r):
    for _ in range(r): m=(m+np.roll(m,1,0)+np.roll(m,-1,0)+np.roll(m,1,1)+np.roll(m,-1,1))/5
    return m
def grow(m,n):
    m=m.astype(np.float32)
    for _ in range(n): m=np.maximum.reduce([m,np.roll(m,1,0),np.roll(m,-1,0),np.roll(m,1,1),np.roll(m,-1,1)])
    return m
def clean(a):
    """hair -> unknown (inpainted from the fabric around it); background -> unknown"""
    rgb=a[...,:3]; lum=rgb.mean(2)
    bg=np.median(np.concatenate([rgb[:30].reshape(-1,3),rgb[:,:30].reshape(-1,3)]),0)
    isbg=np.abs(rgb-bg).sum(2)<0.07
    red=(rgb[...,0]-rgb[...,1])>0.06
    hair=(lum<0.30)&~red
    bad=grow(hair,4)>0.5
    al=(1-np.clip(blur(grow(hair,4),2)*1.3,0,1))*(1-grow(isbg,2))
    a[...,:3]=PL.fill(rgb,(~bad)&(~isbg),wts=al).astype(np.float32)
    a[...,3]=np.clip(al+ (bad&~(grow(isbg,3)>0.5))*1.0,0,1)       # inpainted hair areas are still usable fabric
    return a
pf=clean(plate('03_DancingLady_Body_Front.png'))
ps=clean(plate('04_DancingLady_Body_Left_Profile.png'))
pr=ps[:,::-1].copy()          # right side: the left profile mirrored (front plate dominates where blood is)
PL.save_np(pf[::-1],os.path.join(ROOT,'data','plate_body_front_clean.png'))
views=[dict(name='front',img=pf,yaw=0,**BODY,weight=1.0),
       dict(name='left',img=ps,yaw=90,**BODY,weight=1.0),
       dict(name='right',img=pr,yaw=-90,**BODY,weight=0.55)]
hide=('Layered hair','Hair cards','Scalp cap')
for v in views: v['posimg']=PL.render_posimg(v,hide=hide)
# fabric tone from the plate: bright, unstained dress pixels on the skirt
H,W=pf.shape[:2]; yy,xx=np.mgrid[0:H,0:W]
reg=(yy>500)&(yy<1080)&(np.abs(xx-660)<90)
rgb=pf[...,:3]; lum=rgb.mean(2)
fab=reg&(lum>0.6)&((rgb[...,0]-rgb[...,1])<0.03)
LINEN=np.median(rgb[fab],0); PL.log('linen tone',LINEN)
def noise(shape,scales=((64,0.5),(16,0.3),(4,0.2))):
    out=np.zeros(shape)
    for s,a in scales:
        n=rng.standard_normal((shape[0]//s+2,shape[1]//s+2))
        iy=np.arange(shape[0])/s; ix=np.arange(shape[1])/s
        y0=iy.astype(int); x0=ix.astype(int); fy=(iy-y0)[:,None]; fx=(ix-x0)[None,:]
        n=(n[y0][:,x0]*(1-fy)*(1-fx)+n[y0+1][:,x0]*fy*(1-fx)+n[y0][:,x0+1]*(1-fy)*fx+n[y0+1][:,x0+1]*fy*fx)
        out+=a*n
    return out
def paint(objname,size,outname,power,base_fn):
    o=bpy.data.objects[objname]
    pos,nrm,mask=PL.bake_maps(o,'UVMap',size)
    col,ws=PL.project(pos,nrm,mask,views,power=power)
    known=(ws>0.02)&mask
    PL.log(objname,'known',int(known.sum()),'of',int(mask.sum()))
    base=base_fn(pos,nrm,mask,size)
    wk=np.clip(ws/0.15,0,1)*known
    diff=PL.fill(col-base,known,wts=wk)
    halo=wk.copy()
    for _ in range(30): halo=np.maximum(halo,PL._blur3(halo)*0.97)
    out=base+diff*halo[...,None]*0.8
    out=np.where(known[...,None],col*wk[...,None]+out*(1-wk[...,None]),out)
    if objname=='Lady dress':
        z=pos[...,2]
        for ze in (1.112,1.150):
            sh=np.exp(-((z-ze)/0.006)**2)*0.22*(np.abs(pos[...,0])<0.165); out=out*(1-sh[...,None])
        H2,W2=mask.shape; vv=1-(np.arange(H2)[:,None]+0.5)/H2     # uv v of each texel row (image is top-down)
        uu=(np.arange(W2)[None,:]+0.5)/W2
        sash=(vv<0.032)&np.ones_like(uu,bool)
        out=np.where(sash[...,None],out*np.array([0.90,0.89,0.87]),out)
    out=np.clip(out,0,1)
    rgba=np.concatenate([out,np.ones(out.shape[:2]+(1,))],2).astype(np.float32)
    path=os.path.join(TEX,outname); PL.save_np(rgba[::-1],path)
    return path
def dress_base(pos,nrm,mask,size):
    n=noise((size,size))
    b=LINEN[None,None,:]*(1+0.025*n[...,None])
    # faint grime toward the hem and at the back of the skirt
    z=pos[...,2]; g=np.clip((0.40-z)/0.25,0,1)*0.10
    b=b*(1-g[...,None])+np.array([0.55,0.50,0.46])*g[...,None]
    return b
# the dress must not pick up the hands that hang in front of the skirt in the plates
H_,W_=pf.shape[:2]; Y_,X_=np.mgrid[0:H_,0:W_]
def ell_(cx,cy,rx,ry): return ((X_-cx)/rx)**2+((Y_-cy)/ry)**2<1
skin_views=[dict(v) for v in views]
hm={'front':ell_(395,680,45,75)|ell_(852,680,45,75),'left':ell_(605,670,55,95),'right':ell_(W_-1-605,670,55,95)}
for v in views:
    im=v['img'].copy(); im[...,3]=im[...,3]*(1-blur(hm[v['name']].astype(np.float32),3)); v['img']=im
paint('Lady dress',2048,'Lady_Dress_Color.png',2.5,dress_base)
views[:]=skin_views
# hands and feet: base = the old texture's variation tinted to the plate skin
SK=np.median(rgb[(yy>620)&(yy<720)&((np.abs(xx-395)<20)|(np.abs(xx-850)<20))&(lum>0.55)],0); PL.log('skin',SK)
def skin_base(pos,nrm,mask,size):
    o=bpy.data.objects['Hands and feet']
    oldimg=[n.image for n in o.material_slots[0].material.node_tree.nodes if n.type=='TEX_IMAGE' and n.image and 'normal' not in n.image.name.lower()][0]
    old=PL.img_np(oldimg)[::-1][...,:3]
    if old.shape[0]!=size:
        ix=(np.arange(size)*old.shape[0]/size).astype(int); old=old[ix][:,ix]
    l=old.mean(2); lm=np.median(l[mask])
    return SK[None,None,:]*np.clip((l/lm)**0.35,0.82,1.08)[...,None]
paint('Hands and feet',1024,'Lady_HandsFeet_Color.png',1.5,skin_base)
print('DONE')
