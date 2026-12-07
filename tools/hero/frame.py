"""Step 1 of the block figure: the frame. The body sheet (front | side | back) is read row by row, every row becomes one
layer of blocks, and every block is given to one of 15 body parts so the frame can later bend at the joints.
The result is checked by number: how much of the sheet's outline the blocks cover, seen from the front and from the side.

Run: python3 frame.py <body sheet.jpg> <out dir> [blocks per height, default 96]"""
import sys, json
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

a = sys.argv[1:]
if "--" in a: a = a[a.index("--") + 1:]
sheet, OUT = a[0], a[1].rstrip("/"); N = int(a[2]) if len(a) > 2 else 96
im = Image.open(sheet).convert("RGB"); A = np.asarray(im).astype(int); H, W, _ = A.shape
K = W / 2000.0
def k(v): return int(round(v * K))
bg = np.median(A[:k(40), :k(40)].reshape(-1, 3), axis=0); near = np.abs(A - bg).sum(axis=2) < 46
def longest(row):
    d = np.diff(np.concatenate([[0], row.astype(np.int8), [0]])); s, e = np.flatnonzero(d == 1), np.flatnonzero(d == -1)
    return int((e - s).max()) if len(s) else 0
line_rows = np.array([y for y in range(H // 2, H) if longest(~near[y]) > 0.55 * W])
GROUND = int(line_rows.min()) - 1 if len(line_rows) else H - 1
near[GROUND + 1:, :] = True
lab, _ = ndi.label(near); border = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
fig = ndi.binary_opening(~np.isin(lab, border[border > 0]), iterations=1)
def view_mask(x0, x1):
    m = np.zeros_like(fig); m[:, x0:x1] = fig[:, x0:x1]; l, n = ndi.label(m)
    if n > 1: sizes = ndi.sum(m, l, range(1, n + 1)); m = np.isin(l, 1 + np.flatnonzero(sizes > 0.02 * sizes.max()))
    return m
MF, MS = view_mask(k(60), k(760)), view_mask(k(820), k(1240))
top = int(np.flatnonzero(MF.any(axis=1)).min()); S = float(GROUND - top)
def runs(row, gap=2, minw=3):
    out = []
    for x in np.flatnonzero(row):
        if out and x - out[-1][1] <= gap: out[-1][1] = x
        else: out.append([x, x])
    return [r for r in out if r[1] - r[0] >= minw]
def axis_x(m):
    cs = []
    for z in (0.44, 0.48, 0.52):
        r = max(runs(m[int(GROUND - z * S)]), key=lambda q: q[1] - q[0]); cs.append(0.5 * (r[0] + r[1]))
    return float(np.mean(cs))
CF, CS_ = axis_x(MF), axis_x(MS)

# ---------------------------------------------------------------- the grid: 1 block = 1/N of the height
V = 1.0 / N; GX, GY = int(0.80 * N), int(0.56 * N); OX, OY = -GX // 2, -int(0.24 * N)      # block index of x = 0, y = 0
PARTS = ["head", "neck", "chest", "hips", "upper_arm_L", "fore_arm_L", "hand_L", "upper_arm_R", "fore_arm_R", "hand_R",
         "thigh_L", "shin_L", "foot_L", "thigh_R", "shin_R", "foot_R"]
P = {n: i for i, n in enumerate(PARTS)}
part = np.full((GX, GY, N + 2), -1, np.int8)
xc = (np.arange(GX) + OX + 0.5) * V; yc = (np.arange(GY) + OY + 0.5) * V; X, Y = np.meshgrid(xc, yc, indexing="ij")
# heights where one part ends and the next begins (read off the sheet earlier: body.json and the joint list of build7.py)
CHIN, NECK, WAIST, ELBOW, WRIST, KNEE, ANKLE = 0.687, 0.655, 0.47, 0.520, 0.422, 0.226, 0.070
crotch = None
for iz in range(N + 1):
    z = (iz + 0.5) * V; py = int(round(GROUND - z * S))
    if py < 0: continue
    rf, rs = runs(MF[py]), runs(MS[py])
    if not rf or not rs: continue
    big = max(rs, key=lambda q: q[1] - q[0]); sy0, sy1 = (big[0] - CS_) / S, (big[1] + 1 - CS_) / S
    has_central = any((r[0] - CF) / S < -0.012 and (r[1] + 1 - CF) / S > 0.012 for r in rf)
    if has_central and crotch is None and z > 0.2: crotch = z
    for r in rf:
        x0, x1 = (r[0] - CF) / S, (r[1] + 1 - CF) / S; central = x0 < -0.012 and x1 > 0.012
        cx = 0.0 if central else 0.5 * (x0 + x1); y0, y1 = sy0, sy1
        if not central and z > ANKLE:                                    # a limb: about as deep as it is wide
            half = 0.5 * (x1 - x0) * (1.0 if abs(cx) > 0.115 and z > 0.30 else 1.22)
            yc_ = min(max(0.0, sy0 + half), sy1 - half) if sy1 - sy0 > 2 * half else 0.5 * (sy0 + sy1)
            y0, y1 = max(sy0, yc_ - half), min(sy1, yc_ + half)
        cy = min(max(0.0, y0 + 0.3 * (y1 - y0)), y1 - 0.3 * (y1 - y0))
        ax = np.where(X < cx, cx - x0, x1 - cx); ay = np.where(Y < cy, cy - y0, y1 - cy)
        inside = (np.abs(X - cx) / np.maximum(ax, 1e-4)) ** 2.4 + (np.abs(Y - cy) / np.maximum(ay, 1e-4)) ** 2.4 <= 1.0
        side = np.where(X > 0, "L", "R")
        if central and z < 0.2: central = False
        if central:
            base = "head" if z >= CHIN else "neck" if z >= NECK else "chest" if z >= WAIST else "hips"
            lay = np.full(X.shape, P[base], np.int8)
            if NECK > z > 0.40:                                          # shoulders and upper arms joined to the trunk
                arm_x = 0.118 + max(0.0, (0.60 - z)) * 0.05
                for s in "LR":
                    seg = "upper_arm_" if z >= ELBOW else "fore_arm_" if z >= WRIST else "hand_"
                    lay[(np.abs(X) > arm_x) & (side == s)] = P[seg + s]
        else:
            s = "L" if cx > 0 else "R"
            if z >= CHIN: seg, s = "head", ""
            elif crotch is None and abs(cx) < 0.115 or z < 0.30:
                seg = "thigh_" if z >= KNEE else "shin_" if z >= ANKLE else "foot_"
            else:
                seg = "upper_arm_" if z >= ELBOW else "fore_arm_" if z >= WRIST else "hand_"
            lay = np.full(X.shape, P[seg + s], np.int8)
        sl = part[:, :, iz]; sl[inside] = lay[inside]
solid = part >= 0
np.savez_compressed(OUT + "/frame.npz", part=part, N=N, OX=OX, OY=OY, parts=np.array(PARTS))

# ---------------------------------------------------------------- the numbers
rows = []
for n in PARTS:
    I = np.argwhere(part == P[n])
    if not len(I): rows.append((n, 0, 0, 0, 0, 0)); continue
    lo, hi = I.min(axis=0), I.max(axis=0); rows.append((n, len(I), int(lo[2]), int(hi[2]), int(hi[0] - lo[0] + 1), int(hi[1] - lo[1] + 1)))
print("%-12s %7s %6s %6s %6s %6s" % ("part", "blocks", "from", "to", "wide", "deep"))
for r in rows: print("%-12s %7d %6d %6d %6d %6d" % r)
def score(mine, sheet_mask, c, axis):
    """share of agreement between the blocks seen from one direction and the sheet's outline (1.0 = identical)"""
    proj = mine.any(axis=axis)                                           # (x or y, z)
    n = proj.shape[0]; off = OX if axis == 1 else OY
    ref = np.zeros_like(proj)
    for i in range(n):
        for iz in range(proj.shape[1]):
            px = int(c + (i + off + 0.5) * V * S); py = int(GROUND - (iz + 0.5) * V * S)
            if 0 <= px < W and 0 <= py < H: ref[i, iz] = sheet_mask[py, px]
    return float((proj & ref).sum() / max(1, (proj | ref).sum())), proj, ref
sf, pf, rf_ = score(solid, MF, CF, 1); ss, ps, rs_ = score(solid, MS, CS_, 0)
print("blocks", int(solid.sum()), "match front %.1f%%  side %.1f%%" % (sf * 100, ss * 100))
json.dump({"N": N, "blocks": int(solid.sum()), "match_front": sf, "match_side": ss, "parts": rows}, open(OUT + "/frame.json", "w"))
def diff_img(proj, ref, path):                                           # white = both, red = blocks only, blue = sheet only
    im2 = np.zeros(proj.shape + (3,), np.uint8) + 30
    im2[proj & ref] = (225, 225, 225); im2[proj & ~ref] = (230, 60, 60); im2[~proj & ref] = (70, 120, 255)
    Image.fromarray(im2.transpose(1, 0, 2)[::-1]).resize((proj.shape[0] * 8, proj.shape[1] * 8), Image.NEAREST).save(path)
diff_img(pf, rf_, OUT + "/frame_check_front.png"); diff_img(ps, rs_, OUT + "/frame_check_side.png")

# ---------------------------------------------------------------- pictures and the model file
import bpy, colorsys, voxlib
bpy.ops.wm.read_factory_settings(use_empty=True)
pal = []
for i, n in enumerate(PARTS):
    h = {"head": 0.08, "neck": 0.12, "chest": 0.58, "hips": 0.66}.get(n, 0.33 if "arm" in n or "hand" in n else 0.0 if "_L" in n or "_R" in n else 0.5)
    v = 0.95 if n.startswith(("upper", "thigh", "head", "chest")) else 0.7 if n.startswith(("fore", "shin", "neck", "hips")) else 0.45
    pal.append(tuple(c ** 2.2 for c in colorsys.hsv_to_rgb(h + (0.06 if n.endswith("_R") else 0), 0.55, v)))
voxlib.grid_mesh("frame", part.astype(np.int16), pal, V, (OX * V, OY * V, 0.0))
bpy.ops.export_scene.gltf(filepath=OUT + "/frame.glb")
shot = voxlib.studio()
for nm, az, el in (("front", 0, 0), ("side", 90, 0), ("q1", 35, 22), ("q2", 150, 22)): shot(OUT + "/frame_" + nm + ".png", az, el)
