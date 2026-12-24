"""Load the CC0 realistic female base body and produce low (game) and high (bake) meshes."""
import os

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
BUNDLE = os.path.join(HERE, "ThirdParty", "human_base_meshes_bundle.blend")
BODY = "GEO-body_female_realistic"


def fresh_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system = "METRIC"
    w = bpy.data.worlds.new("World")
    sc.world = w
    return sc


def append_objects(names):
    with bpy.data.libraries.load(BUNDLE, link=False) as (src, dst):
        dst.objects = [n for n in src.objects if n in names]
    objs = []
    for o in dst.objects:
        if o is None:
            continue
        bpy.context.scene.collection.objects.link(o)
        objs.append(o)
    return objs


def body_at_level(level, name):
    """Return a new object with the base body's multires applied at `level` (0..3), centred at x=0."""
    src = append_objects([BODY])[0]
    src.parent = None
    src.location = (0, 0, 0)
    mr = [m for m in src.modifiers if m.type == "MULTIRES"][0]
    mr.levels = level
    mr.sculpt_levels = level
    mr.render_levels = level
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(src.evaluated_get(dg))
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    bpy.data.objects.remove(src)
    for p in me.polygons:
        p.use_smooth = True
    return obj


# UDIM tiles of the base body (u + 10*v): 0/20 head halves, 1/21 mouth interior, 2/22 hands,
# 3/23 arms, 4/24 feet, 5,6/25,26 thighs, 7,8/27,28 shins, 10,11,12/30,31,32 torso.
HEAD_ATLAS = {0: (0.0, 0.5, 0.5), 20: (0.5, 0.5, 0.5), 2: (0.0, 0.0, 0.5), 22: (0.5, 0.0, 0.5)}
MOUTH_ATLAS = {1: (0.0, 0.0, 0.5), 21: (0.5, 0.0, 0.5)}
BODY_TILES = [3, 4, 5, 6, 7, 8, 10, 11, 12, 23, 24, 25, 26, 27, 28, 30, 31, 32]
BODY_ATLAS = {t: ((i % 5) * 0.2, (i // 5) * 0.2, 0.2) for i, t in enumerate(BODY_TILES)}


def repack_udims(obj):
    """Pack the UDIM layout into three 0-1 atlases and set material indices:
    0 = head + hands skin, 1 = body skin, 2 = mouth interior."""
    me = obj.data
    n = len(me.loops)
    uv = np.empty(n * 2)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    tile = (np.floor(uv[:, 0] + 1e-6) + 10 * np.floor(uv[:, 1] + 1e-6)).astype(int)
    local = uv - np.floor(uv + 1e-6)
    out = uv.copy()
    mat_of_tile = {}
    for t, (ou, ov, s) in HEAD_ATLAS.items():
        mat_of_tile[t] = (0, ou, ov, s)
    for t, (ou, ov, s) in BODY_ATLAS.items():
        mat_of_tile[t] = (1, ou, ov, s)
    for t, (ou, ov, s) in MOUTH_ATLAS.items():
        mat_of_tile[t] = (2, ou, ov, s)
    for t in np.unique(tile):
        m = tile == t
        mi, ou, ov, s = mat_of_tile.get(int(t), (1, 0.8, 0.8, 0.2))
        # fit the used part of the tile into the atlas cell (keeps aspect) for more texel density
        lo = local[m].min(0)
        span = max((local[m].max(0) - lo).max(), 1e-6)
        out[m] = (local[m] - lo) / span * (s * 0.985) + np.array([ou, ov]) + s * 0.0075
    me.uv_layers.active.data.foreach_set("uv", out.ravel())
    loop_start = np.empty(len(me.polygons), np.int32)
    me.polygons.foreach_get("loop_start", loop_start)
    mats = np.array([mat_of_tile.get(int(t), (1,))[0] for t in tile[loop_start]], dtype=np.int32)
    for p, mi in zip(me.polygons, mats):
        p.material_index = int(mi)
    me.update()


def get_co(obj):
    co = np.empty(len(obj.data.vertices) * 3)
    obj.data.vertices.foreach_get("co", co)
    return co.reshape(-1, 3)


def set_co(obj, co):
    obj.data.vertices.foreach_set("co", co.ravel())
    obj.data.update()
