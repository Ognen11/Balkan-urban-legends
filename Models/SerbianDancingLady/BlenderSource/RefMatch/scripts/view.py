"""Ortho renders framed like a reference plate, plus side-by-side and 50% overlay.
blender -b file.blend --python view.py -- OUTDIR PREFIX '{json}'
json: spx (m/px), cx, cz (world point at plate centre), views [[name, refpng or null, yaw_deg]], res, hide [names], pose 'rest'|'ref'"""
import bpy, sys, os, math, json, numpy as np
argv=sys.argv[sys.argv.index('--')+1:]; OUT=argv[0]; PRE=argv[1]; P=json.loads(argv[2])
REF=r"C:\Users\ognje\Documents\balkan-urban-legends\Models\SerbianDancingLady\BlenderSource\ModelingReferences\Bloodstained"
os.makedirs(OUT,exist_ok=True)
sc=bpy.context.scene
rig=bpy.data.objects.get('DancingLadyRig')
if rig:
    if rig.animation_data: rig.animation_data.action=None
    for pb in rig.pose.bones: pb.matrix_basis.identity()
    if P.get('pose')=='ref':
        import mathutils
        for side,sg in (('L',1),('R',-1)):
            pb=rig.pose.bones['UpperArm.'+side]
            pb.rotation_mode='XYZ'
        exec(open(os.path.join(os.path.dirname(__file__),'refpose.py')).read())
for o in list(bpy.data.objects):
    if o.type in('LIGHT','CAMERA'): bpy.data.objects.remove(o)
for n in P.get('hide',[]):
    o=bpy.data.objects.get(n)
    if o: o.hide_render=True
for n in P.get('showonly',[]) or []:
    pass
if P.get('showonly'):
    for o in bpy.data.objects:
        if o.type=='MESH': o.hide_render = o.name not in P['showonly']
SPX=P['spx']; RES=P.get('res',1254)
if P.get('clay'):
    cm=bpy.data.materials.new('clay'); cm.use_nodes=True
    b_=cm.node_tree.nodes['Principled BSDF']; b_.inputs['Base Color'].default_value=(0.6,0.6,0.6,1); b_.inputs['Roughness'].default_value=0.6
    for o in bpy.data.objects:
        if o.type=='MESH' and not o.hide_render:
            for i in range(len(o.material_slots)): o.material_slots[i].link='OBJECT'; o.material_slots[i].material=cm
sc.render.engine='BLENDER_EEVEE'
try: sc.eevee.taa_render_samples=P.get('samples',96)
except Exception: pass
try: sc.view_settings.view_transform=P.get('vt','AgX')
except: pass
sc.render.resolution_x=sc.render.resolution_y=RES
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True
bg=w.node_tree.nodes['Background']; bg.inputs[0].default_value=(0.12,0.12,0.135,1); bg.inputs[1].default_value=P.get('world',1.6)
LIGHTS=[]
def light(name,rot,e):
    d=bpy.data.lights.new(name,'SUN'); d.energy=e; d.angle=P.get('sunangle',0.6)
    o=bpy.data.objects.new(name,d); sc.collection.objects.link(o); o.rotation_euler=[math.radians(a) for a in rot]
    LIGHTS.append((o,[math.radians(a) for a in rot]))
if P.get('lights',1):
    if P.get('soft'):   # soft frontal studio light like the head plates
        light('key',(72,0,-18),2.4); light('fill',(80,0,35),1.1)
    else:
        light('key',(55,0,-30),2.6); light('fill',(70,0,140),0.9)
cd=bpy.data.cameras.new('cam'); cd.type='ORTHO'; cd.ortho_scale=1254*SPX; cd.clip_end=50
cam=bpy.data.objects.new('cam',cd); sc.collection.objects.link(cam); sc.camera=cam
cx,cz=P['cx'],P['cz']; cy=P.get('cy',0.0)
def readpng(p):
    im=bpy.data.images.load(p); w_,h_=im.size
    a=np.array(im.pixels[:],np.float32).reshape(h_,w_,4); bpy.data.images.remove(im); return a
def writepng(a,p):
    h_,w_=a.shape[:2]; im=bpy.data.images.new('o',w_,h_,alpha=True)
    im.pixels.foreach_set(np.ascontiguousarray(a,dtype=np.float32).ravel()); im.filepath_raw=p; im.file_format='PNG'; im.save(); bpy.data.images.remove(im)
for name,ref,yaw in P['views']:
    a=math.radians(yaw)   # yaw 0 = camera looking from -Y (front); 90 = from +X (left profile)
    d=5.0
    cam.location=(cx*math.cos(a)+d*math.sin(a), cy-d*math.cos(a)+cx*math.sin(a)*0, cz)
    # keep plate centre on the axis through (cx,cy,cz) rotated
    cam.location=(cx*math.cos(a)+ (d*math.sin(a)), cy+ cx*math.sin(a) - d*math.cos(a), cz)
    cam.rotation_euler=(math.radians(90),0,a)
    if P.get('camlights'):   # keep the studio lights fixed relative to the camera, like a photo turntable
        for o,r0 in LIGHTS: o.rotation_euler=(r0[0],r0[1],r0[2]+a)
    p=os.path.join(OUT,f'{PRE}_{name}.png'); sc.render.filepath=p; bpy.ops.render.render(write_still=True)
    if ref:
        r=readpng(os.path.join(REF,ref)); m=readpng(p)
        if r.shape!=m.shape:
            ys=(np.arange(m.shape[0])*r.shape[0]/m.shape[0]).astype(int); xs=(np.arange(m.shape[1])*r.shape[1]/m.shape[1]).astype(int); r=r[ys][:,xs]
        writepng(np.concatenate([r,m],1),os.path.join(OUT,f'{PRE}_{name}_vs.png'))
        ov=r.copy(); ov[...,:3]=0.5*r[...,:3]+0.5*m[...,:3]; writepng(ov,os.path.join(OUT,f'{PRE}_{name}_overlay.png'))
print('DONE')
