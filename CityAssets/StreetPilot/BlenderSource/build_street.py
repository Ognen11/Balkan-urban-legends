"""Build the authored street dressing in Blender and export one static GLB."""

from collections import defaultdict
from math import cos, pi, sin
from pathlib import Path
import random

import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parent
ORIGIN = (-42.0, 34.0)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.unit_settings.system = "METRIC"
random.seed(427)


def rgb(color):
    channels = [int(color[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return tuple(c / 12.92 if c < 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels)


def material(name, tint, roughness=0.78, metallic=0.0):
    result = bpy.data.materials.new(name)
    result.use_nodes = True
    color = (*rgb(tint), 1.0)
    result.diffuse_color = color
    shader = result.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = color
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    return result


paint = material("Aged turquoise paint", "63776e", 0.73, 0.12)
cream = material("Weathered zinc", "aaa292", 0.72, 0.40)
iron = material("Painted iron", "353538", 0.53, 0.60)
rust = material("Oxide and chipped enamel", "724b3b", 0.87)
stone = material("Dirty concrete", "756b5d", 0.92)
wood = material("Weathered wood", "6e5240")
glass = material("Smoked glass", "3c4748", 0.20, 0.16)
rubber = material("Dry rubber", "242526", 0.94)
car_paint = material("Faded burgundy automotive enamel", "653833", 0.37, 0.28)
tail = material("Old red lens", "67302b", 0.32)
head = material("Old fogged lens", "aaa38b", 0.31, 0.16)
paper = material("Yellowed paper", "b9ac87")
sheet = material("Weathered cream linen", "9a9283", 0.98)
sheet_blue = material("Faded blue linen", "696f72", 0.98)
sheet_red = material("Faded brown linen", "785950", 0.98)
curtain = material("Curtain lit by the television", "687680", 0.94)
curtain_shader = curtain.node_tree.nodes.get("Principled BSDF")
curtain_shader.inputs["Emission Color"].default_value = (*rgb("759db2"), 1.0)
curtain_shader.inputs["Emission Strength"].default_value = 0.65


def point(godot):
    x, y, z = godot
    return Vector((x - ORIGIN[0], ORIGIN[1] - z, y))


def polygon_mesh(name, vertices, faces, mat):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([point(p) for p in vertices], [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(mat)
    return obj


def box(name, loc, size, mat, bevel=0.008):
    bpy.ops.mesh.primitive_cube_add(size=1, location=point(loc))
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = size[0], size[2], size[1]
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(mat)
    if bevel:
        modifier = obj.modifiers.new("Edge wear", "BEVEL")
        modifier.width = bevel
        modifier.segments = 1
    return obj


def pipe(name, start, end, radius, mat, sides=8):
    a, b = point(start), point(end)
    offset = b - a
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=sides, radius=radius, depth=offset.length, location=(a + b) * 0.5
    )
    obj = bpy.context.object
    obj.name = name
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = offset.to_track_quat("Z", "Y")
    obj.data.materials.append(mat)
    for face in obj.data.polygons:
        face.use_smooth = len(face.vertices) == 4
    return obj


def cable(name, start, end, slack, radius=0.014):
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = radius
    curve.bevel_resolution = 0
    line = curve.splines.new("POLY")
    line.points.add(15)
    for index, vertex in enumerate(line.points):
        t = index / 15
        p = point(tuple(a * (1 - t) + b * t for a, b in zip(start, end)))
        p.z -= slack * 4 * t * (1 - t)
        vertex.co = (*p, 1.0)
    obj = bpy.data.objects.new(name, curve)
    bpy.context.collection.objects.link(obj)
    curve.materials.append(iron)


def condenser(x, y, wall, front):
    def z(offset):
        return wall + front * offset
    box("AC compressor cover", (x, y, z(.21)), (.83, .56, .41), cream, .027)
    pipe("AC fan recess", (x - .12, y, z(.407)), (x - .12, y, z(.435)), .203, iron, 20)
    pipe("AC fan hub", (x - .12, y, z(.435)), (x - .12, y, z(.46)), .063, paint, 12)
    for index in range(7):
        dy = .049 * (index - 3)
        width = 1.96 * (.199 ** 2 - dy ** 2) ** .5
        box("AC grille", (x - .12, y + dy, z(.46)), (width, .012, .011), cream, .001)
    for dx in (-.31, .31):
        box("AC wall bracket", (x + dx, y - .43, wall), (.055, .33, .14), rust)
        box("AC support arm", (x + dx, y - .31, z(.23)), (.055, .07, .49), iron)
    cable("Insulated refrigerant line", (x + .4, y - .12, z(.26)),
          (x + .64, y + .41, z(.035)), .11, .027)


def downpipe(x, height, wall, front):
    z = wall + front * .098
    pipe("Rainwater downpipe", (x, .43, z), (x, height, z), .052, cream, 10)
    pipe("Downpipe shoe", (x, .43, z), (x, .25, z + front * .19), .057, rust, 10)
    for y in (1.3, 3.4, 5.5, 7.6):
        if y < height:
            box("Downpipe mounting strap", (x, y, z), (.15, .034, .14), iron, .004)
    pipe("Gutter offset", (x, height, z), (x, height + .17, wall + front * .22), .054, cream)


def balcony(x, y, wall, width, front):
    z = wall + front * 1.04
    box("Concrete balcony slab", (x, y, wall + front * .51), (width, .19, 1.09), stone, .025)
    for dx in (-width * .41, width * .41):
        pipe("Balcony diagonal support", (x + dx, y - .62, wall),
             (x + dx, y - .10, z - front * .18), .037, rust)
    for dx in (-width / 2, width / 2):
        box("Balcony end rail", (x + dx, y + 1.02, wall + front * .54), (.05, .052, 1.0), iron)
    for dy in (.26, 1.02):
        box("Balcony rail", (x, y + dy, z), (width, .049, .06), iron)
    for i in range(11):
        dx = width * (i / 10 - .5)
        box("Balcony upright", (x + dx, y + .56, z), (.032, .94, .033), iron, .001)


def laundry(x, y, z, width, length, mat):
    points = []
    for t in (0.0, .29, .70, 1.0):
        for index in range(8):
            f = index / 7
            fold = sin(f * pi * 5 + t * 1.2) * (.013 + t * .076)
            points.append((x + (f - .5) * width * (1 + t * .06),
                           y - t * length - .035 * sin(pi * f), z + fold))
    faces = [(r * 8 + i, r * 8 + i + 1, (r + 1) * 8 + i + 1, (r + 1) * 8 + i)
             for r in range(3) for i in range(7)]
    obj = polygon_mesh("Hanging laundry", points, faces, mat)
    obj.modifiers.new("Fabric thickness", "SOLIDIFY").thickness = .004
    for dx in (-.35, .35):
        box("Clothes peg", (x + width * dx, y + .021, z), (.025, .079, .042), wood, .003)


def shutter(x, y, z, width, height):
    box("Kiosk shutter", (x, y, z + .04), (width, height, .04), iron)
    for rung in range(20):
        box("Shutter corrugation", (x, y + height * (rung / 20 - .5), z),
            (width, .031, .039), cream if rung % 9 else rust, .003)


def kiosk(x, z):
    base = .24
    box("Kiosk concrete plinth", (x, base + .08, z), (2.63, .16, 1.32), stone)
    box("Kiosk rear panel", (x, 1.31, z + .57), (2.48, 2.0, .13), paint, .018)
    for dx in (-1.19, 1.19):
        box("Kiosk side panel", (x + dx, 1.31, z), (.14, 2.0, 1.22), paint)
    box("Kiosk roof lower edge", (x, 2.34, z - .06), (2.64, .18, 1.51), rust, .024)
    box("Kiosk sheet roof", (x, 2.42, z + .05), (2.73, .06, 1.44), iron, .009)
    box("Kiosk counter facing", (x, .76, z - .61), (2.35, .87, .09), paint, .019)
    box("Kiosk projecting counter", (x, 1.19, z - .70), (2.42, .085, .34), wood, .016)
    shutter(x - .46, 1.68, z - .61, 1.39, .90)
    box("Kiosk closed display glass", (x + .73, 1.68, z - .585), (.85, .91, .044), glass)
    for yy in (1.22, 1.72, 2.14):
        box("Kiosk window mullion", (x + .72, yy, z - .63), (.9, .05, .085), iron)
    box("Enamel sign panel", (x, 2.21, z - .752), (2.39, .25, .046), paint, .012)
    box("Display rack", (x + .72, 1.56, z - .40), (.66, .065, .25), wood)
    for i in range(5):
        box("Newspaper bundle", (x + .49 + i * .12, 1.61 + i % 2 * .027, z - .44),
            (.091, .043 + i % 2 * .018, .18), paper if i % 2 else sheet_blue, .003)


def bus_stop(x, z):
    for dx in (-1.31, 1.31):
        for dz in (-.54, .46):
            box("Bus shelter post foot", (x + dx, .293, z + dz), (.2, .07, .19), rust)
            box("Bus shelter upright", (x + dx, 1.4, z + dz), (.073, 2.29, .075), paint)
    box("Bus shelter roof", (x, 2.57, z + .06), (2.92, .095, 1.37), cream, .024)
    box("Bus shelter fascia", (x, 2.44, z + .69), (2.87, .18, .085), iron)
    box("Bus shelter back panel", (x, 1.50, z - .54), (2.60, 1.54, .058), paint)
    box("Bus shelter bottom rail", (x, .67, z - .51), (2.61, .078, .085), rust)
    for dx in (-.80, .80):
        box("Bench bracket", (x + dx, .49, z - .11), (.11, .48, .37), iron)
    for i in range(4):
        box("Varnished bus bench slat", (x, .75, z - .25 + i * .115), (2.3, .045, .104), wood, .01)
    box("Bus timetable mount", (x - .88, 1.63, z - .494), (.48, .59, .11), iron)
    box("Printed bus timetable", (x - .88, 1.63, z - .431), (.414, .52, .012), paper, .001)


def hatchback(x, z):
    # Sections follow the bonnet, scuttle, hatch and bumper rather than stacking cubes.
    stations = [(-1.87, .54, .71), (-1.71, .73, .82), (-.89, .79, .91),
                (.58, .79, .94), (1.48, .74, .91), (1.78, .67, .77)]
    points = []
    for along, half, top in stations:
        points.extend([(x + along, y, z + side) for y, side in [
            (.35, .9 * half), (.48, half), (top - .085, half), (top, .91 * half),
            (top, -.91 * half), (top - .085, -half), (.48, -half), (.35, -.9 * half)]])
    faces = [tuple(reversed(range(8))), tuple(range(len(points) - 8, len(points)))]
    for i in range(len(stations) - 1):
        faces.extend((i * 8 + n, i * 8 + (n + 1) % 8, (i + 1) * 8 + (n + 1) % 8, (i + 1) * 8 + n)
                     for n in range(8))
    shell = polygon_mesh("Hatchback pressed steel body", points, faces, car_paint)
    # The shell winding is recalc'd after constructing the strips.
    modifier = shell.modifiers.new("Rounded panel edges", "BEVEL")
    modifier.width = .031
    modifier.segments = 1
    roof = [(x + a, y, z + side) for a, y, side in [
        (-.33, 1.49, .57), (.87, 1.48, .56), (.99, 1.46, -.56), (-.33, 1.49, -.57),
        (-.44, 1.44, .60), (.99, 1.42, .59), (1.09, 1.43, -.59), (-.44, 1.44, -.60)]]
    polygon_mesh("Hatchback stamped roof", roof, [(3, 2, 1, 0), (7, 4, 5, 6),
                 (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], car_paint)
    for side in (-1, 1):
        for along in (-1.10, 1.08):
            wheel = z + side * .726
            pipe("Hatchback tyre", (x + along, .31, wheel - .105),
                 (x + along, .31, wheel + .105), .31, rubber, 20)
            pipe("Hatchback hubcap", (x + along, .31, wheel + side * .10),
                 (x + along, .31, wheel + side * .126), .175, cream, 16)
        for a, b in [(1, .95), (-1, -.31)]:
            box("Hatchback door pull", (x + b, .84, z + side * .785), (.10, .037, .029), iron, .005)
        for a, ay, az, b, by, bz in [(-.98, .88, .64, -.41, 1.44, .59),
                (.43, .92, .67, .37, 1.46, .585), (1.48, .91, .64, 1.02, 1.44, .585)]:
            pipe("Hatchback window pillar", (x + a, ay, z + side * az), (x + b, by, z + side * bz),
                 .026, car_paint)
        polygon_mesh("Hatchback side glazing",
                     [(x - .94, .91, z + side * .64), (x + 1.44, .92, z + side * .64),
                      (x + .99, 1.43, z + side * .58), (x - .41, 1.44, z + side * .59)],
                     [(0, 1, 2, 3)] if side == 1 else [(3, 2, 1, 0)], glass)
        box("Hatchback old headlamp", (x - 1.858, .691, z + side * .445), (.048, .162, .271), head, .021)
        box("Hatchback tail lens", (x + 1.767, .68, z + side * .515), (.062, .126, .21), tail, .014)
    for along in (-1.86, 1.79):
        box("Hatchback rubber bumper", (x + along, .465, z), (.174, .146, 1.48), rubber, .035)
    polygon_mesh("Hatchback windshield",
                 [(x - .97, .93, z + .648), (x - .97, .93, z - .648),
                  (x - .41, 1.44, z - .59), (x - .41, 1.44, z + .59)], [(3, 2, 1, 0)], glass)
    polygon_mesh("Hatchback rear window",
                 [(x + 1.48, .91, z - .648), (x + 1.48, .91, z + .648),
                  (x + 1.0, 1.44, z + .59), (x + 1.0, 1.44, z - .59)], [(3, 2, 1, 0)], glass)


kiosk(-48.0, 39.73)
bus_stop(-23.0, 28.11)  # moved off the 2_Story front door
hatchback(-36.65, 36.46)
for x, y, z, front in [(-51.23, 2.72, 40.99, -1), (-45.26, 5.41, 40.99, -1),
                        (-36.65, 2.73, 40.99, -1), (-46.03, 3.15, 26.38, 1),
                        (-39.31, 6.28, 26.38, 1), (-32.29, 3.08, 26.05, 1)]:
    condenser(x, y, z, front)
for x, height, z, front in [(-51.94, 8.7, 40.99, -1), (-35.24, 8.64, 40.99, -1),
                            (-50.93, 13.75, 26.39, 1), (-27.55, 5.68, 26.10, 1)]:
    downpipe(x, height, z, front)
balcony(-39.67, 3.05, 40.97, 2.95, -1)
balcony(-43.44, 6.04, 40.97, 2.68, -1)
balcony(-48.0, 6.06, 26.40, 2.46, 1)
cable("Laundry line", (-41.04, 4.42, 40.19), (-38.29, 4.42, 40.12), .08, .012)
for x, y, z, width, length, mat in [
    (-40.60, 4.38, 40.18, .52, .72, sheet), (-39.83, 4.34, 40.16, .80, .58, sheet_blue),
    (-38.95, 4.36, 40.14, .68, .81, sheet_red),
]:
    laundry(x, y, z, width, length, mat)
for dx in (-.51, .51):
    box("Backlit window frame", (-39.64 + dx, 4.50, 40.87), (.064, 1.22, .08), cream)
for y in (3.90, 5.10):
    box("Backlit window lintel and sill", (-39.64, y, 40.87), (1.09, .069, .15), stone)
box("Curtain wall backing", (-39.64, 4.49, 40.964), (1.066, 1.20, .025), glass)
laundry(-39.66, 5.08, 40.897, 1.02, 1.15, curtain)

for x, y, z, front in [(-42.25, 5.79, 40.91, -1), (-43.00, 6.05, 26.38, 1)]:
    box("Utility junction plate", (x, y, z + front * .09), (.32, .25, .19), iron, .021)
cable("Cross-street electrical service", (-42.25, 5.78, 40.77), (-43.0, 6.06, 26.52), .65, .024)
cable("Cross-street telephone line", (-42.32, 5.64, 40.77), (-43.12, 5.94, 26.52), .83, .011)
cable("Surface cable along the brickwork", (-51.7, 5.65, 40.83), (-42.25, 5.80, 40.75), .16)
cable("Surface cable toward restaurant", (-42.25, 5.80, 40.76), (-35.57, 5.63, 40.82), .11)
for x in (-46.3, -38.2):
    pipe("Roof antenna mast", (x, 8.93, 41.75), (x, 10.11, 41.75), .031, iron)
    pipe("Antenna crossbar", (x - .49, 9.94, 41.75), (x + .49, 9.94, 41.75), .016, cream)
    for i in range(5):
        dx = (i - 2) * .19
        pipe("TV antenna element", (x + dx, 9.94, 41.48), (x + dx, 9.94, 42.01), .012, cream)

for x, z in [(-46.9, 37.77), (-32.8, 30.26), (-24.5, 37.65)]:
    box("Gutter drain frame", (x, .069, z), (.47, .04, .34), stone)
    for i in range(7):
        box("Gutter drain grate", (x + .057 * (i - 3), .094, z), (.022, .018, .25), iron, .003)

for i in range(32):
    x = random.uniform(-55.0, -23.5)
    z = random.choice([random.uniform(37.60, 38.05), random.uniform(29.95, 30.35)])
    width = random.uniform(.044, .16)
    scrap = box("Gutter paper", (x, .058 + i % 5 * .002, z),
                (width, random.uniform(.003, .014), width * random.uniform(.5, 1.8)),
                random.choice([sheet, sheet_blue, paper, wood]), .001)
    scrap.rotation_euler.z = random.uniform(-pi, pi)

# Recalculate normals consistently and keep the separate objects in the Blender source.
bpy.ops.object.select_all(action="DESELECT")
for obj in list(bpy.context.scene.objects):
    if obj.type == "MESH":
        obj.select_set(True)
bpy.context.view_layer.objects.active = next(obj for obj in bpy.context.selected_objects)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.normals_make_consistent(inside=False)
bpy.ops.object.mode_set(mode="OBJECT")
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / "residential_street_dressing.blend"))

# Join the exported copy by material so screws, slats, and cable clips share draw calls.
groups = defaultdict(list)
for obj in list(bpy.context.scene.objects):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")
    groups[bpy.context.object.data.materials[0]].append(bpy.context.object)
for mat, objects in groups.items():
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    bpy.context.object.name = mat.name
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
bpy.ops.export_scene.gltf(filepath=str(ROOT.parent / "residential_street_dressing.glb"),
                          export_format="GLB", export_apply=True, export_cameras=False, export_lights=False)
