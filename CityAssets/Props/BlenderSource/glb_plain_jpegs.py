"""Godot cannot read the colour profile Blender writes into the JPEGs of a GLB. This takes it out.
Runs at the end of build_lady_props.py, or by itself: python glb_plain_jpegs.py file.glb ..."""
import json
import struct
import sys


def plain(jpeg):
    out, i = bytearray(jpeg[:2]), 2
    while jpeg[i + 1] != 0xDA:  # start of the picture itself
        size = 2 + struct.unpack(">H", jpeg[i + 2:i + 4])[0]
        if jpeg[i + 1] != 0xE2:
            out += jpeg[i:i + size]
        i += size
    return bytes(out) + jpeg[i:]


def clean(path):
    data = open(path, "rb").read()
    size = struct.unpack("<I", data[12:16])[0]
    doc, blob = json.loads(data[20:20 + size]), data[28 + size:]
    pictures = {im["bufferView"] for im in doc["images"] if im["mimeType"] == "image/jpeg"}
    out = bytearray()
    for i, view in enumerate(doc["bufferViews"]):
        start = view.get("byteOffset", 0)
        chunk = blob[start:start + view["byteLength"]]
        if i in pictures:
            chunk = plain(chunk)
        view["byteOffset"], view["byteLength"] = len(out), len(chunk)
        out += chunk + b"\0" * (-len(chunk) % 4)
    doc["buffers"][0]["byteLength"] = len(out)
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(out)))
        f.write(struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(out), b"BIN\0") + out)


if __name__ == "__main__":
    for name in sys.argv[1:]:
        clean(name)
