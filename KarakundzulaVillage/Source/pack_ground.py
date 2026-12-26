"""Packs Poly Haven ground maps the way Terrain3D reads them: colour + height, normal + roughness.
Run with Blender's Python: python.exe pack_ground.py <folder with the 1K jpg maps> <output folder>"""
import sys
import numpy as np, OpenImageIO as o
src, out = sys.argv[1:3]


def read(path):
    p = o.ImageBuf(path).get_pixels(o.FLOAT)
    return p[..., :3] if p.shape[2] >= 3 else np.repeat(p[..., :1], 3, 2)


def write(rgb, a, path):
    p = np.dstack([rgb, a]).clip(0, 1).astype(np.float32)
    s = o.ImageSpec(p.shape[1], p.shape[0], 4, o.UINT8)
    s.attribute("oiio:UnassociatedAlpha", 1)
    b = o.ImageBuf(s); b.set_pixels(o.ROI(), p.copy()); b.write(path)


# gain lifts Poly Haven's grey overcast snow to clean snow
for name, gain, gamma in (("snow_02", 1.12, .62), ("snow_03", 1.05, .85), ("rock_face_04", .8, 1.0)):
    m = {k: read(f"{src}/{name}_{k}_1k.jpg") for k in ("diff", "disp", "nor_gl", "arm")}
    h = m["disp"][..., 0]
    h = (h - h.min()) / (h.max() - h.min())
    if name == "snow_02":
        # The photo has dark curls that show up as a repeating pattern, so only its fine grain is kept.
        mean = m["diff"].mean((0, 1))
        m["diff"] = mean + (np.clip(m["diff"] - mean, -.045, .06)) * .8
        lean = m["nor_gl"][..., :2] - .5
        m["nor_gl"][..., :2] = .5 + lean * np.minimum(1, .07 / np.maximum(np.linalg.norm(lean, axis=2, keepdims=True), 1e-4))
    if name == "snow_02":
        h = .5 + np.clip(h - np.median(h), -.12, .12)
    write(m["diff"] ** gamma * gain, h, f"{out}/{name}_albedo_height.png")
    write(m["nor_gl"], m["arm"][..., 1], f"{out}/{name}_normal_roughness.png")
    print(name, m["diff"].shape, m["diff"].mean().round(2))
