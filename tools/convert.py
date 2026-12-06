"""Convert the prototype's JSON assets into .glb + .png for the Godot project.
usage: convert.py <artifact-files-dir> <godot-project-dir>"""
import json, base64, struct, sys, os, shutil
import numpy as np
SRC, DST = sys.argv[1], sys.argv[2]
DT = {5126: np.float32, 5125: np.uint32, 5123: np.uint16}
def dec(a): return np.frombuffer(base64.b64decode(a['d']), dtype=DT[a['t']])

class Glb:
    def __init__(s): s.bin = bytearray(); s.views = []; s.acc = []
    def add(s, arr, typ, target=None, minmax=False):
        arr = np.ascontiguousarray(arr)
        while len(s.bin) % 4: s.bin.append(0)
        v = {'buffer': 0, 'byteOffset': len(s.bin), 'byteLength': arr.nbytes}
        if target: v['target'] = target
        s.bin += arr.tobytes(); s.views.append(v)
        ct = {np.dtype('float32'): 5126, np.dtype('uint32'): 5125, np.dtype('uint16'): 5123}[arr.dtype]
        n = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[typ]
        a = {'bufferView': len(s.views) - 1, 'componentType': ct, 'count': arr.size // n, 'type': typ}
        if minmax:
            r = arr.reshape(-1, n); a['min'] = r.min(0).tolist(); a['max'] = r.max(0).tolist()
        s.acc.append(a); return len(s.acc) - 1
    def write(s, path, g):
        while len(s.bin) % 4: s.bin.append(0)
        g.update({'asset': {'version': '2.0'}, 'buffers': [{'byteLength': len(s.bin)}], 'bufferViews': s.views, 'accessors': s.acc})
        js = json.dumps(g, separators=(',', ':')).encode(); js += b' ' * (-len(js) % 4)
        with open(path, 'wb') as f:
            f.write(struct.pack('<III', 0x46546C67, 2, 28 + len(js) + len(s.bin)))
            f.write(struct.pack('<II', len(js), 0x4E4F534A)); f.write(js)
            f.write(struct.pack('<II', len(s.bin), 0x004E4942)); f.write(s.bin)

def prim(G, pos, nrm, uv, idx, col=None):
    at = {'POSITION': G.add(pos.astype(np.float32), 'VEC3', 34962, True), 'NORMAL': G.add(nrm.astype(np.float32), 'VEC3', 34962),
          'TEXCOORD_0': G.add(uv.astype(np.float32), 'VEC2', 34962)}
    if col is not None: at['COLOR_0'] = G.add(col.astype(np.float32), 'VEC4', 34962)
    return {'attributes': at, 'indices': G.add(idx.astype(np.uint32), 'SCALAR', 34963)}

def kmeans(cen, k, it=12):
    n = len(cen); C = cen[((np.arange(k) + 0.5) / k * n).astype(int)].copy(); w = np.array([1, 0.8, 1.0])
    for _ in range(it):
        d = (((cen[:, None, :] - C[None]) * w) ** 2).sum(2); a = d.argmin(1)
        for j in range(k):
            if (a == j).any(): C[j] = cen[a == j].mean(0)
    return C, a

CENTER = [0.5, 0.58, 0.66, 0.66, 0.62, 0.6, 0.62, 0.45, 0.6, 0.6]
NCL = [5, 5, 3, 6, 6, 7, 6, 5, 6, 4]
def tree(name, k):
    J = json.load(open(f'{SRC}/assets/trees/{name}.json'))
    pos = dec(J['pos']).reshape(-1, 3); nrm = dec(J['nrm']).reshape(-1, 3).copy(); uv = dec(J['uv']).reshape(-1, 2); idx = dec(J['idx']).astype(np.uint32)
    tri = idx.reshape(-1, 3); leaf = uv[tri[:, 0], 0] <= 0.874
    cen = pos[tri[leaf]].mean(1); C, asg = kmeans(cen.astype(np.float64), NCL[k])
    h = pos[:, 1].max(); crown = np.array([0, h * CENTER[k], 0])
    kc = np.zeros_like(pos); has = np.zeros(len(pos), bool)
    for t, j in zip(tri[leaf], asg):
        for v in t:
            if not has[v]: has[v] = True; kc[v] = C[j]
    def nz(v): return v / np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-6)
    sn = nz((pos - crown) * [1, 1.35, 1]); kn = nz((pos - kc) * [1, 1.2, 1]); bn = nz(sn * 0.28 + kn * 0.72)
    nrm[has] = bn[has]
    # COLOR_0: r = foliage flag, g = sway weight (height), b = per-cluster phase
    col = np.zeros((len(pos), 4), np.float32); col[:, 3] = 1; col[:, 0] = has; col[:, 1] = np.clip(pos[:, 1] / h, 0, 1)
    col[has, 2] = (np.abs(kc[has]).sum(1) * 3.7) % 1.0
    G = Glb(); p = prim(G, pos, nrm, uv, idx, col)
    G.write(f'{DST}/assets/trees/{name}.glb', {'scene': 0, 'scenes': [{'nodes': [0]}], 'nodes': [{'name': name, 'mesh': 0}], 'meshes': [{'name': name, 'primitives': [p]}]})
    shutil.copy(f'{SRC}/assets/trees/{name}.png' if os.path.exists(f'{SRC}/assets/trees/{name}.png') else TREE_TEX[name], f'{DST}/assets/trees/{name}.png')

TREE_NAMES = ['01_Spire_Fir', '02_Young_Larch', '03_Field_Sapling', '04_High_Crown', '05_Hillside_Alder', '06_Meadow_Oak', '07_Forked_Elm', '08_Tiered_Pine', '09_Round_Linden', '10_Slender_Poplar']
A, B = f'{SRC}/assets/trees/03_Field_Sapling.png', f'{SRC}/assets/trees/02_Young_Larch.png'   # identical atlases (same sha256 in the artifact)
TREE_TEX = {'04_High_Crown': A, '06_Meadow_Oak': A, '08_Tiered_Pine': A, '05_Hillside_Alder': B, '07_Forked_Elm': B, '10_Slender_Poplar': B}

def ruin(name):
    J = json.load(open(f'{SRC}/assets/ruins/{name}.json'))
    pos = dec(J['pos']).reshape(-1, 3); nrm = dec(J['nrm']).reshape(-1, 3); uv = dec(J['uv']).reshape(-1, 2); idx = dec(J['idx'])
    G = Glb(); p = prim(G, pos, nrm, uv, idx)
    G.write(f'{DST}/assets/ruins/{name}.glb', {'scene': 0, 'scenes': [{'nodes': [0]}], 'nodes': [{'name': name, 'mesh': 0}], 'meshes': [{'name': name, 'primitives': [p]}]})
    s = f'{SRC}/assets/ruins/{name}.png'
    shutil.copy(s if os.path.exists(s) else f'{SRC}/assets/ruins/07_Processional_Arch.png', f'{DST}/assets/ruins/{name}.png')
    if os.path.exists(f'{SRC}/assets/ruins/{name}_e.png'): shutil.copy(f'{SRC}/assets/ruins/{name}_e.png', f'{DST}/assets/ruins/{name}_e.png')

def hero(src='assets/hero/mannequin.json', out='neil'):
    glb = base64.b64decode(json.load(open(f'{SRC}/{src}'))['glb'])
    jl = struct.unpack('<I', glb[12:16])[0]; g = json.loads(glb[20:20 + jl]); b0 = 20 + jl; bl = struct.unpack('<I', glb[b0:b0 + 4])[0]
    G = Glb(); G.bin = bytearray(glb[b0 + 8:b0 + 8 + bl]); G.views = g['bufferViews']; G.acc = g['accessors']
    C = json.load(open(f'{SRC}/assets/neilv/clips.json')); idx = {n['name']: i for i, n in enumerate(g['nodes'])}
    hip_rest = g['nodes'][idx['hips']].get('translation', [0, 0, 0]); anims = []
    for name, c in C.items():
        n = c['n']; t = G.add((np.arange(n) / 60.0).astype(np.float32), 'SCALAR', None, True); S = []; CH = []
        for b, q in zip(c['bones'], c['q']):
            if b not in idx: continue
            q = np.array(q, np.float32)
            for i in range(1, n):   # keep neighbouring keys in the same hemisphere
                if np.dot(q[i], q[i - 1]) < 0: q[i] = -q[i]
            S.append({'input': t, 'output': G.add(q, 'VEC4'), 'interpolation': 'LINEAR'}); CH.append({'sampler': len(S) - 1, 'target': {'node': idx[b], 'path': 'rotation'}})
        hp = np.array(c['hips'], np.float32); tr = np.tile(np.array(hip_rest, np.float32), (n, 1)); tr[:, 1] = hip_rest[1] * hp[:, 1] / hp[0, 1]
        S.append({'input': t, 'output': G.add(tr, 'VEC3'), 'interpolation': 'LINEAR'}); CH.append({'sampler': len(S) - 1, 'target': {'node': idx['hips'], 'path': 'translation'}})
        anims.append({'name': name, 'samplers': S, 'channels': CH})
    g['animations'] = anims; del g['buffers']
    G.write(f'{DST}/assets/hero/{out}.glb', g)

def sword():
    E = json.load(open(f'{SRC}/assets/neilv/emberfall.json')); G = Glb(); nodes = []; meshes = []
    for i, (k, m) in enumerate(E.items()):
        p = prim(G, np.array(m['pos'], np.float32).reshape(-1, 3), np.array(m['nrm'], np.float32).reshape(-1, 3), np.array(m['uv'], np.float32).reshape(-1, 2), np.array(m['idx'], np.uint32))
        meshes.append({'name': k, 'primitives': [p]}); nodes.append({'name': k, 'mesh': i})
    G.write(f'{DST}/assets/weapons/emberfall.glb', {'scene': 0, 'scenes': [{'nodes': list(range(len(nodes)))}], 'nodes': nodes, 'meshes': meshes})
    for f in ('emberfall_albedo.png', 'emberfall_crack.png'): shutil.copy(f'{SRC}/assets/neilv/{f}', f'{DST}/assets/weapons/{f}')

for d in ('trees', 'ruins', 'hero', 'weapons'): os.makedirs(f'{DST}/assets/{d}', exist_ok=True)
for k, n in enumerate(TREE_NAMES): tree(n, k)
for f in sorted(os.listdir(f'{SRC}/assets/ruins')):
    if f.endswith('.json'): ruin(f[:-5])
hero(); hero('assets/neilv/neil.json', 'neil_armoured'); sword(); print('ok')
