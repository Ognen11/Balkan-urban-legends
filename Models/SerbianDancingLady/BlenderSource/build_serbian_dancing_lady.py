"""Build the reference sculpt with Blender, then render optional review views.

Run with blender -b -t 8 --python this_file.py -- <reference-dir> [preview-dir].
"""

import math
from math import cos, exp, pi, sin, sqrt, tau
from pathlib import Path
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector


SOURCE = Path(__file__).resolve().parent
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
REFERENCES = Path(ARGS[0]) if ARGS else Path.home() / "Desktop" / "Serbian Dancing Lady References for 3D Model"
PREVIEWS = Path(ARGS[1]) if len(ARGS) > 1 else None
RNG = random.Random(126)

bpy.ops.wm.read_factory_settings(use_empty=True)
SCENE = bpy.context.scene
SCENE.unit_settings.system = "METRIC"


def collection(name, parent=None):
    result = bpy.data.collections.new(name)
    (parent or SCENE.collection).children.link(result)
    return result


character = collection("Serbian Dancing Lady")
anatomy = collection("Sculpted skin", character)
garment = collection("Wrap dress and sash", character)
groom = collection("Centre-parted hair", character)
studio = collection("Review cameras and lighting")


def clamp(value):
    return max(0.0, min(1.0, value))


def smooth(a, b, x):
    t = clamp((x - a) / (b - a))
    return t * t * (3 - 2 * t)


def sample(rows, x):
    """Cubic Hermite interpolation of an artist-defined profile."""
    for i in range(1, len(rows)):
        if x <= rows[i][0]:
            break
    a, b = rows[i - 1], rows[i]
    p, q = rows[max(0, i - 2)], rows[min(len(rows) - 1, i + 1)]
    span = b[0] - a[0]
    t = clamp((x - a[0]) / span)
    return tuple(
        (2*t**3 - 3*t*t + 1)*v + (t**3 - 2*t*t + t)*span*(w - u)/(b[0] - p[0])
        + (-2*t**3 + 3*t*t)*w + (t**3 - t*t)*span*(r - v)/(q[0] - a[0])
        for u, v, w, r in zip(p[1:], a[1:], b[1:], q[1:])
    )


def gaussian(x, z, cx, cz, wx, wz):
    return exp(-((x-cx)/wx)**2 - ((z-cz)/wz)**2)


def material(name, color, roughness, subsurface=0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Subsurface Weight"].default_value = subsurface
    shader.inputs["Subsurface Scale"].default_value = 0.009
    return mat, shader


def node(mat, kind, inputs=None):
    result = mat.node_tree.nodes.new(kind)
    for key, value in (inputs or {}).items():
        if isinstance(value, bpy.types.NodeSocket):
            mat.node_tree.links.new(value, result.inputs[key])
        else:
            result.inputs[key].default_value = value
    return result


def coords(mat):
    return node(mat, "ShaderNodeTexCoord").outputs


def noise(mat, vector, scale, detail=3, roughness=0.65):
    return node(mat, "ShaderNodeTexNoise", {"Vector": vector, "Scale": scale,
        "Detail": detail, "Roughness": roughness}).outputs["Fac"]


def mix(mat, factor, dark, light):
    return node(mat, "ShaderNodeMixRGB", {0: factor, 1: dark, 2: light}).outputs[0]


def calc(mat, op, a, b):
    math_node = node(mat, "ShaderNodeMath", {0: a, 1: b})
    math_node.operation = op
    return math_node.outputs[0]


def ramp(mat, value, lo, hi):
    ramp_node = node(mat, "ShaderNodeMapRange", {"Value": value, "From Min": lo, "From Max": hi})
    ramp_node.interpolation_type = "SMOOTHERSTEP"
    return ramp_node.outputs[0]


def attribute(mat, name):
    result = node(mat, "ShaderNodeAttribute")
    result.attribute_name = name
    return result.outputs["Fac"]


def bump(mat, shader, height, distance, strength):
    result = node(mat, "ShaderNodeBump", {"Height": height, "Distance": distance, "Strength": strength})
    mat.node_tree.links.new(result.outputs[0], shader.inputs["Normal"])


def use_color(mat, shader, color):
    mat.node_tree.links.new(color, shader.inputs["Base Color"])


def photo_color(mat):
    uv = node(mat, "ShaderNodeUVMap")
    uv.uv_map = "Reference projection"
    image = node(mat, "ShaderNodeTexImage", {"Vector": uv.outputs[0]})
    image.image = face_image
    return image.outputs["Color"]


face_image = bpy.data.images.load(str(REFERENCES / "1.jpg"))
face_image.name = "Front portrait | packed reference"
face_image.pack()


def skin_material(name, photo=False, limbs=False):
    mat, shader = material(name, (.27, .275, .265), .65, .07)
    p = coords(mat)["Object"]
    mottle = noise(mat, p, 65, 5)
    tone = mix(mat, mottle, (.132, .127, .128, 1), (.39, .405, .389, 1))
    if limbs:
        tone = mix(mat, mottle, (.084, .080, .086, 1), (.244, .253, .257, 1))
        stain = ramp(mat, calc(mat, "ADD", calc(mat, "MULTIPLY", mottle, .62),
                              attribute(mat, "Stain")), .58, .90)
        tone = mix(mat, stain, tone, (.115, .051, .038, 1))
    else:
        fresh = mix(mat, mottle, (.108, .027, .017, 1), (.26, .093, .061, 1))
        stains = ramp(mat, calc(mat, "ADD", calc(mat, "MULTIPLY", mottle, .72),
                               attribute(mat, "Stain")), .61, .88)
        tone = mix(mat, stains, tone, fresh)
    if photo:
        tone = mix(mat, attribute(mat, "Portrait blend"), tone, photo_color(mat))
    use_color(mat, shader, tone)
    bump(mat, shader, noise(mat, p, 440, 3), .00050, .26)
    return mat


skin = skin_material("Cold mottled skin")
face_skin = skin_material("Portrait complexion • bruising and tear tracks", photo=True)
limb_skin = skin_material("Ashen hands and feet", limbs=True)
nails, _ = material("Slate nail plates", (.099, .107, .105), .48)
dark_inside, _ = material("Deep nostril and lip shadows", (.030, .016, .016), .79)
eye_mat, eye_shader = material("Clouded eyes • projected iris and sclera", (.26, .28, .25), .35)
use_color(eye_mat, eye_shader, photo_color(eye_mat))
eye_shader.inputs["Specular IOR Level"].default_value = .24


def fabric(name, base, light, sash=False):
    mat, shader = material(name, base, .87)
    shader.inputs["Sheen Weight"].default_value = .22
    p = coords(mat)["Object"]
    mottle = noise(mat, p, 23, 5)
    grain = noise(mat, p, 300, 3)
    tone = mix(mat, mottle, (*base, 1), (*light, 1))
    flecks = ramp(mat, grain, .34, .68)
    tone = mix(mat, calc(mat, "MULTIPLY", flecks, .26), tone, (*base, 1))
    dust = ramp(mat, calc(mat, "ADD", calc(mat, "MULTIPLY", mottle, .72),
                         attribute(mat, "Wear")), .58, .80)
    tone = mix(mat, dust, tone, (.066, .052, .037, 1) if not sash else (.033, .030, .027, 1))
    blood_noise = noise(mat, p, 82, 6, .71)
    blood_field = calc(mat, "ADD", calc(mat, "MULTIPLY", blood_noise, .46),
                      calc(mat, "MULTIPLY", mottle, .43))
    stained = ramp(mat, calc(mat, "ADD", blood_field, attribute(mat, "Stain")), .58, .76)
    stain_color = mix(mat, mottle, (.046, .013, .009, 1), (.142, .050, .035, 1))
    use_color(mat, shader, mix(mat, stained, tone, stain_color))
    weave = node(mat, "ShaderNodeVectorMath", {0: p, 1: (1.25, 1.25, 4.5)})
    weave.operation = "MULTIPLY"
    bump(mat, shader, noise(mat, weave.outputs[0], 500, 2), .00060, .38)
    return mat


linen = fabric("Weathered flax • dirt and dried stains", (.220, .210, .187), (.438, .421, .384))
sash_mat = fabric("Charcoal sash • rubbed cloth", (.039, .037, .035), (.091, .085, .077), sash=True)
thread, _ = material("Frayed flax fibres", (.20, .179, .137), .90)
seam_mat, _ = material("Recessed dress seams", (.205, .181, .142), .91)
hair_mats = []
for i, tone in enumerate((.006, .008, .011, .014, .018, .024, .032)):
    mat, shader = material("Black hair • tone %d" % (i + 1), (tone * .88, tone * .93, tone), .56)
    shader.inputs["Anisotropic"].default_value = .65
    shader.inputs["Specular IOR Level"].default_value = .22
    hair_mats.append(mat)


def make_mesh(name, vertices, faces, mat, target, recalc=True):
    data = bpy.data.meshes.new(name)
    data.from_pydata(vertices, [], faces)
    data.update()
    if recalc:
        bm = bmesh.new()
        bm.from_mesh(data)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(data)
        bm.free()
    obj = bpy.data.objects.new(name, data)
    target.objects.link(obj)
    data.materials.append(mat)
    data.polygons.foreach_set("use_smooth", [True] * len(data.polygons))
    return obj


def paint(obj, name, evaluate):
    field = obj.data.attributes.new(name, "FLOAT", "POINT")
    field.data.foreach_set("value", [evaluate(*v.co) for v in obj.data.vertices])


def photo_uv(obj):
    uv = obj.data.uv_layers.new(name="Reference projection")
    points = [((v.co.x / .000355 + 966) / 1920, 1 - (49 + (1.735-v.co.z) / .000350) / 1080)
              for v in obj.data.vertices]
    uv.data.foreach_set("uv", [a for loop in obj.data.loops for a in points[loop.vertex_index]])


def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def apply(obj, mod):
    activate(obj)
    bpy.ops.object.modifier_apply(modifier=mod.name)


def grid(name, func, nu, nv, mat, target, wrap=False, close=False):
    width = nu if wrap else nu + 1
    vertices = [func(i / nu, j / nv) for j in range(nv + 1) for i in range(width)]
    faces = [(j*width+i, j*width+(i+1)%width, (j+1)*width+(i+1)%width, (j+1)*width+i)
             for j in range(nv) for i in range(nu)]
    if close:
        faces += [tuple(reversed(range(width))), tuple(range(nv*width, (nv+1)*width))]
    return make_mesh(name, vertices, faces, mat, target)


def solidify(obj, thickness):
    mod = obj.modifiers.new("Woven cloth thickness", "SOLIDIFY")
    mod.thickness = thickness
    mod.offset = -.75
    return mod


def tube(name, paths, radius, mat, target, sides=4):
    data = bpy.data.curves.new(name, "CURVE")
    data.dimensions = "3D"
    data.bevel_depth = radius
    data.bevel_resolution = 1 if sides > 4 else 0
    for points, widths in paths:
        spline = data.splines.new("POLY")
        spline.points.add(len(points) - 1)
        spline.points.foreach_set("co", [k for point in points for k in (*point, 1)])
        spline.points.foreach_set("radius", widths)
    obj = bpy.data.objects.new(name, data)
    target.objects.link(obj)
    data.materials.append(mat)
    return obj


HEAD = [
    (1.460,.004,.049,.001), (1.466,.022,.069,.013), (1.478,.040,.079,.031),
    (1.502,.057,.076,.050), (1.531,.071,.075,.062), (1.552,.079,.079,.074),
    (1.581,.081,.077,.080), (1.606,.083,.083,.087), (1.641,.082,.081,.091),
    (1.674,.078,.071,.088), (1.704,.059,.050,.073), (1.722,.035,.027,.054),
    (1.729,.014,.006,.039), (1.731,.001,-.012,.028),
]


def facial_relief(x, z):
    a = abs(x)
    nose = .024*gaussian(x,z,0,1.566,.013,.036)
    nose += .032*gaussian(x,z,.0007,1.535,.014,.013)
    nose += .013*gaussian(a,z,.011,1.530,.009,.007)
    nose += .009*gaussian(x,z,0,1.525,.0048,.008)
    muzzle = .010*gaussian(x,z,0,1.507,.040,.022)
    lips = .0058*gaussian(x,z,0,1.505,.029,.0042)
    lips += .0074*gaussian(x,z,0,1.494,.028,.005)
    lips -= .0041*gaussian(x,z,0,1.501,.028,.0021)
    lips -= .004*gaussian(x,z,0,1.485,.025,.004)
    philtrum = .0027*gaussian(a,z,.0043,1.514,.0027,.009)
    sockets = -.017*gaussian(a,z,.037,1.586,.024,.014)
    orbital_rim = .008*gaussian(a,z,.035,1.604,.027,.009)
    cheeks = .014*gaussian(a,z,.055,1.555,.023,.017)
    cheeks -= .008*gaussian(a,z,.053,1.523,.016,.018)
    chin = .006*gaussian(x,z,0,1.474,.032,.009)
    return nose + muzzle + lips + philtrum + sockets + orbital_rim + cheeks + chin


def head_point(u, t):
    z = 1.460 + .271 * t
    w, front, back = sample(HEAD, z)
    angle = u * tau
    x = w * sin(angle)
    y = .012 - (front+.012)*max(0, cos(angle))**.63 + (back-.012)*max(0,-cos(angle))
    y -= facial_relief(x,z) * max(0,cos(angle))**1.5
    return x, y, z


def face_y(x, z):
    w, _, _ = sample(HEAD, z)
    a = math.asin(min(.999, max(-.999, x / w)))
    return head_point(a/tau, (z-1.460)/.271)[1]


def from_pixel(x, y):
    return (x-966)*.000355, 1.735-(y-49)*.000350


head = grid("Head • carved orbital and nasal anatomy", head_point, 240, 260, face_skin, anatomy, True, True)


def carve(base, cutter, title):
    mod = base.modifiers.new(title, "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.solver = "EXACT"
    mod.object = cutter
    apply(base, mod)
    bpy.data.objects.remove(cutter, do_unlink=True)


def blank_ellipsoid(name, location, scales, mat, target):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=20, location=location)
    result = bpy.context.object
    result.name = name
    result.scale = scales
    for c in list(result.users_collection):
        c.objects.unlink(result)
    target.objects.link(result)
    result.data.materials.append(mat)
    result.data.polygons.foreach_set("use_smooth", [True] * len(result.data.polygons))
    return result


def eye_shape(corners, u, v):
    left, right, middle, tilt, top, bottom = corners
    x = left + (right - left) * u
    opening = sin(pi*u)**.77
    y = middle + tilt*(u-.5) + opening * (top*(1-v) + bottom*v)
    return from_pixel(x, y)


for label, corners in (
    ("Right", (819,907,477,7,-12,13)), ("Left", (1027,1109,477,-6,-11,15)),
):
    rim = [eye_shape(corners, i/72, 0) for i in range(72)]
    rim += [eye_shape(corners, i/72, 1) for i in range(72, 0, -1)]
    verts = [(x,y,z) for y in (-.155,-.024) for x,z in rim]
    n = len(rim)
    faces = [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    faces += [tuple(reversed(range(n))), tuple(range(n,2*n))]
    cutter = make_mesh("Almond sculpt cutter", verts, faces, dark_inside, anatomy)
    carve(head, cutter, "Carve %s eye opening" % label.lower())

    def eye_patch(u, v):
        x,z = eye_shape(corners, clamp(.5+(u-.5)*1.045), .5+(v-.5)*1.09)
        bulge = sin(pi*u)**.6 * sin(pi*v)**.7
        return x, face_y(x,z) + .0017 - .0031*bulge, z

    eye = grid("%s eye • inset cornea" % label, eye_patch, 54, 26, eye_mat, anatomy)
    photo_uv(eye)

    lid_paths = []
    for edge in (0, 1):
        points = []
        for i in range(41):
            u = i/40
            x,z = eye_shape(corners, u, edge)
            points.append((x, face_y(x,z)-.00027, z))
        lid_paths.append((points, [.25+.6*sin(pi*i/40)**.70 for i in range(41)]))
    lid_material, _ = material("%s dark lid margins" % label, (.066,.045,.041), .68)
    tube("%s tapered lid margins" % label, lid_paths, .00072, lid_material, anatomy, sides=6)


for px, py, tilt in ((941, 637, -.24), (992,638,.20)):
    x,z = from_pixel(px, py)
    y = face_y(x, z)
    cutter = blank_ellipsoid("Nostril sculpt cutter", (x,y-.0015,z), (.0046,.0063,.0029), dark_inside, anatomy)
    cutter.rotation_euler.y = tilt
    carve(head, cutter, "Carve nostril bowl")
    inset = blank_ellipsoid("Nostril interior", (x,y+.0033,z), (.0034,.0014,.0023), dark_inside, anatomy)
    inset.rotation_euler.y = tilt


def blend_portrait(x, y, z):
    width, = sample([(1.46,.034),(1.49,.047),(1.53,.062),(1.57,.066),
                     (1.61,.067),(1.66,.060),(1.701,.031),(1.732,.012)], z)
    return (1-smooth(width-.009,width,abs(x))) * (1-smooth(-.039,-.016,y))


photo_uv(head)
paint(head, "Portrait blend", blend_portrait)
edge = head.modifiers.new("Soften carved socket edges", "BEVEL")
edge.width = .00052
edge.segments = 3
edge.limit_method = "ANGLE"
head["Sculpt"] = "Continuous facial surface with Boolean-carved eye apertures and nostril bowls"


def neck_point(u, t):
    z = 1.232 + .296*t
    w, f, b = sample([(1.232,.060,.084,.060),(1.280,.094,.066,.067),
                      (1.310,.125,.067,.070),(1.354,.139,.063,.067),(1.395,.108,.050,.068),
                      (1.426,.079,.044,.061),(1.452,.048,.043,.056),(1.481,.042,.045,.056),
                      (1.509,.052,.046,.064),(1.528,.049,.040,.066)], z)
    a = tau*u
    x = w*sin(a)
    y = .005 - f*max(0,cos(a)) + b*max(0,-cos(a))
    y -= .004*gaussian(abs(x),z,.026,1.391,.017,.013)*max(0,cos(a))
    return x,y,z


neck = grid("Neck, sternum and collarbones", neck_point, 120, 130, face_skin, anatomy, True, True)
photo_uv(neck)
paint(neck, "Portrait blend", lambda x,y,z: .92*(1-smooth(-.036,-.018,y))
      * smooth(1.378,1.396,z) * (1-smooth(1.454,1.475,z)) * (1-smooth(.05,.072,abs(x))))
paint(neck, "Stain", lambda x,y,z: .46*gaussian(x,z,.014,1.372,.033,.031)
      * (1-smooth(-.05,-.015,y)))


def capsule(name, sections, mat, target, resolution=28, steps=35, depth_axis=None):
    """Smooth swept section with independent width and depth."""
    rows = [(i / (len(sections)-1), *p) for i,p in enumerate(sections)]

    def pt(u, t):
        x,y,z,w,d = sample(rows,t)
        before = Vector(sample(rows,t-.001)[:3])
        after = Vector(sample(rows,t+.001)[:3])
        tangent = (after-before).normalized()
        ref = depth_axis
        if ref is None:
            ref = Vector((0,1,0)) if abs(tangent.y) < .91 else Vector((0,0,1))
        a = tangent.cross(ref).normalized()
        b = a.cross(tangent).normalized()
        v = Vector((x,y,z)) + a*w*cos(tau*u) + b*d*sin(tau*u)
        return tuple(v)

    return grid(name, pt, resolution, steps, mat, target, True, True)


def union_sculpt(parts, name, voxel):
    activate(parts[0])
    for obj in parts[1:]:
        obj.select_set(True)
    bpy.ops.object.join()
    obj = parts[0]
    obj.name = name
    remesh = obj.modifiers.new("Voxel sculpt union", "REMESH")
    remesh.mode = "VOXEL"
    remesh.voxel_size = voxel
    remesh.use_smooth_shade = True
    apply(obj, remesh)
    relax = obj.modifiers.new("Relax sculpt surface", "SMOOTH")
    relax.factor = 1.0
    relax.iterations = 4
    apply(obj, relax)
    return obj


for sign, label in ((-1, "Right"), (1, "Left")):
    dz = .006 if sign == 1 else 0
    wrist = Vector((sign*.258, -.020, .908+dz))
    axis = Vector((-sign*.075, -.035, -.997)).normalized()
    back_of_hand = Vector((sign*.84, -.54, 0))
    front = (back_of_hand - axis*back_of_hand.dot(axis)).normalized()
    across = (axis.cross(front)*-sign).normalized()
    nail_y, nail_z = -front, -axis
    nail_rotation = Matrix((nail_y.cross(nail_z), nail_y, nail_z)).transposed().to_euler()

    def hand_pt(length, width, depth=0):
        return wrist + axis*length + across*width + front*depth

    def hand_row(length, width, depth, rw, rd):
        return (*hand_pt(length, width, depth), rw, rd)

    parts = [capsule("Palm", [hand_row(-.065,0,0,.025,.026),hand_row(-.025,0,0,.023,.021),
             hand_row(0,0,0,.023,.014),hand_row(.035,0,0,.032,.015),
             hand_row(.059,.002,.002,.031,.012),hand_row(.067,.003,0,.027,.009),
             hand_row(.071,.004,0,.011,.004)], limb_skin, anatomy, depth_axis=front)]
    for i,(length, offset, spread, radius) in enumerate((
        (.047,.024,.001,.0067),(.064,.009,.001,.0075),(.067,-.007,-.002,.0078),(.059,-.022,-.004,.0075)
    )):
        root = .054 + (.006 if i in (1,2) else 0)
        middle = root+length*.48
        end = root+length
        parts.append(capsule("Finger", [
            hand_row(root-.015,offset,0,radius*1.16,radius*1.07),
            hand_row(root,offset,0,radius*1.09,radius*.98),
            hand_row(middle,offset+spread*.45,-.005,radius,radius*.91),
            hand_row(root+length*.78,offset+spread*.79,-.013,radius*.73,radius*.72),
            hand_row(end-.003,offset+spread,-.023,radius*.68,radius*.67),
            hand_row(end,offset+spread,-.025,.0012,.0012)], limb_skin, anatomy, 20, 28, front))
        nail = blank_ellipsoid("%s fingernail %d" % (label,i+1),
                               hand_pt(end-.008,offset+spread*.96,-.016), (radius*.62,.0013,.0063), nails, anatomy)
        nail.rotation_euler = nail_rotation
    parts.append(capsule("Thumb", [
        hand_row(.011,-.014,-.002,.013,.012),hand_row(.031,-.029,-.001,.011,.010),
        hand_row(.042,-.031,.001,.009,.008),hand_row(.058,-.036,-.005,.0072,.0065),
        hand_row(.067,-.036,-.012,.0019,.0017)], limb_skin, anatomy, 24, 32, front))
    thumb = blank_ellipsoid("%s thumbnail" % label, hand_pt(.059,-.036,-.003),
                            (.0055,.0013,.0062), nails, anatomy)
    thumb.rotation_euler = nail_rotation
    hand = union_sculpt(parts, "%s hand • palm, knuckles and open fingers" % label, .00115)
    paint(hand, "Stain", lambda x,y,z: .41*gaussian(abs(x),z,.260,.856,.053,.063))

    foot_x = sign*.144

    def foot_row(z, xo, y, w, d):
        return (foot_x+sign*xo,y,z,w,d)

    leg = capsule("Calf", [foot_row(.027,0,.014,.026,.030),foot_row(.062,0,.014,.031,.033),
                  foot_row(.109,-.001,.022,.025,.027),foot_row(.158,-.004,.028,.028,.030),
                  foot_row(.226,-.012,.032,.038,.040),foot_row(.313,-.018,.037,.047,.045),
                  foot_row(.395,-.023,.034,.047,.047),foot_row(.505,-.024,.018,.032,.038)],
                  limb_skin, anatomy, 46, 72)
    foot = capsule("Instep", [(foot_x,.056,.035,.012,.015),(foot_x,.038,.039,.027,.027),
                   (foot_x,.007,.040,.031,.030),(foot_x+sign*.006,-.031,.035,.033,.026),
                   (foot_x+sign*.012,-.068,.026,.044,.019),(foot_x+sign*.011,-.093,.024,.045,.016),
                   (foot_x+sign*.006,-.108,.023,.035,.011)], limb_skin, anatomy, 42, 56)
    parts = [leg, foot]
    for i,(xo, reach, radius) in enumerate((
        (-.023,-.147,.0120),(-.001,-.152,.0092),(.017,-.143,.0086),
        (.033,-.131,.0079),(.048,-.115,.0071)
    )):
        root_y = -.095 + .016*(i/4)**2
        root_x = foot_x+sign*xo
        dx = sign*(-.001+i*.0013)
        midpoint = (root_y+reach)*.5
        parts.append(capsule("Toe", [(root_x,root_y+.016,.025,radius*1.12,radius),
                      (root_x,root_y,.023,radius,radius*.92),
                      (root_x+dx*.45,midpoint,.022,radius*.92,radius*.88),
                      (root_x+dx,reach+.006,.019,radius*.87,radius*.83),
                      (root_x+dx,reach,.018,.001,.001)], limb_skin, anatomy, 22, 32))
        blank_ellipsoid("%s toenail %d" % (label,i+1),
                        (root_x+dx,reach+.010,.019+radius*.79),
                        (radius*.71,.0064 if i==0 else .0047,.0013), nails, anatomy)
    leg = union_sculpt(parts, "%s bare lower leg and foot" % label, .00155)
    paint(leg, "Stain", lambda x,y,z: .47*gaussian(y,z,-.065,.051,.094,.068))


def torn_surface(name, func, nu, nv, mat, target, holes):
    """Clip cloth cells against irregular tear outlines and retain frayed edges."""
    def cut(u,v):
        values = []
        for cx,cy,w,h,phase in holes:
            du = (u-cx+.5)%1-.5
            a,b = du/w,(v-cy)/h
            ang = math.atan2(b,a)
            outline = 1 + .16*sin(5*ang+phase) + .10*sin(9*ang-.3*phase)
            values.append(sqrt(a*a+b*b)-outline)
        return min(values)

    verts, faces, cache = [], [], {}
    for j in range(nv):
        for i in range(nu):
            corners = [(i/nu,j/nv),((i+1)/nu,j/nv),((i+1)/nu,(j+1)/nv),(i/nu,(j+1)/nv)]
            vals = [cut(*p) for p in corners]
            if min(vals) > 0:
                patches = [((0,1,2,3), False)]
            else:
                patches = [((0,1,2), True),((0,2,3), True)]
            for indices, clip in patches:
                polygon = []
                for a,b in zip(indices, (*indices[1:], indices[0])):
                    p,q = corners[a],corners[b]
                    if vals[a] >= 0:
                        polygon.append(p)
                    if clip and (vals[a] < 0) != (vals[b] < 0):
                        f = vals[a]/(vals[a]-vals[b])
                        polygon.append(tuple((1-f)*x+f*y for x,y in zip(p,q)))
                if len(polygon) < 3:
                    continue
                face = []
                for u,v in polygon:
                    key = (round(u%1,8),round(v,8))
                    if key not in cache:
                        cache[key] = len(verts)
                        verts.append(func(*key))
                    face.append(cache[key])
                if len(set(face)) >= 3:
                    faces.append(tuple(face))
    obj = make_mesh(name, verts, faces, mat, target)
    solidify(obj, .00135)

    paths = []
    for cx,cy,w,h,phase in holes:
        for i in range(22):
            a = tau*i/22 + RNG.uniform(-.06,.06)
            r = 1+.16*sin(5*a+phase)+.10*sin(9*a-.3*phase)
            u,v = cx+w*r*cos(a), cy+h*r*sin(a)
            if not 0 <= v <= 1:
                continue
            reach = RNG.uniform(.08,.42)
            p = func(u%1,v)
            q = func((u-w*reach*cos(a))%1,clamp(v-h*reach*sin(a)))
            paths.append(([p,tuple((x+y)*.5 for x,y in zip(p,q)),q],[.8,.6,.07]))
    for i in range(145):
        u = RNG.random()
        v = 0 if target == garment and "skirt" in name else 1
        p = Vector(func(u,v))
        q = p+Vector((RNG.uniform(-.0018,.0018),RNG.uniform(-.0014,.0014),-RNG.uniform(.001,.007)))
        paths.append(([p,p.lerp(q,.55),q],[.82,.55,.04]))
    tube(name.split(" • ")[0]+" fraying",paths,.000185,thread,garment)
    return obj


DRESS = [
    (0,.210,.093,.104),(.08,.208,.101,.112),(.19,.198,.107,.121),(.34,.190,.110,.122),
    (.49,.187,.119,.127),(.61,.178,.116,.128),(.69,.155,.111,.112),(.76,.146,.104,.103),
    (.83,.153,.111,.109),(.90,.168,.122,.113),(.96,.175,.108,.105),(1,.089,.081,.072),
]


def dress_point(u,t):
    a = tau*u
    frontal = max(0,cos(a))
    side = abs(sin(a))
    w,f,b = sample(DRESS,t)
    hem = .014*sin(a*3+.7)+.006*sin(a*11-1.1)+.003*sin(a*29+.6)
    z = .232 + 1.213*t + hem*(1-t)**5
    z -= .057*smooth(.21,.68,t)*(1-smooth(.80,.96,t))
    z -= .162*((1-side)**1.12 if cos(a) > 0 else 0)*clamp((t-.79)/.21)**1.22
    z -= (.004*side**4+.012*max(0,-cos(a)))*smooth(.94,1,t)
    ruffle = ((.009*sin(6*a+4*t)+.0045*sin(11*a-6*t+.6))*(1-smooth(.58,.74,t))
              + .0022*sin(18*a+t*45) + .00155*sin(t*238+a*2.4)*exp(-((t-.075)/.049)**2))
    x = (w+ruffle)*sin(a) + .006*sin(t*5)*(1-t)
    y = .013-(f+ruffle)*frontal+(b+ruffle)*max(0,-cos(a))
    y -= .026*gaussian(abs(x),t,.077,.903,.048,.054)*frontal
    y -= .005*smooth(.005,.013,x)*frontal**5*(1-smooth(.63,.72,t))
    return x,y,z


skirt = torn_surface("Wrap skirt and bodice", dress_point, 250, 430, linen, garment,
                     ((.045,.024,.012,.010,1),(.922,.046,.012,.013,2),
                      (.131,.087,.007,.009,3),(.55,.038,.010,.012,2),
                      (.378,.015,.009,.010,1),(.995,.010,.011,.008,4)))


def dress_stain(x,y,z):
    front = 1-smooth(-.038,.052,y)
    hem_shape = .37 + .035*sin(x*32+1.1) + .02*sin(x*87-.6)
    hem = .39*(1-smooth(.248,hem_shape,z))*(.32+.68*front)
    hem += .14*front*gaussian(x,z,-.103,.335,.059,.045)
    chest = front*(.28*gaussian(x,z,.072,1.253,.078,.074)
                   + .28*gaussian(x,z,-.043,1.218,.065,.050)
                   + .24*gaussian(x,z,.021,1.138,.023,.115))
    return max(hem,chest)


paint(skirt, "Stain", dress_stain)
paint(skirt, "Wear", lambda x,y,z: .16+.26*gaussian(abs(x),z,.105,.327,.074,.080)
      + .16*gaussian(x,z,-.08,.61,.082,.073))

wrap_edge = []
for i in range(106):
    t = i/105
    u = .022+.018*sin(t*2.4)
    x,y,z = dress_point(u,t)
    wrap_edge.append((x,y-.00055,z))
neckline = [(x,y-.00025,z) for x,y,z in [dress_point(i/144,1) for i in range(145)]]
tube("Wrap overlap and collar binding",[(wrap_edge,[1]*len(wrap_edge)),(neckline,[1]*len(neckline))],
     .00092,seam_mat,garment)


for sign,label in ((-1,"Right"),(1,"Left")):
    dz = .006 if sign==1 else 0
    sleeve_profile = [
        (0,.145,.013,1.364,.068,.071),(.13,.172,.015,1.371,.067,.070),
        (.27,.208,.012,1.324,.059,.060),(.49,.229,.004,1.225,.050,.050),
        (.65,.243,-.002,1.138,.041,.044),(.83,.253,-.010,1.023,.041,.045),
        (1,.258,-.020,.916,.046,.055),
    ]

    def sleeve_point(u,t):
        a = tau*u
        x,y,z,r,d = sample(sleeve_profile,t)
        axial = sin(a)
        bell = max(0,-.82*cos(a)-.57*axial)**1.5*t**3
        wrinkles = (.0038*sin(5*a+7*t)+.0025*sin(9*a-12*t))*smooth(.18,.7,t)
        wrinkles += .003*sin(78*t+2*a)*exp(-((t-.55)/.18)**2)*max(0,cos(a))
        tilt = .71*(1-smooth(.05,.36,t)) + .07
        x += axial*(r+wrinkles)*cos(tilt) + .014*bell
        y -= (d+wrinkles)*cos(a) - .013*bell
        z += axial*(r+wrinkles)*sin(tilt) - .103*bell + .009*t**11*sin(13*a+.6*sign)
        natural = Vector((x*sign,y,z+dz*t))
        shoulder = Vector(dress_point((.25 if sign > 0 else .75)-sign*.088*cos(a),
                                      .947+.049*sin(a)))
        shoulder += Vector((-sign*.003,0,-.002))
        shoulder += Vector((sign*.117*t,0,-.11*t))
        return tuple(shoulder.lerp(natural,smooth(0,.26,t)))

    sleeve = torn_surface(label+" bell sleeve • torn cuff", sleeve_point, 170, 200, linen, garment,
                          ((.675,.969,.020,.019,2),(.842,.931,.013,.010,3),(.737,.994,.020,.022,2),
                           (.291,.947,.016,.014,1),(.375,.986,.020,.018,4)))
    paint(sleeve,"Stain",lambda x,y,z: .39*(1-smooth(.87,1.01+.021*sin(x*41+sign),z))
          *(.37+.63*(1-smooth(-.04,.055,y))))
    paint(sleeve,"Wear",lambda x,y,z: .16+.27*(1-smooth(.88,1.03,z)))
    seam = [sleeve_point(.19,i/100) for i in range(12,99)]
    tube(label+" sleeve seam",[(seam,[1]*len(seam))],.00053,seam_mat,garment)


def sash_point(u,v):
    t = .685+.100*v
    x,y,z = dress_point(u,t)
    a = tau*u
    fold = .00125*cos(v*29+a*1.5)+.00062*sin(v*49-a*2)
    return x+(.0046+fold)*sin(a), y-(.0048+fold)*cos(a), z+.007*sin(a+1)*sin(pi*v)


sash = grid("Wide charcoal sash • transverse folds", sash_point, 160, 48, sash_mat, garment, True)
solidify(sash,.0023)
paint(sash,"Stain",lambda x,y,z: .26*gaussian(x,z,.022,1.056,.025,.055)*(1-smooth(-.06,.05,y)))
paint(sash,"Wear",lambda x,y,z: .15)


for sign,label in ((-1,"Right"),(1,"Left")):
    tail_profile = [(0,.027,.128,1.162,.044),(.20,.088,.158,1.093,.048),
                    (.42,.115,.167,.999,.054),(.68,.113,.154,.856,.047),
                    (1,.102,.155 if sign==1 else .141,.699 if sign==1 else .743,.044)]

    def tail_point(u,v):
        x,y,z,w = sample(tail_profile,v)
        q = (2*u-1)
        z -= .055-.025*v
        return sign*(x+w*q),y+.009*cos(q*2+v*4)+.0019*sin(q*11+v*6),z+.012*q*sin(v*5)+.002*v**9*sin(u*25)

    tail = grid(label+" sash tail", tail_point, 52, 105, sash_mat, garment)
    solidify(tail,.0018)
    paint(tail,"Wear",lambda x,y,z: .14+.23*gaussian(abs(x),z,.095,.86,.021,.046))

knot = blank_ellipsoid("Draped sash knot", (0,.133,1.076), (.062,.030,.038), sash_mat, garment)
knot.rotation_euler.y = -.19


def hairline(u):
    """Skull cap extends toward the ears and nape, leaving the centre part."""
    a = tau*u
    return .65 + 1.44*(1-max(0,cos(a))**3)


def cap_point(u,v):
    a = tau*u
    t = .0004+hairline(u)*v
    z = 1.593 + .138*cos(t)
    x,y,_ = head_point(u,(z-1.460)/.271)
    ripple = (sin(a*24+2*v)+.5*cos(a*41-v*5))*.0008*v
    return (1.085*x + ripple*sin(a), .012+1.09*(y-.012)-ripple*cos(a),
            z+.008+.0012*v*sin(a*3))


cap = grid("Close-fitting scalp mass",cap_point,232,65,hair_mats[1],groom,True)
front_profile = [
    (0,.003,.048,1.732,-.034,-.006),(.11,.012,.066,1.711,-.062,-.037),
    (.25,.028,.083,1.675,-.079,-.053),(.40,.051,.091,1.626,-.087,-.060),
    (.55,.066,.095,1.563,-.073,-.051),(.68,.072,.100,1.498,-.063,-.065),
    (.80,.076,.117,1.427,-.063,-.077),(.92,.085,.139,1.335,-.095,-.083),
    (1,.100,.139,1.269,-.120,-.096),
]


def curtain(sign,u,v):
    lo,hi,z,lead,edge_y = sample(front_profile,v)
    x = lo+(hi-lo)*u
    y = lead+(edge_y-lead)*u - .008*sin(pi*u) + .0013*sin(u*37+v*13)
    if 1.477 < z < 1.716:
        width,_,_ = sample(HEAD,z)
        if x < width:
            y = min(y,face_y(x*sign,z)-.008-.007*sin(pi*u))
    z += (.0025-.017*u**1.7)*(1-smooth(0,.27,v))
    x += .0045*v**2*sin(v*9+sign+u*.4) + .0015*sin(u*11+v*7)*v
    z += .003*sin(u*3+sign)*v + .014*sin(u*8+sign*.7)*v**7 + (.014 if sign<0 else 0)*v**4
    return sign*x,y,z


def back_hair(u,v):
    a = 1.43 + (tau-2.86)*u
    # The back shell travels from the crown out over the skull and then down the back.
    if v < .43:
        theta = .21+(v/.43)*1.30
        return (.094*sin(theta)*sin(a), .016-.102*sin(theta)*cos(a), 1.6+.141*cos(theta))
    d = (v-.43)/.57
    x = sin(a)*(.094+.027*sin(pi*d*.82)) + .009*d*sin(6*u+1.4)
    y = .015-(.104+.041*sin(pi*d*.69))*cos(a)
    y += .046*sin(pi*d*.73)*abs(sin(a)) + .043*d*d
    z = 1.6+.141*cos(1.51)-(.555-.108*abs(sin(a))**6)*d
    z += .033*sin(13*u+.5)*d**6+.019*sin(41*u)*d**10
    return x,y,z


def hair_sheet(name, func, nu, nv, end):
    obj = grid(name,lambda u,v:func(u,v*end(u)),nu,nv,hair_mats[0],groom)
    for mat in hair_mats[1:4]:
        obj.data.materials.append(mat)
    obj.data.polygons.foreach_set("material_index", [
        max(0,min(3,int(1.05+1.0*sin((poly.index%nu)*.83)+.75*sin((poly.index%nu)*2.43))))
        for poly in obj.data.polygons
    ])


def hair_ribbons(name, func, count, surface_offset, front=False):
    vertices, polygons, indices = [], [], []
    for i in range(count):
        u = RNG.random()
        start = RNG.uniform(0,.20) if i%4 else RNG.uniform(.13,.65)
        finish = RNG.uniform(.84,1.0) if i%4 else RNG.uniform(.56,1.0)
        wave,phase = RNG.uniform(.001,.010),RNG.uniform(0,tau)
        fibre = RNG.uniform(.00011,.00039)
        offset = RNG.uniform(-.0015,surface_offset)
        style = RNG.choices(range(7), (13,24,28,17,11,5,2), k=1)[0]
        base = len(vertices)
        segments = 34
        for j in range(segments+1):
            t = j/segments
            v = start+(finish-start)*t
            uu = clamp(u+(wave*sin(v*17+phase)+.013*sin(v*6+phase))*smooth(0,.43,v))
            x,y,z = func(uu,v)
            if front:
                y -= offset
                if i%15 == 0:
                    x -= math.copysign(.025*sin(pi*v)**2,x)
                    y -= .0075*sin(pi*v)
            else:
                y += math.copysign(offset,y-.018)
                x += math.copysign(offset*.72,x)
            z += .009*sin(phase)*v**5
            width = fibre * (.28+.72*sin(pi*(.08+.91*t))**.35) * (1-.91*t**9)
            dx = width*cos(phase)*.55 + width*.78
            dy = width*sin(phase)*.72
            vertices.extend(((x-dx,y-dy,z),(x+dx,y+dy,z)))
            if j:
                a = base+2*j
                polygons.append((a-2,a-1,a+1,a))
                indices.append(style)
    obj = make_mesh(name,vertices,polygons,hair_mats[0],groom,recalc=False)
    for mat in hair_mats[1:]:
        obj.data.materials.append(mat)
    obj.data.polygons.foreach_set("material_index",indices)


hair_sheet("Back underlayer • waist-length fall",back_hair,198,138,lambda u:.935+.025*sin(51*u)+.02*sin(23*u))
hair_ribbons("Back and temple fibres",back_hair,3800,.0080)
for sign,label in ((-1,"Right"),(1,"Left")):
    def front_hair(u,v):
        return curtain(sign,u,v)
    hair_sheet(label+" front underlayer",front_hair,100,122,lambda u:.875+.045*sin(34*u+sign)+.025*sin(u*93))
    hair_ribbons(label+" face-framing fibres",front_hair,1700,.0060,front=True)

hair_ribbons("Scalp crown fibres",cap_point,1800,.0024)


def point_at(obj, location):
    obj.rotation_euler = (Vector(location)-obj.location).to_track_quat("-Z","Y").to_euler()


def camera(name, location, target, scale):
    data = bpy.data.cameras.new(name)
    obj = bpy.data.objects.new(name,data)
    studio.objects.link(obj)
    obj.location = location
    point_at(obj,target)
    data.type = "ORTHO"
    data.ortho_scale = scale
    return obj


def area(name, location, target, energy, size, color):
    data = bpy.data.lights.new(name,"AREA")
    obj = bpy.data.objects.new(name,data)
    studio.objects.link(obj)
    obj.location = location
    point_at(obj,target)
    data.energy = energy
    data.shape = "DISK"
    data.size = size
    data.color = color


front_cam = camera("Front | full figure", (0,-4.8,.875), (0,0,.875), 1.93)
portrait_cam = camera("Portrait | facial sculpt", (.12,-2.6,1.598), (0,-.028,1.53), .49)
back_cam = camera("Back | sash and hair", (.60,4.8,1.18), (0,0,.885), 1.92)
three_quarter_cam = camera("Three-quarter | face and drape", (1.5,-2.5,1.60), (0,0,1.34), .82)
area("Soft key", (-2.0,-3.4,4.0),(0,0,1.10), 205, 3.0,(1.0,.95,.89))
area("Cool fill", (1.6,-2.4,1.8),(0,0,1.10), 76, 2.6,(.87,.93,1.0))
area("Rear softbox", (1.3,2.0,3.2),(0,0,1.15), 154, 2.5,(1.0,.96,.92))

SCENE.world = bpy.data.worlds.new("Neutral review studio")
SCENE.world.use_nodes = True
world_nodes = SCENE.world.node_tree.nodes
world_link = SCENE.world.node_tree.links.new
world_nodes["Background"].inputs["Color"].default_value = (.34,.35,.37,1)
world_nodes["Background"].inputs["Strength"].default_value = .62
backdrop = world_nodes.new("ShaderNodeBackground")
backdrop.inputs["Color"].default_value = (.71,.71,.71,1)
ray = world_nodes.new("ShaderNodeLightPath")
background_mix = world_nodes.new("ShaderNodeMixShader")
world_link(ray.outputs["Is Camera Ray"], background_mix.inputs[0])
world_link(world_nodes["Background"].outputs[0], background_mix.inputs[1])
world_link(backdrop.outputs[0], background_mix.inputs[2])
world_link(background_mix.outputs[0], world_nodes["World Output"].inputs["Surface"])
SCENE.camera = front_cam
SCENE.render.engine = "CYCLES"
SCENE.cycles.samples = 24
SCENE.cycles.use_denoising = True
SCENE.render.image_settings.file_format = "PNG"
SCENE.render.resolution_x = 840
SCENE.render.resolution_y = 1120
SCENE.render.resolution_percentage = 100
SCENE.view_settings.view_transform = "AgX"
SCENE["Reference emphasis"] = "Relaxed arms-down stance, portrait and dried stains from 1.jpg and 10.jpg."

activate(head)
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type == "VIEW_3D":
            area.spaces.active.overlay.show_overlays = False
            area.spaces.active.shading.color_type = "MATERIAL"
            area.spaces.active.shading.light = "STUDIO"
            area.spaces.active.shading.type = "MATERIAL"
            area.spaces.active.region_3d.view_perspective = "CAMERA"

bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "SerbianDancingLady.blend"),compress=True)

if PREVIEWS:
    PREVIEWS.mkdir(parents=True,exist_ok=True)
    for cam, name, width, height in (
        (portrait_cam,"Portrait",760,800),
        (front_cam,"Full Figure",750,1000),
        (back_cam,"Back",690,920),
        (three_quarter_cam,"Three Quarter",720,800),
    ):
        SCENE.camera = cam
        SCENE.render.resolution_x,SCENE.render.resolution_y = width,height
        SCENE.render.filepath = str(PREVIEWS / (name + ".png"))
        bpy.ops.render.render(write_still=True)
