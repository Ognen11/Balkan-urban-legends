"""The item pictures of the inventory, on a clear background. Run: blender -b -P tools/inventory_art/item_icons.py"""
import os, sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import items as I, bpy, numpy as np
NAMES = {"rakija": "rakija", "cigs": "cigarette_box", "despair": "blinding_despair", "battery": "battery", "key": "house_key",
    "salt": "salt_jar", "lighter": "lighter", "card": "cake_note", "map": "drekavac_world_map", "hammer": "sledgehammer"}
ROWS = 3
sc = I.reset(); b = sc.world.node_tree.nodes['Background']; b.inputs[0].default_value = (.12, .12, .13, 1)
sc.render.film_transparent = True
for i, k in enumerate(NAMES): I.put(k, (i % 4 - 1.5, 1 - i // 4, 0), .94)
I.area((-4, 4, 4.5), 1.6, 360, (1, .74, .48)); I.area((4, 1, 4), 3, 90, (.75, .85, 1))
I.cam((0, 0, 20), (0, 0, 0), ortho=4)
sc.render.resolution_x = 4 * 512; sc.render.resolution_y = ROWS * 512
sheet = I.TEMP + "item_icons.png"; sc.render.filepath = sheet; bpy.ops.render.render(write_still=True)
image = bpy.data.images.load(sheet); w, h = image.size
p = np.empty(w * h * 4, 'f'); image.pixels.foreach_get(p); p = p.reshape(h, w, 4)
for i, name in enumerate(NAMES.values()):
    x = i % 4 * 512; y = h - (i // 4 + 1) * 512
    n = bpy.data.images.new(name, 512, 512, alpha=True); n.pixels.foreach_set(p[y:y + 512, x:x + 512].ravel().copy())
    n.filepath_raw = I.R + "Items/Icons/" + name + ".png"; n.file_format = 'PNG'; n.save()
