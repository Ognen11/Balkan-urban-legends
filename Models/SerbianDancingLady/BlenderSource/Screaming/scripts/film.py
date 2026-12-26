"""Puts finished clips on the rig and films them.
blender -b data/s7_rig.blend --python film.py -- <clip,clip> [step=2] [yaw=30] [res=540x720] [sheet] [travel]"""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from common import *
A=sys.argv[sys.argv.index('--')+1:]; opt=dict(a.split('=') for a in A[1:] if '=' in a); rig=bpy.data.objects['DancingLadyRig']; rig.data.pose_position='POSE'; rig.animation_data_clear(); sc=bpy.context.scene; names=[b.name for b in rig.data.bones]
def flat(M): return M.transpose(0,2,1).reshape(-1) if M.ndim==3 else M.ravel()
def quats(M):
    from mathutils import Matrix as Mx
    return [Mx(m.tolist()).to_quaternion() for m in M]
def pose(c,f):
    for i,n in enumerate(names):
        pb=rig.pose.bones[n]; pb.rotation_mode='QUATERNION'; pb.rotation_quaternion=Matrix(c['q'][f,i].tolist()).to_quaternion()
    for n in('Pelvis','Jaw'): rig.pose.bones[n].location=c['loc_'+n][f]
    for o in bpy.data.objects:
        if o.type=='MESH' and o.data.shape_keys:
            for b in o.data.shape_keys.key_blocks[1:]:
                if 'face_'+b.name in c: b.value=float(c['face_'+b.name][f])
    v=float(min(1,c['face_Scream'][f]+.6*c['face_Snarl'][f])); [setattr(m.node_tree.nodes['scream'].inputs[0],'default_value',v) for m in bpy.data.materials if m.use_nodes and 'scream' in m.node_tree.nodes]
if __name__=='__main__':
    SHOW=('Lady body','Mouth inside','Eyes','Teeth upper','Teeth lower','Dress','Hair')
    for o in bpy.data.objects:
        if o.type=='MESH': o.hide_render=o.name not in SHOW
    studio(world=.75,key=2.6,fill=.8,vt='Standard'); sc.eevee.taa_render_samples=int(opt.get('aa',12)); W,H=map(int,opt.get('res','540x720').split('x')); step=int(opt.get('step',2)); yaws=[float(y) for y in opt.get('yaw','30').split(',')]
    bpy.ops.mesh.primitive_plane_add(size=30); fl=bpy.context.object; fl.name='floor'; m=mat('floor',(.10,.10,.11),.9,.1); fl.data.materials.append(m)
    # stripes show whether planted feet hold still
    tx=m.node_tree.nodes.new('ShaderNodeTexChecker'); tx.inputs['Scale'].default_value=60; tx.inputs[1].default_value=(.085,.085,.095,1); tx.inputs[2].default_value=(.13,.13,.14,1); gc=m.node_tree.nodes.new('ShaderNodeTexCoord'); mp=m.node_tree.nodes.new('ShaderNodeMapping'); m.node_tree.links.new(gc.outputs['Generated'],mp.inputs[0]); m.node_tree.links.new(mp.outputs[0],tx.inputs[0]); m.node_tree.links.new(tx.outputs[0],bsdf(m).inputs['Base Color'])
    sc.render.resolution_x,sc.render.resolution_y=W,H; sc.render.resolution_percentage=100; cam=sc.camera; cam.data.type='PERSP'; cam.data.lens=float(opt.get('lens',72)); SPD={'StreetWalk':1.2,'StreetRun':6.45}
    if 'mood' in A:   # night street feel: cold key from the side, faint warm rim, dark ground
        bpy.context.preferences.system.gl_texture_limit='CLAMP_1024'
        for l in [o for o in bpy.data.objects if o.type=='LIGHT']: bpy.data.objects.remove(l)
        sc.world.node_tree.nodes['Background'].inputs[1].default_value=.16
        def lamp(p,e,c,s):
            L=bpy.data.lights.new('l','AREA'); L.energy=e; L.color=c; L.size=s; o=bpy.data.objects.new('l',L); sc.collection.objects.link(o); o.location=p; o.rotation_euler=(Vector((0,0,1))-o.location).to_track_quat('-Z','Y').to_euler()
        lamp((-2.2,-3.2,3.2),170,(.80,.88,1),1.0); lamp((2.6,2.4,2.6),150,(1,.72,.45),.8); lamp((2.8,-2.4,1.4),26,(.6,.75,1),2)
    if 'fast' in A: sc.render.engine='BLENDER_WORKBENCH'; sh=sc.display.shading; sh.light='STUDIO'; sh.color_type='TEXTURE'; sh.show_cavity=True; sc.display.render_aa='5'
    # name: clip, first, last, step, yaw, distance, camera height, look-at height (60 fps clips filmed at 30)
    PLAN={'1_dance':('SerbianDance',0,600,2,12,4.7,1.1,.95),'2_stare':('Stare',90,210,2,-15,4.2,1.2,.95),'3_scream':('Scream',0,72,2,-20,4.2,1.2,.92),'4_scream_close':('Scream',0,72,2,-12,1.9,1.45,1.36),'5_walk':('StreetWalk',0,126,2,42,4.4,1.1,.92),'6_chase':('StreetRun',0,108,2,42,4.6,1.0,.88),'7_grab':('GrabShakeEat',0,153,2,42,4.4,1.2,.95),'8_throw':('RoofThrow',0,252,2,42,4.9,1.2,.95)}
    if A[0]=='plan':
        import time; sc.render.image_settings.file_format='PNG'; order=opt['only'].split(',') if 'only' in opt else list(PLAN)
        for nme in order:
            clip,a,b,st,y,d,h,tz=PLAN[nme]; z=np.load(f'{DATA}/clip_{clip}.npz'); c={k:z[k] for k in z.files}; n=len(c['q'])-(1 if c['loop'] else 0); out=f'{REN}/film/{nme}'; os.makedirs(out,exist_ok=True); t0=time.time(); k=0
            cam.location=(d*math.sin(math.radians(y)),-d*math.cos(math.radians(y)),h); cam.rotation_euler=(Vector((0,0,tz))-cam.location).to_track_quat('-Z','Y').to_euler()
            for i,f in enumerate(range(a,b,st)):
                fn=f'{out}/{i:04d}.png'
                if os.path.exists(fn): continue
                pose(c,f%n); mp.inputs['Location'].default_value=(0,-SPD.get(clip,0)*f/60/30,0); sc.render.filepath=fn; bpy.ops.render.render(write_still=True); k+=1
            print('FILMED',nme,k,'%.2f s each'%((time.time()-t0)/max(k,1)),flush=True)
        sys.exit()
    for clip in A[0].split(','):
        z=np.load(f'{DATA}/clip_{clip}.npz'); c={k:z[k] for k in z.files}; n=len(c['q'])-(1 if c['loop'] else 0); out=f'{REN}/anim/{clip}'; os.makedirs(out,exist_ok=True); [os.remove(out+'/'+x) for x in os.listdir(out)]; fr=[int(x) for x in opt['frames'].split(',')] if 'frames' in opt else range(0,n*int(opt.get('cycles',1)),step); i=0
        for f in fr:
            pose(c,f%n); mp.inputs['Location'].default_value=(0,-SPD.get(clip,0)*f/60/30,0)
            for y in yaws:
                a=math.radians(y); d=float(opt.get('dist',4.2)); h=float(opt.get('h',1.0)); tz=float(opt.get('tz',.92)); cam.location=(d*math.sin(a),-d*math.cos(a),h); cam.rotation_euler=(Vector((0,0,tz))-cam.location).to_track_quat('-Z','Y').to_euler(); sc.render.filepath=f'{out}/{i:04d}.png'; bpy.ops.render.render(write_still=True); i+=1
        print(clip,i,'pictures')
