"""Projection painting helpers: bake world-space position/normal maps in UV space, render position images
from plate-framed ortho cameras, and blend reference plates onto the texture with visibility tests."""
import bpy, os, math, numpy as np
REF=None
OFF=10.0   # emission cannot carry negative values: everything is baked +OFF
def set_ref(p):
    global REF; REF=p
def log(*a): print('[proj]',*a,flush=True)
def img_np(im):
    w,h=im.size; return np.array(im.pixels[:],np.float32).reshape(h,w,4)
def load_np(path):
    im=bpy.data.images.load(path,check_existing=False); a=img_np(im); bpy.data.images.remove(im); return a
def save_np(a,path,fmt='PNG'):
    h,w=a.shape[:2]
    if a.shape[2]==3: a=np.concatenate([a,np.ones((h,w,1),np.float32)],2)
    im=bpy.data.images.new('tmp_save',w,h,alpha=True,float_buffer=(fmt=='OPEN_EXR'))
    im.pixels.foreach_set(np.ascontiguousarray(a,np.float32).ravel()); im.filepath_raw=path; im.file_format=fmt
    if fmt=='PNG': im.alpha_mode='STRAIGHT'
    im.save(); bpy.data.images.remove(im)
def emission_mat(name,socket,comp):
    m=bpy.data.materials.new(name); m.use_nodes=True; nt=m.node_tree; nt.nodes.clear()
    g=nt.nodes.new('ShaderNodeNewGeometry'); e=nt.nodes.new('ShaderNodeEmission'); o=nt.nodes.new('ShaderNodeOutputMaterial')
    sp=nt.nodes.new('ShaderNodeSeparateXYZ'); ad=nt.nodes.new('ShaderNodeMath'); ad.operation='ADD'; ad.inputs[1].default_value=OFF
    nt.links.new(g.outputs[socket],sp.inputs[0])
    if comp<3: nt.links.new(sp.outputs[comp],ad.inputs[0])
    else: ad.inputs[0].default_value=0.0          # calibration: constant OFF
    nt.links.new(ad.outputs[0],e.inputs['Color'])
    nt.links.new(e.outputs[0],o.inputs[0]); return m
def bake_maps(obj,uvname,size):
    """world-space position and normal per texel (evaluated mesh, current pose). Returns pos,nrm,(mask)"""
    sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.samples=1; sc.cycles.device=os.environ.get('BUL_DEVICE','CPU')
    sc.render.bake.margin=0; sc.view_settings.view_transform='Standard'
    me=obj.data; saved=[s.material for s in obj.material_slots]; old_uv=me.uv_layers.active.name
    me.uv_layers.active=me.uv_layers[uvname]
    for ln in me.uv_layers: ln.active_render=(ln.name==uvname)
    out={}
    sc.render.bake.use_clear=False
    for kind,sock,comp in [(k,s_,c) for k,s_ in (('pos','Position'),('nrm','Normal')) for c in range(3)]+[('cal','Position',3)]:
        img=bpy.data.images.new(f'bake_{kind}',size,size,float_buffer=True,alpha=True)
        img.pixels.foreach_set(np.zeros(size*size*4,np.float32))
        m=emission_mat('bk_'+kind,sock,comp); t=m.node_tree.nodes.new('ShaderNodeTexImage'); t.image=img; m.node_tree.nodes.active=t
        if not obj.material_slots: me.materials.append(m)
        for s in obj.material_slots: s.material=m
        for o in bpy.context.view_layer.objects: o.select_set(o==obj)
        bpy.context.view_layer.objects.active=obj
        bpy.ops.object.bake(type='EMIT')
        out[(kind,comp)]=img_np(img)[::-1].copy(); bpy.data.images.remove(img); bpy.data.materials.remove(m)
    for s,m in zip(obj.material_slots,saved): s.material=m
    me.uv_layers.active=me.uv_layers[old_uv]
    for ln in me.uv_layers: ln.active_render=(ln.name==old_uv)
    cal=out[('cal',3)][...,0]; mask=cal>OFF*0.5; k=np.where(mask,cal/OFF,1.0)[...,None]
    log('bake colour scale',float(np.median(k[mask])) if mask.any() else None)
    pos=np.stack([out[('pos',c)][...,0] for c in range(3)],2)/k-OFF; nrm=np.stack([out[('nrm',c)][...,0] for c in range(3)],2)/k-OFF
    n=np.linalg.norm(nrm,axis=2,keepdims=True); nrm=nrm/np.maximum(n,1e-6)
    return pos,nrm,mask
def view_frame(v):
    a=math.radians(v['yaw']); right=np.array([math.cos(a),math.sin(a),0.0]); fwd=np.array([-math.sin(a),math.cos(a),0.0])
    T=v['cx']*right+np.array([0.0,v.get('cy',0.0),v['cz']])
    return right,fwd,T
def plate_uv(P,v):
    right,fwd,T=view_frame(v); res=v.get('res',1254)
    u=res/2+((P-T)@right)/v['spx']; vv=res/2-(P[...,2]-T[2])/v['spx']
    return u,vv
def render_posimg(v,hide=()):
    """render world positions seen from the plate camera (all visible meshes occlude)"""
    sc=bpy.context.scene; res=v.get('res',1254)
    sc.render.engine='CYCLES'; sc.cycles.samples=1; sc.cycles.device=os.environ.get('BUL_DEVICE','CPU'); sc.cycles.pixel_filter_type='BOX'; sc.cycles.filter_width=0.01
    sc.render.resolution_x=sc.render.resolution_y=res; sc.render.resolution_percentage=100
    sc.view_settings.view_transform='Standard'; sc.render.film_transparent=True
    sc.render.image_settings.file_format='OPEN_EXR'; sc.render.image_settings.color_depth='32'
    keep={}
    for o in sc.objects:
        if o.type=='MESH':
            keep[o.name]=(o.hide_render,[s_.material for s_ in o.material_slots])
            if o.name in hide: o.hide_render=True
    for o in list(sc.objects):
        if o.type in ('CAMERA','LIGHT'): bpy.data.objects.remove(o)
    for mk in sc.timeline_markers: mk.camera=None
    right,fwd,T=view_frame(v)
    cd=bpy.data.cameras.new('pc'); cd.type='ORTHO'; cd.ortho_scale=res*v['spx']; cd.clip_end=50
    cam=bpy.data.objects.new('pc',cd); sc.collection.objects.link(cam); sc.camera=cam
    cam.location=tuple(T-5.0*fwd); cam.rotation_euler=(math.radians(90),0,math.radians(v['yaw']))
    bpy.context.view_layer.update(); print('CAMDBG',cam.matrix_world.translation[:],cd.ortho_scale,sc.camera.name,sc.render.use_border,cd.shift_x,cd.shift_y,cd.sensor_fit, [m.camera for m in sc.timeline_markers], sc.render.use_multiview)
    chans=[]
    for comp in range(4):
        m=emission_mat('posimg',  'Position',comp)
        for o in sc.objects:
            if o.type=='MESH':
                if not o.material_slots: o.data.materials.append(m)
                for s_ in o.material_slots: s_.material=m
        path=os.path.join(bpy.app.tempdir,'posimg%d.exr'%comp); sc.render.filepath=path
        bpy.ops.render.render(write_still=True)
        chans.append(load_np(path)[::-1]); bpy.data.materials.remove(m)
    k=np.where(chans[3][...,3]>0.5,chans[3][...,0]/OFF,1.0)
    a=np.stack([chans[0][...,0]/k,chans[1][...,0]/k,chans[2][...,0]/k,chans[0][...,3]],2); a[...,:3]-=OFF
    print('[proj] render colour scale',float(np.median(k[chans[3][...,3]>0.5])) if (chans[3][...,3]>0.5).any() else None)
    for o in sc.objects:
        if o.name in keep:
            hr,mats=keep[o.name]; o.hide_render=hr
            for s_,mm in zip(o.material_slots,mats): s_.material=mm
    bpy.data.objects.remove(cam)
    sc.render.image_settings.file_format='PNG'; sc.render.film_transparent=False
    return a   # (res,res,4) world pos + alpha
def sample(img,u,v):
    """bilinear sample img (H,W,C) at float pixel coords (u right, v down)"""
    H,W=img.shape[:2]
    u=np.clip(u,0,W-1.001); v=np.clip(v,0,H-1.001)
    u0=np.floor(u).astype(int); v0=np.floor(v).astype(int); fu=(u-u0)[...,None]; fv=(v-v0)[...,None]
    return (img[v0,u0]*(1-fu)*(1-fv)+img[v0,u0+1]*fu*(1-fv)+img[v0+1,u0]*(1-fu)*fv+img[v0+1,u0+1]*fu*fv)
def project(pos,nrm,mask,views,power=3.0,tol=0.003):
    """returns colour (H,W,3), weight sum (H,W)"""
    H,W=mask.shape; acc=np.zeros((H,W,3),np.float64); ws=np.zeros((H,W),np.float64)
    for v in views:
        plate=v['img']                                  # (res,res,4) top-down, rgb in [0,1]
        u,vv=plate_uv(pos,v)
        right,fwd,T=view_frame(v)
        facing=np.clip(-(nrm@fwd),0,1)**power
        pim=v['posimg']; res=pim.shape[0]
        ui=np.clip(np.round(u).astype(int),0,res-1); vi=np.clip(np.round(vv).astype(int),0,res-1)
        seen=pim[vi,ui]; vis=(seen[...,3]>0.5)&(np.linalg.norm(seen[...,:3]-pos,axis=2)<tol)
        inb=(u>=0)&(u<plate.shape[1]-1)&(vv>=0)&(vv<plate.shape[0]-1)
        col=sample(plate,u,vv)
        ok=col[...,3] if plate.shape[2]==4 else np.ones((H,W))
        w=facing*vis*inb*mask*ok*v.get('weight',1.0)
        acc+=col[...,:3]*w[...,None]; ws+=w
        log('view',v.get('name'),'texels used',int((w>0.01).sum()))
    return acc/np.maximum(ws,1e-9)[...,None],ws
def _blur3(a):
    return (a*4+np.roll(a,1,0)*2+np.roll(a,-1,0)*2+np.roll(a,1,1)*2+np.roll(a,-1,1)*2+np.roll(np.roll(a,1,0),1,1)+np.roll(np.roll(a,1,0),-1,1)+np.roll(np.roll(a,-1,0),1,1)+np.roll(np.roll(a,-1,0),-1,1))/16
def fill(col,known,valid=None,levels=12,wts=None):
    """smooth pull-push: fill unknown texels from known ones (bilinear-ish upsampling, no blocks)"""
    w0=known.astype(np.float64) if wts is None else wts.astype(np.float64)
    c=np.where(w0[...,None]>0,col,0.0).astype(np.float64)
    pyr=[(c,w0)]
    for l in range(levels):
        c,w=pyr[-1]
        if min(c.shape[:2])<4: break
        H,W=c.shape[:2]; H2,W2=H//2*2,W//2*2
        cc=c[:H2,:W2]*w[:H2,:W2,None]; ww=w[:H2,:W2]
        cs=cc[0::2,0::2]+cc[1::2,0::2]+cc[0::2,1::2]+cc[1::2,1::2]; wsum=ww[0::2,0::2]+ww[1::2,0::2]+ww[0::2,1::2]+ww[1::2,1::2]
        pyr.append((cs/np.maximum(wsum,1e-9)[...,None],np.minimum(wsum,1.0)))
    c,w=pyr[-1]
    for l in range(len(pyr)-2,-1,-1):
        cf,wf=pyr[l]; H,W=cf.shape[:2]
        up=np.repeat(np.repeat(c,2,0),2,1); up=np.pad(up,((0,H-up.shape[0]),(0,W-up.shape[1]),(0,0)),mode='edge')
        up=_blur3(_blur3(up))
        c=cf*wf[...,None]+up*(1-wf[...,None])
    return c
