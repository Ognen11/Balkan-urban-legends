"""Build an original rigged Drekavac, based on the user's supplied silhouette.
Run with Blender 4.5 --background --python build_drekavac.py.
Coordinates: Blender Z up, face toward -Y. Exported Godot model faces -Z.
"""
import bpy, math, random, json, wave, os
import numpy as np
from pathlib import Path
from mathutils import Vector, Matrix, Quaternion
from mathutils.noise import fractal

BASE = Path(os.environ.get('DREKAVAC_BUILD_DIR', Path(__file__).resolve().parent.parent))
BASE.mkdir(exist_ok=True)
(BASE/'BlenderSource').mkdir(exist_ok=True)
(BASE/'Textures').mkdir(exist_ok=True)
random.seed(817)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
scene = bpy.context.scene
scene.render.fps = 30
parts = []
skin_parts = []
bone_specs = {}

def make_texture(name, pixels, noncolor=False):
    h,w,_ = pixels.shape
    image = bpy.data.images.new(name,width=w,height=h,alpha=True)
    if noncolor: image.colorspace_settings.name = 'Non-Color'
    image.pixels.foreach_set(pixels.astype(np.float32).ravel())
    image.filepath_raw = str(BASE/'Textures'/(name+'.png'))
    image.file_format = 'PNG'
    image.save()
    return image

# Original tileable skin maps: mottling, fine wrinkles and faint capillaries.
rng = np.random.default_rng(817)
size = 2048
fy,fx = np.meshgrid(np.fft.fftfreq(size),np.fft.fftfreq(size),indexing='ij')
freq = np.sqrt(fx*fx+fy*fy)
field = np.fft.fft2(rng.standard_normal((size,size)))
def noise_band(scale, power):
    values = np.fft.ifft2(field/(scale+freq)**power).real
    return (values-values.mean())/values.std()

noise = noise_band(.003,1.42)
pores = noise_band(.09,1.6)
y,x = np.mgrid[0:size,0:size]/size
vein_phase = x*9+.17*np.sin(y*math.tau*3)+.12*np.sin((x+y)*math.tau*5)
veins = np.exp(-(np.sin(math.tau*vein_phase)/.075)**2)*np.clip(noise+.42,0,1)
wrinkle_phase = y*125+.38*np.sin(x*math.tau*8)+.19*np.sin((x+y)*math.tau*13)
wrinkles = np.clip((np.sin(math.tau*wrinkle_phase)-.52)*1.65,0,1)**2
freckles = np.clip((-pores-1.35)*.4,0,.65)
height = noise*.065 - wrinkles*.041 - freckles*.059 + pores*.024
rgba = np.ones((size,size,4))
palette = np.array([.43,.423,.401])
mottling = (0.94+noise*.105-freckles*.20-wrinkles*.048)[:,:,None]
rgba[:,:,:3] = np.clip(palette[None,None,:]*mottling-veins[:,:,None]*np.array([.036,.018,.009]),0,1)
skin_image = make_texture('drekavac_skin_color',rgba)
gx = (np.roll(height,-1,1)-np.roll(height,1,1))*4.4
gy = (np.roll(height,-1,0)-np.roll(height,1,0))*4.4
normal = np.stack((-gx,-gy,np.ones_like(gx)),axis=-1)
normal /= np.linalg.norm(normal,axis=-1)[:,:,None]
rgba[:,:,:3] = normal*0.5+0.5
normal_image = make_texture('drekavac_skin_normal',rgba,True)
rgba[:,:,:3] = np.clip((.82+noise*.045+freckles*.07-wrinkles*.04)[:,:,None],.67,.96)
rough_image = make_texture('drekavac_skin_roughness',rgba,True)

def material(name, color, roughness=.7, textured=False, emission=0):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color,1)
    m.use_nodes = True
    p = m.node_tree.nodes.get('Principled BSDF')
    p.inputs['Base Color'].default_value = (*color,1)
    p.inputs['Roughness'].default_value = roughness
    if emission:
        p.inputs['Emission Color'].default_value = (*color,1)
        p.inputs['Emission Strength'].default_value = emission
    if textured:
        n = m.node_tree.nodes.new('ShaderNodeTexImage'); n.image = skin_image
        tint = m.node_tree.nodes.new('ShaderNodeMixRGB'); tint.blend_type='MULTIPLY'
        tint.inputs[0].default_value=1; tint.inputs[2].default_value=(*color,1)
        m.node_tree.links.new(n.outputs['Color'],tint.inputs[1])
        m.node_tree.links.new(tint.outputs[0],p.inputs['Base Color'])
        n = m.node_tree.nodes.new('ShaderNodeTexImage'); n.image = normal_image
        normal_node = m.node_tree.nodes.new('ShaderNodeNormalMap')
        normal_node.inputs['Strength'].default_value=.68
        m.node_tree.links.new(n.outputs['Color'],normal_node.inputs['Color'])
        m.node_tree.links.new(normal_node.outputs['Normal'],p.inputs['Normal'])
        n = m.node_tree.nodes.new('ShaderNodeTexImage'); n.image=rough_image
        m.node_tree.links.new(n.outputs['Color'],p.inputs['Roughness'])
    return m

skin = material('Ashen mottled skin',(0.80,0.84,0.85),textured=True)
bone = material('Weathered dorsal keratin',(.083,.080,.075),.45)
ridge = material('Skin stretched over tendons',(.11,.124,.107),.89)
dark = material('Recessed orbital cavities',(0.017,0.014,0.012),.9)
mouth = material('Unlit throat',(0.009,0.002,0.004),.9)
gum = material('Dark dried gums',(.058,.021,.018),.66)
tongue_mat = material('Desaturated tongue',(.124,.043,.040),.62)
claw = material('Blackened horn',(.034,.031,.027),.32)
teeth = material('Dirty pointed teeth',(.38,.33,.211),.71)
eye = material('Wet deep-set eyes',(.065,.055,.044),.18)
pupil = material('Pinpoint pupils',(0.008,0.009,0.006),.3)
cloth = material('Tattered burial cloth',(.24,.215,.15),.95,textured=True)
wing_skin = material('Weathered wing membrane',(.47,.40,.38),.67,textured=True)
wing_surface = wing_skin.node_tree.nodes.get('Principled BSDF')
wing_surface.inputs['Alpha'].default_value = .88
wing_skin.surface_render_method = 'DITHERED'
wing_sinew = material('Dark wing keratin',(.077,.069,.063),.37)
wing_vein = material('Fine membrane vessels',(.083,.065,.055),.88)
ear_inner = material('Ear cartilage',(.092,.058,.045),.84)
hair = material('Ash-grey spinal mane',(.099,.085,.076),.84)
lip = material('Creased lip tissue',(.053,.045,.038),.88)
weighted_parts = []

def finish(obj,name,mat,bind=None,organic=False):
    obj.name=name
    if mat: obj.data.materials.append(mat)
    for f in obj.data.polygons: f.use_smooth=True
    if bind:
        obj['bind_bone']=bind
        parts.append(obj)
    if organic: skin_parts.append(obj)
    return obj

def sphere(name,pos,scale,mat,bind=None,organic=False,segments=24):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments,ring_count=16,location=pos)
    obj=bpy.context.object
    obj.scale=scale
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    return finish(obj,name,mat,bind,organic)

def tube(name,points,radii,mat,bind=None,sides=12,organic=False):
    vertices=[]; faces=[]; uv=[]
    ps=[Vector(p) for p in points]
    frame = None
    for i,p in enumerate(ps):
        d=(ps[min(i+1,len(ps)-1)]-ps[max(i-1,0)]).normalized()
        if frame is None or abs(frame.dot(d))>.97:
            reference=Vector((0,1,0)) if abs(d.y)<.9 else Vector((1,0,0))
            frame=d.cross(reference)
        frame=(frame-d*frame.dot(d)).normalized()
        u=frame; v=d.cross(u).normalized()
        r=radii[i] if isinstance(radii,(tuple,list)) else radii
        rx,ry=r if isinstance(r,(tuple,list)) else (r,r)
        for j in range(sides):
            a=math.tau*j/sides
            vertices.append(p+u*math.cos(a)*rx+v*math.sin(a)*ry)
            uv.append((j/sides,i/max(1,len(ps)-1)))
    for i in range(len(ps)-1):
        for j in range(sides):
            a=i*sides+j; b=i*sides+(j+1)%sides
            faces.append((a,b,b+sides,a+sides))
    faces.append(tuple(reversed(range(sides))))
    faces.append(tuple((len(ps)-1)*sides+j for j in range(sides)))
    mesh=bpy.data.meshes.new(name); mesh.from_pydata(vertices,[],faces); mesh.update()
    layer=mesh.uv_layers.new(name='UVMap')
    for poly in mesh.polygons:
        for li in poly.loop_indices: layer.data[li].uv=uv[mesh.loops[li].vertex_index]
    obj=bpy.data.objects.new(name,mesh); scene.collection.objects.link(obj)
    return finish(obj,name,mat,bind,organic)

def ellipsoid_between(name,a,b,width,depth,mat,bind=None,organic=False):
    a,b=Vector(a),Vector(b)
    obj=sphere(name,(a+b)/2,(width,depth,(b-a).length*.62),mat,bind,organic)
    obj.rotation_mode='QUATERNION'; obj.rotation_quaternion=(b-a).to_track_quat('Z','Y')
    return obj

def add_bone(name,head,tail,parent=None):
    bone_specs[name]=(Vector(head),Vector(tail),parent)

def smooth_path(points, steps=5):
    """Sample a Catmull–Rom curve, preserving the endpoints."""
    points=[Vector(p) for p in points]
    output=[]
    for i in range(len(points)-1):
        a,b,c,d=points[max(0,i-1)],points[i],points[i+1],points[min(len(points)-1,i+2)]
        for step in range(steps):
            t=step/steps
            output.append(.5*(2*b+(-a+c)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t*t*t))
    return output+[points[-1]]

def age_skin(obj, strength, frequency):
    """Put shallow pits and small ridges into the silhouette and broad planes."""
    obj.data.update()
    normals=[vertex.normal.copy() for vertex in obj.data.vertices]
    transform=obj.matrix_world.copy()
    for vertex,normal in zip(obj.data.vertices,normals):
        point=transform@vertex.co
        coarse=fractal(point*frequency,1.05,2.1,3)
        creases=fractal(Vector((point.x*1.4,point.y*1.15,point.z*.62))*frequency*2,1.1,2.0,2)
        offset=strength*(coarse*.75+creases*.25)
        vertex.co+=normal*offset
    obj.data.update()

add_bone('Pelvis',(0,0,1.12),(0,-.015,1.4))
add_bone('Spine',(0,-.015,1.4),(0,-.035,1.7),'Pelvis')
add_bone('Chest',(0,-.035,1.7),(0,-.045,1.97),'Spine')
add_bone('Neck',(0,-.045,1.97),(0,-.27,2.16),'Chest')
add_bone('Head',(0,-.27,2.16),(0,-.44,2.52),'Neck')
add_bone('Jaw',(0,-.35,2.225),(0,-.69,2.17),'Head')
add_bone('TailBase',(0,.11,1.14),(0,.52,.90),'Pelvis')
add_bone('TailMid',(0,.52,.90),(.12,.96,.73),'TailBase')
add_bone('TailTip',(.12,.96,.73),(.40,1.26,.89),'TailMid')
for side,s in [('L',1),('R',-1)]:
    shoulder=(s*.365,-.045,1.91); elbow=(s*.59,.035,1.18); wrist=(s*.565,-.12,.43)
    hip=(s*.18,.015,1.13); knee=(s*.265,-.035,.60); ankle=(s*.23,.105,.135)
    add_bone('UpperArm.'+side,shoulder,elbow,'Chest')
    add_bone('Forearm.'+side,elbow,wrist,'UpperArm.'+side)
    add_bone('Hand.'+side,wrist,(s*.565,-.27,.255),'Forearm.'+side)
    add_bone('Thigh.'+side,hip,knee,'Pelvis')
    add_bone('Shin.'+side,knee,ankle,'Thigh.'+side)
    add_bone('Foot.'+side,ankle,(s*.23,-.12,.07),'Shin.'+side)
    add_bone('Wing.'+side,(s*.21,.096,1.81),(s*.47,.37,1.94),'Chest')

# Lofts make the anatomy angular and emaciated rather than a chain of primitives.
sections=[(1.06,.20,.14,.025),(1.18,.235,.16,.025),(1.32,.16,.105,.005),
          (1.46,.145,.105,-.015),(1.60,.205,.13,-.025),(1.76,.27,.145,-.025),
          (1.89,.31,.125,-.035),(1.98,.23,.105,-.07),(2.04,.11,.085,-.13)]
verts=[]; faces=[]; uvs=[]; rings=36
for k,(z,rx,ry,cy) in enumerate(sections):
    for j in range(rings):
        a=math.tau*j/rings
        irregular=1+.025*math.sin(j*2.31+k*1.7)
        verts.append((rx*math.cos(a)*irregular,cy+ry*math.sin(a),z))
        uvs.append((j/rings,k/(len(sections)-1)))
for k in range(len(sections)-1):
    for j in range(rings):
        faces.append((k*rings+j,k*rings+(j+1)%rings,(k+1)*rings+(j+1)%rings,(k+1)*rings+j))
faces.extend([tuple(reversed(range(rings))),tuple((len(sections)-1)*rings+j for j in range(rings))])
mesh=bpy.data.meshes.new('Emaciated torso'); mesh.from_pydata(verts,[],faces); mesh.update()
uvlayer=mesh.uv_layers.new(name='UVMap')
for poly in mesh.polygons:
    for li in poly.loop_indices: uvlayer.data[li].uv=uvs[mesh.loops[li].vertex_index]
torso=bpy.data.objects.new('Gaunt torso',mesh); scene.collection.objects.link(torso); finish(torso,torso.name,skin,organic=True)
sub=torso.modifiers.new('Organic contour','SUBSURF'); sub.levels=2
bpy.context.view_layer.objects.active=torso; bpy.ops.object.modifier_apply(modifier=sub.name)

for side,s in [('L',1),('R',-1)]:
    sh,el,_=bone_specs['UpperArm.'+side]
    _,wr,_=bone_specs['Forearm.'+side]
    hi,kn,_=bone_specs['Thigh.'+side]; _,an,_=bone_specs['Shin.'+side]
    ellipsoid_between('Deltoid '+side,(s*.24,-.014,1.92),sh.lerp(el,.34),.128,.129,skin,organic=True)
    tube('Upper arm '+side,[sh,sh.lerp(el,.3),sh.lerp(el,.65),el],[.11,.105,.072,.064],skin,organic=True,sides=20)
    ellipsoid_between('Triceps '+side,sh.lerp(el,.16)+Vector((s*.023,.035,0)),sh.lerp(el,.82),.086,.083,skin,organic=True)
    ellipsoid_between('Biceps '+side,sh.lerp(el,.26)+Vector((-s*.025,-.058,0)),sh.lerp(el,.81)+Vector((0,-.018,0)),.073,.064,skin,organic=True)
    sphere('Elbow '+side,el,(.075,.067,.075),skin,organic=True)
    tube('Long forearm '+side,[el,el.lerp(wr,.26),el.lerp(wr,.62),wr],[.067,.09,.06,.043],skin,organic=True,sides=20)
    tube('Femur '+side,[hi,hi.lerp(kn,.3),hi.lerp(kn,.72),kn],[.115,.145,.10,.067],skin,organic=True,sides=20)
    sphere('Patella '+side,kn,(.075,.07,.078),skin,organic=True)
    tube('Shin '+side,[kn,kn.lerp(an,.30),kn.lerp(an,.70),an],[.063,.073,.045,.034],skin,organic=True,sides=18)
    ellipsoid_between('Lateral quadriceps '+side,hi.lerp(kn,.06)+Vector((s*.06,-.034,0)),
                      hi.lerp(kn,.86)+Vector((s*.024,-.03,0)),.109,.113,skin,organic=True)
    ellipsoid_between('Tapered calf '+side,kn.lerp(an,.10)+Vector((0,.045,0)),
                      kn.lerp(an,.79)+Vector((0,.012,0)),.064,.066,skin,organic=True)
    ellipsoid_between('Pectoral '+side,(s*.037,-.124,1.79),(s*.288,-.108,1.885),.104,.080,skin,organic=True)
    ellipsoid_between('Latissimus '+side,(s*.18,.075,1.56),(s*.23,.091,1.88),.098,.072,skin,organic=True)
    ellipsoid_between('Oblique '+side,(s*.14,-.014,1.29),(s*.17,-.026,1.58),.055,.074,skin,organic=True)
    # Ropey tendons and exposed ulna make the long limbs read at distance.
    tube('Forearm tendon '+side,[el+Vector((s*.045,-.035,0)),wr+Vector((s*.025,-.035,.02))],[.018,.009],ridge,'Forearm.'+side)
    tube('Tibial crest '+side,[kn+Vector((0,-.06,0)),an+Vector((0,-.025,.01))],[.018,.009],ridge,'Shin.'+side)
    ellipsoid_between('Scapula '+side,(s*.15,.12,1.89),(s*.31,.095,1.72),.105,.035,ridge,'Chest')
    tube('Clavicle '+side,[(s*.025,-.17,1.89),(s*.17,-.17,1.93),(s*.35,-.08,1.91)],[.021,.025,.017],ridge,'Chest',sides=12)
    # Subtle rib relief follows the lower chest and merges into the skin shell.
    for rib in range(5):
        z=1.71-rib*.042
        rx=.243-rib*.013; ry=.133-rib*.008
        ps=[]
        for j in range(19):
            a=-1.15+2.41*j/18
            ps.append((s*rx*math.cos(a),-.025+ry*math.sin(a),z-.046*math.cos(a)))
        tube('Costal relief %s %02d'%(side,rib),ps,[.007+.008*math.sin(math.pi*j/18) for j in range(19)],skin,organic=True,sides=10)
    # Four long fingers, with the shortest acting as an opposing digit.
    tube('Palm web '+side,[wr+Vector((0,-.035,-.015)),wr+Vector((0,-.10,-.10)),wr+Vector((0,-.17,-.20))],
         [(.05,.045),(.078,.045),(.078,.027)],skin,'Hand.'+side,sides=20)
    sphere('Wrist connection '+side,wr,(.055,.055,.065),skin,'Hand.'+side,segments=16)
    for digit in range(4):
        offset=(digit-1.5)*.046
        length=[.175,.278,.315,.255][digit]
        start=wr+Vector((s*offset,-.165,-.17))
        tube('Metacarpal '+side,[wr+Vector((s*offset*.5,-.04,-.025)),start],
             [.019,.019],skin,'Hand.'+side,sides=10)
        ps=[start,start+Vector((s*offset*.55,-.060,-length*.32)),
            start+Vector((s*offset*.72,-.085,-length*.72)),start+Vector((s*offset*.58,-.028,-length))]
        tube('Finger %s %d'%(side,digit),ps,[.019,.018,.013,.008],skin,'Hand.'+side,sides=12)
        for index,joint in enumerate(ps[1:3]):
            radius=.016-index*.004
            sphere('Finger knuckle',joint,(radius,radius*.9,radius),skin,'Hand.'+side,segments=12)
        tip=ps[-1]
        tube('Hooked hand claw',[tip,tip+Vector((0,-.022,-.045)),tip+Vector((0,-.054,-.072)),
             tip+Vector((0,-.084,-.078))],[(.014,.012),(.011,.009),(.006,.005),.001],claw,'Hand.'+side,sides=12)
    sphere('Heel '+side,an+Vector((0,.01,-.04)),(.055,.07,.075),skin,'Foot.'+side)
    ellipsoid_between('Foot '+side,an,(s*.23,-.14,.065),.065,.06,skin,'Foot.'+side)
    for toe in range(3):
        p=Vector((s*.23+(toe-1)*.042,-.11,.068))
        l=.12-abs(toe-1)*.018
        tube('Toe',[p,p+Vector((0,-l*.7,-.012)),p+Vector((0,-l,-.02))],[.024,.021,.014],skin,'Foot.'+side,sides=10)
        tube('Foot talon',[p+Vector((0,-l,-.02)),p+Vector((0,-l-.035,-.025)),p+Vector((0,-l-.055,-.058))],[.017,.012,.001],claw,'Foot.'+side,sides=10)
    heel = an + Vector((0,.032,-.053))
    tube('Hind claw '+side,[heel,heel+Vector((0,.051,-.018)),
         heel+Vector((0,.085,-.054))],[.026,.015,.0015],claw,'Foot.'+side,sides=10)

# A single smoothed skin shell connects torso, shoulders and leg/arm masses.
bpy.ops.object.select_all(action='DESELECT')
for obj in skin_parts: obj.select_set(True)
bpy.context.view_layer.objects.active=torso
bpy.ops.object.join()
body=bpy.context.object; body.name='Continuous emaciated anatomy'
remesh=body.modifiers.new('Joined anatomical skin','REMESH'); remesh.mode='VOXEL'; remesh.voxel_size=.0105; remesh.use_smooth_shade=True
bpy.ops.object.modifier_apply(modifier=remesh.name)
smooth=body.modifiers.new('Relax skin','SMOOTH'); smooth.factor=.58; smooth.iterations=5
bpy.ops.object.modifier_apply(modifier=smooth.name)
age_skin(body,.007,22)
# Regenerate UVs after the anatomical union.
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=1.2,island_margin=.015)
bpy.ops.object.mode_set(mode='OBJECT')
for f in body.data.polygons: f.use_smooth=True

# Vertebrae and hooked dorsal spines, longer near the shoulders.
for i in range(12):
    z=1.16+i*.073; y=.14+.055*math.sin(i/11*math.pi)
    bind='Pelvis' if z<1.4 else ('Spine' if z<1.7 else 'Chest')
    sphere('Vertebra %02d'%i,(0,y-.012,z),(.027,.028,.034),skin,bind,segments=14)
    if i>1 and i%2==0:
        length=.05+.063*math.sin((i-1)/11*math.pi)
        tube('Dorsal spine %02d'%i,[(0,y-.023,z),(0,y+length*.45,z+.023),(0,y+length,z+.05)],
             [.024,.015,.0015],bone,bind,sides=12)
for side,s in [('L',1),('R',-1)]:
    p=Vector((s*.25,.085,1.91))
    tube('Shoulder spur',[p,p+Vector((s*.05,.063,.045)),p+Vector((s*.082,.09,.10))],[.028,.016,.001],bone,'Chest',sides=12)

for i in range(38):
    strand = i/37
    x = .046*math.sin(i*2.399)
    root = Vector((x, -.28+.48*strand, 2.51-.62*strand))
    length = .085+.115*math.sin(i*1.38)**2
    bind = 'Head' if strand<.35 else ('Neck' if strand<.66 else 'Chest')
    tube('Spinal mane wisp %02d'%i,[root,root+Vector((x*.34,length*.46,.069)),
         root+Vector((x*.62,length,.045))],[.007,.004,.0006],hair,bind,sides=6)

# Dorsal wings are swept back in the walk, then flare with the rise.
# The membrane sags between curved spars and has real holes in its trailing panels.
for side,sign in [('L',1),('R',-1)]:
    bind='Wing.'+side
    root=Vector((sign*.21,.097,1.82))
    wrist=Vector((sign*.49,.37,1.78))
    leading=smooth_path([root,(sign*.37,.16,1.95),wrist],7)
    tube('Wing shoulder '+side,leading,[.067-(i/(len(leading)-1))*.031 for i in range(len(leading))],skin,bind,sides=18)
    tips=[
        (sign*.77,.56,2.93),
        (sign*.89,.70,2.66),
        (sign*1.00,.86,2.34),
        (sign*.71,1.07,2.57),
        (sign*.76,1.27,2.23),
        (sign*.48,1.30,1.75),
    ]
    curves=[]
    for index, tip in enumerate(tips):
        tip=Vector(tip)
        midpoint=wrist.lerp(tip,.56)+Vector((sign*(.105 if index<4 else .04),-.06,.045))
        curve=smooth_path([wrist,midpoint,tip],12)
        curves.append(curve)
        if index<5:
            radii=[.0015+(.034-index*.0025)*(1-i/(len(curve)-1))**.85 for i in range(len(curve))]
            tube('Wing spar %s %d'%(side,index),curve,radii,wing_sinew,bind,sides=12)
    for panel,(curve_a,curve_b) in enumerate(zip(curves,curves[1:])):
        if panel == 2:
            continue
        across=20; reach=24
        vertices=[]; faces=[]; tex=[]
        for row in range(reach+1):
            for col in range(across+1):
                u=col/across
                v=row/reach
                fray=.026*math.sin(math.tau*(u*8+panel))**2
                scallop=(.235+panel*.027)*math.sin(math.pi*u)**.7+fray
                t=max(.01,v*(1-scallop))
                index=min(reach-1,int(t*reach))
                step=t*reach-index
                point=curve_a[index].lerp(curve_a[index+1],step).lerp(curve_b[index].lerp(curve_b[index+1],step),u)
                bulge=math.sin(math.pi*u)*math.sin(math.pi*v)
                point.y-=.062*bulge + .007*bulge*math.sin((u*5+v*.7)*math.tau)
                vertices.append(point)
                tex.append(((panel+u)/5,v))
        for row in range(reach):
            for col in range(across):
                u=(col+.5)/across; v=(row+.5)/reach
                if panel in [1,3,4]:
                    hole=((u- .63-(panel%2)*.05)/.12)**2+((v-.84)/.13)**2
                    if hole < 1+.14*math.sin((u+v)*65):
                        continue
                a=row*(across+1)+col
                quad=(a,a+1,a+across+2,a+across+1)
                faces.append(quad if sign>0 else tuple(reversed(quad)))
        mesh=bpy.data.meshes.new('Wing membrane panel')
        mesh.from_pydata(vertices,[],faces); mesh.update()
        uv=mesh.uv_layers.new(name='UVMap')
        for polygon in mesh.polygons:
            for loop in polygon.loop_indices: uv.data[loop].uv=tex[mesh.loops[loop].vertex_index]
        web=bpy.data.objects.new('Wing membrane %s %d'%(side,panel),mesh)
        scene.collection.objects.link(web)
        finish(web,web.name,wing_skin,bind)
        for strain in (.19,.34,.62,.78):
            line=[]
            for row in range(3,20):
                col=int(across*(strain+.075*math.sin(row*.1+panel)))
                line.append(vertices[row*(across+1)+col]+Vector((0,-.0014,0)))
            tube('Subtle membrane vessel',line,[.0009+.0017*(1-i/len(line)) for i in range(len(line))],wing_vein,bind,sides=6)

tail_points=smooth_path([(0,.105,1.13),(0,.38,1.00),(-.04,.68,.80),(.10,1.00,.73),
                         (.37,1.25,.82),(.64,1.39,1.13),(.57,1.44,1.36),(.41,1.40,1.44)],13)
tail=tube('Ridged flexible tail',tail_points,[
    .002+.069*(1-i/(len(tail_points)-1))**1.15*(1+.082*math.cos(i*1.62))
    for i in range(len(tail_points))],skin,sides=18)
weighted_parts.append((tail,('TailBase','TailMid','TailTip')))

# Taut neck, prominent throat cords.
tube('Neck',[(0,-.08,1.96),(0,-.19,2.08),(0,-.34,2.25)],[.105,.095,.10],skin,'Neck',sides=24)
for s in [-1,1]:
    tube('Neck tendon',[(s*.105,-.13,1.98),(s*.08,-.31,2.13),(s*.13,-.42,2.23)],[.018,.016,.012],ridge,'Neck',sides=10)

# Skull with true recessed sockets and a nasal opening.
skull=sphere('Skull',(0,-.435,2.386),(.227,.226,.235),skin,'Head',segments=56)
for vertex in skull.data.vertices:
    # Sloping temporal planes and a narrow lower face give the head an angular profile.
    x,y,z=vertex.co
    vertex.co.x*=.87+.20*max(0,1-abs(z-.028)/.22)
    vertex.co.y+=.04*(abs(x)/.24)**1.7*max(0,-y)/.23
    vertex.co.z+=.018*math.exp(-(x/.052)**2)*max(0,z/.24)
def subtract(obj,cutter):
    bpy.context.view_layer.objects.active=obj
    mod=obj.modifiers.new('Carved cavity','BOOLEAN'); mod.operation='DIFFERENCE'; mod.solver='EXACT'; mod.object=cutter
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.data.objects.remove(cutter,do_unlink=True)
for s in [-1,1]:
    cut=sphere('Socket cutter',(s*.103,-.638,2.392),(.072,.110,.052),None,segments=36)
    cut.rotation_euler.y=s*-.25
    subtract(skull,cut)
    sphere('Orbital shadow',(s*.103,-.539,2.392),(.060,.038,.046),dark,'Head')
    sphere('Wet eye',(s*.103,-.578,2.391),(.024,.023,.019),eye,'Head',segments=28)
    sphere('Eye pupil',(s*.103,-.599,2.391),(.006,.003,.008),pupil,'Head',segments=16)
    tube('Angry supraorbital ridge',smooth_path([(s*.021,-.621,2.415),(s*.082,-.647,2.432),
         (s*.142,-.622,2.464),(s*.199,-.563,2.462)],4),
         [.018+.014*math.sin(i/12*math.pi) for i in range(13)],skin,'Head',sides=18)
    tube('Cheekbone',[(s*.18,-.46,2.327),(s*.177,-.550,2.325),(s*.142,-.598,2.246)],
         [.032,.030,.025],skin,'Head',sides=18)
    tube('Lower eyelid',[(s*.055,-.61,2.373),(s*.102,-.622,2.353),(s*.157,-.58,2.378)],
         [.009,.015,.012],skin,'Head',sides=12)
cut=sphere('Nasal cavity cutter',(0,-.653,2.302),(.047,.088,.072),None,segments=24)
subtract(skull,cut)
sphere('Nasal darkness',(0,-.61,2.30),(.034,.035,.055),dark,'Head')
tube('Nasal bridge',[(0,-.615,2.43),(0,-.657,2.35),(0,-.66,2.32)],[.022,.018,.007],bone,'Head',sides=12)
for s in [-1,1]:
    # Temple ridges and fine forehead furrows.
    tube('Temporal crest',[(s*.19,-.38,2.60),(s*.23,-.45,2.48),(s*.24,-.48,2.34)],[.018,.014,.01],ridge,'Head',sides=10)
    for i in range(3):
        tube('Forehead furrow',[(s*(.035+i*.025),-.60,2.48),(s*(.045+i*.027),-.58,2.53),(s*(.065+i*.03),-.53,2.59)],
             [.004,.005,.002],ridge,'Head',sides=6)

    # Long swept ears use curved cartilage rims and a recessed inner surface.
    outline=[(s*.177,-.454,2.40),(s*.209,-.477,2.53),(s*.292,-.442,2.59),
             (s*.46,-.35,2.70),(s*.352,-.37,2.54),(s*.255,-.418,2.42)]
    perimeter=smooth_path(outline+[outline[0]],4)[:-1]
    middle=Vector((s*.257,-.426,2.51))
    vertices=[middle+Vector((0,.038,0))]
    vertices.extend(perimeter)
    vertices.append(middle+Vector((0,-.004,0)))
    faces=[]; back=len(vertices)-1
    for i in range(len(perimeter)):
        a=i+1; b=(i+1)%len(perimeter)+1
        faces.extend([(0,a,b),(back,b,a)])
    mesh=bpy.data.meshes.new('Pointed ear cartilage')
    mesh.from_pydata(vertices,[],faces); mesh.update()
    ob=bpy.data.objects.new('Swept pointed ear',mesh); scene.collection.objects.link(ob)
    finish(ob,ob.name,ear_inner,'Head')
    tube('Ear rim',perimeter+[perimeter[0]],[.005+.011*(1-min(1,abs(p.x)/.47)) for p in perimeter]+[.012],
         ridge,'Head',sides=10)
    tube('Ear inner fold',smooth_path([(s*.193,-.447,2.426),(s*.24,-.439,2.489),(s*.262,-.435,2.546),
         (s*.364,-.392,2.626)],4),[.011*(1-i/14)+.002 for i in range(13)],ridge,'Head',sides=9)
    for start,end in [(0,2),(1,3),(2,3),(3,4),(4,5)]:
        first = Vector(outline[start])
        last = Vector(outline[end])
        origin = middle.lerp(first,.18)+Vector((0,-.008,0))
        tip = middle.lerp(last,.83)+Vector((0,-.006,0))
        tube('Ear capillary',[origin,origin.lerp(tip,.52),tip],
             [.003,.002,.0005],wing_vein,'Head',sides=6)

    ellipsoid_between('Muzzle bridge',(s*.056,-.596,2.332),(s*.087,-.656,2.221),
                      .056,.037,skin,'Head')
    tube('Nasolabial fold',smooth_path([(s*.098,-.618,2.318),(s*.137,-.635,2.283),
         (s*.149,-.621,2.235),(s*.166,-.580,2.209)],4),
         [.010+.007*math.sin(i/12*math.pi) for i in range(13)],skin,'Head',sides=12)

tube('Triangular forehead crest',[(0,-.612,2.403),(0,-.591,2.516),
     (0,-.508,2.616),(0,-.381,2.721)],[(.016,.013),(.069,.033),(.057,.030),(.001,.001)],
     bone,'Head',sides=7)

outer_lip=[]
for i in range(25):
    angle=-1.5+3*i/24
    outer_lip.append((.171*math.sin(angle),-.493-.193*math.cos(angle),2.22+.003*math.cos(i*.91)))
tube('Upper muzzle shell',outer_lip,[(.020+.014*math.sin(i*math.pi/24),.018) for i in range(25)],skin,'Head',sides=18)

# Fuse the orbital ridges into the skull so the face reads as sculpted bone/skin.
head_components=[ob for ob in parts if ob==skull or ob.name.startswith(
    ('Angry supraorbital','Cheekbone','Temporal crest','Forehead furrow','Nasal bridge',
     'Lower eyelid','Muzzle bridge','Nasolabial fold','Upper muzzle shell'))]
parts=[ob for ob in parts if ob not in head_components]
bpy.ops.object.select_all(action='DESELECT')
for ob in head_components: ob.select_set(True)
bpy.context.view_layer.objects.active=skull
bpy.ops.object.join()
skull=bpy.context.object
skull.data.materials.clear(); skull.data.materials.append(skin)
voxel=skull.modifiers.new('Sculpted orbital ridges','REMESH'); voxel.mode='VOXEL'; voxel.voxel_size=.006; voxel.use_smooth_shade=True
bpy.ops.object.modifier_apply(modifier=voxel.name)
relax=skull.modifiers.new('Soften skull transitions','SMOOTH'); relax.factor=.35; relax.iterations=2
bpy.ops.object.modifier_apply(modifier=relax.name)
age_skin(skull,.005,33)
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=1.2,island_margin=.01); bpy.ops.object.mode_set(mode='OBJECT')
skull['bind_bone']='Head'; parts.append(skull)

# Upper palate, serrated teeth and a separately hinged lower jaw.
sphere('Upper palate',(0,-.525,2.237),(.155,.136,.028),gum,'Head')
sphere('Deep throat',(0,-.424,2.20),(.144,.08,.10),mouth,'Head')
upper_arc=[]; lower_arc=[]
upper_lip=[]; lower_lip=[]
for i in range(19):
    a=-1.5+3.0*i/18
    upper_arc.append((.161*math.sin(a),-.49-.186*math.cos(a),2.228))
    lower_arc.append((.163*math.sin(a),-.49-.186*math.cos(a),2.144))
    upper_lip.append((.161*math.sin(a),-.497-.199*math.cos(a),2.197+.016*abs(math.sin(a))+.002*math.sin(i*1.9)))
    lower_lip.append((.161*math.sin(a),-.496-.200*math.cos(a),2.187+.016*abs(math.sin(a))+.002*math.sin(i*1.9)))
tube('Upper maxilla',upper_arc,.013,gum,'Head',sides=12)
tube('Lower mandible',lower_arc,[(.018+.005*abs(i-9)/9,.020) for i in range(19)],skin,'Jaw',sides=16)
tube('Upper lip',upper_lip,[.004+.004*math.sin(i*math.pi/18)**.6 for i in range(19)],lip,'Head',sides=14)
tube('Lower lip',lower_lip,[.004+.005*math.sin(i*math.pi/18)**.6 for i in range(19)],lip,'Jaw',sides=14)
sphere('Angular chin',(0,-.634,2.149),(.106,.068,.047),skin,'Jaw')
for s in [-1,1]:
    tube('Jaw hinge',smooth_path([(s*.168,-.354,2.224),(s*.17,-.439,2.162),
         (s*.152,-.540,2.154),(s*.100,-.627,2.151)],4),
         [.022+.005*math.sin(i*math.pi/12) for i in range(13)],skin,'Jaw',sides=16)
sphere('Lower mouth floor',(0,-.53,2.135),(.16,.15,.022),gum,'Jaw')
sphere('Tongue',(0,-.539,2.155),(.048,.091,.015),tongue_mat,'Jaw')
for i in range(17):
    a=-1.42+2.84*i/16
    p=Vector((.152*math.sin(a),-.49-.180*math.cos(a),2.221))
    length=.046+(.041 if i in [3,13] else .017*math.sin(i*4.7)**2)
    tube('Upper fang %02d'%i,[p,p+Vector((.003*math.sin(i*3),-.004,-length*.55)),
         p+Vector((.006*math.sin(i*3),.009,-length))],[.011,.008,.001],teeth,'Head',sides=10)
    a=-1.38+2.76*(i+.3)/17
    p=Vector((.151*math.sin(a),-.49-.176*math.cos(a),2.153))
    length=.042+(.030 if i in [2,14] else .012*math.cos(i*3.1)**2)
    tube('Lower fang %02d'%i,[p,p+Vector((0,-.005,length*.6)),p+Vector((.004*math.sin(i),.008,length))],[.011,.008,.001],teeth,'Jaw',sides=10)

# Cheek membranes stretch between head and hinged jaw during the scream.
membranes=[]
wall_mesh=bpy.data.meshes.new('Throat wall')
wall_mesh.from_pydata([(-.145,-.43,2.23),(.145,-.43,2.23),(-.145,-.43,2.14),(.145,-.43,2.14)],[],[(0,2,3,1)])
wall_mesh.update()
wall=bpy.data.objects.new('Stretching black throat',wall_mesh); scene.collection.objects.link(wall); wall.data.materials.append(mouth)
membranes.append(wall)
wall['throat_wall']=True
for s in [-1,1]:
    ps=[(s*.196,-.39,2.25),(s*.20,-.475,2.235),(s*.192,-.56,2.215),
        (s*.19,-.55,2.143),(s*.20,-.46,2.142),(s*.19,-.36,2.21)]
    m=bpy.data.meshes.new('Cheek membrane'); m.from_pydata(ps,[],[(0,1,5),(1,4,5),(1,2,4),(2,3,4)]); m.update()
    ob=bpy.data.objects.new('Stretched cheek tissue',m); scene.collection.objects.link(ob); ob.data.materials.append(ridge)
    membranes.append(ob)

# Wrinkled scraps hang from a twisted hip wrap with torn, asymmetric hems.
wrap=[]
for i in range(81):
    a=math.tau*i/80
    wrap.append((.229*math.cos(a),.027+.158*math.sin(a),1.185+.028*math.sin(a+.65)))
tube('Twisted hip wrap',wrap,[.012+.003*math.sin(i*.73) for i in range(81)],cloth,'Pelvis',sides=10)
for i in range(9):
    angle=math.tau*i/9
    length=.215+random.random()*.19
    columns=16; rows=19
    vertices=[]; faces=[]; tex=[]
    for r in range(rows+1):
        v=r/rows
        for c in range(columns+1):
            u=c/columns
            a=angle+(u-.5)*(.79-.17*v)+.07*v*math.sin(i)
            hem=.82+.11*math.sin(c*1.22+i)+.08*math.sin(c*.45+i*2)
            fold=.014*math.sin((u*3.1+v*.38+i*.41)*math.tau)*(.8+.3*v)
            outward=fold+.053*v+.024*math.sin(v*math.pi)
            vertices.append(((.231+outward)*math.cos(a),.027+(.161+outward)*math.sin(a),
                             1.181+.028*math.sin(a+.65)-v*length*hem))
            tex.append(((i+u)/9,v*.48))
    for r in range(rows):
        for c in range(columns):
            if r>14 and (c+i*5)%11==2 and (r>16 or i%3==0):
                continue
            a=r*(columns+1)+c
            faces.append((a,a+columns+1,a+columns+2,a+1))
    m=bpy.data.meshes.new('Torn cloth panel'); m.from_pydata(vertices,[],faces); m.update()
    uv=m.uv_layers.new(name='UVMap')
    for polygon in m.polygons:
        for loop in polygon.loop_indices: uv.data[loop].uv=tex[m.loops[loop].vertex_index]
    ob=bpy.data.objects.new('Draped burial rag %02d'%i,m); scene.collection.objects.link(ob); finish(ob,ob.name,cloth,'Pelvis')
    solid=ob.modifiers.new('Cloth thickness','SOLIDIFY'); solid.thickness=.003
    bpy.context.view_layer.objects.active=ob; bpy.ops.object.modifier_apply(modifier=solid.name)

# Armature. IK is used only while authoring; export contains baked bone animation.
arm=bpy.data.armatures.new('Drekavac skeleton')
rig=bpy.data.objects.new('DrekavacRig',arm); scene.collection.objects.link(rig)
bpy.ops.object.select_all(action='DESELECT'); rig.select_set(True); bpy.context.view_layer.objects.active=rig
bpy.ops.object.mode_set(mode='EDIT')
for name,(head,tail,parent) in bone_specs.items():
    b=arm.edit_bones.new(name); b.head=head; b.tail=tail
    if parent: b.parent=arm.edit_bones[parent]
bpy.ops.object.mode_set(mode='OBJECT')
rig.show_in_front=True
for ob in parts:
    if ob.name not in bpy.data.objects: continue
    name=ob['bind_bone']
    group=ob.vertex_groups.new(name=name); group.add(list(range(len(ob.data.vertices))),1,'REPLACE')
    modifier=ob.modifiers.new('Drekavac armature','ARMATURE'); modifier.object=rig
    ob.parent=rig

# Skin uses smooth distance weights, with the jaw and small extremities excluded.
deform_names=[n for n in bone_specs if n not in ['Jaw','Head'] and not n.startswith(('Hand','Foot','Wing','Tail'))]
def segment_distance(p,a,b):
    d=b-a; t=max(0,min(1,(p-a).dot(d)/d.length_squared))
    return (p-a-d*t).length
def bind_smooth(obj,names):
    groups={name:obj.vertex_groups.new(name=name) for name in names}
    for vertex in obj.data.vertices:
        p=obj.matrix_world@vertex.co
        scores=sorted((segment_distance(p,*bone_specs[n][:2]),n) for n in names)[:3]
        weights=[1/max(.035,d)**5 for d,n in scores]
        total=sum(weights)
        for (_,name),weight in zip(scores,weights): groups[name].add([vertex.index],weight/total,'REPLACE')
    modifier=obj.modifiers.new('Smooth anatomical rig','ARMATURE')
    modifier.object=rig
    obj.parent=rig

bind_smooth(body,deform_names)
for obj,names in weighted_parts:
    bind_smooth(obj,names)
for ob in membranes:
    assignments=[('Head',[0,1]),('Jaw',[2,3])] if ob.get('throat_wall') else [('Head',[0,1,2]),('Jaw',[3,4,5])]
    for name,ids in assignments:
        group=ob.vertex_groups.new(name=name); group.add(ids,1,'REPLACE')
    mod=ob.modifiers.new('Jaw membrane rig','ARMATURE'); mod.object=rig; ob.parent=rig

controls={}
for side,s in [('L',1),('R',-1)]:
    for kind,tip in [('Hand','Forearm'),('Foot','Shin')]:
        target=bpy.data.objects.new(kind+' target '+side,None); scene.collection.objects.link(target)
        target.location=bone_specs[tip+'.'+side][1]
        target.rotation_mode='QUATERNION'
        target.rotation_quaternion=arm.bones[kind+'.'+side].matrix_local.to_quaternion()
        pole=bpy.data.objects.new(kind+' pole '+side,None); scene.collection.objects.link(pole)
        pole.location=(s*1.2,-.15,1.0) if kind=='Hand' else (s*.3,-1.2,.65)
        ik=rig.pose.bones[tip+'.'+side].constraints.new('IK'); ik.target=target; ik.chain_count=2; ik.use_stretch=False
        # No pole constraint: the authored joint bends define a stable preferred plane.
        copy=rig.pose.bones[kind+'.'+side].constraints.new('COPY_ROTATION'); copy.target=target; copy.target_space='WORLD'; copy.owner_space='WORLD'
        controls[(kind,side)]=target

def rotate_bone(name,angle,rest_axis):
    pb=rig.pose.bones[name]; pb.rotation_mode='QUATERNION'
    axis=arm.bones[name].matrix_local.to_3x3().inverted()@Vector(rest_axis)
    pb.rotation_quaternion=pb.rotation_quaternion@Quaternion(axis,angle)

def pitch(name,angle):
    rotate_bone(name,angle,(1,0,0))

def smooth(a):
    a=max(0,min(1,a)); return a*a*(3-2*a)

def set_pose(time,mode):
    for pb in rig.pose.bones:
        pb.location=(0,0,0); pb.rotation_mode='QUATERNION'; pb.rotation_quaternion=(1,0,0,0); pb.scale=(1,1,1)
    stand=0.0
    if mode=='Scream': stand=smooth(time/.8)*(1-smooth((time-3.1)/.8))
    cycle=1.2 if mode=='Walk' else 3.2
    breath=math.sin(time*math.tau/cycle)*.012
    pelvis=rig.pose.bones['Pelvis']
    pelvis.location.z=-.27*(1-stand)+breath
    pitch('Pelvis',math.radians(64*(1-stand)+10*stand))
    pitch('Chest',math.radians(-7)*(1-stand)+math.sin(time*7)*.012*stand)
    pitch('Neck',math.radians(-48)*(1-stand)-math.radians(7)*stand)
    pitch('Head',math.radians(-8)*(1-stand)-math.radians(19)*stand)
    mouth_open=0.0
    if mode=='Scream': mouth_open=smooth((time-.65)/.4)*(1-smooth((time-2.85)/.32))
    pitch('Jaw',math.radians(70)*mouth_open)
    rotate_bone('TailBase',.15*math.sin(time*math.tau/cycle)-.10*stand,(0,0,1))
    rotate_bone('TailMid',.19*math.sin(time*math.tau/cycle-.8),(0,0,1))
    pitch('TailTip',.17*math.sin(time*math.tau/cycle-1.4)+.24*stand)
    for side,s in [('L',1),('R',-1)]:
        phase=time/1.2*math.tau+(0 if side=='L' else math.pi)
        flutter=.035*math.sin(time*math.tau/cycle+s*.4)
        rotate_bone('Wing.'+side,s*(.78*(1-stand)-.19*stand+flutter),(0,0,1))
        pitch('Wing.'+side,-.62*(1-stand)+.10*stand)
        for kind in ['Hand','Foot']:
            offset=phase+(0 if kind=='Hand' else math.pi)
            stride=.19*math.cos(offset) if mode=='Walk' else 0
            lift=.115*max(0,math.sin(offset)) if mode=='Walk' else 0
            if kind=='Hand':
                crawl=Vector((s*.47,-.97+stride,.50+lift))
                scream=Vector((s*(.71+.04*math.sin(time*8)),-.41,1.16+.05*math.sin(time*10)))
                controls[(kind,side)].location=crawl.lerp(scream,stand)
            else:
                controls[(kind,side)].location=(s*(.25+.10*stand),.50+stride*(1-stand)-(.28 if side=='L' else .11)*stand,.15+lift*(1-stand))
    bpy.context.view_layer.update()

frames_by_action={}
for name,seconds in [('Idle',3.2),('Walk',1.2),('Scream',4.0)]:
    frames=[]
    for frame in range(round(seconds*30)+1):
        scene.frame_set(frame)
        set_pose(frame/30,name)
        deps=bpy.context.evaluated_depsgraph_get()
        evaluated=rig.evaluated_get(deps)
        frames.append({b.name:b.matrix.copy() for b in evaluated.pose.bones})
    frames_by_action[name]=frames
for pb in rig.pose.bones:
    for c in list(pb.constraints): pb.constraints.remove(c)
rig.animation_data_create()
for name,frames in frames_by_action.items():
    action=bpy.data.actions.new(name); rig.animation_data.action=action
    for frame,matrices in enumerate(frames):
        scene.frame_set(frame)
        for pb in rig.pose.bones:
            pb.matrix=matrices[pb.name]
            pb.keyframe_insert('location',frame=frame,group=pb.name)
            pb.keyframe_insert('rotation_quaternion',frame=frame,group=pb.name)
            pb.keyframe_insert('scale',frame=frame,group=pb.name)
    action.use_fake_user=True
rig.animation_data.action=bpy.data.actions['Idle']
scene.frame_set(0)

# Consolidate rigid submeshes by material to keep the runtime draw count bounded.
rigged_meshes=[ob for ob in scene.objects if ob.type=='MESH' and ob.parent==rig]
bpy.ops.object.select_all(action='DESELECT')
for ob in rigged_meshes: ob.select_set(True)
bpy.context.view_layer.objects.active=body
bpy.ops.object.join()
body=bpy.context.object; body.name='Drekavac_SkinnedMesh'
for mod in list(body.modifiers):
    if mod.type=='ARMATURE': body.modifiers.remove(mod)
mod=body.modifiers.new('Drekavac skin','ARMATURE'); mod.object=rig
body.parent=rig

# Synthesized original creature cry, no third-party sound or voice recordings.
rate=44100; duration=2.3; t=np.arange(int(rate*duration))/rate
fundamental=195+170*np.sin(np.pi*t/duration)**2+25*np.sin(2*np.pi*6*t)
phase=2*np.pi*np.cumsum(fundamental)/rate
cry=np.zeros_like(t)
for harmonic in range(1,15):
    weight=(.8/(harmonic**.8))*(.4+np.exp(-((harmonic*fundamental-1500)/650)**2))
    cry+=np.sin(phase*harmonic)*weight
cry+=rng.standard_normal(len(t))*.18
envelope=np.minimum(1,t/.16)*np.minimum(1,(duration-t)/.35)*(0.82+.18*np.sin(2*np.pi*7.3*t))
cry=np.tanh(cry*1.4)*envelope*.65
with wave.open(str(BASE/'drekavac_scream.wav'),'wb') as f:
    f.setnchannels(1); f.setsampwidth(2); f.setframerate(rate); f.writeframes((cry*32767).astype('<i2').tobytes())

for image in [skin_image,normal_image,rough_image]: image.pack()
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(BASE/'BlenderSource'/'drekavac.blend'))
bpy.ops.object.select_all(action='DESELECT'); rig.select_set(True); body.select_set(True); bpy.context.view_layer.objects.active=rig
export_props=bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
kwargs=dict(filepath=str(BASE/'drekavac.glb'),export_format='GLB',use_selection=True,
            export_animations=True,export_yup=True,export_frame_range=False,export_force_sampling=True)
if 'export_animation_mode' in export_props: kwargs['export_animation_mode']='ACTIONS'
if 'export_anim_single_armature' in export_props: kwargs['export_anim_single_armature']=True
bpy.ops.export_scene.gltf(**kwargs)
print('DREKAVAC BUILT',len(body.data.vertices),'vertices',len(body.data.polygons),'polygons',list(frames_by_action))
(BASE/'build_manifest.json').write_text(json.dumps({'bones':len(arm.bones),'vertices':len(body.data.vertices),
    'polygons':len(body.data.polygons),'animations':{n:(len(f)-1)/30 for n,f in frames_by_action.items()},
    'reference':'User-supplied creature reference images','mouth_closed':['Idle','Walk']},indent=2))
