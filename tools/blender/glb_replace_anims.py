"""Replace the animations of a skinned glb with those of a skeleton-only glb (matched by node name).

    python glb_replace_anims.py <model.glb> <clips.glb> <out.glb>

Meshes, skins and textures are copied untouched. Fails if a clip has no motion or a bone is missing.
"""
import json
import struct
import sys
import numpy as np

WIDTH = {'SCALAR': 1, 'VEC3': 3, 'VEC4': 4}


def read(path):
    b = open(path, 'rb').read()
    n = struct.unpack('<I', b[12:16])[0]
    return json.loads(b[20:20 + n]), bytearray(b[28 + n:28 + n + struct.unpack('<I', b[20 + n:24 + n])[0]])


def floats(j, data, i):
    a = j['accessors'][i]
    assert a['componentType'] == 5126 and 'sparse' not in a
    v, w = j['bufferViews'][a['bufferView']], WIDTH[a['type']]
    assert 'byteStride' not in v
    return np.frombuffer(bytes(data), '<f4', a['count'] * w, v.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(-1, w)


model, blob = read(sys.argv[1])
clips, clip_blob = read(sys.argv[2])

# drop the old clips; their accessors are always last-owned by animations, so rebuild both lists
dead = {i for a in model.get('animations', []) for s in a['samplers'] for i in (s['input'], s['output'])}
views_dead = {model['accessors'][i]['bufferView'] for i in dead}
views_live = {a['bufferView'] for i, a in enumerate(model['accessors']) if i not in dead and 'bufferView' in a}
views_dead -= views_live
amap, vmap, accessors, views, out = {}, {}, [], [], bytearray()
for i, v in enumerate(model['bufferViews']):
    if i in views_dead:
        continue
    out += b'\0' * (-len(out) % 4)
    o = v.get('byteOffset', 0)
    vmap[i] = len(views)
    views.append({**v, 'byteOffset': len(out)})
    out += blob[o:o + v['byteLength']]
for i, a in enumerate(model['accessors']):
    if i in dead:
        continue
    assert 'sparse' not in a
    amap[i] = len(accessors)
    accessors.append({**a, **({'bufferView': vmap[a['bufferView']]} if 'bufferView' in a else {})})
for m in model['meshes']:
    for p in m['primitives']:
        p['attributes'] = {k: amap[x] for k, x in p['attributes'].items()}
        if 'indices' in p:
            p['indices'] = amap[p['indices']]
        for t in p.get('targets', []):
            t.update({k: amap[x] for k, x in t.items()})
for s in model.get('skins', []):
    if 'inverseBindMatrices' in s:
        s['inverseBindMatrices'] = amap[s['inverseBindMatrices']]
for im in model.get('images', []):
    if 'bufferView' in im:
        im['bufferView'] = vmap[im['bufferView']]

nodes = {n['name']: i for i, n in enumerate(model['nodes'])}
copied = {}


def copy(i):
    if i not in copied:
        d = floats(clips, clip_blob, i)
        views.append({'buffer': 0, 'byteOffset': len(out), 'byteLength': d.nbytes})
        a = clips['accessors'][i]
        accessors.append({'bufferView': len(views) - 1, 'componentType': 5126, 'count': a['count'], 'type': a['type'],
                          'min': d.min(0).tolist(), 'max': d.max(0).tolist()})
        out.extend(d.tobytes())
        copied[i] = len(accessors) - 1
    return copied[i]


out += b'\0' * (-len(out) % 4)
model['animations'] = []
for a in clips['animations']:
    motion = max(float(np.ptp(floats(clips, clip_blob, s['output']), axis=0).max()) for s in a['samplers'])
    assert motion > 0.01, a['name'] + ' has no motion'
    model['animations'].append({
        'name': a['name'],
        'samplers': [{**s, 'input': copy(s['input']), 'output': copy(s['output'])} for s in a['samplers']],
        'channels': [{'sampler': c['sampler'], 'target': {
            'node': nodes[clips['nodes'][c['target']['node']]['name']], 'path': c['target']['path']}} for c in a['channels']]})
    print('CLIP', a['name'], 'motion', round(motion, 3))
model['accessors'], model['bufferViews'] = accessors, views
out += b'\0' * (-len(out) % 4)
model['buffers'] = [{'byteLength': len(out)}]
text = json.dumps(model, separators=(',', ':')).encode()
text += b' ' * (-len(text) % 4)
with open(sys.argv[3], 'wb') as f:
    f.write(struct.pack('<4sII', b'glTF', 2, 28 + len(text) + len(out)))
    f.write(struct.pack('<I4s', len(text), b'JSON') + text)
    f.write(struct.pack('<I4s', len(out), b'BIN\0') + out)
print('WROTE', sys.argv[3])
