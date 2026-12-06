"""Turn the prototype's dumped world (heights, splat map, static meshes, plant positions) into Godot assets.
usage: world_convert.py <dump-dir> <godot-project-dir>
The dump holds: H.bin (513x513 float32 heights, 0.5 m apart), SP.bin (512x512 RGBA splat), mesh.json + mesh.bin
(static meshes in world space with a colour per vertex), info.json (trees, bushes, places, lights)."""
import json, sys, os, struct, zlib
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
SRC, DST = sys.argv[1], sys.argv[2]
OUT = os.path.join(DST, 'world'); os.makedirs(OUT, exist_ok=True)
CELL = 32.0

class Glb:
    def __init__(s): s.bin = bytearray(); s.views = []; s.acc = []
    def add(s, arr, typ, target=None, minmax=False):
        arr = np.ascontiguousarray(arr)
        while len(s.bin) % 4: s.bin.append(0)
        v = {'buffer': 0, 'byteOffset': len(s.bin), 'byteLength': arr.nbytes}
        if target: v['target'] = target
        s.bin += arr.tobytes(); s.views.append(v)
        ct = {np.dtype('float32'): 5126, np.dtype('uint32'): 5125}[arr.dtype]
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

def write_scene(path, parts):
    """parts: name -> (pos, nrm, col or None, idx)"""
    G = Glb(); meshes = []; nodes = []
    for name, (p, n, c, i) in sorted(parts.items()):
        at = {'POSITION': G.add(p.astype(np.float32), 'VEC3', 34962, True), 'NORMAL': G.add(n.astype(np.float32), 'VEC3', 34962)}
        if c is not None:
            at['COLOR_0'] = G.add(np.concatenate([c, np.ones((len(c), 1))], 1).astype(np.float32), 'VEC4', 34962)
        meshes.append({'name': name, 'primitives': [{'attributes': at, 'indices': G.add(i.astype(np.uint32), 'SCALAR', 34963)}]})
        nodes.append({'name': name, 'mesh': len(meshes) - 1})
    G.write(path, {'scene': 0, 'scenes': [{'nodes': list(range(len(nodes)))}], 'nodes': nodes, 'meshes': meshes})

def png(path, rgba):
    h, w, _ = rgba.shape
    raw = b''.join(b'\x00' + rgba[y].tobytes() for y in range(h))
    def ch(t, d): return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
    with open(path, 'wb') as f:
        f.write(b'\x89PNG\r\n\x1a\n' + ch(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0)) + ch(b'IDAT', zlib.compress(raw, 9)) + ch(b'IEND', b''))

# ---------------------------------------------------------------- heights, splat
H = np.fromfile(os.path.join(SRC, 'H.bin'), dtype=np.float32).reshape(513, 513)      # [z, x]
H.tofile(os.path.join(OUT, 'heights.bin'))
SP = np.fromfile(os.path.join(SRC, 'SP.bin'), dtype=np.uint8).reshape(512, 512, 4)
png(os.path.join(OUT, 'splat.png'), SP)

# cobbled ground: every patch is a disc (centre, radius); the map keeps 1 at a patch's middle falling to 0 at its rim
ex = json.load(open(os.path.join(SRC, 'extra.json')))
cob = np.zeros((1024, 1024), np.float32); yy, xx = np.mgrid[0:1024, 0:1024]; wx = (xx + 0.5) * 0.25; wz = (yy + 0.5) * 0.25
for cx, r, cz, _ in ex['cob']:
    x0, x1 = max(0, int((cx - r) * 4)), min(1024, int((cx + r) * 4) + 2); z0, z1 = max(0, int((cz - r) * 4)), min(1024, int((cz + r) * 4) + 2)
    rr = np.hypot(wx[z0:z1, x0:x1] - cx, wz[z0:z1, x0:x1] - cz) / r
    cob[z0:z1, x0:x1] = np.maximum(cob[z0:z1, x0:x1], 1 - rr)
c8 = (np.clip(cob, 0, 1) * 255).astype(np.uint8); png(os.path.join(OUT, 'cobble.png'), np.stack([c8, c8, c8, np.full_like(c8, 255)], -1))

# ---------------------------------------------------------------- terrain, as the prototype draws it: rock faces pulled upright
CS = 0.5; N = 512
def hc(i, j): return H[np.clip(j, 0, N), np.clip(i, 0, N)]
jj, ii = np.mgrid[0:N + 1, 0:N + 1]
dx = (hc(ii + 1, jj) - hc(ii - 1, jj)) / (2 * CS); dz = (hc(ii, jj + 1) - hc(ii, jj - 1)) / (2 * CS); gl = np.hypot(dx, dz)
px = ii * CS; pz = jj * CS; py = H.copy()
st = gl > 0.6; ux = np.where(st, dx / np.maximum(gl, 1e-6), 0); uz = np.where(st, dz / np.maximum(gl, 1e-6), 0)
off = py - (hc(np.rint(ii + ux).astype(int), np.rint(jj + uz).astype(int)) + hc(np.rint(ii - ux).astype(int), np.rint(jj - uz).astype(int))) / 2
d = np.clip(off * 0.9, -0.32, 0.32) * st
px = px - ux * d; pz = pz - uz * d; dx = np.where(st, dx * 1.8, dx); dz = np.where(st, dz * 1.8, dz)
l = np.sqrt(dx * dx + 1 + dz * dz)
TP = np.stack([px, py, pz], -1); TN = np.stack([-dx / l, 1 / l, -dz / l], -1)
parts = {}; n = int(CELL / CS)
for cz in range(0, N, n):
    for cx in range(0, N, n):
        p = TP[cz:cz + n + 1, cx:cx + n + 1].reshape(-1, 3); nr = TN[cz:cz + n + 1, cx:cx + n + 1].reshape(-1, 3)
        a = (np.arange(n)[None, :] + np.arange(n)[:, None] * (n + 1)).reshape(-1); b = a + 1; c = a + n + 1; e = c + 1
        idx = np.stack([a, c, e, a, e, b], 1).reshape(-1)       # counter-clockwise seen from above, as glTF wants
        parts['t_%d_%d' % (cx // n, cz // n)] = (p, nr, None, idx)
write_scene(os.path.join(OUT, 'terrain.glb'), parts)

# ---------------------------------------------------------------- everything built: split by kind and by 32 m cell
recs = json.load(open(os.path.join(SRC, 'mesh.json'))); blob = np.memmap(os.path.join(SRC, 'mesh.bin'), dtype=np.uint8, mode='r')
acc = {}
for r in recs:
    o = r['off']; nv = r['nv']; ni = r['ni']
    P = np.frombuffer(blob, np.float32, nv * 3, o).reshape(-1, 3); o += nv * 12
    Nn = np.frombuffer(blob, np.float32, nv * 3, o).reshape(-1, 3); o += nv * 12
    C = np.frombuffer(blob, np.float32, nv * 3, o).reshape(-1, 3); o += nv * 12
    I = np.frombuffer(blob, np.uint32, ni, o).reshape(-1, 3)
    if r['flip']: I = I[:, ::-1]              # mirrored instances come out inside-out
    cen = P[I].mean(1); cell = np.clip((cen[:, [0, 2]] // CELL).astype(int), 0, 7)
    key = cell[:, 0] + cell[:, 1] * 8
    for k in np.unique(key):
        tri = I[key == k]; u, inv = np.unique(tri, return_inverse=True)
        acc.setdefault((r['kind'], int(k)), []).append((P[u], Nn[u], np.clip(C[u], 0, 1), inv.reshape(-1, 3)))
parts = {}
for (kind, k), lst in acc.items():
    base = 0; ps = []; ns = []; cs = []; isx = []
    for p, nn, c, i in lst: ps.append(p); ns.append(nn); cs.append(c); isx.append(i + base); base += len(p)
    parts['%s_%d_%d' % (kind, k % 8, k // 8)] = (np.concatenate(ps), np.concatenate(ns), np.concatenate(cs), np.concatenate(isx).reshape(-1))
write_scene(os.path.join(OUT, 'static.glb'), parts)

# ---------------------------------------------------------------- places, plants, lights
info = json.load(open(os.path.join(SRC, 'info.json'))); w = info['world']
r3 = lambda a: [round(float(v), 3) for v in a]
bush = np.array(w['lookBush']).reshape(-1, 5)
out = {'water': w['WATER'], 'start': w['start'], 'pond': w['pond'], 'arena': w['arena'], 'camp': w['camp'], 'train': w['train'], 'ruin': w['ruin'],
       'knoll': w['knoll'], 'square': w['SQ'], 'river': w['river'], 'paths': w['paths'], 'bridge': w['bridge'], 'shrines': [{k: s[k] for k in ('id', 'x', 'z', 'name')} for s in w['shrines']],
       'chests': w['chests'], 'camps': w['camps'], 'houses': w['layout'], 'enemies': [r3([e['x'], e['z']]) for e in w['enemies']],
       'fires': [r3([f['x'], f['y'], f['z'], (f['color'] >> 16) / 255, (f['color'] >> 8 & 255) / 255, (f['color'] & 255) / 255, f['power'], f['radius']]) for f in w['fires']],
       'colliders': [r3([c['x'], c['z'], c['r']]) for c in w['colliders']],
       'trees': [r3(t) for t in info['trees']], 'bushes': [r3(b[:4]) for b in bush],
       'sun_dir': r3([info['env']['sunDir'][k] for k in 'xyz'])}
json.dump(out, open(os.path.join(OUT, 'world.json'), 'w'), separators=(',', ':'))
for f in sorted(os.listdir(OUT)): print(f, os.path.getsize(os.path.join(OUT, f)))

# ---------------------------------------------------------------- creatures (rest pose, colour per vertex; alpha 1 = glows, unlit)
import base64
en = json.load(open(os.path.join(SRC, 'enemies.json'))); ED = os.path.join(DST, 'assets', 'enemies'); os.makedirs(ED, exist_ok=True)
for name, m in en['models'].items():
    f = lambda k, t: np.frombuffer(base64.b64decode(m[k]), dtype=t)
    G = Glb(); P = f('P', np.float32).reshape(-1, 3); at = {'POSITION': G.add(P, 'VEC3', 34962, True), 'NORMAL': G.add(f('N', np.float32).reshape(-1, 3), 'VEC3', 34962),
        'COLOR_0': G.add(np.clip(f('C', np.float32), 0, 1).reshape(-1, 4), 'VEC4', 34962)}
    G.write(os.path.join(ED, name + '.glb'), {'scene': 0, 'scenes': [{'nodes': [0]}], 'nodes': [{'name': name, 'mesh': 0}],
        'meshes': [{'name': name, 'primitives': [{'attributes': at, 'indices': G.add(f('I', np.uint32), 'SCALAR', 34963)}]}]})
    print(name, len(P), P.min(0).round(2), P.max(0).round(2))
out['enemies'] = en['enemies']      # [type, x, z, hp, camp]
json.dump(out, open(os.path.join(OUT, 'world.json'), 'w'), separators=(',', ':'))
