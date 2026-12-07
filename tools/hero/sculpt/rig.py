"""Joints for the hero: the game moves its hero by turning named joints (body, hips, chest, head, shR/armR/elR, legL/knL, ...),
so the new model gets joints with the same names and the game's moves work on it as they are.

  skin    - one skin; every point follows the joints nearest to it *through the body* (distances are walked through a
            grid of cubes filling the figure, so a hand never sticks to the hip it hangs beside)
  rules   - hair and face follow the head only; the scarf follows the chest; its two tails follow two chains of four links
            (the game already swings such chains); pouches and belt never follow an arm
  extras  - the greatsword and the gauntlet coal are taken over from the old hero file as they are

Run: python3 rig.py <hero_low.glb> <hero_low_src.npz> <old assets/rigs/hero.glb> <out.glb> [check picture or -] [cubes tall]

With a number of cubes the figure is cast into cubes first (that many to its height): every cube takes the colour most of the
model's surface inside it has and follows one joint only, so cubes stay cubes when the hero moves."""
import sys, json, struct
import numpy as np
from scipy import ndimage as ndi
from scipy import sparse
from scipy.sparse import csgraph
from scipy.spatial import cKDTree

SRC, META, OLD, OUT = sys.argv[1:5]
S = 2.2                                                                   # game units per hero height

def read_glb(path):
    b = open(path, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; J = json.loads(b[20:20 + n]); o = 20 + n; BIN = bytes(b[o + 8:])
    def acc(i):
        a = J["accessors"][i]; bv = J["bufferViews"][a["bufferView"]]; dt = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}[a["componentType"]]
        k = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]; st = bv.get("byteStride", 0); off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
        if st and st != np.dtype(dt).itemsize * k:
            return np.stack([np.frombuffer(BIN, dt, k, off + st * r) for r in range(a["count"])])
        return np.frombuffer(BIN, dt, a["count"] * k, off).reshape(-1, k)
    return J, BIN, acc

J, BIN, acc = read_glb(SRC)
pr = J["meshes"][0]["primitives"]; assert len(pr) == 1, len(pr); pr = pr[0]
GP = acc(pr["attributes"]["POSITION"]).astype(np.float64); GN = acc(pr["attributes"]["NORMAL"]).astype(np.float64); GUV = acc(pr["attributes"]["TEXCOORD_0"]).astype(np.float64)
IDX = acc(pr["indices"]).reshape(-1, 3).astype(np.int64)
for nd in J["nodes"]:
    assert "matrix" not in nd and "rotation" not in nd and "scale" not in nd and not any(nd.get("translation", [0, 0, 0])), nd
iv = J["bufferViews"][J["images"][0]["bufferView"]]; PNG = BIN[iv.get("byteOffset", 0):iv.get("byteOffset", 0) + iv["byteLength"]]
P = np.stack([GP[:, 0], -GP[:, 2], GP[:, 1]], 1)                           # our working frame: x = hero's left, y = back, z = up
m = np.load(META); tree = cKDTree(m["P"]); _, near = tree.query(P, workers=-1); vc = m["vc"][near].astype(int); piece = m["L"][near]
print("points", len(P), "triangles", len(IDX))

# ------------------------------------------------------------------ joints (measured on the model; z up, in hero heights)
def mir(p): return (-p[0], p[1], p[2])
SH, EL, HAND = (0.115, -0.02, 0.635), (0.155, -0.02, 0.53), (0.232, -0.04, 0.36)
HIP, KNEE, ANK, TOE = (0.06, -0.04, 0.39), (0.086, -0.043, 0.24), (0.108, -0.026, 0.10), (0.127, -0.085, 0.02)
def tailB(z): return (-0.008, 0.065 + (0.66 - z) * 0.47, z)
def tailA(z): return (0.079 + (0.64 - z) * 0.44, 0.064 + (0.64 - z) * 0.40, z)
B = {}                                                                    # name -> (parent, pivot, bone segments or None)
B["body"] = (None, (0, 0, 0), None)
B["hips"] = ("body", (0, -0.04, 0.42), [((0, -0.04, 0.37), (0, -0.04, 0.47)), ((-0.05, -0.04, 0.40), (0.05, -0.04, 0.40))])
B["chest"] = ("hips", (0, -0.035, 0.49), [((0, -0.035, 0.49), (0, -0.02, 0.69)), ((-0.085, -0.02, 0.62), (0.085, -0.02, 0.62)), ((-0.06, -0.03, 0.53), (0.06, -0.03, 0.53))])
B["head"] = ("chest", (0, -0.02, 0.705), [((0, -0.03, 0.72), (0, -0.02, 0.92))])
for sd, f in (("L", lambda p: p), ("R", mir)):
    B["leg" + sd] = ("hips", f(HIP), [(f(HIP), f(KNEE))]); B["kn" + sd] = ("leg" + sd, f(KNEE), [(f(KNEE), f(ANK)), (f(ANK), f(TOE))])
    B["sh" + sd] = ("chest", f(SH), None); B["arm" + sd] = ("sh" + sd, f(SH), [(f(SH), f(EL))]); B["el" + sd] = ("arm" + sd, f(EL), [(f(EL), f(HAND))])
zb = [0.66, 0.615, 0.57, 0.525, 0.49]; za = [0.66, 0.58, 0.50, 0.42, 0.35]
for i in range(4):
    B["n%d" % (60 + i)] = ("chest" if i == 0 else "n%d" % (59 + i), tailB(zb[i]), [(tailB(zb[i]), tailB(zb[i + 1]))])
    B["n%d" % (70 + i)] = ("chest" if i == 0 else "n%d" % (69 + i), tailA(za[i]), [(tailA(za[i]), tailA(za[i + 1]))])
B["sword"] = ("elR", mir((0.228, -0.045, 0.375)), None); B["core"] = ("elL", (0.222, -0.045, 0.445), None)
NAMES = list(B); SKIN = [n for n in NAMES if B[n][2]]; CH_B = ["n60", "n61", "n62", "n63"]; CH_A = ["n70", "n71", "n72", "n73"]

# ------------------------------------------------------------------ the figure as a grid of cubes, and walking distances through it
N = 128; lo = P.min(0) - 0.02; G = np.ceil((P.max(0) + 0.02 - lo) * N).astype(int) + 1
def cell(q): return np.clip(np.floor((np.asarray(q) - lo) * N).astype(int), 0, G - 1)
tri = P[IDX]; r = np.random.default_rng(0); pts = [P]
for _ in range(6):                                                         # sprinkle points over the triangles so the shell has no holes
    u = r.random((len(tri), 2)); f = u.sum(1) > 1; u[f] = 1 - u[f]; pts.append(tri[:, 0] + u[:, :1] * (tri[:, 1] - tri[:, 0]) + u[:, 1:] * (tri[:, 2] - tri[:, 0]))
c = cell(np.concatenate(pts)); shell = np.zeros(G, bool); shell[c[:, 0], c[:, 1], c[:, 2]] = True
fx = np.stack([ndi.binary_fill_holes(shell[i]) for i in range(G[0])], 0); fy = np.stack([ndi.binary_fill_holes(shell[:, i]) for i in range(G[1])], 1); fz = np.stack([ndi.binary_fill_holes(shell[:, :, i]) for i in range(G[2])], 2)
solid = shell | ndi.binary_fill_holes(shell) | ((fx.astype(int) + fy + fz) >= 2)
solid = ndi.binary_dilation(solid)                                         # one cube of fat: thin cloth stays connected
ids = -np.ones(G, int); ids[solid] = np.arange(solid.sum()); nn = int(solid.sum()); rows = []; cols = []; ws = []
X, Y, Z = np.where(solid)
for dx in (-1, 0, 1):
    for dy in (-1, 0, 1):
        for dz in (-1, 0, 1):
            if (dx, dy, dz) <= (0, 0, 0): continue
            x2, y2, z2 = X + dx, Y + dy, Z + dz; ok = (x2 >= 0) & (y2 >= 0) & (z2 >= 0) & (x2 < G[0]) & (y2 < G[1]) & (z2 < G[2])
            j = np.full(len(X), -1); j[ok] = ids[x2[ok], y2[ok], z2[ok]]; ok = j >= 0
            rows.append(ids[X[ok], Y[ok], Z[ok]]); cols.append(j[ok]); ws.append(np.full(ok.sum(), np.sqrt(dx * dx + dy * dy + dz * dz) / N))
A = sparse.coo_matrix((np.concatenate(ws), (np.concatenate(rows), np.concatenate(cols))), shape=(nn, nn)).tocsr(); A = A + A.T
ctree = cKDTree(np.stack([X, Y, Z], 1)); print("cubes", nn)
def seg_dist(q, a, b):
    a = np.asarray(a, float); b = np.asarray(b, float); ab = b - a; t = np.clip(((q - a) @ ab) / (ab @ ab), 0, 1); return np.linalg.norm(q - (a + t[:, None] * ab), axis=1)
D = np.zeros((len(SKIN), nn))
for k, nm in enumerate(SKIN):
    seeds = []
    for a, b in B[nm][2]:
        q = np.asarray(a) + np.linspace(0, 1, 40)[:, None] * (np.asarray(b) - np.asarray(a)); _, j = ctree.query((q - lo) * N - 0.5); seeds.append(j)
    D[k] = csgraph.dijkstra(A, directed=False, indices=np.unique(np.concatenate(seeds)), min_only=True)
vcell = cell(P); _, vj = ctree.query(vcell); DV = D[:, vj].T                 # walking distance from every point to every bone
DV = np.where(np.isfinite(DV), DV, 9.0) + 0.004

NSMOOTH = 16
# ------------------------------------------------------------------ who may follow what
si = {n: i for i, n in enumerate(SKIN)}; allow = np.ones((len(P), len(SKIN)), bool)
chain = np.array([n in CH_A or n in CH_B for n in SKIN]); allow[:, chain] = False
x, y, z = P.T; RED, DARK, BROWN, STEEL = 2, 3, 4, 5
head_only = (vc == 0) | ((z > 0.715) & np.isin(vc, [1, 7])) | ((z > 0.74) & (vc != RED))
allow[head_only] = False; allow[head_only, si["head"]] = True
tailA_v = (vc == RED) & (y > 0.05) & (x > 0.045) & (z < 0.665); tailB_v = (vc == RED) & (y > 0.05) & (np.abs(x + 0.008) <= 0.053) & (z > 0.47) & (z < 0.665) & ~tailA_v
tailA_v |= (vc == RED) & (y > 0.10) & (z < 0.40)
for tv, names in ((tailA_v, CH_A), (tailB_v, CH_B)):
    allow[tv] = False; allow[tv, si["chest"]] = True
    for n in names: allow[tv, si[n]] = True
scarf = (vc == RED) & (z > 0.60) & ~tailA_v & ~tailB_v
allow[scarf] = False; allow[scarf, si["chest"]] = True
arm_cols = np.array([n[:3] in ("arm",) or n[:2] == "el" for n in SKIN])
for sd, f in (("L", lambda p: p), ("R", mir)):                             # arms only reach what lies along the arm
    dcap = np.minimum(seg_dist(P, f(SH), f(EL)) - 0.085, seg_dist(P, f(EL), f(HAND)) - 0.062)
    out = (dcap > 0) | (piece == 47) | ((vc == BROWN) & (np.abs(x) < 0.165) & (z < 0.48))
    allow[np.ix_(out, [si["arm" + sd], si["el" + sd]])] = False
    leg_out = (x < 0) if sd == "L" else (x > 0); allow[np.ix_(leg_out & (np.abs(x) > 0.015), [si["leg" + sd], si["kn" + sd]])] = False
leg_cols = np.array([n[:3] == "leg" or n[:2] == "kn" for n in SKIN]); allow[np.ix_(z > 0.50, np.where(leg_cols)[0])] = False
Wt = np.where(allow, (DV.min(1, keepdims=True) / DV) ** 0, 0.0)
dm = np.where(allow, DV, np.inf).min(1, keepdims=True); Wt = np.where(allow, (dm / DV) ** 6, 0.0)
tab = (vc == RED) & (z < 0.37) & ~tailA_v                                   # the torn cloth at the waist: mostly the hips, a little the leg beside it
Wt[tab] = 0; Wt[tab, si["hips"]] = 0.7; Wt[tab & (x >= 0), si["legL"]] = 0.3; Wt[tab & (x < 0), si["legR"]] = 0.3
Wt /= Wt.sum(1, keepdims=True)
# even the weights out a little along the surface (not across the fixed groups)
E = np.concatenate([IDX[:, [0, 1]], IDX[:, [1, 2]], IDX[:, [2, 0]]]); E = np.concatenate([E, E[:, ::-1]])
key = np.round(P * 5000).astype(np.int64); _, weld = np.unique(key, axis=0, return_inverse=True); weld = weld.ravel()
Aw = sparse.coo_matrix((np.ones(len(E)), (weld[E[:, 0]], weld[E[:, 1]])), shape=(weld.max() + 1, weld.max() + 1)).tocsr(); Aw.data[:] = 1
deg = np.asarray(Aw.sum(1)).ravel(); deg[deg == 0] = 1; fixed = head_only | scarf | tab
for _ in range(3):
    Ww = np.zeros((weld.max() + 1, len(SKIN))); np.add.at(Ww, weld, Wt); cnt = np.bincount(weld, minlength=weld.max() + 1)[:, None]; Ww /= cnt
    sm = (0.5 * Ww + 0.5 * (Aw @ Ww) / deg[:, None])[weld]; sm = np.where(allow, sm, 0); sm /= np.maximum(sm.sum(1, keepdims=True), 1e-9)
    Wt = np.where(fixed[:, None], Wt, sm)
# shading normals: evened out, so light falls on the figure in broad bands (the fine surface stays in the picture);
# the hair leans on a ball round the head, and the face plate is one flat tone
tn = np.cross(P[IDX[:, 1]] - P[IDX[:, 0]], P[IDX[:, 2]] - P[IDX[:, 0]]); Nw = np.zeros((weld.max() + 1, 3))
for k in range(3): np.add.at(Nw, weld[IDX[:, k]], tn)
def unit(v): return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)
Nw = unit(Nw)
for _ in range(NSMOOTH): Nw = unit(0.5 * Nw + 0.5 * (Aw @ Nw) / deg[:, None])
SN = Nw[weld]; hair = vc == 0
SN[hair] = unit(0.55 * SN[hair] + 0.45 * unit(P[hair] - np.array([0.0, 0.0, 0.83])))
plate = (GUV[:, 1] > 0.872) & (GUV[:, 0] < 0.252); SN[plate | ((vc == 1) & (z > 0.69))] = unit(np.array([0.0, -0.55, 0.83]))      # ... and the skin round it, so the plate's rim does not show
print("face plate points", int(plate.sum()), "normals agree with the model's own:", round(float(((SN * np.stack([GN[:, 0], -GN[:, 2], GN[:, 1]], 1)).sum(1) > 0).mean()), 3))
GN = np.stack([SN[:, 0], SN[:, 2], -SN[:, 1]], 1)
top = np.argsort(-Wt, 1)[:, :4]; tw = np.take_along_axis(Wt, top, 1); tw[tw < 0.02] = 0; tw /= tw.sum(1, keepdims=True)
print("points with 1/2/3/4 joints:", [(np.count_nonzero(tw > 0, axis=1) == k).sum() for k in (1, 2, 3, 4)])

# ------------------------------------------------------------------ the cube figure (optional)
CUBES = int(sys.argv[6]) if len(sys.argv) > 6 else 0
if CUBES:
    import io
    from PIL import Image
    N = CUBES; tex = np.asarray(Image.open(io.BytesIO(PNG)).convert("RGB")).astype(np.float64); TS = tex.shape[0]; rng = np.random.default_rng(7)
    A, Bv, Cv = P[IDX[:, 0]], P[IDX[:, 1]], P[IDX[:, 2]]; area = 0.5 * np.linalg.norm(np.cross(Bv - A, Cv - A), axis=1)
    ns = np.maximum(1, np.round(area * N * N * 48)).astype(int); ti = np.repeat(np.arange(len(IDX)), ns)                       # about 48 samples for every cube face of surface
    r1 = np.sqrt(rng.random(len(ti))); r2 = rng.random(len(ti)); bc = np.stack([1 - r1, r1 * (1 - r2), r1 * r2], 1)
    Q = (bc[:, :, None] * P[IDX[ti]]).sum(1); uvq = (bc[:, :, None] * GUV[IDX[ti]]).sum(1)
    col = tex[np.clip((uvq[:, 1] * TS).astype(int), 0, TS - 1), np.clip((uvq[:, 0] * TS).astype(int), 0, TS - 1)]
    sbone = top[IDX[ti, bc.argmax(1)], 0]; tplate = plate[IDX].all(1)[ti]; tskin = (vc[IDX] == 1).any(1)[ti]
    keep = ~(tskin & ~tplate & (np.abs(Q[:, 0]) < 0.080) & (Q[:, 2] > 0.698) & (Q[:, 2] < 0.802) & (Q[:, 1] < -0.03))          # behind the face plate lies the old face: not part of the cast
    scls = vc[IDX[ti, bc.argmax(1)]]; snrm = SN[IDX[ti, bc.argmax(1)]]
    Q, col, sbone, scls, snrm = Q[keep], col[keep], sbone[keep], scls[keep], snrm[keep]
    GXc = int(np.ceil(np.abs(Q[:, 0]).max() * N)) + 2; GYc = int(np.ceil(np.abs(Q[:, 1]).max() * N)) + 2; GZc = int(np.ceil(Q[:, 2].max() * N)) + 2; shp = (2 * GXc, 2 * GYc, GZc)
    ci = np.floor(Q * N).astype(int) + [GXc, GYc, 0]; ci[:, 2] = np.clip(ci[:, 2], 0, GZc - 1); flat = np.ravel_multi_index(ci.T, shp)
    def most(flat, key):                                                   # for every cube: the commonest key among its samples, and which samples have it
        u, inv, cnt = np.unique(flat.astype(np.int64) * 65536 + key, return_inverse=True, return_counts=True); cell = u // 65536
        order = np.lexsort((cnt, cell)); last = np.r_[cell[order][1:] != cell[order][:-1], True]; win = order[last]
        return cell[win], u[win] % 65536, np.isin(inv, win), cnt
    qk = (col[:, 0].astype(int) // 16) * 256 + (col[:, 1].astype(int) // 16) * 16 + col[:, 2].astype(int) // 16
    cells, _, isw, _ = most(flat, qk); tot = np.bincount(flat, minlength=np.prod(shp))
    csum = np.stack([np.bincount(flat[isw], col[isw, k], np.prod(shp)) for k in range(3)], 1); cn = np.bincount(flat[isw], minlength=np.prod(shp))
    ccol = np.zeros((np.prod(shp), 3)); ccol[cn > 0] = csum[cn > 0] / cn[cn > 0][:, None]
    bcell, bkey, _, _ = most(flat, sbone); cbone = np.zeros(np.prod(shp), int); cbone[bcell] = bkey
    occ = (tot >= 3).reshape(shp); solid = ndi.binary_fill_holes(occ)
    idxn = ndi.distance_transform_edt(~occ, return_distances=False, return_indices=True); near = np.ravel_multi_index(idxn, shp)
    ccol = ccol[near.ravel()].reshape(shp + (3,)); cbone = cbone[near.ravel()].reshape(shp)
    kc, kk, _, _ = most(flat, scls); ccls = np.zeros(np.prod(shp), int); ccls[kc] = kk; ccls = ccls[near.ravel()].reshape(shp)
    cnrm = np.stack([np.bincount(flat, snrm[:, k], np.prod(shp)) for k in range(3)], 1)[near.ravel()].reshape(shp + (3,))
    # the eyes are set by hand, two cubes wide and two tall: a dark lid over a brown iris (a cast alone blurs them away)
    i0 = int(round(0.0335 * N)) - 1; kt = int(np.floor(0.773 * N)); jmax = int(GYc - 0.03 * N)
    for cols in ((GXc + i0, GXc + i0 + 1), (GXc - i0 - 2, GXc - i0 - 1)):
        for i in cols:
            for k, c in ((kt, (34, 18, 22)), (kt - 1, (168, 78, 40))):
                for j in range(jmax):
                    if not solid[i, j, k]: continue
                    if ccls[i, j, k] == 0: solid[i, j, k] = False; continue          # a lock of hair in front of the eye: gone
                    ccol[i, j, k] = c; break
    pal, pidx = np.unique(np.round(ccol[solid]).astype(np.uint8), axis=0, return_inverse=True); PW = 128; PH = int(np.ceil(len(pal) / PW))
    pimg = np.zeros((PH * PW, 3), np.uint8); pimg[:len(pal)] = pal; buf = io.BytesIO(); Image.fromarray(pimg.reshape(PH, PW, 3)).save(buf, "PNG"); PNG = buf.getvalue()
    pgrid = np.zeros(shp, int); pgrid[solid] = pidx.ravel(); sp = np.pad(solid, 1); bp = np.pad(cbone, 1, constant_values=-1)
    VP, VNn, VUV, VB, VI = [], [], [], [], []
    for ax in range(3):
        for sg in (1, -1):
            nb = np.roll(sp, -sg, ax)[1:-1, 1:-1, 1:-1]; nbb = np.roll(bp, -sg, ax)[1:-1, 1:-1, 1:-1]
            show = solid & (~nb | (nbb != cbone)); c = np.argwhere(show).astype(np.float64); u_, v_ = (ax + 1) % 3, (ax + 2) % 3
            quad = np.repeat(c[:, None, :], 4, 1); quad[:, :, ax] += (1 if sg > 0 else 0)
            offs = [(0, 0), (1, 0), (1, 1), (0, 1)] if sg > 0 else [(0, 0), (0, 1), (1, 1), (1, 0)]
            for k, (a_, b_) in enumerate(offs): quad[:, k, u_] += a_; quad[:, k, v_] += b_
            nn = np.zeros(3); nn[ax] = sg; base = sum(len(v) for v in VP); m_ = len(c)
            VP.append(((quad - [GXc, GYc, 0]) / N).reshape(-1, 3)); VNn.append(np.repeat(unit(0.7 * unit(cnrm[show]) + 0.3 * nn), 4, 0))      # mostly the figure's own roundness, a little of the cube's face
            pi = pgrid[show]; VUV.append(np.repeat(np.stack([(pi % PW + 0.5) / PW, (pi // PW + 0.5) / PH], 1), 4, 0)); VB.append(np.repeat(cbone[show], 4))
            q0 = base + np.arange(m_) * 4; VI.append(np.stack([q0, q0 + 1, q0 + 2, q0, q0 + 2, q0 + 3], 1).reshape(-1, 3))
    P = np.concatenate(VP); SN = np.concatenate(VNn); GN = np.stack([SN[:, 0], SN[:, 2], -SN[:, 1]], 1); GUV = np.concatenate(VUV); IDX = np.concatenate(VI)
    top = np.zeros((len(P), 4), int); top[:, 0] = np.concatenate(VB); tw = np.zeros((len(P), 4)); tw[:, 0] = 1
    print("cubes", N, "tall:", int(solid.sum()), "cubes,", len(IDX), "triangles,", len(pal), "colours")
# ------------------------------------------------------------------ write the file (y up, front +z, as the game's rigs are)
def gl(p): p = np.asarray(p, float); return np.stack([p[..., 0], p[..., 2], -p[..., 1]], -1) * S
class Glb:
    def __init__(s): s.bin = bytearray(); s.views = []; s.acc = []
    def raw(s, data):
        while len(s.bin) % 4: s.bin.append(0)
        s.views.append({"buffer": 0, "byteOffset": len(s.bin), "byteLength": len(data)}); s.bin += data; return len(s.views) - 1
    def add(s, arr, typ, target=None, minmax=False):
        arr = np.ascontiguousarray(arr); v = s.raw(arr.tobytes())
        if target: s.views[v]["target"] = target
        ct = {"float32": 5126, "uint32": 5125, "uint16": 5123, "uint8": 5121}[arr.dtype.name]; n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[typ]
        a = {"bufferView": v, "componentType": ct, "count": arr.size // n, "type": typ}
        if minmax: q = arr.reshape(-1, n); a["min"] = q.min(0).tolist(); a["max"] = q.max(0).tolist()
        s.acc.append(a); return len(s.acc) - 1
g = Glb(); nodes = []; idx = {}
def node(name, **kw): nodes.append({"name": name, **kw}); return len(nodes) - 1
wp = {n: np.array(B[n][1], float) for n in NAMES}
def local(n): return (gl(wp[n]) - (gl(wp[B[n][0]]) if B[n][0] else 0)).tolist()
root = node("root", children=[])
for n in NAMES:                                                            # the joints the game turns
    idx[n] = node(n, translation=local(n))
    if B[n][0]: nodes[idx[B[n][0]]].setdefault("children", []).append(idx[n])
nodes[root]["children"].append(idx["body"])
jn = {}                                                                    # the same joints again as the bones of the skin
JN = ["body", "hips", "chest", "head", "legL", "knL", "legR", "knR", "shL", "armL", "elL", "shR", "armR", "elR"] + CH_B + CH_A
for n in JN:
    jn[n] = node("b_" + n, translation=local(n))
    if n != "body": nodes[jn[B[n][0]]].setdefault("children", []).append(jn[n])
nodes[root]["children"].append(jn["body"])
jmap = np.array([JN.index(n) for n in SKIN]); ibm = np.tile(np.eye(4, dtype=np.float32), (len(JN), 1, 1))
for i, n in enumerate(JN): ibm[i, 3, :3] = -gl(wp[n])                      # column-major: translation in the last column
mesh = {"primitives": [{"attributes": {"POSITION": g.add(gl(P).astype(np.float32), "VEC3", 34962, True), "NORMAL": g.add(np.stack([GN[:, 0], GN[:, 1], GN[:, 2]], 1).astype(np.float32), "VEC3", 34962),
        "TEXCOORD_0": g.add(GUV.astype(np.float32), "VEC2", 34962), "JOINTS_0": g.add(jmap[top].astype(np.uint8), "VEC4", 34962), "WEIGHTS_0": g.add(tw.astype(np.float32), "VEC4", 34962)},
        "indices": g.add(IDX.astype(np.uint32).ravel(), "SCALAR", 34963), "material": 0}], "name": "hero"}
meshes = [mesh]; skin_node = node("skin", mesh=0, skin=0); nodes[root]["children"].append(skin_node)
skins = [{"joints": [jn[n] for n in JN], "inverseBindMatrices": g.add(ibm.reshape(-1, 16), "MAT4"), "skeleton": jn["body"]}]
img = g.raw(PNG)
# the sword and the coal from the old hero
OJ, OBIN, oacc = read_glb(OLD); on = {nd.get("name"): i for i, nd in enumerate(OJ["nodes"])}
def take(old_name, parent, new_name, offset=(0, 0, 0)):
    om = OJ["meshes"][OJ["nodes"][on[old_name]]["mesh"]]; prims = []
    for p in om["primitives"]:
        at = {k: g.add(oacc(v).astype(np.float32), {1: "SCALAR", 2: "VEC2", 3: "VEC3", 4: "VEC4"}[oacc(v).shape[1]], 34962, k == "POSITION") for k, v in p["attributes"].items()}
        prims.append({"attributes": at, "indices": g.add(oacc(p["indices"]).astype(np.uint32).ravel(), "SCALAR", 34963)})
    meshes.append({"primitives": prims, "name": new_name}); i = node(new_name, mesh=len(meshes) - 1, translation=list(offset)); nodes[parent].setdefault("children", []).append(i)
blade = [c for c in OJ["nodes"][on["sword"]]["children"] if "mesh" in OJ["nodes"][c] and OJ["nodes"][c].get("name") != "edge"][0]
take(OJ["nodes"][blade]["name"], idx["sword"], "n28"); take("edge", idx["sword"], "edge")
cm = OJ["meshes"][OJ["nodes"][on["core"]]["mesh"]]; nodes[idx["core"]]["mesh"] = len(meshes)
CORE = np.array([0.55, 0.5, 0.42])                                         # the coal is a small gem on the bracer here, not the block the first hero's gauntlet held
meshes.append({"primitives": [{"attributes": {k: g.add((oacc(v) * (CORE if k == "POSITION" else 1)).astype(np.float32), {3: "VEC3", 4: "VEC4"}[oacc(v).shape[1]], 34962, k == "POSITION") for k, v in p["attributes"].items()},
                               "indices": g.add(oacc(p["indices"]).astype(np.uint32).ravel(), "SCALAR", 34963)} for p in cm["primitives"]], "name": "core"})
doc = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [root]}], "nodes": nodes, "meshes": meshes, "skins": skins,
       "materials": [{"name": "hero", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0, "roughnessFactor": 1}}],
       "textures": [{"source": 0, "sampler": 0}], "samplers": [{"magFilter": 9728, "minFilter": 9728}], "images": [{"bufferView": img, "mimeType": "image/png"}]}
while len(g.bin) % 4: g.bin.append(0)
doc.update({"buffers": [{"byteLength": len(g.bin)}], "bufferViews": g.views, "accessors": g.acc})
js = json.dumps(doc, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4)
with open(OUT, "wb") as f:
    f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(g.bin))); f.write(struct.pack("<II", len(js), 0x4E4F534A)); f.write(js); f.write(struct.pack("<II", len(g.bin), 0x004E4942)); f.write(g.bin)
print("saved", OUT, len(js) + len(g.bin), "bytes")

# ------------------------------------------------------------------ check picture: who follows whom, and a pose bent by hand
if len(sys.argv) > 5 and sys.argv[5] != "-" and not CUBES:
    from PIL import Image
    rng = np.random.default_rng(5); pal = rng.integers(60, 255, (len(SKIN), 3)).astype(float); colr = (Wt[:, :, None] * pal[None]).sum(1)
    def rot(ax, a):
        c, s_ = np.cos(a), np.sin(a); return np.array({"x": [[1, 0, 0], [0, c, -s_], [0, s_, c]], "y": [[c, 0, s_], [0, 1, 0], [-s_, 0, c]], "z": [[c, -s_, 0], [s_, c, 0], [0, 0, 1]]}[ax])
    def posed(pose):                                                       # pose: joint -> rotation matrix in the game's frame
        M = {}
        for n in JN:
            R = pose.get(n, np.eye(3)); T = np.eye(4); T[:3, :3] = R; T[:3, 3] = np.array(local(n)); M[n] = (M[B[n][0]] @ T) if n != "body" else T
        Q = gl(P); out = np.zeros_like(Q)
        for k, n in enumerate(SKIN):
            Mi = M[n].copy(); bind = np.eye(4); bind[:3, 3] = -gl(wp[n]); F = Mi @ bind; out += Wt[:, k:k + 1] * (Q @ F[:3, :3].T + F[:3, 3])
        return out
    def splat(Q, view, colour):
        HH = 560; h = Q[:, 0] if view == "front" else Q[:, 2]; dep = -Q[:, 2] if view == "front" else Q[:, 0]
        Wd = 420; u = np.clip((h / S * HH * 0.9 + Wd / 2).astype(int), 0, Wd - 1); v = np.clip(((1.05 - Q[:, 1] / S) * HH * 0.9).astype(int), 0, HH - 1)
        img_ = np.zeros((HH, Wd, 3), np.uint8); o = np.argsort(-dep)
        for a in (0, 1):
            for b in (0, 1): img_[np.clip(v[o] + a, 0, HH - 1), np.clip(u[o] + b, 0, Wd - 1)] = colour[o]
        return img_
    tri_p = np.concatenate([np.arange(len(P))]); dense_i = np.concatenate([IDX[:, 0], IDX[:, 1], IDX[:, 2]])
    def dense(Q):                                                          # points plus triangle middles, so the splat has no holes
        return np.concatenate([Q, Q[IDX].mean(1), (Q[IDX[:, 0]] + Q[IDX[:, 1]]) / 2, (Q[IDX[:, 1]] + Q[IDX[:, 2]]) / 2]), None
    def dc(c): return np.concatenate([c, c[IDX[:, 0]], c[IDX[:, 0]], c[IDX[:, 1]]])
    tex = np.asarray(Image.open(__import__("io").BytesIO(PNG)).convert("RGB")).astype(float); tc = tex[np.clip((GUV[:, 1] * tex.shape[0]).astype(int), 0, tex.shape[0] - 1), np.clip((GUV[:, 0] * tex.shape[1]).astype(int), 0, tex.shape[1] - 1)]
    walk = {"legL": rot("x", -0.7), "knL": rot("x", 0.9), "legR": rot("x", 0.6), "knR": rot("x", 0.3), "armL": rot("x", 0.6), "elL": rot("x", -0.5), "armR": rot("x", -0.7), "elR": rot("x", -0.9), "chest": rot("y", 0.25), "head": rot("y", -0.2),
            "n60": rot("x", 0.6), "n61": rot("x", 0.3), "n70": rot("x", 0.6), "n71": rot("x", 0.3), "n72": rot("x", 0.3)}
    raise_ = {"armR": rot("z", -1.9) , "elR": rot("x", -0.4), "armL": rot("z", 0.9), "legL": rot("z", 0.35), "chest": rot("x", 0.2), "head": rot("x", -0.3)}
    tiles = [splat(dense(gl(P))[0], "front", dc(colr)), splat(dense(gl(P))[0], "side", dc(colr))]
    for ps in (walk, raise_):
        Q = dense(posed(ps))[0]; tiles += [splat(Q, "front", dc(tc)), splat(Q, "side", dc(tc))]
    Image.fromarray(np.concatenate(tiles, 1)).save(sys.argv[5]); print("check picture", sys.argv[5])
