"""Turn the prototype's recorded hero (its part hierarchy, meshes and a recording of every part's motion while the
prototype was played) into assets/hero/hero.glb with named animation clips.
usage: hero_convert.py <dump-dir> <godot-project-dir>"""
import json, sys, os, base64, struct
import numpy as np
SRC, DST = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
D = json.load(open(os.path.join(SRC, 'hero.json'))); H = D['head']; nodes = H['nodes']; NN = len(nodes)
dec = lambda s, t: np.frombuffer(base64.b64decode(s), dtype=t)
T = np.array([f[0] for f in D['rec']]); ST = [f[1] for f in D['rec']]; AN = [f[2] for f in D['rec']]
X = np.stack([dec(f[5], np.float32).reshape(NN, 10) for f in D['rec']])            # frame, node, (pos3 quat4 scale3)
marks = dict(D['marks'])
fi = lambda t: int(np.searchsorted(T, t))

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

# ---- clips: [first frame, last frame] picked from the recording
def runs(a, b, pred):
    out = []; s = None
    for i in range(a, b):
        if pred(i) and s is None: s = i
        if not pred(i) and s is not None: out.append((s, i)); s = None
    if s is not None: out.append((s, b))
    return out
def loop(t0, lo, hi):          # a stretch that ends in the pose it began with
    f0 = fi(t0); best = None
    for f1 in range(f0 + int(lo * 60), min(f0 + int(hi * 60), len(T) - 1)):
        d = np.abs(X[f1, 1:, :7] - X[f0, 1:, :7]).sum() + np.abs((X[f1 + 1, 1:, :7] - X[f1, 1:, :7]) - (X[f0 + 1, 1:, :7] - X[f0, 1:, :7])).sum() * 8
        if best is None or d < best[0]: best = (d, f1)
    return f0, best[1]
clips = {}
clips['idle'] = loop(marks['idle'] + 0.3, 0.8, 2.6)
clips['walk'] = loop(marks['walk'] + 0.8, 0.35, 1.5)
clips['run'] = loop(marks['run'] + 0.9, 0.3, 1.2)
a, b = fi(marks['combo']), fi(marks['atk1'])
for n in range(4):
    r = runs(a, b, lambda i: ST[i] == 'atk' and AN[i] == n)
    if r: clips['atk%d' % (n + 1)] = (r[0][0], min(r[0][1] + (22 if n == 3 else 0), len(T) - 1))
r = runs(fi(marks['atk1']), fi(marks['heavy']), lambda i: ST[i] == 'atk')
if r: clips['atk1'] = (r[0][0], r[0][1] + 18)
r = runs(fi(marks['heavy']), fi(marks['shoot']), lambda i: ST[i] in ('launch', 'air'))
if r: clips['launch'] = (r[0][0], r[-1][1] + 6)
r = runs(0, len(T), lambda i: ST[i] == 'beam')
if r: clips['beam'] = (r[0][0] - 4, r[0][1] + 34); clips['charge'] = (r[0][0] - 40, r[0][0] - 4)
a = fi(marks['shoot']); clips['shoot'] = (a, a + 30)
r = runs(0, len(T), lambda i: ST[i] == 'parry')
if r: clips['parry'] = r[0]
r = runs(0, len(T), lambda i: ST[i] == 'ult')
if r: clips['ult'] = (r[0][0], r[-1][1] + 10)
r = runs(0, len(T), lambda i: ST[i] == 'hurt')
if r: clips['hurt'] = (max(r, key=lambda q: q[1] - q[0])[0], max(r, key=lambda q: q[1] - q[0])[0] + 24)
for k, (a, b) in clips.items(): print(k, a, b, round((b - a) / 60, 2), 's')

# ---- glTF
G = Glb(); rest = X[clips['idle'][0]]; gn = []; gm = []
for i, n in enumerate(nodes):
    o = {'name': n['name'] or 'n%d' % i, 'translation': rest[i, 0:3].tolist(), 'rotation': rest[i, 3:7].tolist(), 'scale': rest[i, 7:10].tolist()}
    if i == 0: o.update({'name': 'root', 'translation': [0, 0, 0], 'rotation': [0, 0, 0, 1], 'scale': [1, 1, 1]})
    if n['mesh'] >= 0 and n['vis']:
        m = H['meshes'][n['mesh']]
        at = {'POSITION': G.add(dec(m['P'], np.float32), 'VEC3', 34962, True), 'NORMAL': G.add(dec(m['N'], np.float32), 'VEC3', 34962), 'COLOR_0': G.add(np.clip(dec(m['C'], np.float32), 0, 1), 'VEC4', 34962)}
        gm.append({'primitives': [{'attributes': at, 'indices': G.add(dec(m['I'], np.uint32), 'SCALAR', 34963)}]}); o['mesh'] = len(gm) - 1
    gn.append(o)
for i, n in enumerate(nodes):
    if n['parent'] >= 0: gn[n['parent']].setdefault('children', []).append(i)
moving = [i for i in range(1, NN) if np.abs(X[:, i] - X[0, i]).max() > 1e-4]
anims = []
for name, (a, b) in clips.items():
    seg = X[a:b + 1].copy(); n = len(seg); t = G.add((np.arange(n) / 60.0).astype(np.float32), 'SCALAR', None, True); S = []; CH = []
    for i in moving:
        q = seg[:, i, 3:7].copy()
        for k in range(1, n):
            if np.dot(q[k], q[k - 1]) < 0: q[k] = -q[k]
        for path, arr, typ in (('translation', seg[:, i, 0:3], 'VEC3'), ('rotation', q, 'VEC4'), ('scale', seg[:, i, 7:10], 'VEC3')):
            if path != 'rotation' and np.abs(X[:, i, (0 if path == 'translation' else 7):(3 if path == 'translation' else 10)] - rest[i, (0 if path == 'translation' else 7):(3 if path == 'translation' else 10)]).max() < 1e-4: continue
            S.append({'input': t, 'output': G.add(arr.astype(np.float32), typ), 'interpolation': 'LINEAR'}); CH.append({'sampler': len(S) - 1, 'target': {'node': i, 'path': path}})
    anims.append({'name': name, 'samplers': S, 'channels': CH})
os.makedirs(os.path.join(DST, 'assets', 'hero'), exist_ok=True)
G.write(os.path.join(DST, 'assets', 'hero', 'hero.glb'), {'scene': 0, 'scenes': [{'nodes': [0]}], 'nodes': gn, 'meshes': gm, 'animations': anims})
print('nodes', NN, 'moving', len(moving), 'meshes', len(gm), [nodes[i]['name'] for i in moving][:30])
