import bpy
for im in bpy.data.images: print(repr(im.name), im.filepath, im.packed_file is not None, im.has_data, im.size[:], im.source)
