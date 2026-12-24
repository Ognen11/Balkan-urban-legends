"""Stage: clothing geometry on the OLD Baba Roga garments (same objects, slots, weights).

blender -b IN.blend --python revise_baba_cloth.py -- OUT.blend
- adds resolution to the very low-poly wool mantle/sleeves and the linen dress (simple
  subdivision, so the silhouette and torn hems stay exactly where they were and the
  vertex groups are interpolated)
- matted, lumpy wool; frayed cuffs that let the wrists show
- tight gathered linen folds across the chest fanning into the old skirt pleats
"""
import bpy, bmesh, sys, os, math
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib, sculpt_lib as S
importlib.reload(S)
OUT = sys.argv[sys.argv.index('--') + 1]
rng = np.random.default_rng(5)
OB = bpy.data.objects
rig = OB['BabaRogaRig']


def subdivide(o, levels):
    bpy.context.view_layer.objects.active = o
    for ob in bpy.context.view_layer.objects:
        ob.select_set(ob == o)
    m = o.modifiers.new('tmp_sub', 'SUBSURF')
    m.subdivision_type = 'SIMPLE'; m.levels = levels; m.render_levels = levels
    bpy.ops.object.modifier_move_to_index(modifier=m.name, index=0)
    bpy.ops.object.modifier_apply(modifier=m.name)


# ------------------------------------------------------------------ wool
wool = OB['PeatWool']
subdivide(wool, 2)
P = S.mixed_positions(wool); N = S.normals_for(wool, P)
isl = S.islands(wool)
lump = (S.fbm(P, 22, 4, 3) - 0.5) * 2
fuzz = (S.fbm(P, 140, 3, 9) - 0.5) * 2
disp = 0.0045 * lump + 0.0012 * fuzz
D = N * disp[:, None]
# frayed cuffs: find each sleeve's open end near the wrist and tear it into uneven strips
for side, s in (('L', 1), ('R', -1)):
    fa_h = np.array(rig.data.bones[f'Forearm_{side}'].head_local)
    fa_t = np.array(rig.data.bones[f'Forearm_{side}'].tail_local)
    ax = (fa_t - fa_h) / np.linalg.norm(fa_t - fa_h)
    t = (P - fa_h) @ ax
    L = np.linalg.norm(fa_t - fa_h)
    near = (np.linalg.norm(P - fa_t, axis=1) < 0.12) & (P[:, 0] * s > 0)
    if not near.any():
        continue
    tmax = t[near].max()
    # angle around the forearm axis
    ref = np.cross(ax, [0, 0, 1]); ref /= np.linalg.norm(ref); ref2 = np.cross(ax, ref)
    rel = P - fa_h
    ang = np.arctan2(rel @ ref2, rel @ ref)
    strip = np.floor((ang + np.pi) / (2 * np.pi) * 26).astype(int)
    tear = rng.uniform(-0.035, 0.012, 27)[strip]           # negative = torn back, exposing the wrist
    end = S.smoothstep(tmax - 0.05, tmax, t) * near
    D += np.outer(end * tear, ax)
    # strips curl outward a touch
    D += N * (end * 0.004 * rng.uniform(0, 1, 27)[strip])[:, None]
S.apply_offsets(wool, D)

# ------------------------------------------------------------------ linen
lin = OB['DriedLinen']
subdivide(lin, 2)
P = S.mixed_positions(lin); N = S.normals_for(lin, P)
x, y, z = P[:, 0], P[:, 1], P[:, 2]
ang = np.arctan2(x, -(y - 0.05))                 # 0 = front centre
# tight gathers across the chest that fan out (fewer, wider) into the skirt
k = 46 - 24 * S.smoothstep(1.25, 0.75, z)
ph = ang * k + 1.5 * np.sin(z * 9) + 2.0 * (S.fbm(P, 6, 2, 4) - 0.5)
gather = np.sin(ph)
amp = 0.0042 * S.smoothstep(1.02, 1.18, z) * S.smoothstep(1.36, 1.28, z) + 0.0028 * S.smoothstep(1.1, 0.6, z)
disp = amp * gather
# crumpled hem, general cloth breakup
disp += 0.003 * (S.fbm(P, 18, 3, 12) - 0.5) * 2 * S.smoothstep(0.45, 0.05, z)
disp += 0.0008 * (S.fbm(P, 90, 3, 15) - 0.5) * 2
# apron edge: a raised seam where the tan bib/apron overlaps the brown underlayer
apron_edge = np.exp(-((np.abs(ang) - 0.95) / 0.04) ** 2) * S.smoothstep(1.36, 1.3, z) * S.smoothstep(0.25, 0.35, z)
disp += 0.0035 * apron_edge
S.apply_offsets(lin, N * disp[:, None])
lin['apron_half_angle'] = 0.95

bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
print('SAVED', OUT, len(wool.data.vertices), len(lin.data.vertices))
