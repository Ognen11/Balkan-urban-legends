"""Rebuild Baba Roga from the CC0 realistic base body.

Run headless:
  blender -b --factory-startup --python build_baba_roga.py -- <stage> [--fast]
Stages: body (mesh, bakes, eyes, teeth, claws), dress (hair + garments), all.
Outputs go to ../../BabaRoga/BlenderSource/Remake/ (blend + textures).
"""
import math
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402

import base_body as B  # noqa: E402
import body_warp as W  # noqa: E402
import legend_lib as L  # noqa: E402
import parts as P  # noqa: E402
import skin as S  # noqa: E402
import wrinkles as WR  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["all"]
STAGE = ARGS[0]
FAST = "--fast" in ARGS
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "BabaRoga", "BlenderSource", "Remake"))
TEX = os.path.join(OUT, "textures")
os.makedirs(TEX, exist_ok=True)
SIZE = 2048 if FAST else 4096

WARPS = [
    (W.crone_face, {}),
    (W.body_age, {"gaunt": 0.7}),
    (W.dowager_hump, {}),
    (W.limb_thin, {"factor_arm": 0.82, "factor_leg": 0.84}),
    (W.elongate_hands, {"length": 1.28, "thin": 0.86}),
]


def warp(points):
    return W.apply(np.atleast_2d(np.asarray(points, float)), WARPS)


def log(*a):
    print("[baba]", time.strftime("%H:%M:%S"), *a, flush=True)


def stage_body():
    B.fresh_scene()
    low = B.body_at_level(1, "WeatheredSkin_Body")
    high = B.body_at_level(3, "_BakeHigh")
    base_low = B.get_co(low)
    base_high = B.get_co(high)
    B.set_co(low, warp(base_low))
    co_h = warp(base_high)
    B.set_co(high, co_h)
    nrm = np.empty(len(co_h) * 3)
    high.data.vertices.foreach_get("normal", nrm)
    h = WR.crone(base_high, age=1.35, rough=1.0)
    B.set_co(high, co_h + nrm.reshape(-1, 3) * h[:, None])
    log("meshes", len(base_low), len(base_high))

    # --- skin textures -----------------------------------------------------
    def cavity(pos, col, rough):
        # darken every wrinkle groove (grime settles in the creases) and lift the ridges slightly
        hh = WR.crone(pos, age=1.35, rough=1.0)
        groove = np.clip(-hh / 0.0018, 0, 1)
        ridge = np.clip(hh / 0.0012, 0, 1)
        col = col * (1 - 0.55 * groove[:, None]) + np.array([0.07, 0.05, 0.035]) * 0.55 * groove[:, None]
        col = col * (1 + 0.12 * ridge[:, None])
        return col, rough + 0.1 * groove

    S.texture_body(low, high, base_low, TEX, "baba", S.crone_albedo, SIZE,
                   ("WeatheredSkin", "WeatheredSkin_Body", "Mouth Interior"), sss=0.12,
                   ao_samples=16 if FAST else 48, log=log, extra=cavity, mouth_color=(0.06, 0.015, 0.015))
    bpy.data.objects.remove(high)

    # --- eyes ----------------------------------------------------------------
    eye_tex = P.iris_texture(os.path.join(TEX, "baba_eye.png"), iris_col=(0.30, 0.27, 0.20), clouded=0.6,
                             bloodshot=0.9, sclera_col=(0.46, 0.40, 0.29), pupil=0.25)
    eye_mat = L.principled("CloudedEye", base_tex=eye_tex, roughness=0.04, coat=1.0, specular=0.8, sss=0.05)
    centers = warp([W.EYE_L, W.EYE_R])
    fwd = Vector((0, -1, 0.05))
    P.make_eye("Eye_L", Vector(centers[0]) + Vector((0, 0.0015, 0)), 0.0118, fwd + Vector((0.08, 0, 0)), eye_tex, "CloudedEye")
    P.make_eye("Eye_R", Vector(centers[1]) + Vector((0, 0.0015, 0)), 0.0118, fwd + Vector((-0.08, 0, 0)), eye_tex, "CloudedEye")

    # --- rotten teeth ------------------------------------------------------
    L.principled("StainedIvory", (0.42, 0.32, 0.17), 0.5, coat=0.3)
    teeth = P.make_teeth("StainedIvory_Teeth", front_y=-0.1438, occlusal_z=1.4700, width=0.054, keep=0.62,
                         rot_amount=1.0, gum_mat="Gums", gum_color=(0.16, 0.05, 0.05))
    tc = B.get_co(teeth)
    B.set_co(teeth, warp(tc))

    # --- claws -------------------------------------------------------------
    co = B.get_co(low)
    tips = []
    for sign in (1, -1):
        flip = np.array([sign, 1, 1])
        wrist, elbow = warp([W.WRIST_L * flip, W.ELBOW_L * flip])
        tips += P.fingertips(co, wrist, elbow, (co[:, 0] * sign) > 0.25)
    claws = P.make_claws("Claws", tips, length=0.028, width=0.010, curl=0.9, mat_name="ClawKeratin")
    log("claws", len(tips))

    # --- blackthorn walking staff, gripped in the right hand -------------------
    bark = P.bark_textures(TEX, "baba_staff_bark", 1024, seed=9)
    staff = P.make_staff("Blackthorn_Staff", length=1.55)
    L.assign(staff, L.principled("Blackthorn", base_tex=bark[0], normal_tex=bark[1], rough_tex=bark[2]))
    wrist, elbow = warp([W.mirror(W.WRIST_L), W.mirror(W.ELBOW_L)])
    d = (wrist - elbow) / np.linalg.norm(wrist - elbow)
    palm = Vector(wrist + d * 0.05)
    staff.location = palm - Vector((0, 0, 1.55 * 0.6))
    log("staff")

    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "BabaRoga_Remake_body.blend"))
    log("saved body stage")


def scalp_roots(body, base_co, count, select_fn, seed=1):
    """Random root points on the body surface (warped) where select_fn(base_co) is True."""
    rng = np.random.default_rng(seed)
    co = B.get_co(body)
    nrm = np.empty(len(co) * 3)
    body.data.vertices.foreach_get("normal", nrm)
    nrm = nrm.reshape(-1, 3)
    idx = np.nonzero(select_fn(base_co))[0]
    pick = rng.choice(idx, count, replace=len(idx) < count)
    jitter = rng.normal(0, 0.002, (count, 3))
    return [Vector(co[i] + j) for i, j in zip(pick, jitter)], [Vector(nrm[i]) for i in pick], base_co[pick]


def stage_dress():
    bpy.ops.wm.open_mainfile(filepath=os.path.join(OUT, "BabaRoga_Remake_body.blend"))
    body = bpy.data.objects["WeatheredSkin_Body"]
    # base (unwarped) positions of the same vertices for anatomical masks
    tmp = B.body_at_level(1, "_base")
    base = B.get_co(tmp)
    bpy.data.objects.remove(tmp)
    bpy.context.view_layer.update()
    collider = L.bvh_from_objects([body])

    # --- hair ----------------------------------------------------------------
    atlas = L.make_hair_atlas(os.path.join(TEX, "baba_hair_atlas.png"), columns=8, width=1024, height=2048,
                              strands_per_clump=55, frizz=0.9, tip_thin=0.75, seed=21)
    under_atlas = L.make_hair_atlas(os.path.join(TEX, "baba_hair_under_atlas.png"), columns=8, width=1024,
                                    height=2048, strands_per_clump=110, frizz=0.7, tip_thin=0.5, seed=22)

    def scalp(c):
        x, y, z = c[:, 0], c[:, 1], c[:, 2]
        hairline = (z > 1.588 + 0.02 * (np.abs(x) / 0.07) ** 2) | ((y > -0.055) & (z > 1.47))
        ears = (np.abs(x) > 0.066) & (z < 1.56) & (y < 0.0)
        return hairline & ~ears & (z > 1.44)
    head_c = Vector(warp([[0, -0.03, 1.53]])[0])

    def hair_len(p):
        back = max(0.0, min(1.0, (p.y - head_c.y + 0.03) / 0.08))
        return 0.42 + 0.30 * back + np.random.uniform(-0.08, 0.12)

    def part_bias(p):
        # middle parting: hair on the front half of the head is swept to the sides and back,
        # leaving the face framed by lank strands instead of hidden behind a curtain
        front = max(0.0, min(1.0, (head_c.y - p.y) / 0.07))
        side = 1.0 if p.x >= head_c.x else -1.0
        return Vector((side * (0.5 + 0.3 * front), 0.30 + 0.5 * front, 0.0)) * (0.20 + 0.40 * front)

    for name, mat_name, atlas_path, count, width, jit, stiff, color, seed in (
            ("HairUnderlayer", "HairUnderlayer", under_atlas, 260 if FAST else 420, (0.018, 0.022), 0.10, 0.55,
             (0.20, 0.19, 0.17), 31),
            ("AshHair", "AshHair", atlas, 520 if FAST else 950, (0.011, 0.012), 0.35, 0.60, (0.40, 0.38, 0.34), 32)):
        roots, nrms, _ = scalp_roots(body, base, count, scalp, seed)
        roots = [r + n * (0.0015 if name == "AshHair" else 0.0006) for r, n in zip(roots, nrms)]
        guides = L.grow_guides(roots, nrms, hair_len, Vector((0, 0.15, -1.0)), segments=18, stiffness=stiff,
                               seed=seed, collider=collider, collide_margin=0.010 if name == "AshHair" else 0.006,
                               jitter=jit, bias_fn=part_bias)
        # drop strays that were flung away by the collision push-out
        guides = [g for g in guides if max(math.hypot(p.x - head_c.x, p.y - head_c.y) for p in g) < 0.26]
        obj = L.build_hair_cards(name, guides, width, scalp_center=head_c, seed=seed, twist=0.5)
        log(name, "cards pushed out of the body:", P.push_hair_outside(obj, collider, 0.005))
        L.assign(obj, L.hair_material(mat_name, atlas_path, color, color, roughness=0.6))
    log("hair done")

    # --- fabric ----------------------------------------------------------------
    lin = P.fabric_textures(TEX, "baba_linen", "linen", 1024, seed=3, base=(0.42, 0.38, 0.30), dirt=0.9)
    wool = P.fabric_textures(TEX, "baba_wool", "wool", 1024, seed=4, base=(0.17, 0.14, 0.11), dirt=0.6)
    linen_mat = L.principled("DriedLinen", base_tex=lin[0], normal_tex=lin[1], rough_tex=lin[2], sss=0.05)
    wool_mat = L.principled("PeatWool", base_tex=wool[0], normal_tex=wool[1], rough_tex=wool[2], sss=0.05)

    # bodice with long sleeves down to the wrist
    def bodice(c):
        z = c[:, 2]
        _, _, t_l = W.polyline_closest(c, [W.SHOULDER_L, W.ELBOW_L, W.WRIST_L, W.FINGERTIP_L])
        _, _, t_r = W.polyline_closest(c, [W.mirror(W.SHOULDER_L), W.mirror(W.ELBOW_L), W.mirror(W.WRIST_L),
                                           W.mirror(W.FINGERTIP_L)])
        arm = W.arm_weight(c) > 0.3
        t = np.where(c[:, 0] > 0, t_l, t_r)
        sleeve = arm & (t < 0.80)
        torso = (~arm) & (z > 0.86) & (z < 1.395)
        return sleeve | torso
    shell = P.shell_from_body("DriedLinen_Bodice", body, lambda c: bodice(base), offset=0.016, uv_scale=8)
    # relax the shell so it reads as cloth over the body (volume preserving), then add soft folds
    sm = shell.modifiers.new("Smooth", "LAPLACIANSMOOTH")
    sm.lambda_factor = 0.8
    sm.iterations = 4
    sm.use_volume_preserve = True
    P.apply_modifiers(shell)
    co = B.get_co(shell)
    from wrinkles import Noise3
    folds = Noise3(5, 22.0)(co) * 0.006 + Noise3(6, 70.0)(co) * 0.002
    nrm = np.empty(len(co) * 3)
    shell.data.vertices.foreach_get("normal", nrm)
    B.set_co(shell, co + nrm.reshape(-1, 3) * (np.abs(folds)[:, None] + 0.002))
    P.solidify(shell, 0.003)
    P.apply_modifiers(shell)
    L.assign(shell, linen_mat)

    # skirt: cloth-simulated tube from the waist to the floor
    bco = B.get_co(body)
    def body_radii(z):
        m = (np.abs(bco[:, 2] - z) < 0.02) & (W.arm_weight(base) < 0.05) & (np.abs(base[:, 0]) < 0.30)
        if m.sum() < 10:
            return 0.0, 0.0, 0.02
        p = bco[m]
        cy = (p[:, 1].max() + p[:, 1].min()) / 2
        return np.abs(p[:, 0]).max(), max(p[:, 1].max() - cy, cy - p[:, 1].min()), cy
    # envelope: the skirt is never narrower than any part of the body above it (belly, behind)
    zs = np.linspace(1.1, 0.0, 56)
    env = []
    rx = ry = 0.0
    for zz in zs:
        bx, by, _ = body_radii(zz)
        rx, ry = max(rx, bx), max(ry, by)
        env.append((rx, ry))

    def radii(z):
        i = int(np.clip(np.searchsorted(-zs, -z), 0, len(zs) - 1))
        flare = (1.0 - z) * 0.08
        return env[i][0] + 0.03 + flare, env[i][1] + 0.035 + flare

    def center(z):
        return 0.0, body_radii(min(max(z, 0.9), 1.05))[2]
    skirt = P.skirt_tube("DriedLinen_Skirt", 1.04, 0.02, radii, center, rings=40 if FAST else 56,
                         segs=72 if FAST else 96, uv_scale=8)
    # gathered waist: pleat the tube so the simulation settles into vertical folds
    sco = B.get_co(skirt)
    ang = np.arctan2(sco[:, 0], -(sco[:, 1] - 0.02))
    depth = 0.018 * (0.4 + 0.6 * np.clip((1.0 - sco[:, 2]) / 0.9, 0, 1))
    radial = np.stack([np.sin(ang), -np.cos(ang), np.zeros_like(ang)], 1)
    pleat = np.sin(ang * 14 + np.sin(ang * 3) * 1.5) * depth + np.sin(ang * 5 + 1.0) * depth * 0.6
    B.set_co(skirt, sco + radial * pleat[:, None])
    torso = P.torso_collider(body, base)
    P.simulate_cloth(skirt, [torso], frames=40 if FAST else 70, mass=0.3, stiffness=6)
    bpy.data.objects.remove(torso)
    P.tatter_hem(skirt, 0.035, amount=0.14, seed=12, holes=0.0)
    P.solidify(skirt, 0.003)
    P.apply_modifiers(skirt)
    L.assign(skirt, linen_mat)
    # knotted sash hides the bodice/skirt seam
    sash = P.skirt_tube("PeatWool_Sash", 1.085, 0.985, lambda z: tuple(r + 0.012 for r in radii(z)), center,
                        rings=6, segs=72, uv_scale=4)
    sco = B.get_co(sash)
    ang = np.arctan2(sco[:, 0], -(sco[:, 1] - 0.02))
    sco[:, 2] += np.sin(ang * 3) * 0.008
    B.set_co(sash, sco)
    P.solidify(sash, 0.006)
    P.apply_modifiers(sash)
    L.assign(sash, wool_mat)
    log("dress done")

    # shawl: annulus dropped over the shoulders
    import bmesh
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    neck = Vector(warp([[0, 0.0, 1.40]])[0])
    rings, segs = 14, 64
    grid = []
    for i in range(rings + 1):
        r = 0.11 + 0.50 * i / rings
        row = []
        for j in range(segs + 1):
            a = -math.pi * 0.86 + (math.tau * 0.86) * j / segs  # open slit at the front
            row.append(bm.verts.new((neck.x + math.sin(a) * r, neck.y + math.cos(a) * r * 0.9, neck.z + 0.06)))
        grid.append(row)
    for i in range(rings):
        for j in range(segs):
            f = bm.faces.new((grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]))
            for l, (u, v) in zip(f.loops, ((j, i), (j + 1, i), (j + 1, i + 1), (j, i + 1))):
                l[uv].uv = (u / segs * 6, v / rings * 3)
    shawl = P.mesh_obj("PeatWool_Shawl", bm)
    P.simulate_cloth(shawl, [body, shell], frames=40 if FAST else 60, pin_group=None, mass=0.4, stiffness=8)
    P.tatter_hem(shawl, -10, amount=0, holes=0.0, seed=5)
    P.solidify(shawl, 0.006)
    P.apply_modifiers(shawl)
    L.assign(shawl, wool_mat)
    log("shawl done")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "BabaRoga_Remake.blend"))


def stage_rig():
    import rig as R
    bpy.ops.wm.open_mainfile(filepath=os.path.join(OUT, "BabaRoga_Remake.blend"))
    for o in [o for o in bpy.data.objects if o.type in ("LIGHT", "CAMERA") or o.name == "Floor"]:
        bpy.data.objects.remove(o)
    body = bpy.data.objects["WeatheredSkin_Body"]
    tmp = B.body_at_level(1, "_base")
    base = B.get_co(tmp)
    bpy.data.objects.remove(tmp)
    arm = R.build(body, warp, "BabaRogaRig")
    extras = [(bpy.data.objects["Eye_L"], "rigid:Eye_L"), (bpy.data.objects["Eye_R"], "rigid:Eye_R"),
              (bpy.data.objects["StainedIvory_Teeth"], "teeth"), (bpy.data.objects["Claws"], "claws"),
              (bpy.data.objects["Blackthorn_Staff"], "rigid:Hand_R"),
              (bpy.data.objects["AshHair"], "head_hair"), (bpy.data.objects["HairUnderlayer"], "head_hair")]
    for n in ("DriedLinen_Bodice", "DriedLinen_Skirt", "PeatWool_Shawl", "PeatWool_Sash"):
        extras.append((bpy.data.objects[n], "cloth"))
    R.skin_character(arm, body, base, extras)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "BabaRoga_Remake.blend"))
    log("rigged and skinned")


def concept_pose(arm, mouth=4.0):
    import rig as R
    X = (1, 0, 0)
    for b in arm.pose.bones:
        b.rotation_mode = "QUATERNION"
    # Old crone stance: hips stay over the feet, the curve is in the upper back (dowager's hump),
    # neck juts forward, face lifted to look ahead, knees soft, claws hanging in front of the body.
    R.aim(arm, "Spine", (0, -0.35, 0.94))
    R.aim(arm, "Chest", (0, -0.90, 0.44))
    R.aim(arm, "Neck", (0, -0.97, 0.22))
    R.aim(arm, "Head", (0, 0.25, 0.97))
    R.pose_world(arm, "Jaw", X, mouth)
    for s, sx in (("L", 1), ("R", -1)):
        R.pose_world(arm, f"Clavicle_{s}", X, 6)
        R.aim(arm, f"UpperArm_{s}", (sx * 0.22, -0.30, -0.93))
        R.aim(arm, f"Forearm_{s}", (sx * 0.06, -0.80 if s == "R" else -0.55, -0.55 if s == "R" else -0.83))
        R.aim(arm, f"Hand_{s}", (sx * 0.02, -0.45, -0.89))
        for f in ("Index", "Middle", "Ring", "Little"):
            for i, a in ((1, 22), (2, 28), (3, 18)):
                d = R.bone_dir(arm, f"{f}{i}_{s}")
                axis = d.cross(Vector((0, 0, 1)))
                if axis.length < 1e-3:
                    axis = Vector((1, 0, 0))
                R.pose_world(arm, f"{f}{i}_{s}", axis.normalized(), a)
        R.aim(arm, f"Thigh_{s}", (sx * 0.04, -0.26, -0.97))
        R.aim(arm, f"Shin_{s}", (sx * 0.02, 0.20, -0.98))
        R.aim(arm, f"Foot_{s}", (sx * 0.08, -0.98, -0.18))


def concept_lighting(center, height):
    sc = bpy.context.scene
    world = sc.world or bpy.data.worlds.new("World")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.004, 0.005, 0.008, 1)
    try:
        sc.view_settings.view_transform = "AgX"
        sc.view_settings.look = "AgX - High Contrast"
    except Exception:
        pass

    def area(name, loc, energy, size, color):
        d = bpy.data.lights.new(name, "AREA")
        d.energy, d.size, d.color = energy, size, color
        o = bpy.data.objects.new(name, d)
        sc.collection.objects.link(o)
        o.location = loc
        o.rotation_euler = (Vector(center) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    # warm candle/hearth key from low front-left, cold moonlight rim from behind, faint fill
    area("Hearth", (center.x - 1.1, center.y - 1.3, center.z - 0.35), 240, 0.5, (1.0, 0.70, 0.45))
    area("Moon rim", (center.x + 1.2, center.y + 1.6, center.z + 1.2), 520, 0.6, (0.55, 0.68, 1.0))
    area("Fill", (center.x + 1.8, center.y - 1.5, center.z + 0.4), 25, 2.0, (0.6, 0.7, 0.9))
    import bmesh
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=20)
    me = bpy.data.meshes.new("Floor")
    bm.to_mesh(me)
    fo = bpy.data.objects.new("Floor", me)
    sc.collection.objects.link(fo)
    fo.data.materials.append(L.principled("Floor dirt", (0.03, 0.025, 0.02), 0.9))


def stage_concept():
    bpy.ops.wm.open_mainfile(filepath=os.path.join(OUT, "BabaRoga_Remake.blend"))
    arm = bpy.data.objects["BabaRogaRig"]
    concept_pose(arm)
    ground(arm, bpy.data.objects["WeatheredSkin_Body"])
    plant_staff(arm, bpy.data.objects["Blackthorn_Staff"])
    center = Vector((0, -0.1, 0.8))
    concept_lighting(center, 1.6)
    concept_shots(bpy.data.objects["WeatheredSkin_Body"], os.path.join(OUT, "concept", "baba_roga"), center)


def plant_staff(arm, staff):
    """Concept pose only: stand the staff on the floor so it passes through her right palm."""
    bpy.context.view_layer.update()
    pb = arm.pose.bones["Hand_R"]
    head = arm.matrix_world @ pb.head
    tail = arm.matrix_world @ pb.tail
    palm = head.lerp(tail, 0.45)
    for m in [m for m in staff.modifiers if m.type == "ARMATURE"]:
        staff.modifiers.remove(m)
    for g in list(staff.vertex_groups):
        staff.vertex_groups.remove(g)
    staff.parent = None
    foot = Vector((palm.x - 0.06, palm.y - 0.12, 0.0))
    up = (palm - foot).normalized()
    from mathutils import Matrix
    rot = Vector((0, 0, 1)).rotation_difference(up).to_matrix().to_4x4()
    staff.matrix_world = Matrix.Translation(foot) @ rot


def ground(arm, body):
    """Drop the posed character so the lowest point of the body touches the floor (bent knees lift the feet)."""
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    ev = body.evaluated_get(dg).data
    low = min((body.matrix_world @ v.co).z for v in ev.vertices)
    arm.location.z -= low
    bpy.context.view_layer.update()


def concept_shots(body, prefix, center, full_height=1.55, warp_fn=None):
    warp_fn = warp_fn or warp
    """Camera shots aimed with the posed face: uses the evaluated nose tip and eye positions."""
    dg = bpy.context.evaluated_depsgraph_get()
    rest = np.array([v.co[:] for v in body.data.vertices])
    mid = np.nonzero((np.abs(rest[:, 0]) < 0.004) & (rest[:, 2] > 1.40))[0]
    nose_i = mid[np.argmin(rest[mid, 1])]
    eyes_i = [int(np.argmin(np.linalg.norm(rest - np.array(warp_fn([W.EYE_L * np.array([s, 1, 1])])[0]), axis=1)))
              for s in (1, -1)]
    ev = body.evaluated_get(dg).data.vertices
    nose = body.matrix_world @ ev[nose_i].co
    eyes = [body.matrix_world @ ev[i].co for i in eyes_i]
    eye_mid = (eyes[0] + eyes[1]) / 2
    face_c = eye_mid.lerp(nose, 0.5) + Vector((0, 0, -0.015))
    fwd = (nose - (eye_mid + Vector((0, 0.06, 0)))).normalized()
    fwd = Vector((fwd.x, fwd.y, fwd.z * 0.6)).normalized()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 48 if FAST else 256
    sc.cycles.use_denoising = True
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "OPTIX"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
        sc.cycles.device = "GPU"
    except Exception:
        pass
    sc.render.resolution_x, sc.render.resolution_y = (720, 900) if FAST else (1440, 1800)
    cam_d = bpy.data.cameras.new("ConceptCam")
    cam = bpy.data.objects.new("ConceptCam", cam_d)
    sc.collection.objects.link(cam)
    sc.camera = cam
    from mathutils import Matrix

    def shoot(tag, target, direction, dist, lens):
        cam.location = target + direction * dist
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        cam_d.lens = lens
        sc.render.filepath = f"{prefix}_{tag}.png"
        bpy.ops.render.render(write_still=True)
    rot = lambda deg: Matrix.Rotation(math.radians(deg), 3, "Z")
    flat = Vector((fwd.x, fwd.y, 0)).normalized()
    shoot("1_full_front", center + Vector((0, 0, 0.05)), flat, full_height * 2.1, 50)
    shoot("2_full_three_quarter", center + Vector((0, 0, 0.05)), rot(35) @ flat, full_height * 2.1, 50)
    shoot("2b_full_side", center + Vector((0, 0, 0.05)), rot(80) @ flat, full_height * 2.1, 50)
    shoot("3_face_front", face_c, fwd, 0.62, 85)
    shoot("4_face_three_quarter", face_c, (rot(33) @ fwd + Vector((0, 0, -0.08))).normalized(), 0.62, 85)
    shoot("5_face_side", face_c, rot(85) @ fwd, 0.66, 85)
    shoot("6_face_low_angle", face_c, (rot(-20) @ fwd + Vector((0, 0, -0.45))).normalized(), 0.5, 50)


def preview(tag):
    sc = bpy.context.scene
    objs = [o for o in sc.objects if o.type == "MESH" and not o.name.startswith("_")]
    co = np.vstack([np.array([(o.matrix_world @ v.co)[:] for v in list(o.data.vertices)[::7]]) for o in objs])
    top = co[:, 2].max()
    head = Vector(warp([[0, -0.10, 1.52]])[0])
    L.studio(Vector((0, 0, top / 2)), top)
    L.render_views(os.path.join(OUT, "preview", tag), Vector((0, 0, top / 2)), top, head,
                   samples=48 if FAST else 128, res=(720, 900) if FAST else (1080, 1350), face_dist=0.62)


if __name__ == "__main__":
    if STAGE in ("body", "all"):
        stage_body()
        if STAGE == "body":
            preview("body")
    if STAGE in ("dress", "all"):
        stage_dress()
        if STAGE == "dress":
            preview("dressed")
    if STAGE in ("rig", "all"):
        stage_rig()
    if STAGE in ("concept", "rig", "all"):
        stage_concept()
    print("BUILD_DONE")
