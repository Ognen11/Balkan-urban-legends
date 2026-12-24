"""Put the Bloodstained reference plates into the open Blender scene as image
empties, lined up with the same plate framing that view.py / projlib.py use.

Made for the MCP for Blender workflow: Claude (or you) runs this inside the live
Blender GUI, then works in front/side ortho views with the photo behind the
model, and checks progress with the MCP "look" tool. Safe to run again: it
rebuilds the "MCP_RefPlates" collection and touches nothing else.

Run from Blender's Text Editor, or ask Claude:
  "run Models/SerbianDancingLady/BlenderSource/RefMatch/scripts/mcp_ref_setup.py
   in my Blender 3D scene"
"""
import bpy, math, os

REF = r"C:\Users\ognje\Documents\balkan-urban-legends\Models\SerbianDancingLady\BlenderSource\ModelingReferences\Bloodstained"

# Plate framing (metres per plate pixel, world point at plate centre); same numbers as the RefMatch view jsons.
HEAD = dict(spx=0.000277, cx=-0.0014, cz=1.5631)
BODY = dict(spx=0.001408, cx=0.0, cz=0.873)

# name, file, framing, yaw (0 = seen from -Y / front, 90 = seen from +X / left profile)
PLATES = [
    ("Ref_Head_Front",   "01_DancingLady_Head_Front.png",          HEAD, 0),
    ("Ref_Head_Profile", "02_DancingLady_Head_Left_Profile.png",   HEAD, 90),
    ("Ref_Body_Front",   "03_DancingLady_Body_Front.png",          BODY, 0),
    ("Ref_Body_Profile", "04_DancingLady_Body_Left_Profile.png",   BODY, 90),
]
# The profile photos are not drawn on the same axis as the front photos. head_fit.py lines the head
# profile up on the nose-to-chin landmarks with a 93 px depth offset (scale 1); rows also differ a
# little, so treat the profile plates as a close guide, not pixel-exact.
PROFILE_SHIFT_PX = {"Ref_Head_Profile": 93, "Ref_Body_Profile": 0}
BEHIND = 1.0      # metres behind the model, so the plate never hides the mesh
OPACITY = 0.5


def setup(opacity=OPACITY, show_head=True, show_body=True):
    coll = bpy.data.collections.get("MCP_RefPlates")
    if coll:
        for o in list(coll.objects):
            bpy.data.objects.remove(o, do_unlink=True)
    else:
        coll = bpy.data.collections.new("MCP_RefPlates")
        bpy.context.scene.collection.children.link(coll)

    made = []
    for name, fn, fr, yaw in PLATES:
        path = os.path.join(REF, fn)
        img = bpy.data.images.load(path, check_existing=True)
        w, h = img.size
        a = math.radians(yaw)
        o = bpy.data.objects.new(name, None)
        o.empty_display_type = 'IMAGE'
        o.data = img
        o.empty_display_size = max(w, h) * fr["spx"]
        o.empty_image_offset = (-0.5, -0.5)
        o.use_empty_image_alpha = True
        o.color[3] = opacity
        o.empty_image_side = 'FRONT'
        o.show_empty_image_only_axis_aligned = True   # only in straight front/side views
        o.hide_select = True
        # plate centre sits on the camera axis through (cx, 0, cz), pushed BEHIND the model
        if yaw == 0:
            o.location = (fr["cx"], BEHIND, fr["cz"])
        else:
            o.location = (-BEHIND, fr["cx"] + PROFILE_SHIFT_PX.get(name, 0) * fr["spx"], fr["cz"])
        o.rotation_euler = (math.radians(90), 0.0, a)
        coll.objects.link(o)
        is_head = "Head" in name
        o.hide_viewport = not (show_head if is_head else show_body)
        made.append(name)
    return made


def rest_pose(on=True):
    """Show DancingLadyRig in rest pose (what view.py renders against the plates). Reversible: rest_pose(False)."""
    rig = bpy.data.objects.get("DancingLadyRig")
    if rig:
        rig.data.pose_position = 'REST' if on else 'POSE'
    return bool(rig)


def compare_view(which="Head", axis="FRONT", xray=0.5):
    """Point the first 3D view straight down a plate axis, X-ray on, armature hidden."""
    for o in bpy.data.collections["MCP_RefPlates"].objects:
        o.hide_viewport = which not in o.name
    for o in bpy.data.objects:
        if o.type == 'ARMATURE':
            o.hide_viewport = True
    fr = HEAD if which == "Head" else BODY
    for w in bpy.context.window_manager.windows:
        for a in w.screen.areas:
            if a.type != 'VIEW_3D':
                continue
            reg = [r for r in a.regions if r.type == 'WINDOW'][0]
            with bpy.context.temp_override(window=w, area=a, region=reg):
                bpy.ops.view3d.view_axis(type=axis)
            sp = a.spaces[0]
            r3 = sp.region_3d
            r3.view_perspective = 'ORTHO'
            r3.view_location = (fr["cx"], 0.0, fr["cz"]) if axis == "FRONT" else (0.0, fr["cx"], fr["cz"])
            r3.view_distance = 1254 * fr["spx"] * 1.1
            sp.overlay.show_overlays = True
            sp.overlay.show_extras = True
            sp.show_object_viewport_empty = True
            sp.shading.show_xray = True
            sp.shading.xray_alpha = xray
            return True
    return False


result = {"plates": setup()}
print("mcp_ref_setup:", result)
