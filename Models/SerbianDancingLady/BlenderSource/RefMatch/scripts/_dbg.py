import bpy, sys, os, numpy as np
ROOT=sys.argv[sys.argv.index('--')+1]
sys.path.insert(0,os.path.join(ROOT,'scripts')); import projlib as PL
rig=bpy.data.objects['DancingLadyRig']
if rig.animation_data:
    rig.animation_data.action=None
    for t in list(rig.animation_data.nla_tracks): t.mute=True
rig.data.pose_position='REST'
for pb in rig.pose.bones: pb.matrix_basis.identity()
v=dict(yaw=0,spx=0.000277,cx=0.001,cz=1.5631)
a=PL.render_posimg(v,hide=('Layered hair',))
al=a[...,3]>0.5; print('POS alpha frac',al.mean(), 'range',a[al][:,:3].min(0),a[al][:,:3].max(0))
print('center px',a[627,627], 'eye px', a[548,490])
o=bpy.data.objects['Eyes']; pos,nrm,mask=PL.bake_maps(o,'UVMap',256)
print('BAKE eyes mask',mask.sum(), pos[mask].min(0), pos[mask].max(0), 'nrm', nrm[mask][:3])
u,vv=PL.plate_uv(pos[mask],v); print('uv range',u.min(),u.max(),vv.min(),vv.max())
print('SHAPE',a.shape, bpy.context.scene.render.resolution_x, bpy.context.scene.render.pixel_aspect_x, bpy.context.scene.render.use_border)
ys,xs=np.where(al); print('alpha bbox',xs.min(),xs.max(),ys.min(),ys.max())
# find pixel whose position is closest to eye centre
P=np.array([-0.037,-0.06,1.585]); d=np.linalg.norm(a[...,:3]-P,axis=2); i=np.unravel_index(np.argmin(d),d.shape); print('closest to left eye',i,d[i])
rr,cc=np.where(al&(a[...,2]>1.3))
ex=(cc-627)*0.000277+0.001; ez=1.5631-(rr-627)*0.000277
X=a[rr,cc,0]; Z=a[rr,cc,2]
print('FITX',np.polyfit(ex,X,1),'FITZ',np.polyfit(ez,Z,1))
print('sc exposure',bpy.context.scene.view_settings.exposure,bpy.context.scene.view_settings.gamma,bpy.context.scene.view_settings.look, bpy.context.scene.sequencer_colorspace_settings.name, bpy.context.scene.display_settings.display_device)
for r,c in ((548,490),(548,757),(627,627),(300,627),(900,627),(627,400),(627,850)):
    print('PIX',r,c,a[r,c].round(4),'expect x',round((c-627)*0.000277+0.001,4),'z',round(1.5631-(r-627)*0.000277,4))
dg=bpy.context.evaluated_depsgraph_get(); fo=bpy.data.objects['Face and neck'].evaluated_get(dg)
co=np.array([v.co[:] for v in fo.data.vertices]); M=np.array(fo.matrix_world)
cw=co@M[:3,:3].T+M[:3,3]
i=np.argmin(cw[:,1]); print('EVAL nose tip',cw[i].round(4),'mw',M[:3,3])
m2=al&(a[...,2]>1.3); yv=np.where(m2,a[...,1],9); j=np.unravel_index(np.argmin(yv),yv.shape); print('IMG frontmost',j,a[j].round(4))
print('rig loc',bpy.data.objects['DancingLadyRig'].matrix_world.translation[:], 'face parent', fo.parent.name if fo.parent else None)
