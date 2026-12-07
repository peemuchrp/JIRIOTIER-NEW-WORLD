import sys, json, numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi
d = np.load(sys.argv[1]); P = d["V"].astype(np.float64); F = d["F"]; VN = np.load(sys.argv[1].replace(".npz", "_vn.npy")).astype(np.float64)
sg = np.load(sys.argv[2]); L = sg["L"]; H = sg["H"]; OUT = sys.argv[3]; nseg = L.max() + 1
CLS = ["hair", "skin", "red", "dark", "brown", "steel", "gold", "eye"]
REF = {"hair": [(238, 241, 238), (228, 230, 226), (196, 204, 212)], "skin": [(251, 210, 180), (195, 156, 135), (225, 180, 150)], "red": [(162, 59, 62), (113, 40, 50), (74, 23, 35), (190, 60, 60)],
       "dark": [(37, 36, 43), (64, 61, 65), (31, 27, 31), (52, 50, 58)], "brown": [(109, 80, 64), (77, 57, 48), (54, 38, 35), (130, 95, 70)], "steel": [(173, 183, 188), (131, 143, 154), (108, 113, 125), (150, 156, 163)]}
refc = np.array([c for k in REF for c in REF[k]], float); refk = np.array([CLS.index(k) for k in REF for _ in REF[k]])
im = np.asarray(Image.open(__file__.rsplit("/", 2)[0] + "/ref/full_turnaround.jpg").convert("RGB")).astype(float)
bgc = np.median(im[:40].reshape(-1, 3), 0); fg = ndi.binary_opening(np.abs(im - bgc).sum(2) > 60, iterations=2)
rows = np.where(fg.sum(1) > 1500)[0]; fg[rows.min() - 3:] = False
lab, n = ndi.label(ndi.binary_closing(fg, iterations=6)); big = np.argsort(ndi.sum(fg, lab, range(1, n + 1)))[-3:] + 1; figs = {}
for b, view in zip(sorted(big, key=lambda b: ndi.center_of_mass(lab == b)[1]), ("front", "left", "back")):
    m = ndi.binary_fill_holes(lab == b); ys, xs = np.where(m); m = m[ys.min():ys.max() + 1, xs.min():xs.max() + 1]; rgb = im[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    dist = ndi.distance_transform_edt(m); idx = ndi.distance_transform_edt(dist < 7, return_distances=False, return_indices=True); rgb = rgb[idx[0], idx[1]]
    k = refk[((rgb[:, :, None] - refc[None, None]) ** 2).sum(3).argmin(2)]; figs[view] = (m, k)
def runs(row):
    e = np.diff(np.concatenate([[0], row.astype(np.int8), [0]])); return list(zip(np.where(e == 1)[0], np.where(e == -1)[0]))
R = 500
def proj(view):
    if view == "front": return P[:, 0], P[:, 1], -VN[:, 1]
    if view == "back": return -P[:, 0], -P[:, 1], VN[:, 1]
    if view == "left": return P[:, 1], -P[:, 0], VN[:, 0]
    return -P[:, 1], P[:, 0], -VN[:, 0]
def raster(view, RR, k=1):
    h, dep, w = proj(view); Wd = int(0.56 * RR); u0 = (h * RR + Wd / 2).astype(int); v0 = ((1 - P[:, 2]) * RR).astype(int)
    us = []; vs = []
    for a in range(-k, k + 1):
        for b in range(-k, k + 1): us.append(u0 + a); vs.append(v0 + b)
    u = np.clip(np.concatenate(us), 0, Wd - 1); v = np.clip(np.concatenate(vs), 0, RR - 1); idn = np.tile(np.arange(len(P)), (2 * k + 1) ** 2); dd = np.tile(dep, (2 * k + 1) ** 2)
    o = np.argsort(-dd); buf = np.full((RR, Wd), -1); buf[v[o], u[o]] = idn[o]
    return buf, u0, v0
votes = np.zeros((nseg, len(CLS)))
for view in ("front", "back", "left"):
    m, k = figs[view]; buf, u0, v0 = raster(view, R); sil = buf >= 0; h, dep, w = proj(view)
    Wd = sil.shape[1]; u0c = np.clip(u0, 0, Wd - 1); v0c = np.clip(v0, 0, R - 1)
    vis = dep <= dep[buf[v0c, u0c]] + 0.012
    Hh = m.shape[0]; zs = np.where(sil.any(1))[0]; r0, r1 = zs.min(), zs.max() + 1; s = Hh / (r1 - r0)
    mapx = np.full(sil.shape, -1); mapy = np.full(sil.shape, -1); mid_g = np.mean(np.where(sil.any(0))[0]); mid_m = np.mean(np.where(m.any(0))[0])
    for r in range(r0, r1):
        rm_ = int(np.clip((r + 0.5 - r0) * s, 0, Hh - 1)); rg = runs(sil[r]); rm = runs(m[rm_])
        for j, (a, b) in enumerate(rg):
            hh = np.arange(a, b)
            if len(rm) == len(rg): c, e = rm[j]; x = c + (hh + 0.5 - a) / (b - a) * (e - c)
            else: x = mid_m + (hh + 0.5 - mid_g) * s
            mapx[r, a:b] = np.clip(x, 0, m.shape[1] - 1).astype(int); mapy[r, a:b] = rm_
    ok = vis & (w > 0.3) & (mapx[v0c, u0c] >= 0)
    kk = k[mapy[v0c, u0c][ok], mapx[v0c, u0c][ok]]
    np.add.at(votes, (L[ok], kk), w[ok])
# height decides between hair and steel (same greys in the drawing)
cz = ndi.mean(P[:, 2], L, range(nseg)); cx = ndi.mean(P[:, 0], L, range(nseg)); cy = ndi.mean(P[:, 1], L, range(nseg)); sz = np.bincount(L, minlength=nseg)
light = votes[:, 0] + votes[:, 5]; votes[:, 0] = np.where(cz > 0.72, light, 0); votes[:, 5] = np.where(cz > 0.72, 0, light)
cls = votes.argmax(1)
RULES = json.load(open(sys.argv[4])) if len(sys.argv) > 4 else {}
bufs = {}
def seg_at(view, h, z):
    if view not in bufs: bufs[view] = raster(view, 1300, 1)[0]
    b = bufs[view]; u = int(h * 1300 + b.shape[1] / 2); v = int((1 - z) * 1300)
    return int(L[b[v, u]]) if b[v, u] >= 0 else -1
for view, h, z, c in RULES.get("picks", []):
    sgi = seg_at(view, h, z); print("pick", view, h, z, "->", sgi, "size", int(sz[sgi]) if sgi >= 0 else 0, CLS[cls[sgi]] if sgi >= 0 else "-", "=>", c)
    if sgi >= 0: cls[sgi] = CLS.index(c)
for pid, c in RULES.get("pieces", []): cls[pid] = CLS.index(c); print("piece", pid, "=>", c)      # a piece named by its number
vc = cls[L].copy()                                                         # class of every point
for view, h, z, z0, z1, c in RULES.get("below", []):                       # part of one piece between two heights
    sgi = seg_at(view, h, z); mk = (L == sgi) & (P[:, 2] >= z0) & (P[:, 2] < z1); vc[mk] = CLS.index(c); print("band", sgi, int(mk.sum()))
for view, h, z, x0, x1, y0, y1, z0, z1, c in RULES.get("box", []):         # part of one piece inside a box
    sgi = seg_at(view, h, z); mk = (L == sgi) & (P[:, 0] >= x0) & (P[:, 0] < x1) & (P[:, 1] >= y0) & (P[:, 1] < y1) & (P[:, 2] >= z0) & (P[:, 2] < z1); vc[mk] = CLS.index(c); print("box", sgi, int(mk.sum()), c)
for view, h, z, zt, r, c in RULES.get("cloth", []):                          # what hangs clear of both legs
    sgi = seg_at(view, h, z); dl = np.hypot(P[:, 0] - 0.0625, P[:, 1] + 0.049); dr = np.hypot(P[:, 0] + 0.069, P[:, 1] + 0.049)
    mk = (L == sgi) & (P[:, 2] < zt) & (dl > r) & (dr > r); vc[mk] = CLS.index(c); print("cloth", sgi, int(mk.sum()))
for x0, x1, y0, y1, z0, z1, c0, c in RULES.get("zone", []):               # everything of one material inside a box becomes another (a drawn-on detail, or a stray patch)
    mk = (vc == CLS.index(c0)) & (P[:, 0] >= x0) & (P[:, 0] < x1) & (P[:, 1] >= y0) & (P[:, 1] < y1) & (P[:, 2] >= z0) & (P[:, 2] < z1); vc[mk] = CLS.index(c); print("zone", c0, "->", c, int(mk.sum()))
if "face" in RULES:                                                       # the lock of hair over the face is one piece with the face: tell them apart by the clean half
    view, h, z = RULES["face"]; sgi = seg_at(view, h, z); mk = L == sgi; print("face piece", sgi, int(mk.sum()))
    B = 0.004; gi = np.floor(np.abs(P[:, 0]) / B).astype(int); gz = np.floor(P[:, 2] / B).astype(int); fmap = np.full((80, 260), 9.0)
    r = mk & (P[:, 0] < 0); np.minimum.at(fmap, (gi[r], gz[r]), P[r, 1])
    fmap = np.minimum(fmap, np.where(fmap > 8, 9.0, fmap)); f2 = fmap.copy()
    from scipy import ndimage as ndi2
    f2 = ndi2.minimum_filter(fmap, 3)
    lft = mk & (P[:, 0] >= -0.004); ref = f2[gi, gz]
    hair = lft & ((P[:, 1] < ref - 0.007) | ((ref > 8) & (P[:, 2] > 0.79))) | (mk & (P[:, 2] > 0.792)) | (mk & (P[:, 1] > 0.035) & (P[:, 2] > 0.735))
    vc[hair] = CLS.index("hair"); print("hair taken off the face piece", int(hair.sum()))
if "eyes" in RULES:                                                       # both eyes open to view: the lock that hangs over one is painted as face below the brow line
    zb, ex, ez, hw, hh = RULES["eyes"]; fp = seg_at(*RULES["face"]); front = (P[:, 1] < -0.04) & (VN[:, 1] < -0.2)
    low = (L == fp) & (vc == CLS.index("hair")) & (P[:, 2] < zb) & (P[:, 1] < 0) & (np.abs(P[:, 0]) < 0.075); vc[low] = CLS.index("skin")
    # ... and laid flat onto the face, whose shape there is known from the clean half (a face is the same on both sides)
    fm = np.where(fmap > 8, np.nan, fmap); bad = np.isnan(fm); idx = ndi.distance_transform_edt(bad, return_distances=False, return_indices=True); fm = ndi.gaussian_filter(fm[idx[0], idx[1]], 1.2)
    tgt = fm[gi, gz]; P[low, 1] = np.maximum(P[low, 1], tgt[low] - 0.002); print("lock laid onto the face:", int(low.sum()), "points")
    np.save(OUT + "_face.npy", fm.astype(np.float32))                      # depth of the face surface over (|x|, z) in cells of 0.004, for the face plate
np.save(OUT + "_vc.npy", vc.astype(np.int8))
np.save(OUT + "_P.npy", P.astype(np.float32))
SHOW = {"hair": (236, 238, 240), "skin": (244, 196, 160), "red": (176, 40, 48), "dark": (48, 48, 58), "brown": (124, 82, 54), "steel": (170, 178, 190), "gold": (230, 190, 70), "eye": (110, 44, 36)}
colv = np.array([SHOW[c] for c in CLS], float)[vc]
def view_img(view, RR, x0, x1, z0, z1, numbers=True):
    buf, u0, v0 = raster(view, RR, 2 if RR > 1500 else 1); h, dep, w = proj(view); Wd = buf.shape[1]
    lit = np.clip(0.55 + 0.45 * w + 0.25 * VN[:, 2] - np.clip(H * 600, -0.2, 0.3), 0.25, 1.15)
    img = np.zeros((RR, Wd, 3)); mk = buf >= 0; img[mk] = np.clip(colv[buf[mk]] * lit[buf[mk]][:, None], 0, 255)
    edge = np.zeros_like(mk); sl = np.where(mk, L[buf], -1)
    edge[:, 1:] |= sl[:, 1:] != sl[:, :-1]; edge[1:] |= sl[1:] != sl[:-1]; img[edge & mk] *= 0.45
    pim = Image.fromarray(img.astype(np.uint8)); dr = ImageDraw.Draw(pim)
    if numbers:
        for sgi in np.unique(sl[mk]):
            ys, xs = np.where(sl == sgi)
            if len(ys) < 60: continue
            j = len(ys) // 2; o = np.argsort(ys * 10000 + xs); yy, xx = ys[o][j], xs[o][j]
            dr.text((xx - 8, yy - 7), str(sgi), fill=(255, 255, 0), stroke_width=2, stroke_fill=(0, 0, 0), font_size=17)
    a = int(x0 * RR + Wd / 2); b = int(x1 * RR + Wd / 2); return pim.crop((a, int((1 - z1) * RR), b, int((1 - z0) * RR)))
if "--zoom" in sys.argv:
    for nm, view, box in (("head_f", "front", (-0.2, 0.2, 0.62, 1.0)), ("head_b", "back", (-0.2, 0.2, 0.62, 1.0)), ("head_l", "left", (-0.2, 0.2, 0.62, 1.0)), ("head_r", "right", (-0.2, 0.2, 0.62, 1.0)),
                          ("torso_f", "front", (-0.27, 0.27, 0.3, 0.72)), ("torso_b", "back", (-0.27, 0.27, 0.3, 0.72)), ("torso_l", "left", (-0.2, 0.2, 0.3, 0.72)), ("torso_r", "right", (-0.2, 0.2, 0.3, 0.72)),
                          ("legs_f", "front", (-0.2, 0.2, 0.0, 0.36)), ("legs_b", "back", (-0.2, 0.2, 0.0, 0.36)), ("legs_l", "left", (-0.2, 0.2, 0.0, 0.36)), ("legs_r", "right", (-0.2, 0.2, 0.0, 0.36))):
        view_img(view, 2600, *box).save("%s_%s.png" % (OUT, nm))
ims = [view_img(v, 900, -0.28, 0.28, 0, 1, False) for v in ("front", "left", "back", "right")]; s = Image.new("RGB", (sum(i.width for i in ims), 900)); x = 0
for i in ims: s.paste(i, (x, 0)); x += i.width
s.save(OUT + "_all.png"); print("segments", nseg, {c: int((cls == i).sum()) for i, c in enumerate(CLS)})
