"""Packs the simulation of bake_fire.py, seen from the front, into one looping sheet for hearth_flames.gdshader.

blender -b --factory-startup --python pack_fire.py -- <work folder> <sheet.png>
"""
import glob, os, sys
import numpy as np
import openvdb
import OpenImageIO as oiio

work, out = sys.argv[sys.argv.index("--") + 1:][:2]
WARM, FRAMES, OVERLAP = 45, 128, 24
ACROSS, DOWN, CELL_X, CELL_Y, RIM = 16, 8, 192, 256, 3

files = sorted(glob.glob(work + "/cache/data/fluid_data_*.vdb"))[WARM:WARM + FRAMES + OVERLAP]
size = [n + 1 for n in openvdb.read(files[0], "shadow").evalActiveVoxelBoundingBox()[1]]
heat = np.zeros([len(files)] + size, np.float32)
for k, f in enumerate(files):
    openvdb.read(f, "flame").copyToArray(heat[k])
for k in range(OVERLAP):  # the end runs into the start
    w = (k + 1) / (OVERLAP + 1)
    heat[k] = heat[k] * w + heat[FRAMES + k] * (1 - w)
heat = heat[:FRAMES]
if os.environ.get("FIRE_VOLUME"):
    np.save(os.environ["FIRE_VOLUME"], heat)

seen = heat.sum(2).transpose(0, 2, 1)[:, ::-1]  # frame, row from the top, column
seen = np.apply_along_axis(np.convolve, 2, seen, [.06, .24, .4, .24, .06], "same")  # no hairlines between the columns of the grid
n, h, w = seen.shape
print("grid", size, "strongest at the rim:", seen[:, 0].max(), seen[:, :, 0].max(), seen[:, :, -1].max(), "of", seen.max())
seen = np.sqrt(np.clip(seen / np.percentile(seen[seen > .01], 98), 0, 1))  # more steps for the faint edges; the shader squares it
ease = lambda t: np.clip(t, 0, 1) ** 2 * (3 - 2 * np.clip(t, 0, 1))
x, y = np.arange(w), np.arange(h)
seen *= ease(np.minimum(x, x[::-1]) / (w * .1))[None, None] * ease(y / (h * .22))[None, :, None]  # no flame reaches the rim, so none is cut off
assert max(seen[:, 0].max(), seen[:, :, 0].max(), seen[:, :, -1].max()) < .02, "a flame reaches the rim and would be cut off"
sheet = np.zeros((DOWN * CELL_Y, ACROSS * CELL_X), np.float32)
for k in range(FRAMES):
    a, b = CELL_Y - 2 * RIM, CELL_X - 2 * RIM
    big = oiio.ImageBufAlgo.resize(oiio.ImageBuf(np.ascontiguousarray(seen[k][..., None])), "cubic", roi=oiio.ROI(0, b, 0, a)).get_pixels(oiio.FLOAT)[..., 0]
    top, left = k // ACROSS * CELL_Y + RIM, k % ACROSS * CELL_X + RIM
    sheet[top:top + a, left:left + b] = big
image = oiio.ImageBuf(oiio.ImageSpec(sheet.shape[1], sheet.shape[0], 1, oiio.UINT8))
image.set_pixels(oiio.ROI(), np.clip(sheet, 0, 1)[..., None])
image.write(out)
