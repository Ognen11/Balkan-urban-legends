# Set the hair cards material in the exported glb to alpha-test (MASK) instead of BLEND.
import json, struct, sys
path = sys.argv[1]
data = open(path, 'rb').read()
jlen = struct.unpack_from('<I', data, 12)[0]
j = json.loads(data[20:20 + jlen])
rest = data[20 + jlen:]
for m in j['materials']:
    if m['name'] == 'Lady hair cards':
        m['alphaMode'] = 'MASK'; m['alphaCutoff'] = 0.4; m['doubleSided'] = True
js = json.dumps(j, separators=(',', ':')).encode()
js += b' ' * ((4 - len(js) % 4) % 4)
out = struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + len(rest)) + struct.pack('<II', len(js), 0x4E4F534A) + js + rest
open(path, 'wb').write(out)
print('ok', [(m['name'], m.get('alphaMode')) for m in j['materials'] if 'hair' in m['name']])
