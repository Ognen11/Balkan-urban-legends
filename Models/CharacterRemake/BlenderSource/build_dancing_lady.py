"""Rebuild the Serbian Dancing Lady from the CC0 realistic base body.

  blender -b --factory-startup --python build_dancing_lady.py -- <body|dress|rig|concept|all> [--fast]
Outputs: ../../SerbianDancingLady/BlenderSource/Remake/
"""
import math
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bmesh  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import base_body as B  # noqa: E402
import body_warp as W  # noqa: E402
import legend_lib as L  # noqa: E402
import parts as P  # noqa: E402
import skin as S  # noqa: E402
import wrinkles as WR  # noqa: E402
from wrinkles import Noise3  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["all"]
STAGE = ARGS[0]
FAST = "--fast" in ARGS
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "SerbianDancingLady", "BlenderSource", "Remake"))
TEX = os.path.join(OUT, "textures")
os.makedirs(TEX, exist_ok=True)
SIZE = 2048 if FAST else 4096

WARPS = [
    (W.ghost_face, {}),
    (W.body_age, {"gaunt": 0.45}),
    (W.limb_thin, {"factor_arm": 0.88, "factor_leg": 0.9, "keep_joints": 0.3}),
    (W.elongate_hands, {"length": 1.1, "thin": 0.92}),
]


def warp(points):
    return W.apply(np.atleast_2d(np.asarray(points, float)), WARPS)


def log(*a):
    print("[lady]", time.strftime("%H:%M:%S"), *a, flush=True)


def stage_body():
    B.fresh_scene()
    low = B.body_at_level(1, "PaleSkin_Body")
    high = B.body_at_level(3, "_BakeHigh")
    base_low = B.get_co(low)
    base_high = B.get_co(high)
    B.set_co(low, warp(base_low))
    co_h = warp(base_high)
    B.set_co(high, co_h)
    nrm = np.empty(len(co_h) * 3)
    high.data.vertices.foreach_get("normal", nrm)
    B.set_co(high, co_h + nrm.reshape(-1, 3) * WR.ghost(base_high)[:, None])

    def blood(pos, col, rough):
        b = S.blood_streaks(pos)
        # dried blood smeared over the collarbones and chest
        chest = W.falloff(pos, np.array([0.0, -0.10, 1.30]), 0.10, (1.4, 1, 0.8)) * \
            W.smoothstep(-0.2, 0.6, Noise3(41, 35.0)(pos) + 0.4 * Noise3(42, 120.0)(pos))
        b = np.maximum(b, chest * 0.75)
        wet = np.array([0.15, 0.010, 0.008])
        col = col * (1 - b[:, None] * 0.9) + wet * b[:, None] * 0.9
        return col, rough * (1 - 0.55 * b)

    S.texture_body(low, high, base_low, TEX, "lady", S.ghost_albedo, SIZE,
                   ("PaleSkin", "PaleSkin_Body", "Mouth Interior"), sss=0.15, ao_samples=16 if FAST else 48,
                   log=log, extra=blood)
    bpy.data.objects.remove(high)

    eye_tex = P.iris_texture(os.path.join(TEX, "lady_eye.png"), iris_col=(0.55, 0.57, 0.56), clouded=0.85,
                             bloodshot=1.0, sclera_col=(0.80, 0.74, 0.70), pupil=0.18, limbal=0.25)
    L.principled("WhiteEye", base_tex=eye_tex, roughness=0.03, coat=1.0, specular=0.8, sss=0.05)
    centers = warp([W.EYE_L, W.EYE_R])
    fwd = Vector((0, -1, 0.0))
    P.make_eye("Eye_L", Vector(centers[0]) + Vector((0, 0.001, 0)), 0.0118, fwd + Vector((0.06, 0, 0)), eye_tex, "WhiteEye")
    P.make_eye("Eye_R", Vector(centers[1]) + Vector((0, 0.001, 0)), 0.0118, fwd + Vector((-0.06, 0, 0)), eye_tex, "WhiteEye")
    L.principled("Teeth", (0.62, 0.58, 0.48), 0.35, coat=0.4)
    teeth = P.make_teeth("Teeth", front_y=-0.1452, occlusal_z=1.4675, width=0.054, keep=1.0, rot_amount=0.12,
                         tooth_mat="Teeth", gum_mat="Gums", gum_color=(0.22, 0.07, 0.08))
    B.set_co(teeth, warp(B.get_co(teeth)))
    # slate-grey nails
    co = B.get_co(low)
    tips = []
    for sign in (1, -1):
        flip = np.array([sign, 1, 1])
        wrist, elbow = warp([W.WRIST_L * flip, W.ELBOW_L * flip])
        tips += P.fingertips(co, wrist, elbow, (co[:, 0] * sign) > 0.25)
    P.make_claws("Nails", tips, length=0.012, width=0.011, curl=0.2, mat_name="SlateNails")
    bpy.data.materials["SlateNails"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.12, 0.12, 0.13, 1)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "SerbianDancingLady_Remake_body.blend"))
    log("saved body stage")


def stage_dress():
    bpy.ops.wm.open_mainfile(filepath=os.path.join(OUT, "SerbianDancingLady_Remake_body.blend"))
    body = bpy.data.objects["PaleSkin_Body"]
    tmp = B.body_at_level(1, "_base")
    base = B.get_co(tmp)
    bpy.data.objects.remove(tmp)
    bpy.context.view_layer.update()
    collider = L.bvh_from_objects([body])

    # --- long black hair, wet and straight, partly hanging over the face ------------
    atlas = L.make_hair_atlas(os.path.join(TEX, "lady_hair_atlas.png"), columns=8, width=1024, height=2048,
                              strands_per_clump=90, frizz=0.15, tip_thin=0.55, seed=41)
    head_c = Vector(warp([[0, -0.03, 1.53]])[0])

    def scalp(c):
        x, y, z = c[:, 0], c[:, 1], c[:, 2]
        hairline = (z > 1.580 + 0.02 * (np.abs(x) / 0.07) ** 2) | ((y > -0.05) & (z > 1.46))
        ears = (np.abs(x) > 0.066) & (z < 1.56) & (y < 0.0)
        return hairline & ~ears & (z > 1.44)

    rng = np.random.default_rng(3)

    def hair_len(p):
        front = max(0.0, min(1.0, (head_c.y - p.y) / 0.07))
        return 0.70 + 0.15 * rng.random() - 0.10 * front

    def bias(p):
        front = max(0.0, min(1.0, (head_c.y - p.y) / 0.07))
        side = 1.0 if p.x >= head_c.x else -1.0
        # most front hair parts to the sides; a few strands fall straight over the face
        curtain = 0.0
        return Vector((side * 0.55, 0.35, 0)) * (0.2 + 0.6 * front)

    for name, count, width, color, seed in (("HairUnderlayer", 320 if FAST else 520, (0.016, 0.020), (0.012, 0.011, 0.011), 51),
                                            ("BlackHair", 700 if FAST else 1300, (0.010, 0.010), (0.028, 0.026, 0.025), 52)):
        co = B.get_co(body)
        nv = np.empty(len(co) * 3)
        body.data.vertices.foreach_get("normal", nv)
        nv = nv.reshape(-1, 3)
        idx = np.nonzero(scalp(base))[0]
        pick = np.random.default_rng(seed).choice(idx, count)
        roots = [Vector(co[i]) + Vector(nv[i]) * 0.001 for i in pick]
        nrms = [Vector(nv[i]) for i in pick]
        guides = L.grow_guides(roots, nrms, hair_len, Vector((0, 0.05, -1.0)), segments=20, stiffness=0.5,
                               seed=seed, collider=collider, collide_margin=0.007, jitter=0.05, bias_fn=bias)
        guides = [g for g in guides if max(math.hypot(p.x - head_c.x, p.y - head_c.y) for p in g) < 0.24]
        obj = L.build_hair_cards(name, guides, width, scalp_center=head_c, seed=seed, twist=0.3)
        log(name, "cards pushed out of the body:", P.push_hair_outside(obj, collider, 0.005))
        L.assign(obj, L.hair_material(name, atlas, color, color, roughness=0.32))

    # wet curtain of hair hanging straight down over the face (the ghost's signature look):
    # roots along the front hairline, grown forward first so they clear the brow, then straight down,
    # kept 9 mm off the skin so the face never pokes through.
    co = B.get_co(body)
    nv = np.empty(len(co) * 3)
    body.data.vertices.foreach_get("normal", nv)
    nv = nv.reshape(-1, 3)
    bx, by, bz = base[:, 0], base[:, 1], base[:, 2]
    band = (np.abs(bx) < 0.052) & (by < -0.05) & (bz > 1.583 + 0.02 * (np.abs(bx) / 0.07) ** 2) & \
        (bz < 1.612 + 0.02 * (np.abs(bx) / 0.07) ** 2)
    # middle parting: nothing grows from the centre line, so the nose, lips and chin stay visible
    band &= np.abs(bx) > 0.010
    idx = np.nonzero(band)[0]
    crng = np.random.default_rng(61)
    pick = crng.choice(idx, 190 if FAST else 300)
    roots = [Vector(co[i]) + Vector(nv[i]) * 0.001 for i in pick]
    nrms = [Vector(nv[i]) for i in pick]
    # strands swing out from the part so the gap widens from ~2.5 cm at the brow to the full mouth width;
    # they still cross the outer half of each eye, which keeps her look hidden and mysterious
    guides = L.grow_guides(roots, nrms, lambda p: 0.48 + 0.14 * crng.random(), Vector((0, -0.08, -1.0)),
                           segments=22, stiffness=0.72, seed=61, collider=collider, collide_margin=0.009,
                           jitter=0.02, bias_fn=lambda p: Vector((0.30 if p.x > 0 else -0.30, -0.55, 0.15)))
    guides = [g for g in guides if max(math.hypot(p.x - head_c.x, p.y - head_c.y) for p in g) < 0.24]
    curtain = L.build_hair_cards("HairCurtain", guides, (0.012, 0.010), scalp_center=head_c, seed=61, twist=0.2)
    log("HairCurtain cards pushed out of the body:", P.push_hair_outside(curtain, collider, 0.008))
    L.assign(curtain, bpy.data.materials["BlackHair"])
    log("hair done")

    # --- robe: linen bodice, wide bell sleeves, long skirt, grey sash -------------
    lin = P.fabric_textures(TEX, "lady_linen", "linen", 1024, seed=7, base=(0.66, 0.62, 0.55), dirt=0.55)
    robe = L.principled("Dress and sash", base_tex=lin[0], normal_tex=lin[1], rough_tex=lin[2], sss=0.1)
    sash_tex = P.fabric_textures(TEX, "lady_sash", "linen", 1024, seed=8, base=(0.30, 0.30, 0.31), dirt=0.3)
    sash_mat = L.principled("Grey sash", base_tex=sash_tex[0], normal_tex=sash_tex[1], rough_tex=sash_tex[2])

    def bodice(c):
        z = c[:, 2]
        arm = W.arm_weight(c) > 0.3
        _, _, t_l = W.polyline_closest(c, [W.SHOULDER_L, W.ELBOW_L, W.WRIST_L, W.FINGERTIP_L])
        _, _, t_r = W.polyline_closest(c, [W.mirror(W.SHOULDER_L), W.mirror(W.ELBOW_L), W.mirror(W.WRIST_L),
                                           W.mirror(W.FINGERTIP_L)])
        t = np.where(c[:, 0] > 0, t_l, t_r)
        # V neckline
        neck = (z > 1.30 - np.clip(0.10 - np.abs(c[:, 0]), 0, None) * 1.2) & (c[:, 1] < -0.02) & (np.abs(c[:, 0]) < 0.09)
        return ((arm & (t < 0.42)) | ((~arm) & (z > 0.86) & (z < 1.385))) & ~neck
    shell = P.shell_from_body("Dress_Bodice", body, lambda c: bodice(base), offset=0.010, uv_scale=8)
    sm = shell.modifiers.new("Smooth", "LAPLACIANSMOOTH")
    sm.lambda_factor = 0.8
    sm.iterations = 4
    sm.use_volume_preserve = True
    P.apply_modifiers(shell)
    P.solidify(shell, 0.003)
    P.apply_modifiers(shell)
    L.assign(shell, robe)

    # bell sleeves: cones from mid upper arm flaring past the wrist, cloth simulated
    sleeves = []
    for s, sx in (("L", 1), ("R", -1)):
        f = np.array([sx, 1, 1])
        a, e, w = warp([W.SHOULDER_L * f, W.ELBOW_L * f, W.WRIST_L * f])
        start = a + (e - a) * 0.55
        end = w + (w - e) / np.linalg.norm(w - e) * 0.10
        axis = Vector(end - start)
        bm = bmesh.new()
        uv = bm.loops.layers.uv.new("UVMap")
        rings, segs = 22, 40
        grid = []
        q = Vector((0, 0, -1)).rotation_difference(axis.normalized())
        for i in range(rings + 1):
            t = i / rings
            r = 0.055 + 0.17 * t ** 1.6
            row = []
            for j in range(segs):
                ang = j / segs * math.tau
                off = q @ Vector((math.cos(ang) * r, math.sin(ang) * r, 0))
                row.append(bm.verts.new(Vector(start) + axis * t + off))
            grid.append(row)
        for i in range(rings):
            for j in range(segs):
                j2 = (j + 1) % segs
                fc = bm.faces.new((grid[i][j], grid[i][j2], grid[i + 1][j2], grid[i + 1][j]))
                for l, (uu, vv) in zip(fc.loops, ((j, i), (j + 1, i), (j + 1, i + 1), (j, i + 1))):
                    l[uv].uv = (uu / segs * 3, vv / rings * 3)
        sl = P.mesh_obj(f"Dress_Sleeve_{s}", bm)
        pin = sl.vertex_groups.new(name="pin")
        pin.add(list(range(segs)), 1.0, "REPLACE")
        sleeves.append(sl)
    for sl in sleeves:
        P.simulate_cloth(sl, [body], frames=30 if FAST else 50, mass=0.2, stiffness=6)
        P.tatter_hem(sl, -10, amount=0, holes=0.0)
        P.solidify(sl, 0.0025)
        P.apply_modifiers(sl)
        L.assign(sl, robe)

    bco = B.get_co(body)

    def radii(z):
        m = (np.abs(base[:, 2] - z) < 0.02) & (W.arm_weight(base) < 0.05) & (np.abs(base[:, 0]) < 0.17)
        if m.sum() < 10:
            return 0.2, 0.15
        p = bco[m]
        flare = (1.0 - z) * 0.14
        return (p[:, 0].max() - p[:, 0].min()) / 2 + 0.018 + flare, (p[:, 1].max() - p[:, 1].min()) / 2 + 0.02 + flare

    def center(z):
        m = (np.abs(base[:, 2] - z) < 0.02) & (W.arm_weight(base) < 0.05) & (np.abs(base[:, 0]) < 0.17)
        if m.sum() < 10:
            return 0.0, 0.02
        p = bco[m]
        return 0.0, (p[:, 1].max() + p[:, 1].min()) / 2
    skirt = P.skirt_tube("Dress_Skirt", 1.04, 0.01, radii, center, rings=40 if FAST else 56, segs=72 if FAST else 96,
                         uv_scale=8)
    sco = B.get_co(skirt)
    ang = np.arctan2(sco[:, 0], -(sco[:, 1] - 0.02))
    radial = np.stack([np.sin(ang), -np.cos(ang), np.zeros_like(ang)], 1)
    depth = 0.014 * (0.3 + 0.7 * np.clip((1.0 - sco[:, 2]) / 0.9, 0, 1))
    B.set_co(skirt, sco + radial * (np.sin(ang * 11 + np.sin(ang * 2) * 1.5) * depth)[:, None])
    torso = P.torso_collider(body, base)
    P.simulate_cloth(skirt, [torso], frames=40 if FAST else 70, mass=0.25, stiffness=6)
    bpy.data.objects.remove(torso)
    P.tatter_hem(skirt, 0.02, amount=0.08, seed=4)
    P.solidify(skirt, 0.003)
    P.apply_modifiers(skirt)
    L.assign(skirt, robe)

    sash = P.skirt_tube("Grey_Sash", 1.10, 0.98, lambda z: tuple(r + 0.014 for r in radii(z)), center, rings=6,
                        segs=72, uv_scale=4)
    P.solidify(sash, 0.006)
    P.apply_modifiers(sash)
    L.assign(sash, sash_mat)
    # hanging sash tails at the back (like the reference)
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    _, cy = center(1.0)
    _, ry = radii(1.0)
    for k, (dx, length) in enumerate(((-0.05, 0.55), (0.04, 0.48))):
        rows = []
        for i in range(13):
            t = i / 12
            zz = 1.02 - length * t
            yy = cy + ry + 0.02 + 0.03 * t
            rows.append((bm.verts.new((dx - 0.045, yy, zz)), bm.verts.new((dx + 0.045, yy, zz))))
        for i in range(12):
            fc = bm.faces.new((rows[i][0], rows[i][1], rows[i + 1][1], rows[i + 1][0]))
            for l, c in zip(fc.loops, ((0, i), (1, i), (1, i + 1), (0, i + 1))):
                l[uvl].uv = (c[0], c[1] / 12 * 3)
    tails = P.mesh_obj("Grey_Sash_Tails", bm)
    pin = tails.vertex_groups.new(name="pin")
    pin.add([v.index for v in tails.data.vertices if v.co.z > 1.0], 1.0, "REPLACE")
    P.simulate_cloth(tails, [body, skirt], frames=30 if FAST else 50, mass=0.2, stiffness=10)
    P.solidify(tails, 0.004)
    P.apply_modifiers(tails)
    L.assign(tails, sash_mat)
    log("dress done")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "SerbianDancingLady_Remake.blend"))


def stage_rig():
    import rig as R
    bpy.ops.wm.open_mainfile(filepath=os.path.join(OUT, "SerbianDancingLady_Remake.blend"))
    body = bpy.data.objects["PaleSkin_Body"]
    tmp = B.body_at_level(1, "_base")
    base = B.get_co(tmp)
    bpy.data.objects.remove(tmp)
    arm = R.build(body, warp, "DancingLadyRig")
    extras = [(bpy.data.objects["Eye_L"], "rigid:Eye_L"), (bpy.data.objects["Eye_R"], "rigid:Eye_R"),
              (bpy.data.objects["Teeth"], "teeth"), (bpy.data.objects["Nails"], "claws"),
              (bpy.data.objects["BlackHair"], "head_hair"), (bpy.data.objects["HairUnderlayer"], "head_hair"),
              (bpy.data.objects["HairCurtain"], "head_hair")]
    for n in ("Dress_Bodice", "Dress_Sleeve_L", "Dress_Sleeve_R", "Dress_Skirt", "Grey_Sash", "Grey_Sash_Tails"):
        extras.append((bpy.data.objects[n], "cloth"))
    R.skin_character(arm, body, base, extras)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "SerbianDancingLady_Remake.blend"))
    log("rigged")


def concept_pose(arm):
    import rig as R
    X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
    # head tilted and dropped, like a broken doll, arms lifted mid-dance
    R.pose_world(arm, "Spine", X, 4)
    R.pose_world(arm, "Chest", Y, 5)
    R.pose_world(arm, "Neck", X, 10)
    R.pose_world(arm, "Head", Y, -16)
    R.pose_world(arm, "Head", X, 8)
    R.pose_world(arm, "Jaw", X, 9)
    R.pose_world(arm, "UpperArm_L", X, 34)
    R.pose_world(arm, "Forearm_L", X, 26)
    R.pose_world(arm, "UpperArm_R", X, 12)
    R.pose_world(arm, "Forearm_R", X, 18)


def stage_concept():
    import build_baba_roga as BB
    bpy.ops.wm.open_mainfile(filepath=os.path.join(OUT, "SerbianDancingLady_Remake.blend"))
    arm = bpy.data.objects["DancingLadyRig"]
    for b in arm.pose.bones:
        b.rotation_mode = "QUATERNION"
    concept_pose(arm)
    BB.ground(arm, bpy.data.objects["PaleSkin_Body"])
    center = Vector((0, -0.05, 0.85))
    BB.FAST = FAST
    BB.concept_lighting(center, 1.6)
    BB.concept_shots(bpy.data.objects["PaleSkin_Body"], os.path.join(OUT, "concept", "dancing_lady"), center,
                     full_height=1.62, warp_fn=warp)


if __name__ == "__main__":
    if STAGE in ("body", "all"):
        stage_body()
    if STAGE in ("dress", "all"):
        stage_dress()
    if STAGE in ("rig", "all"):
        stage_rig()
    if STAGE in ("concept", "rig", "all"):
        stage_concept()
    print("BUILD_DONE")
