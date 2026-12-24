import bpy, sys, os, math, colorsys
from mathutils import Vector
argv=sys.argv[sys.argv.index('--')+1:]; ROOT=argv[0]
out=os.path.join(ROOT,'renders'); sc=bpy.context.scene
for o in list(bpy.data.objects):
    if o.type in('LIGHT','CAMERA'): bpy.data.objects.remove(o)
objs=[o for o in bpy.data.objects if o.type=='MESH' and o.name!='BabaRoga_Head_HighRes' and not any(c.name=='glTF_not_exported' for c in o.users_collection)]
for o in bpy.data.objects:
    if o.type=='MESH' and o not in objs: o.hide_render=True
legend=[]
for i,o in enumerate(objs):
    h=i/len(objs); c=colorsys.hsv_to_rgb(h,0.9,1.0)
    m=bpy.data.materials.new('id_'+o.name)
    try: m.use_nodes=True
    except: pass
    nt=m.node_tree; [nt.nodes.remove(n) for n in list(nt.nodes)]
    e=nt.nodes.new('ShaderNodeEmission'); e.inputs[0].default_value=(*c,1); oo=nt.nodes.new('ShaderNodeOutputMaterial'); nt.links.new(e.outputs[0],oo.inputs[0])
    o.data.materials.clear(); o.data.materials.append(m)
    legend.append((o.name,[round(x,2) for x in c]))
print('LEGEND',legend)
sc.render.engine='BLENDER_EEVEE'; sc.view_settings.view_transform='Standard'
w=bpy.data.worlds.new('rw'); sc.world=w
cd=bpy.data.cameras.new('cam'); cam=bpy.data.objects.new('cam',cd); sc.collection.objects.link(cam); sc.camera=cam
sc.render.resolution_x=900; sc.render.resolution_y=1300
ctr=Vector((0,-0.1,0.75))
for n,az in(('front',0),('threequarter',35),('side',90)):
    a=math.radians(az); d=Vector((math.sin(a),-math.cos(a),0)); cd.lens=50
    cam.location=ctr+d*3.6+Vector((0,0,0.3)); cam.rotation_euler=(ctr-cam.location).to_track_quat('-Z','Y').to_euler()
    sc.render.filepath=os.path.join(out,'ids_'+n+'.png'); bpy.ops.render.render(write_still=True)
