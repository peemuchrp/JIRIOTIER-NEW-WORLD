"""Body mesh only (no head, no artwork): the silhouette-filled shape of sculpt.py, cut at the neck, saved as numbers for build3.py.
Original description of the method follows.

Sculpt the hero straight from a turnaround sheet (front | side | back, flat views on a plain background).

Shape: every height of the figure is filled from the two silhouettes - the front view gives how far the figure reaches to
the left and right, the side view how far to the front and back - and the stack is turned into one smooth surface.
Skin: the sheet's own artwork is projected back onto that surface (front art on the front, back art on the back, side art
on the flanks), so face, hair, folds and straps are the artist's, not approximations.

Run: python3 bodymesh.py <body sheet.jpg> <out.npz>"""
import sys, math, json
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
from skimage import measure

sheet, OUTF = sys.argv[-2], sys.argv[-1]
im = Image.open(sheet).convert("RGB"); A = np.asarray(im).astype(int); H, W, _ = A.shape
K = W / 2000.0
def k(v): return int(round(v * K))

# ------------------------------------------------------------------ figure mask
bg = np.median(A[:k(40), :k(40)].reshape(-1, 3), axis=0)
near = np.abs(A - bg).sum(axis=2) < 46
def longest(row):
    d = np.diff(np.concatenate([[0], row.astype(np.int8), [0]])); a, b = np.flatnonzero(d == 1), np.flatnonzero(d == -1)
    return int((b - a).max()) if len(a) else 0
line_rows = np.array([y for y in range(H // 2, H) if longest(~near[y]) > 0.55 * W])   # the drawn floor line: one unbroken stroke
GROUND = int(line_rows.min()) - 1 if len(line_rows) else H - 1
near[GROUND + 1:, :] = True
lab, _ = ndi.label(near)
border = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
fig = ~np.isin(lab, border[border > 0])
fig = ndi.binary_opening(fig, iterations=1)
VIEWS = {"front": (k(60), k(760)), "side": (k(820), k(1240)), "back": (k(1260), k(1940))}
def view_mask(name):
    x0, x1 = VIEWS[name]; m = np.zeros_like(fig); m[:, x0:x1] = fig[:, x0:x1]
    l, n = ndi.label(m)
    if n > 1:                                                           # keep the figure, drop specks
        sizes = ndi.sum(m, l, range(1, n + 1)); m = np.isin(l, 1 + np.flatnonzero(sizes > 0.02 * sizes.max()))
    return m
MF, MS, MB = view_mask("front"), view_mask("side"), view_mask("back")
top = int(np.flatnonzero(MF.any(axis=1)).min()); S = float(GROUND - top)   # pixels per 1.0 of height
def runs(row, gap=2, minw=3):
    xs = np.flatnonzero(row); out = []
    for x in xs:
        if out and x - out[-1][1] <= gap: out[-1][1] = x
        else: out.append([x, x])
    return [r for r in out if r[1] - r[0] >= minw]
def axis_x(m):                                                          # the body's centre line in a view
    cs = []
    for z in (0.44, 0.48, 0.52):
        r = runs(m[int(GROUND - z * S)]); r = max(r, key=lambda q: q[1] - q[0]); cs.append(0.5 * (r[0] + r[1]))
    return float(np.mean(cs))
CF, CS_, CB = axis_x(MF), axis_x(MS), axis_x(MB)

# ------------------------------------------------------------------ fill the volume, one height at a time
STEP = 0.004
xs = np.arange(-0.36, 0.36, STEP); ys = np.arange(-0.24, 0.30, STEP); zs = np.arange(0.0, 1.02, STEP)
X, Y = np.meshgrid(xs, ys, indexing="ij"); vol = np.zeros((len(xs), len(ys), len(zs)), np.float32)
for iz, z in enumerate(zs):
    py = int(round(GROUND - z * S))
    if py < 0 or py >= H: continue
    rf = runs(MF[py]); rs = runs(MS[py])
    if not rf or not rs: continue
    big = max(rs, key=lambda q: q[1] - q[0])
    sy0, sy1 = (big[0] - CS_) / S, (big[1] + 1 - CS_) / S                 # front-most and back-most reach at this height
    for r in rf:
        x0, x1 = (r[0] - CF) / S, (r[1] + 1 - CF) / S
        central = x0 < -0.012 and x1 > 0.012
        cx = 0.0 if central else 0.5 * (x0 + x1)
        y0, y1 = sy0, sy1
        if not central and z > 0.075:                                    # a limb: about as deep as it is wide
            half = 0.5 * (x1 - x0) * (1.0 if abs(cx) > 0.115 and z > 0.30 else 1.22)
            yc = min(max(0.0, sy0 + half), sy1 - half) if sy1 - sy0 > 2 * half else 0.5 * (sy0 + sy1)
            y0, y1 = max(sy0, yc - half), min(sy1, yc + half)
        cy = min(max(0.0, y0 + 0.3 * (y1 - y0)), y1 - 0.3 * (y1 - y0))
        ax = np.where(X < cx, cx - x0, x1 - cx); ay = np.where(Y < cy, cy - y0, y1 - cy)
        vol[:, :, iz] = np.maximum(vol[:, :, iz], ((np.abs(X - cx) / np.maximum(ax, 1e-4)) ** 2.2 + (np.abs(Y - cy) / np.maximum(ay, 1e-4)) ** 2.2 <= 1.0))
vol[:, :, zs > 0.694] = 0                                               # the head is modelled separately
vol = ndi.gaussian_filter(vol, (1.3, 1.3, 2.4))                        # smoother up and down, so heights do not read as stacked slices
verts, faces, _, _ = measure.marching_cubes(vol, 0.5, spacing=(STEP, STEP, STEP))
verts += np.array([xs[0], ys[0], zs[0]])

np.savez_compressed(OUTF, verts=verts.astype(np.float32), faces=faces.astype(np.int32))
print("body mesh", len(verts), "verts", len(faces), "faces")
