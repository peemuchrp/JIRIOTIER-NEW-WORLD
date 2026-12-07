import sys, numpy as np
from PIL import Image
from scipy import sparse
from scipy.sparse import csgraph
d = np.load(sys.argv[1]); P = d["V"].astype(np.float64); F = d["F"].astype(np.int64); VN = np.load(sys.argv[1].replace(".npz", "_vn.npy")).astype(np.float64)
T = float(sys.argv[3]); SM = int(sys.argv[4]); MINSZ = int(sys.argv[5])
n = len(P)
# weld duplicate positions (exporters split vertices at seams)
key = np.round(P * 200000).astype(np.int64); _, inv = np.unique(key, axis=0, return_inverse=True); inv = inv.ravel()
print("verts", n, "welded", inv.max() + 1)
m = inv.max() + 1; Pw = np.zeros((m, 3)); Pw[inv] = P; Nw = np.zeros((m, 3)); np.add.at(Nw, inv, VN); Nw /= np.linalg.norm(Nw, axis=1, keepdims=True) + 1e-12
Fw = inv[F]
E = np.concatenate([Fw[:, [0, 1]], Fw[:, [1, 2]], Fw[:, [2, 0]]]); E = np.concatenate([E, E[:, ::-1]])
A = sparse.coo_matrix((np.ones(len(E)), (E[:, 0], E[:, 1])), shape=(m, m)).tocsr(); A.data[:] = 1
deg = np.asarray(A.sum(1)).ravel(); deg[deg == 0] = 1; D = sparse.diags(1 / deg) @ A
el = np.linalg.norm(Pw[E[:, 0]] - Pw[E[:, 1]], axis=1); print("edge length median", np.median(el))
# curvature at a chosen scale: smooth the positions a few rounds, see how far a point sits below its neighbours
Q = Pw.copy()
for _ in range(SM): Q = 0.5 * Q + 0.5 * (D @ Q)
R = Q.copy()
for _ in range(SM * 2): R = 0.5 * R + 0.5 * (D @ R)
H = ((R - Q) * Nw).sum(1)                      # > 0: the point sits in a groove
print("H percentiles", np.percentile(H, [1, 5, 25, 50, 75, 95, 99]))
groove = H > T
keep = ~groove
Ak = A[keep][:, keep]; nc, lab = csgraph.connected_components(Ak, directed=False)
sz = np.bincount(lab); print("groove share", groove.mean(), "pieces", nc, "big", (sz >= MINSZ).sum())
L = np.full(m, -1); ids = np.where(keep)[0]; big = np.where(sz >= MINSZ)[0]; remap = np.full(nc, -1); remap[big] = np.arange(len(big)); L[ids] = remap[lab]
for it in range(400):                           # grow pieces into the grooves and crumbs
    un = L < 0
    if not un.any(): break
    src = E[(L[E[:, 0]] >= 0) & un[E[:, 1]]]
    if len(src) == 0: break
    L[src[:, 1]] = L[src[:, 0]]
print("unlabelled left", (L < 0).sum(), "pieces", len(big), "sizes", np.sort(sz[big])[::-1][:25])
np.savez_compressed(sys.argv[2] + ".npz", L=L[inv].astype(np.int32), H=H[inv].astype(np.float32))
rng = np.random.default_rng(3); pal = rng.integers(40, 255, (len(big) + 1, 3)); Lv = L[inv]
HH = 1500
def splat(view):
    if view == "front": h, dep = P[:, 0], P[:, 1]
    elif view == "back": h, dep = -P[:, 0], -P[:, 1]
    elif view == "left": h, dep = P[:, 1], -P[:, 0]
    else: h, dep = -P[:, 1], P[:, 0]
    Wd = int(0.56 * HH); u = np.clip((h * HH + Wd / 2).astype(int), 0, Wd - 1); v = np.clip(((1 - P[:, 2]) * HH).astype(int), 0, HH - 1)
    o = np.argsort(-dep); img = np.zeros((HH, Wd, 3), np.uint8); lit = (np.clip(VN @ np.array([0.2, -0.5, 0.6]) if view == "front" else VN[:, 2] * 0.5 + 0.5, 0, 1) * 0.5 + 0.5)[:, None]
    img[v[o], u[o]] = (pal[Lv[o]] * lit[o]).astype(np.uint8); return Image.fromarray(img)
ims = [splat(v) for v in ("front", "left", "back", "right")]; s = Image.new("RGB", (sum(i.width for i in ims), HH)); x = 0
for i in ims: s.paste(i, (x, 0)); x += i.width
s.save(sys.argv[2] + ".png")
