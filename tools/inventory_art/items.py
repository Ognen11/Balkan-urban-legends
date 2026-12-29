"""Puts models of the game under a camera that looks straight down. Used by bag.py and item_icons.py."""
import bpy, os, math, tempfile
from mathutils import Matrix, Vector
HERE=os.path.dirname(os.path.abspath(__file__)).replace("\\","/")+"/"
R=os.path.normpath(HERE+"../..").replace("\\","/")+"/"
# name: (file, spin degrees, tilt x, fill)
ITEMS={
"battery":(R+"Models/BabaRoga/Props/Battery.glb",-25,0,.80),
"rakija":(R+"Models/QuestItems/RakijaBottle.glb",18,0,.98),
"cigs":(R+"Models/Player/Emotes/cigarette_pack.glb",-14,0,.72),
"lighter":(R+"Models/QuestItems/Lighter.glb",20,0,.70),
"key":(R+"Models/QuestItems/HouseKey.glb",-35,0,.92),
"salt":(R+"Models/BabaRoga/Props/SaltJar.glb",0,40,.86),
"card":(R+"Models/QuestItems/BirthdayCard.glb",-8,0,.92),
"map":(R+"Models/QuestItems/WorldMap.glb",-6,0,.86),
"despair":(R+"Models/BabaRoga/Props/DespairBottle.glb",-20,0,.94),
"hammer":(R+"CityAssets/Props/Sledgehammer/Sledgehammer.glb",40,0,1.05),
}
TEMP=tempfile.gettempdir().replace("\\","/")+"/"
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc=bpy.context.scene; sc.render.engine='CYCLES'
    p=bpy.context.preferences.addons['cycles'].preferences
    for t in ('OPTIX','CUDA'):
        try: p.compute_device_type=t; break
        except TypeError: pass
    p.get_devices()
    for d in p.devices: d.use=True
    sc.cycles.device='GPU'; sc.cycles.samples=96; sc.cycles.use_denoising=True
    sc.view_settings.view_transform='AgX'
    w=bpy.data.worlds.new("w"); sc.world=w; w.use_nodes=True
    return sc
def put(name, at=(0,0,0), cell=1.0, spin=None, extra=1.0):
    f,s,tilt,fill=ITEMS[name]; before=set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=f)
    new=[o for o in bpy.data.objects if o not in before]
    for o in [o for o in new if o.type in('LIGHT','CAMERA')]:
        bpy.data.objects.remove(o); new.remove(o)
    bpy.context.view_layer.update()
    ms=[o for o in new if o.type=='MESH']
    if not ms: print("EMPTY",name); return
    root=bpy.data.objects.new("root_"+name,None); bpy.context.scene.collection.objects.link(root)
    for o in new:
        if o.parent is None: o.parent=root
    root.rotation_euler=(math.radians(-90+tilt),0,0); bpy.context.view_layer.update()
    if name=='cigs':
        root.matrix_world=Matrix.Rotation(math.pi,4,'Y')@root.matrix_world; bpy.context.view_layer.update()
        m=bpy.data.materials.new('cigpaint'); m.use_nodes=True; nn=m.node_tree.nodes; b_=next(n for n in nn if n.type=='BSDF_PRINCIPLED'); b_.inputs['Roughness'].default_value=.45
        t=nn.new('ShaderNodeTexImage'); t.image=bpy.data.images.load(R+'Models/Player/Emotes/cigarette_pack_cigarette_pack_diff.png',check_existing=False); m.node_tree.links.new(t.outputs[0],b_.inputs['Base Color']); print('CIG',t.image.filepath,t.image.size[:])
        for o in ms:
            for sl in o.material_slots: sl.material=m
    turn=Matrix.Rotation(math.radians(s if spin is None else spin),4,'Z'); root.matrix_world=turn@root.matrix_world
    bpy.context.view_layer.update()
    def box():
        c=[o.matrix_world@Vector(v) for o in ms for v in o.bound_box]
        return Vector([min(v[i] for v in c) for i in range(3)]),Vector([max(v[i] for v in c) for i in range(3)])
    a,b=box(); k=cell*fill*extra/max(b.x-a.x,b.y-a.y)
    root.matrix_world=Matrix.Scale(k,4)@root.matrix_world; bpy.context.view_layer.update()
    a,b=box(); root.matrix_world=Matrix.Translation(Vector(at)-Vector(((a.x+b.x)/2,(a.y+b.y)/2,a.z)))@root.matrix_world
    bpy.context.view_layer.update(); a,b=box(); print("ITEM",name,round(k,2),[round(x,2) for x in b-a])
    return root
def area(loc,size,power,color,look=(0,0,0)):
    l=bpy.data.lights.new("a",'AREA'); l.size=size; l.energy=power; l.color=color
    o=bpy.data.objects.new("a",l); bpy.context.scene.collection.objects.link(o); o.location=loc
    o.rotation_euler=(Vector(look)-Vector(loc)).to_track_quat('-Z','Y').to_euler(); return o
def cam(loc,look,ortho=None,lens=50):
    c=bpy.data.cameras.new("c"); o=bpy.data.objects.new("c",c); bpy.context.scene.collection.objects.link(o); o.location=loc
    d=Vector(look)-Vector(loc)
    o.rotation_euler=(0,0,0) if abs(d.x)+abs(d.y)<1e-6 else d.to_track_quat('-Z','Y').to_euler()
    if ortho: c.type='ORTHO'; c.ortho_scale=ortho
    else: c.lens=lens
    c.clip_end=1000; bpy.context.scene.camera=o; return o
