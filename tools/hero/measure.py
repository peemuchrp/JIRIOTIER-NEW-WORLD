"""Turn the bodysuit turnaround sheet into numbers: for every height, the width (front view) and depth (side view).
Run: python3 measure.py ref/body_turnaround.jpg <out json> <out overlay png>"""
import sys, json, math
from PIL import Image, ImageDraw
import numpy as np

src, out_json, out_png = sys.argv[1:4]
im = Image.open(src).convert("RGB"); A = np.asarray(im).astype(int); H, W, _ = A.shape
bg = A[5, 5]
near = (np.abs(A - bg).sum(axis=2) < 46)                 # background-ish pixels
# background = near-colour pixels connected to the border (so white hair inside its outline is kept as figure)
back = np.zeros((H, W), bool); stack = [(0, 0), (0, W - 1), (H - 1, 0), (H - 1, W - 1)]
while stack:
    y, x = stack.pop()
    if 0 <= y < H and 0 <= x < W and near[y, x] and not back[y, x]:
        back[y, x] = True; stack += [(y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)]
fig = ~back
K = W / 2000.0                                            # the ranges below were read off a 2000 px wide copy
def k(v): return int(round(v * K))
dark = fig & (A.sum(axis=2) < 200)                        # the suit
GROUND = int(np.flatnonzero(dark[:, k(80):k(740)].sum(axis=1) > 20).max()) + 1   # soles of the front view
fig[GROUND:, :] = False; dark[GROUND:, :] = False
skin = fig & (A[:, :, 0] > 190) & (A[:, :, 2] < 190) & (A[:, :, 0] - A[:, :, 2] > 40)

def runs(row, x0, x1, gap=4):
    xs = np.flatnonzero(row[x0:x1]) + x0; out = []
    for x in xs:
        if out and x - out[-1][1] <= gap: out[-1][1] = x
        else: out.append([x, x])
    return [r for r in out if r[1] - r[0] >= 4]

FRONT, SIDE = (k(80), k(740)), (k(840), k(1220))
cols = np.flatnonzero(fig[:, FRONT[0]:FRONT[1]].any(axis=0)) + FRONT[0]
rows = np.flatnonzero(fig[:, FRONT[0]:FRONT[1]].any(axis=1))
top = rows.min(); S = GROUND - top                        # pixels per 1.0 unit of height
cx = 0.5 * (np.flatnonzero(dark[k(700), FRONT[0]:FRONT[1]]).min() + np.flatnonzero(dark[k(700), FRONT[0]:FRONT[1]]).max()) + FRONT[0]
srows = np.flatnonzero(dark[:, SIDE[0]:SIDE[1]].any(axis=1))
def z_of(y): return (GROUND - y) / S

d = ImageDraw.Draw(im); data = {"scale_px": int(S), "top_y": int(top), "ground_y": GROUND, "centre_x": float(cx), "torso": [], "legs": [], "arm": [], "head": {}}
# ---- torso and legs from the front view, depth from the side view
for y in range(int(top), GROUND, k(6)):
    rf = runs(dark[y], *FRONT); rs = runs(fig[y] & ~skin[y] if y > k(420) else fig[y], *SIDE)
    if not rf: continue
    z = z_of(y)
    mid = [r for r in rf if r[0] <= cx <= r[1]]
    depth = None
    if rs:
        big = max(rs, key=lambda r: r[1] - r[0]); depth = (big[1] - big[0]) / S; d.line((big[0], y, big[1], y), fill=(0, 190, 255))
    if mid:                                               # one body: torso (arms may be fused in at the shoulders)
        r = mid[0]; others = [q for q in rf if q is not r]
        data["torso"].append({"z": round(z, 4), "w": round((r[1] - r[0]) / S, 4), "d": depth and round(depth, 4), "arms_fused": bool(len(others) == 0 and z > 0.5)})
        d.line((r[0], y, r[1], y), fill=(255, 60, 60))
        for q in others:
            if q[1] < cx:                                 # the arm on the left of the picture
                data["arm"].append({"z": round(z, 4), "x": round((cx - 0.5 * (q[0] + q[1])) / S, 4), "w": round((q[1] - q[0]) / S, 4)}); d.line((q[0], y, q[1], y), fill=(255, 200, 0))
    else:                                                 # below the crotch: two legs
        left = [q for q in rf if q[1] < cx]
        legs = [q for q in rf if abs(0.5 * (q[0] + q[1]) - cx) < 0.2 * S]
        if legs:
            q = min(legs, key=lambda q: q[0])
            data["legs"].append({"z": round(z, 4), "x": round((cx - 0.5 * (q[0] + q[1])) / S, 4), "w": round((q[1] - q[0]) / S, 4), "d": depth and round(depth, 4)})
            for q in legs: d.line((q[0], y, q[1], y), fill=(60, 255, 90))
# ---- head: skin and hair extents
ys = np.flatnonzero(skin[:k(420), FRONT[0]:FRONT[1]].any(axis=1)); xs = np.flatnonzero(skin[:k(420), FRONT[0]:FRONT[1]].any(axis=0)) + FRONT[0]
hx = np.flatnonzero(fig[:int(ys.max()), FRONT[0]:FRONT[1]].any(axis=0)) + FRONT[0]
sx = np.flatnonzero(fig[:int(ys.max()), SIDE[0]:SIDE[1]].any(axis=0)) + SIDE[0]
ssk = np.flatnonzero(skin[:k(420), SIDE[0]:SIDE[1]].any(axis=0)) + SIDE[0]
data["head"] = {"chin_z": round(z_of(ys.max()), 4), "face_w": round((xs.max() - xs.min()) / S, 4), "hair_w": round((hx.max() - hx.min()) / S, 4),
                "hair_d": round((sx.max() - sx.min()) / S, 4), "face_front_to_hair_back": round((sx.max() - ssk.min()) / S, 4)}
d.rectangle((xs.min(), ys.min(), xs.max(), ys.max()), outline=(255, 0, 255)); d.rectangle((hx.min(), top, hx.max(), ys.max()), outline=(0, 0, 255))
d.rectangle((sx.min(), top, sx.max(), ys.max()), outline=(0, 0, 255))
for zz in (0.0, 0.25, 0.5, 0.75, 1.0):
    y = GROUND - zz * S; d.line((k(60), y, k(1240), y), fill=(120, 120, 120)); d.text((k(62), y - 12), "%.2f" % zz, fill=(0, 0, 0))
json.dump(data, open(out_json, "w"), indent=1, default=float); im.crop((k(60), k(60), k(1260), k(1100))).resize((1200, 1040), Image.LANCZOS).save(out_png)
print(json.dumps(data["head"]), "S", S, "torso", len(data["torso"]), "legs", len(data["legs"]), "arm", len(data["arm"]))
