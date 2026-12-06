"""Turn the prototype's rigs (hero and creatures: a hierarchy of named parts, each with its coloured mesh) and its
collision grids into Godot assets: assets/rigs/<name>.glb and world/{ch,fl,st,wk}.bin.
usage: rig_convert.py <dump-dir> <godot-project-dir>
Part names are the prototype's own handles (body, chest, armL, ...; lists become legs0, legs1, ...), so code ported from
it can move the same parts."""
import json, sys, os, base64, struct
import numpy as np
SRC, DST = sys.argv[1], sys.argv[2]
D = json.load(open(os.path.join(SRC, 'rigs.json')))
dec = lambda s, t: np.frombuffer(base64.b64decode(s), dtype=t)
for k, t in (('CH', 'ch'), ('FL', 'fl'), ('ST', 'st'), ('WK', 'wk')):
    open(os.path.join(DST, 'world', t + '.bin'), 'wb').write(base64.b64decode(D[k]))

class Glb:
    def __init__(s): s.bin = bytearray(); s.views = []; s.acc = []
    def add(s, arr, typ, target=None, minmax=False):
        arr = np.ascontiguousarray(arr)
        while len(s.bin) % 4: s.bin.append(0)
        v = {'buffer': 0, 'byteOffset': len(s.bin), 'byteLength': arr.nbytes}
        if target: v['target'] = target
        s.bin += arr.tobytes(); s.views.append(v)
        ct = {np.dtype('float32'): 5126, np.dtype('uint32'): 5125}[arr.dtype]; n = {'SCALAR': 1, 'VEC3': 3, 'VEC4': 4}[typ]
        a = {'bufferView': len(s.views) - 1, 'componentType': ct, 'count': arr.size // n, 'type': typ}
        if minmax: r = arr.reshape(-1, n); a['min'] = r.min(0).tolist(); a['max'] = r.max(0).tolist()
        s.acc.append(a); return len(s.acc) - 1
    def write(s, path, g):
        while len(s.bin) % 4: s.bin.append(0)
        g.update({'asset': {'version': '2.0'}, 'buffers': [{'byteLength': len(s.bin)}], 'bufferViews': s.views, 'accessors': s.acc})
        js = json.dumps(g, separators=(',', ':')).encode(); js += b' ' * (-len(js) % 4)
        with open(path, 'wb') as f:
            f.write(struct.pack('<III', 0x46546C67, 2, 28 + len(js) + len(s.bin))); f.write(struct.pack('<II', len(js), 0x4E4F534A)); f.write(js)
            f.write(struct.pack('<II', len(s.bin), 0x004E4942)); f.write(s.bin)

os.makedirs(os.path.join(DST, 'assets', 'rigs'), exist_ok=True)
for name, rig in D['rigs'].items():
    nodes = rig['nodes']; names = {}
    for h, v in rig['handles'].items():
        if isinstance(v, list):
            for i, q in enumerate(v): names[q] = '%s%d' % (h, i)
        else: names[v] = h
    G = Glb(); gn = []; gm = []
    for i, n in enumerate(nodes):
        o = {'name': names.get(i, 'n%d' % i), 'translation': n['p'], 'rotation': n['q'], 'scale': n['s']}
        if n['mesh'] >= 0 and n['vis'] and not n.get('transparent'):
            m = rig['meshes'][n['mesh']]
            at = {'POSITION': G.add(dec(m['P'], np.float32), 'VEC3', 34962, True), 'NORMAL': G.add(dec(m['N'], np.float32), 'VEC3', 34962), 'COLOR_0': G.add(np.clip(dec(m['C'], np.float32), 0, 1), 'VEC4', 34962)}
            gm.append({'primitives': [{'attributes': at, 'indices': G.add(dec(m['I'], np.uint32), 'SCALAR', 34963)}]}); o['mesh'] = len(gm) - 1
        gn.append(o)
    for i, n in enumerate(nodes):
        if n['parent'] >= 0: gn[n['parent']].setdefault('children', []).append(i)
    G.write(os.path.join(DST, 'assets', 'rigs', name + '.glb'), {'scene': 0, 'scenes': [{'nodes': [0]}], 'nodes': gn, 'meshes': gm})
    print(name, [g['name'] for g in gn if not g['name'].startswith('n') or not g['name'][1:].isdigit()])
