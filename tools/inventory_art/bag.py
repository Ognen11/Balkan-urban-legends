"""The bag behind the inventory: a linen cloth with 20 pockets and a strap with 5 loops.
Run: blender -b -P tools/inventory_art/bag.py   Then turn the PNG into UI/Bag/bag.jpg, see README.md.
The pockets sit where Items/adventure_menu.gd has its slots."""
import os, sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import items as I, bpy, math, random
from mathutils import Vector, noise
test='test' in sys.argv
T=I.R+"Models/BabaRoga/Props/BlenderSource/textures/"; L=I.R+"CityAssets/Landmarks/Textures/"
random.seed(4)
def mat(name,diff,nor,rough=None,arm=None,scale=.25,tint=None,nstr=1.0,hsv=None):
    m=bpy.data.materials.new(name); m.use_nodes=True; n=m.node_tree.nodes; l=m.node_tree.links
    b=next(x for x in n if x.type=='BSDF_PRINCIPLED'); g=n.new('ShaderNodeTexCoord'); mp=n.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value=(scale,)*3; l.new(g.outputs['Object'],mp.inputs[0])
    def tex(p,cs):
        t=n.new('ShaderNodeTexImage'); t.image=bpy.data.images.load(p); t.image.colorspace_settings.name=cs; t.projection='BOX'; t.projection_blend=.1; l.new(mp.outputs[0],t.inputs[0]); return t
    c=tex(diff,'sRGB').outputs[0]
    if tint:
        x=n.new('ShaderNodeMix'); x.data_type='RGBA'; x.blend_type='MULTIPLY'; x.inputs[0].default_value=1; l.new(c,x.inputs[6]); x.inputs[7].default_value=(*tint,1); c=x.outputs[2]
    l.new(c,b.inputs['Base Color'])
    nm=n.new('ShaderNodeNormalMap'); nm.inputs[0].default_value=nstr; l.new(tex(nor,'Non-Color').outputs[0],nm.inputs[1]); l.new(nm.outputs[0],b.inputs['Normal'])
    if rough: l.new(tex(rough,'Non-Color').outputs[0],b.inputs['Roughness'])
    if arm:
        s=n.new('ShaderNodeSeparateColor'); l.new(tex(arm,'Non-Color').outputs[0],s.inputs[0]); l.new(s.outputs[1],b.inputs['Roughness'])
    return m
def poly(name): return dict(diff=T+name+"_diff_2k.jpg",nor=T+name+"_nor_gl_2k.jpg",arm=T+name+"_arm_2k.jpg")
def sheet(w,h,at,m,amp,freq,n=260,seed=0,flat=None,frame=.0):
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=n,y_subdivisions=int(n*h/w),size=1,location=(0,0,0)); o=bpy.context.object
    for v in o.data.vertices:
        x,y=v.co.x*w,v.co.y*h
        e=min(w/2-abs(x),h/2-abs(y))
        z=noise.fractal(Vector((x*freq+seed,y*freq,0)),1,2,4)*amp
        r=noise.noise(Vector((x*.6+seed*3,y*.35,4)))
        z+=amp*1.6*max(0,1-abs(r)*9)             # a few soft creases
        if frame and e<.25: x+=noise.noise(Vector((y*1.3,seed,1)))*frame; y+=noise.noise(Vector((x*1.3,seed,2)))*frame
        v.co=(x,y,z)
    o.location=at; o.data.materials.append(m); bpy.ops.object.shade_smooth()
    if frame: s=o.modifiers.new('s','SOLIDIFY'); s.thickness=.03
    return o
def box(w,h,d,at,m,bev=.03,rot=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=at,rotation=(0,0,rot)); o=bpy.context.object; o.scale=(w,h,d); bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    b=o.modifiers.new('b','BEVEL'); b.width=bev; b.segments=3; o.data.materials.append(m); return o
def flatmat(name,c,r=.8,metal=0):
    m=bpy.data.materials.new(name); m.use_nodes=True; b=next(x for x in m.node_tree.nodes if x.type=='BSDF_PRINCIPLED'); b.inputs['Base Color'].default_value=(*c,1); b.inputs['Roughness'].default_value=r; b.inputs['Metallic'].default_value=metal; return m
def stitch(a,b,m,z,step=.105,r=.013):
    a,b=Vector(a),Vector(b); d=b-a; n=int(d.length/step); u=d.normalized(); c=bpy.data.curves.new('st','CURVE'); c.dimensions='3D'; c.bevel_depth=r; c.bevel_resolution=2
    for i in range(n):
        p=a+u*(i+.2)*step; q=a+u*(i+.78)*step; j=lambda:Vector((random.uniform(-.008,.008),random.uniform(-.008,.008),0))
        s=c.splines.new('POLY'); s.points.add(2)
        for k,(t,h) in enumerate(((0,-.012),(.5,.012),(1,-.012))): w=p.lerp(q,t)+j(); s.points[k].co=(w.x,w.y,z+h,1)
    o=bpy.data.objects.new('st',c); bpy.context.scene.collection.objects.link(o); c.materials.append(m); return o
sc=I.reset(); bg=sc.world.node_tree.nodes['Background']; bg.inputs[0].default_value=(.10,.09,.085,1); bg.inputs[1].default_value=.55
# grid: cell centres
GX=[-4.9+i*1.06 for i in range(5)]; GY=[2.42-i*1.06 for i in range(4)]; QY=-2.45; C=1.06
wood=mat('wood',**poly('wood_table_worn'),scale=.16,tint=(.55,.5,.47)); linen=mat('linen',**poly('rough_linen'),scale=.32,tint=(.66,.49,.30) ,nstr=1.6); wool=mat('wool',**poly('poly_wool_herringbone'),scale=.4,tint=(.35,.28,.24))
planks=mat('pl',**poly('weathered_planks'),scale=.3,tint=(.62,.5,.4)); leather=mat('le',L+"leather_color.jpg",L+"leather_normal.jpg",L+"leather_rough.jpg",scale=.5,tint=(.55,.36,.24)); red=flatmat('red',(.30,.018,.015),.75); brass=flatmat('br',(.45,.29,.10),.35,1)
x0,x1=GX[0]-C/2,GX[-1]+C/2; y0,y1=GY[-1]-C/2,GY[0]+C/2; cx=(x0+x1)/2
sheet(26,16,(0,0,-.30),wood,.0,1,n=40)
sheet(12.1,7.1,(0,-.05,-.10),wool,.018,.5,seed=3,frame=.07)
sheet(x1-x0+.5,y1-y0+.42,(cx,(y0+y1)/2,-.02),linen,.030,.9,seed=7,frame=.045)
for i in range(6): X=x0+i*C; stitch((X,y0,0),(X,y1,0),red,.045)
for i in range(5): Y=y0+i*C; stitch((x0,Y,0),(x1,Y,0),red,.045)
# quick row: a leather strap with five loops
box(x1-x0+.55,1.12,.07,(cx,QY,.0),leather,.03)
for s in(-1,1): stitch((x0-.2,QY+s*.49,0),(x1+.2,QY+s*.49,0),flatmat('t',(.42,.32,.2)),.045)
for i in range(6):
    X=x0+i*C; box(.075,1.0,.05,(X,QY,.05),leather,.02)
    for s in(-1,1):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=.045,location=(X,QY+s*.40,.085)); bpy.context.object.data.materials.append(brass)
I.area((-7,6,6.5),1.2,900,(1,.62,.32),(-1,0,0)); I.area((8,3,8),5,130,(.75,.82,1)); I.area((0,-9,7),4,60,(1,.8,.6))
c=I.cam((0,0,30),(0,0,0),lens=50); c.data.sensor_width=36; c.data.lens=36*30/16.8  # 2560 wide shows what 1920 shows of 12.6, and more table around it
sc.render.resolution_x=2560; sc.render.resolution_y=1200; sc.render.resolution_percentage=50 if test else 100; sc.cycles.samples=48 if test else 160
sc.view_settings.look='AgX - Medium High Contrast'
sc.render.image_settings.file_format="PNG"
sc.render.filepath=I.TEMP+"bag.png"; bpy.ops.render.render(write_still=True)
