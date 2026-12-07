"""The head, built from its own sheet (front | side | back | top).

 - skull and face: a stack of rings through the jaw line and the profile read off the sheet
 - hair: a cap on the skull plus separate locks. Every lock has a root on the cap, a direction, a length and a width;
   the script adjusts those numbers by itself until the outline of all locks together matches the sheet from all four sides
   (and until the fringe covers the forehead where the sheet shows hair and leaves the face free where it shows skin)
 - eyes, brows, mouth: the marks of the front view, laid on the face as small flat coloured tiles, one per art pixel
 - pictures: flat colours with a dark line around the head and between the pieces, at the sheet's pixel size, next to the sheet

Run: python3 head.py <head sheet.jpg> <out dir> [rounds of fitting, default 10]"""
import sys, math, json, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageChops
from scipy import ndimage as ndi
from scipy.cluster.vq import kmeans2

a = sys.argv[1:]
if "--" in a: a = a[a.index("--") + 1:]
sheet, OUT = a[0], a[1].rstrip("/"); ROUNDS = int(a[2]) if len(a) > 2 else 10
random.seed(7); np.random.seed(7)
im = Image.open(sheet).convert("RGB"); A = np.asarray(im).astype(int); H, W, _ = A.shape
bg = np.median(A[:30, :30].reshape(-1, 3), axis=0)
fig = np.abs(A - bg).sum(axis=2) > 46
lab, n = ndi.label(fig); sizes = ndi.sum(fig, lab, range(1, n + 1)); fig = np.isin(lab, 1 + np.flatnonzero(sizes > 0.05 * sizes.max()))
R, G, B = A[:, :, 0], A[:, :, 1], A[:, :, 2]
skin = fig & (R > 150) & (R - B > 38) & (G > 95)
cols = np.flatnonzero(fig.any(axis=0)); cuts = np.flatnonzero(np.diff(cols) > 12)
segs = [(cols[0 if i == 0 else cuts[i - 1] + 1], cols[cuts[i]] + 1) for i in range(len(cuts))] + [(cols[cuts[-1] + 1], cols[-1] + 1)]
assert len(segs) == 4, segs
def view(i, m): x0, x1 = segs[i]; o = np.zeros_like(m); o[:, x0:x1] = m[:, x0:x1]; return o
def skin_area(i): return ndi.binary_fill_holes(ndi.binary_closing(view(i, skin), iterations=5))
SF, SS, SB, STp = (skin_area(i) for i in range(4))
def whole(i): return ndi.binary_fill_holes(ndi.binary_closing(view(i, fig), iterations=2))
WF, WS, WB, WT = (whole(i) for i in range(4))
HF, HS, HB, HT = (ndi.binary_opening(w & ~s, iterations=2) for w, s in ((WF, SF), (WS, SS), (WB, SB), (WT, STp)))
def rows(m): r = np.flatnonzero(m.any(axis=1)); return int(r.min()), int(r.max())
def colsr(m): c = np.flatnonzero(m.any(axis=0)); return int(c.min()), int(c.max())
CHIN = 0.687                                                            # from the body sheet: hair top 1.0, chin 0.687
topF = rows(WF)[0]; c0 = int(np.median(np.flatnonzero(SF.any(axis=0))))
def crun(y):
    r = SF[y]
    if not r[c0]: return 0, 0
    l = c0
    while l > 0 and r[l - 1]: l -= 1
    q = c0
    while q < W - 1 and r[q + 1]: q += 1
    return l, q
sw = np.array([crun(y)[1] - crun(y)[0] for y in range(H)], float); wide = np.flatnonzero(sw > 0.8 * sw.max()).max()
chin_row = next(y for y in range(wide, H) if sw[y] < 0.5 * sw.max())
Sh = (chin_row - topF) / (1.0 - CHIN)
l_, q_ = crun(chin_row + int(0.01 * Sh)); cxF = 0.5 * (l_ + q_)
topS, topB = rows(WS)[0], rows(WB)[0]
bx0, bx1 = colsr(HB); cxB = 0.5 * (bx0 + bx1); sx0, sx1 = colsr(HS); Y_FRONT = -0.136
tx0, tx1 = colsr(HT); ty0, ty1 = rows(HT); cxT = 0.5 * (tx0 + tx1)
def zrow(z, top): return int(round(top + (1.0 - z) * Sh))

# ------------------------------------------------------------------ skull and face: numbers
hz = np.arange(CHIN - 0.006, 0.80, 0.004); fw = []; ff = []
for z in hz:
    l, q = crun(zrow(z, topF)); fw.append(max(q - cxF, cxF - l) / Sh)
    r = np.flatnonzero(SS[zrow(z, topS)]); ff.append(Y_FRONT + (r.min() - sx0) / Sh if len(r) else np.nan)
fw = ndi.gaussian_filter1d(np.array(fw), 1.5); ff = np.array(ff); ok = ~np.isnan(ff); ff = np.interp(hz, hz[ok], ff[ok]); ffs = ndi.gaussian_filter1d(ff, 5.0)
FACE_FRONT = float(np.median(ffs[(hz > 0.72) & (hz < 0.77)])); HRX = 0.101; HEAD_TOP = 0.935; HDEPTH = 0.236
HZC = 0.5 * (CHIN + HEAD_TOP) + 0.004; HRZ = HEAD_TOP - HZC; YC = FACE_FRONT + HDEPTH / 2
def ring(z):
    u = max(-0.999, min(0.999, (z - HZC) / HRZ)); ball = (1 - abs(u) ** 2.0) ** 0.5 if u > 0 else (1 - abs(u) ** 2.6) ** 0.5
    hx = HRX * ball
    if z < 0.74: hx = min(hx, max(float(np.interp(z, hz, fw)), 0.02))
    front = FACE_FRONT + (1 - ball) * (0.06 if u > 0 else 0.03)
    if z < 0.79: front = min(front, float(np.interp(z, hz, ffs)) + 0.003) if z > 0.72 else float(np.interp(z, hz, ffs)) + 0.003
    back = FACE_FRONT + HDEPTH - (1 - ball) * (0.10 if u > 0 else 0.14)
    return max(hx, 0.012), front, max(back, front + 0.012)
def face_y(x, z):
    hx, f, b = ring(z); t = min(0.999, abs(x) / hx); return 0.5 * (f + b) - 0.5 * (b - f) * (1 - t ** 2.0) ** 0.5
print("Sh %.0f  face half width %.3f  face front %.3f  hair: width %.3f depth %.3f" % (Sh, HRX, FACE_FRONT, (colsr(HF)[1] - colsr(HF)[0]) / Sh, (sx1 - sx0) / Sh))

import os
if os.environ.get('DBG'): sys.exit()
# ------------------------------------------------------------------ the sheet's views as small grids in model units
PX = 0.0025; X0, X1, Y0, Y1, Z0, Z1 = -0.22, 0.22, -0.20, 0.24, 0.70, 1.02
NX, NY, NZ = int((X1 - X0) / PX), int((Y1 - Y0) / PX), int((Z1 - Z0) / PX)
gx = X0 + (np.arange(NX) + 0.5) * PX; gy = Y0 + (np.arange(NY) + 0.5) * PX; gz = Z1 - (np.arange(NZ) + 0.5) * PX
def grab(m, py, px): return m[np.clip(py, 0, H - 1)[:, None], np.clip(np.round(px).astype(int), 0, W - 1)[None, :]]
rF = np.array([zrow(z, topF) for z in gz]); rS = np.array([zrow(z, topS) for z in gz]); rB = np.array([zrow(z, topB) for z in gz])
T_F, T_Fskin, T_Fhair = (grab(m, rF, cxF + gx * Sh) for m in (WF, SF, HF))
T_S, T_Sskin = (grab(m, rS, sx0 + (gy - Y_FRONT) * Sh) for m in (WS, SS))
T_B = grab(WB, rB, cxB + gx * Sh)                                         # grid u for the back view is -x
T_T = grab(WT, np.round(ty1 - (gy - Y_FRONT) * Sh).astype(int), cxT + gx * Sh)   # rows: y, front first
def pF(p): return ((p[:, 0] - X0) / PX, (Z1 - p[:, 2]) / PX)
def pS(p): return ((p[:, 1] - Y0) / PX, (Z1 - p[:, 2]) / PX)
def pB(p): return ((-p[:, 0] - X0) / PX, (Z1 - p[:, 2]) / PX)
def pT(p): return ((p[:, 0] - X0) / PX, (p[:, 1] - Y0) / PX)
VIEWS = (("front", pF, (NZ, NX), T_F), ("side", pS, (NZ, NY), T_S), ("back", pB, (NZ, NX), T_B), ("top", pT, (NY, NX), T_T))

# skull and cap as seen in each grid
def hairline(az_deg): return float(np.interp(abs(az_deg), [0, 50, 72, 100, 180], [0.868, 0.868, 0.805, 0.745, 0.718]))
CAP = 0.026; SEG = 28
def grow_at(z, az_deg):
    t = max(0.0, min(1.0, (z - hairline(az_deg)) / 0.055)); t = t * t * (3 - 2 * t)
    return 0.006 + (CAP if abs(az_deg) > 60 else 0.020) * t
def cap_ring(z):
    """outline of the hair mass at one height: list of (x, y, on) around the head; on = above the hairline there"""
    zz = min(z, HEAD_TOP - 0.0005); hx, f, b = ring(zz); out = []; over = max(0.0, z - HEAD_TOP); kk = max(0.0, 1 - (over / CAP) ** 2) ** 0.5
    for j in range(SEG):
        t = 2 * math.pi * j / SEG; az = math.degrees(t); az = az - 360 if az > 180 else az; g = grow_at(z, az)
        out.append(((hx + g) * math.sin(t) * kk, YC + (-(0.5 * (b - f) + g) * math.cos(t) + (0.5 * (f + b) - YC)) * kk, z >= hairline(az)))
    return out
skullF = np.zeros((NZ, NX), bool); skullS = np.zeros((NZ, NY), bool); capF = np.zeros((NZ, NX), bool); capS = np.zeros((NZ, NY), bool); tt = np.zeros((NY, NX), bool)
for i, z in enumerate(gz):
    if z <= HEAD_TOP and z >= CHIN:
        hx, f, b = ring(z); skullF[i] = np.abs(gx) <= hx; skullS[i] = (gy >= f) & (gy <= b)
    if 0.715 <= z <= HEAD_TOP + CAP * 0.98:
        on = [(x, y) for x, y, o in cap_ring(z) if o]
        if on:
            xs_ = [p[0] for p in on]; ys_ = [p[1] for p in on]; capF[i] = (gx >= min(xs_)) & (gx <= max(xs_)); capS[i] = (gy >= min(ys_)) & (gy <= max(ys_))
            tt |= ((gx[None, :] / max(1e-4, max(xs_))) ** 2 + ((gy[:, None] - 0.5 * (min(ys_) + max(ys_))) / max(1e-4, 0.5 * (max(ys_) - min(ys_)))) ** 2) <= 1.0
capB = capF
BASE = {"front": skullF | capF, "side": skullS | capS, "back": skullF | capB, "top": tt}

# ------------------------------------------------------------------ locks: root on the cap, swept over the head, tip standing off the head
CEN = np.array([0, 0, 0.0])
def dirv(az, el): az, el = math.radians(az), math.radians(el); return np.array([math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el)])
MASS = np.array([HRX + 0.030, HDEPTH / 2 + 0.030, HRZ + 0.034])
def capP(az, el, k): return np.array([0, YC, HZC]) + dirv(az, el) * MASS * k
def norm_az(a_): return (a_ + 180) % 360 - 180
LOCKS = []
def lock(kind, raz, rel, sweep, tel, k, w, shade=False): LOCKS.append(dict(kind=kind, raz=raz, rel=rel, taz=raz + sweep, tel=tel, k=k, w=w, shade=shade, daz=0.0, de=0.0))
for j in range(9):
    raz = j * 40; front = abs(norm_az(raz + 28)) < 52
    lock("top", raz, 76, 28, 36 if front else 22, 1.2 if front else 1.3, 0.085)
for j in range(10):
    raz = j * 36 + 10
    if abs(norm_az(raz + 20)) >= 60: lock("second", raz, 46, 20, -8, 1.3, 0.085)
for j in range(14):
    raz = j * 25.7 + 5
    if abs(norm_az(raz + 14)) >= 62: lock("flare", raz, 28, 14, -4 + (j % 3) * 9, 1.38, 0.055, shade=(j % 2 == 0 and abs(norm_az(raz)) > 90))
for raz in range(100, 262, 23): lock("low", raz, 14, 10, -48, 1.18, 0.075, shade=True)
for sgn in (-1, 1):
    lock("side", sgn * 66, 30, sgn * 6, -44, 1.0, 0.055); lock("side", sgn * 84, 22, sgn * 6, -52, 1.02, 0.055, shade=True)
for raz, sweep in ((-30, -20), (20, 20), (150, 20)): lock("spike", raz, 80, sweep, 62, 1.3, 0.045)
TS = np.linspace(0, 1, 10)
def centre(l):
    r = capP(l["raz"], l["rel"], 0.96); taz, tel = l["taz"] + l["daz"], l["tel"] + l["de"]; t = capP(taz, tel, l["k"])
    c = capP(0.5 * (l["raz"] + taz), 0.5 * (l["rel"] + tel) + 10, 1.10 + (l["k"] - 1) * 0.6)
    return ((1 - TS) ** 2)[:, None] * r + (2 * TS * (1 - TS))[:, None] * c + (TS ** 2)[:, None] * t
def radius(l): return l["w"] / 2 * (1 - TS ** 1.5) * (0.6 + 0.4 * np.minimum(1, TS * 4))
def draw(l, proj, shape):
    Pc = centre(l); r = radius(l) / PX * 0.9; u, v = proj(Pc); du, dv = np.gradient(u), np.gradient(v); nn = np.hypot(du, dv) + 1e-6; nu, nv = -dv / nn, du / nn
    poly = list(zip(u + nu * r, v + nv * r)) + list(zip(u - nu * r, v - nv * r))[::-1]
    img = Image.new("1", (shape[1], shape[0]), 0); ImageDraw.Draw(img).polygon(poly, fill=1); return np.asarray(img)
DT = {nm: ndi.distance_transform_edt(~t) for nm, _, _, t in VIEWS}
def masks_of(l): return [draw(l, proj, shape) for _, proj, shape, _ in VIEWS]
FACE_REGION = skullF & (gz[:, None] > 0.705) & (gz[:, None] < 0.868)
FRINGE_F = T_Fhair & FACE_REGION                                         # the fringe is taken straight from the sheet (below)
BASE["front"] = BASE["front"] | FRINGE_F
def loss(per_lock):
    tot = 0.0; parts = []
    for vi, (nm, _, _, target) in enumerate(VIEWS):
        m = BASE[nm].copy()
        for pm in per_lock: m |= pm[vi]
        iou = (m & target).sum() / max(1, (m | target).sum()); parts.append(iou)
        miss = ndi.distance_transform_edt(~m)[target].mean(); over = DT[nm][m].mean()
        tot += (1 - iou) + 0.16 * (miss + over)
    fh = np.zeros((NZ, NX), bool); sh = np.zeros((NZ, NY), bool)
    for l, pm in zip(LOCKS, per_lock):
        if abs(norm_az(l["taz"] + l["daz"])) < 95: fh |= pm[0]
        if 0 < norm_az(l["raz"]) < 180: sh |= pm[1]
    face = (fh & T_Fskin).sum() / max(1, T_Fskin.sum()); side = (sh & T_Sskin).sum() / max(1, T_Sskin.sum())
    tot += 2.0 * face + 1.0 * side; parts.append(1 - face); return tot, parts
per = [masks_of(l) for l in LOCKS]; best, parts = loss(per)
print("start  loss %.3f  match front %.1f side %.1f back %.1f top %.1f  face %.1f" % (best, *[p * 100 for p in parts]))
LIM = {"top": (22, 20, 1.18, 1.5), "second": (20, 22, 1.2, 1.5), "flare": (18, 24, 1.25, 1.6), "low": (16, 20, 1.1, 1.35), "side": (10, 12, 0.98, 1.12), "spike": (25, 18, 1.22, 1.45)}
for rnd in range(ROUNDS):
    sig = 1.0 * (0.82 ** rnd)
    for i, l in enumerate(LOCKS):
        for _ in range(5):
            old = dict(l); la, le, k0, k1 = LIM[l["kind"]]
            l["daz"] = max(-la, min(la, l["daz"] + random.gauss(0, 8 * sig))); l["de"] = max(-le, min(le, l["de"] + random.gauss(0, 8 * sig)))
            l["k"] = max(k0, min(k1, l["k"] + random.gauss(0, 0.05 * sig))); l["w"] = max(0.04 if l["kind"] in ("flare", "spike") else 0.06, min(0.07 if l["kind"] in ("flare", "spike") else 0.11, l["w"] + random.gauss(0, 0.007 * sig)))
            keep = per[i]; per[i] = masks_of(l); val, pp = loss(per)
            if val < best - 1e-5: best, parts = val, pp
            else: per[i] = keep; l.update(old)
    print("round %d  loss %.3f  match front %.1f side %.1f back %.1f top %.1f  face %.1f" % (rnd + 1, best, *[p * 100 for p in parts]), flush=True)
json.dump({"match": dict(zip(("front", "side", "back", "top", "face_free"), [float(p) for p in parts]))}, open(OUT + "/head.json", "w"))

# ------------------------------------------------------------------ Blender
import bpy, bmesh
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
MATS = {}
def mat(name, c):
    if name in MATS: return MATS[name]
    m = bpy.data.materials.new(name); m.use_nodes = True; bs = m.node_tree.nodes["Principled BSDF"]
    bs.inputs["Base Color"].default_value = (*[(v / 255) ** 2.2 for v in c], 1); bs.inputs["Roughness"].default_value = 1.0; MATS[name] = m; return m
def add(name, vs, fs, m, smooth=True):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(map(float, v)) for v in vs], [], fs); me.update(); me.materials.append(m)
    for p in me.polygons: p.use_smooth = smooth
    ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob)
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free(); return ob
def med(mask): return tuple(int(v) for v in np.median(A[mask], axis=0))
hair_all = fig & ~skin & ((B >= R - 12) | ((R > 200) & (G > 200) & (B > 190)))
C_HAIR = med(hair_all & (R > 222)); C_SHADE = med(hair_all & (R > 120) & (R < 200)); C_SKIN = med(skin & (R > 225)); C_LINE = med(hair_all & (R < 120))
print("colours hair", C_HAIR, "shade", C_SHADE, "skin", C_SKIN, "line", C_LINE)
hairpix = fig & hair_all
cls = np.zeros((H, W, 3), np.uint8); cls[:] = C_HAIR; cls[hairpix & (R < 212)] = C_SHADE; cls[hairpix & (R < 135)] = C_LINE
_, idx = ndi.distance_transform_edt(~hairpix, return_indices=True); cls = cls[idx[0], idx[1]]
Image.fromarray(cls).save(OUT + "/hair_paint.png"); PAINT = bpy.data.images.load(OUT + "/hair_paint.png")
hm = bpy.data.materials.new("hair_paint"); hm.use_nodes = True; _t = hm.node_tree.nodes.new("ShaderNodeTexImage"); _t.image = PAINT; _t.interpolation = "Closest"
hm.node_tree.links.new(_t.outputs["Color"], hm.node_tree.nodes["Principled BSDF"].inputs["Base Color"]); hm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
def paint(ob):
    """give a hair piece the sheet's drawing: each face takes the view it faces most"""
    me = ob.data; me.materials.clear(); me.materials.append(hm); uv = me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        n = p.normal
        for li in p.loop_indices:
            x, y, z = me.vertices[me.loops[li].vertex_index].co
            if abs(n.x) > 0.72: px, py = sx0 + (y - Y_FRONT) * Sh, topS + (1.0 - z) * Sh
            elif n.z > 0.80: px, py = cxT + x * Sh, ty1 - (y - Y_FRONT) * Sh
            elif n.y < 0: px, py = cxF + x * Sh, topF + (1.0 - z) * Sh
            else: px, py = cxB - x * Sh, topB + (1.0 - z) * Sh
            uv.data[li].uv = ((px + 0.5) / W, 1.0 - (py + 0.5) / H)
    return ob
def plate(name, mask, us, vs_, f, T):
    """a blade cut to the sheet's outline: thick in the middle, thinning to nothing at the rim"""
    m = mask[::2, ::2]; uu = us[::2]; vv = vs_[::2]; t = np.minimum(T, 0.75 * ndi.distance_transform_edt(m) * (uu[1] - uu[0]))
    ix = -np.ones(m.shape + (2,), int); verts = []; faces = []
    for i, j in np.argwhere(m):
        for sgn in (0, 1): ix[i, j, sgn] = len(verts); verts.append(f(uu[j], vv[i], (t[i, j] if sgn else -t[i, j])))
    for i in range(m.shape[0] - 1):
        for j in range(m.shape[1] - 1):
            if m[i, j] and m[i + 1, j] and m[i, j + 1] and m[i + 1, j + 1]:
                for sgn in (0, 1): faces.append((ix[i, j, sgn], ix[i, j + 1, sgn], ix[i + 1, j + 1, sgn], ix[i + 1, j, sgn]))
    return paint(add(name, verts, faces, hm))
zr = list(np.arange(CHIN - 0.006, HEAD_TOP + 0.0001, 0.004))
def ringverts(z, grow=0.0):
    hx, f, b = ring(min(z, HEAD_TOP - 0.0005)); out = []
    for j in range(SEG):
        t = 2 * math.pi * j / SEG; out.append(((hx + grow) * math.sin(t), 0.5 * (f + b) - (0.5 * (b - f) + grow) * math.cos(t), z))
    return out
vs = []; fs = []
for z in zr: vs += ringverts(z)
for i in range(len(zr) - 1):
    for j in range(SEG): j2 = (j + 1) % SEG; fs.append((i * SEG + j, i * SEG + j2, (i + 1) * SEG + j2, (i + 1) * SEG + j))
fs.append(tuple(range(SEG - 1, -1, -1))); fs.append(tuple((len(zr) - 1) * SEG + j for j in range(SEG)))
add("head", vs, fs, mat("skin", C_SKIN))
vs = []; fs = []; zc = list(np.arange(0.712, HEAD_TOP + CAP * 0.97, 0.006)) + [HEAD_TOP + CAP * 0.995]; onr = []
for z in zc:
    rr = cap_ring(z); vs += [(x, y, z) for x, y, _ in rr]; onr.append([o for _, _, o in rr])
for i in range(len(zc) - 1):
    for j in range(SEG):
        j2 = (j + 1) % SEG
        if onr[i][j] and onr[i][j2]: fs.append((i * SEG + j, i * SEG + j2, (i + 1) * SEG + j2, (i + 1) * SEG + j))
fs.append(tuple((len(zc) - 1) * SEG + j for j in range(SEG)))
paint(add("hair_cap", vs, fs, hm))
T_Fh = grab(HF, rF, cxF + gx * Sh); T_Bh = grab(HB, rB, cxB + gx * Sh); T_Sh = grab(HS, rS, sx0 + (gy - Y_FRONT) * Sh); T_Th = grab(HT, np.round(ty1 - (gy - Y_FRONT) * Sh).astype(int), cxT + gx * Sh)
zok = (gz >= 0.70)[:, None]
plate("hair_plate_front", (T_Fh | skullF) & zok, gx, gz, lambda u, v, d: (u, YC - 0.012 + d, v), 0.020)
plate("hair_plate_back", (T_Bh | skullF) & zok, gx, gz, lambda u, v, d: (-u, YC + 0.050 + d, v), 0.020)
plate("hair_plate_side", (T_Sh | skullS) & zok, gy, gz, lambda u, v, d: (d, u, v), 0.018)
plate("hair_skirt", T_Th | tt, gx, gy, lambda u, v, d: (u, v, 0.968 - 0.118 * (math.hypot(u, v - YC - 0.01) / 0.165) ** 2 + d), 0.014)
for i, l in enumerate(LOCKS):
    P = centre(l); r = radius(l); vs = []; fs = []; NS = 6
    for k in range(len(TS) - 1):
        tan = P[min(k + 1, len(P) - 1)] - P[max(k - 1, 0)]; tan /= np.linalg.norm(tan); rad = P[k] - np.array([0, YC, HZC]); rad /= np.linalg.norm(rad)
        side = np.cross(tan, rad); side /= np.linalg.norm(side) + 1e-9; nor = np.cross(side, tan)
        for j in range(NS): t = 2 * math.pi * j / NS; vs.append(P[k] + side * (r[k] * math.cos(t)) + nor * (r[k] * 0.5 * math.sin(t)))
    vs.append(P[-1]); tipi = len(vs) - 1; nr = len(TS) - 1
    for k in range(nr - 1):
        for j in range(NS): j2 = (j + 1) % NS; fs.append((k * NS + j, k * NS + j2, (k + 1) * NS + j2, (k + 1) * NS + j))
    for j in range(NS): fs.append(((nr - 1) * NS + j, (nr - 1) * NS + (j + 1) % NS, tipi))
    fs.append(tuple(range(NS - 1, -1, -1)))
    paint(add("hair_%s_%02d" % (l["kind"], i), vs, fs, hm))
for s in (1, -1):
    c = np.array([s * (ring(0.775)[0] - 0.002), YC + 0.012, 0.772]); vs = []; fs = []
    for k, (t, rr) in enumerate(((-1, 0.3), (-0.6, 0.8), (0, 1), (0.6, 0.85), (1, 0.3))):
        for j in range(8): q = 2 * math.pi * j / 8; vs.append(c + np.array([0.012 * rr * math.cos(q), 0.014 * rr * math.sin(q), 0.022 * t]))
    for k in range(4):
        for j in range(8): fs.append((k * 8 + j, k * 8 + (j + 1) % 8, (k + 1) * 8 + (j + 1) % 8, (k + 1) * 8 + j))
    add("ear_" + ("L" if s > 0 else "R"), vs, fs, mat("skin", C_SKIN))
vs = []; fs = []
for i, z in enumerate((0.640, CHIN + 0.02)):
    for j in range(16): t = 2 * math.pi * j / 16; vs.append((0.036 * math.cos(t), YC - 0.01 + 0.034 * math.sin(t), z))
for j in range(16): fs.append((j, (j + 1) % 16, 16 + (j + 1) % 16, 16 + j))
add("neck", vs, fs, mat("skin", C_SKIN))
# face marks: one small tile per art pixel that is not skin, well inside the face
CELL = 8.0 / Sh * (W / 2576.0); plain = (np.abs(A - np.array(C_SKIN)).sum(axis=2) < 60) | (np.abs(A - np.array(med(skin & (R < 240) & (R > 200)))).sum(axis=2) < 34)
feat = WF & ~plain & (B < R - 14) & ndi.binary_erosion(ndi.binary_fill_holes(SF | (WF & (B < R - 14))), iterations=int(0.012 * Sh))
feat |= (R > 215) & (G > 215) & ndi.binary_fill_holes(ndi.binary_closing(feat, iterations=int(0.005 * Sh))) & ndi.binary_dilation(feat, iterations=int(0.006 * Sh))
cells = []; colsT = []
for x in np.arange(-0.085, 0.0851, CELL):
    for z in np.arange(0.700, 0.84, CELL):
        px, py = int(round(cxF + x * Sh)), zrow(z, topF); h = max(1, int(CELL * Sh / 2) - 1)
        blk = feat[py - h:py + h + 1, px - h:px + h + 1]
        if blk.mean() < 0.5: continue
        cells.append((x, z)); colsT.append(np.median(A[py - h:py + h + 1, px - h:px + h + 1][blk], axis=0))
colsT = np.array(colsT, float); K = min(6, len(cells)); cen, lbl = kmeans2(colsT, K, minit="++", seed=3)
for k in range(K):
    vs = []; fs = []
    for (x, z), lb in zip(cells, lbl):
        if lb != k: continue
        k0 = len(vs); h = CELL / 2
        for dx, dz in ((-h, -h), (h, -h), (h, h), (-h, h)): vs.append((x + dx, face_y(x + dx, z + dz) - 0.0016, z + dz))
        fs.append((k0, k0 + 1, k0 + 2, k0 + 3))
    if vs: add("face_%d" % k, vs, fs, mat("face_%d" % k, tuple(int(v) for v in cen[k])), smooth=False)
# fringe and the locks beside the cheeks: the sheet's own shape, one block per art pixel, standing a little off the face
fr = {}
for x in np.arange(-0.118, 0.1181, CELL):
    for z in np.arange(0.700, 0.880, CELL):
        px, py = int(round(cxF + x * Sh)), zrow(z, topF); h = max(1, int(CELL * Sh / 2) - 1)
        if HF[py - h:py + h + 1, px - h:px + h + 1].mean() < 0.5 or abs(x) > ring(z)[0] * 0.97: continue
        c = np.median(A[py - h:py + h + 1, px - h:px + h + 1].reshape(-1, 3), axis=0)
        if c[2] < c[0] - 14: continue
        fr[(int(round(x / CELL)), int(round(z / CELL)))] = "line" if c[0] < 135 else "shade" if c[0] < 212 else "light"
WV = []; WF_ = []
def fy(x, z): hx = ring(z)[0]; return face_y(max(-hx * 0.93, min(hx * 0.93, x)), z)
for cls, colr in (("light", C_HAIR), ("shade", C_SHADE), ("line", C_LINE)):
    vs = []; fs = []
    for (ix, iz), c in fr.items():
        if c != cls: continue
        x, z = ix * CELL, iz * CELL; h = CELL / 2; k0 = len(vs)
        for dx, dz in ((-h, -h), (h, -h), (h, h), (-h, h)): vs.append((x + dx, fy(x + dx, z + dz) - 0.015, z + dz))
        for dx, dz in ((-h, -h), (h, -h), (h, h), (-h, h)): vs.append((x + dx, fy(x + dx, z + dz) + 0.004, z + dz))
        fs.append((k0, k0 + 1, k0 + 2, k0 + 3))
        for e, (nx_, nz_) in enumerate(((0, -1), (1, 0), (0, 1), (-1, 0))):
            if (ix + nx_, iz + nz_) not in fr:
                e2 = (e + 1) % 4; w0 = len(WV); WV.extend([vs[k0 + e], vs[k0 + 4 + e], vs[k0 + 4 + e2], vs[k0 + e2]]); WF_.append((w0, w0 + 1, w0 + 2, w0 + 3))
    if vs: add("fringe_" + cls, vs, fs, mat("hair_line", C_LINE) if cls == "line" else mat("hair_shade", C_SHADE) if cls == "shade" else mat("hair", C_HAIR), smooth=False)
if WV: add("fringe_walls", WV, WF_, mat("hair", C_HAIR), smooth=False)
tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
print("TRIS", tris, "locks", len(LOCKS), "face tiles", len(cells))
bpy.ops.export_scene.gltf(filepath=OUT + "/head.glb")

# ------------------------------------------------------------------ pictures: flat colour + lines, at the sheet's pixel size
ART = CELL; SS_ = 6; SPAN = 0.47; NPX = int(round(SPAN / ART))
sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.use_denoising = False
sc.render.film_transparent = True; sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.9, 0.94, 1.0, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.78
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 1.5; sun.data.use_shadow = False; sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); cam.data.type = "ORTHO"; cam.data.ortho_scale = SPAN; sc.collection.objects.link(cam); sc.camera = cam
sc.render.resolution_x = sc.render.resolution_y = NPX * SS_
obs = [o for o in bpy.data.objects if o.type == "MESH"]; real = {o.name: o.data.materials[0] for o in obs}; idm = {}; flat = {}; IDC = []; GRP = []
def emit(name, colour=None, image=None):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
    e = nt.nodes.new("ShaderNodeEmission"); out = nt.nodes.new("ShaderNodeOutputMaterial"); nt.links.new(e.outputs[0], out.inputs[0])
    if image is not None:
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = image; t.interpolation = "Closest"; nt.links.new(t.outputs["Color"], e.inputs[0])
    else: e.inputs[0].default_value = colour
    return m
for i, o in enumerate(obs):
    ic = (20 + (i * 67) % 230, 20 + (i * 101) % 230, 20 + (i * 149) % 230); idm[o.name] = emit("id%d" % i, (*[(v / 255.0) ** 2.2 for v in ic], 1)); IDC.append(ic)
    rm = real[o.name]
    if rm.name not in flat: flat[rm.name] = emit("flat_" + rm.name, image=PAINT) if rm is hm else emit("flat_" + rm.name, tuple(rm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value))
    GRP.append(-1 if o.name.startswith("face") else -4 if o.name.startswith(("hair", "fringe")) else -2)
IDC = np.array(IDC, float); GRP = np.array(GRP)
BGc = tuple(int(v) for v in bg); sc.cycles.samples = 1; sc.cycles.filter_width = 0.01
def shot(name, d, sun_d):
    d = Vector(d).normalized(); cam.location = Vector((0, 0.022, 0.83)) + d * 3; cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    for o in obs: o.data.materials[0] = flat[real[o.name].name]
    sc.render.filepath = OUT + "/h_" + name + ".png"; bpy.ops.render.render(write_still=True)
    for o in obs: o.data.materials[0] = idm[o.name]
    sc.render.filepath = OUT + "/h_" + name + "_id.png"; bpy.ops.render.render(write_still=True)
    for o in obs: o.data.materials[0] = real[o.name]
    c = np.asarray(Image.open(OUT + "/h_" + name + ".png").convert("RGBA"))[SS_ // 2::SS_, SS_ // 2::SS_].astype(float)
    ids = np.asarray(Image.open(OUT + "/h_" + name + "_id.png").convert("RGBA"))[SS_ // 2::SS_, SS_ // 2::SS_].astype(float)
    al = (c[:, :, 3] > 120) & (ids[:, :, 3] > 120); q = c[:, :, :3].copy()
    oi = np.argmin(((ids[:, :, None, :3] - IDC[None, None, :, :]) ** 2).sum(axis=3), axis=2); g = GRP[oi]; edge = np.zeros_like(al)
    edge[:, :-1] |= (g[:, :-1] != g[:, 1:]) & al[:, :-1] & al[:, 1:] & (g[:, :-1] != -1) & (g[:, 1:] != -1)
    edge[:-1, :] |= (g[:-1, :] != g[1:, :]) & al[:-1, :] & al[1:, :] & (g[:-1, :] != -1) & (g[1:, :] != -1)
    q[edge & (g == -2)] = q[edge & (g == -2)] * 0.72
    outl = ndi.binary_dilation(al) & ~al; res = np.zeros((NPX, NPX, 3), np.uint8) + np.array(BGc, np.uint8); res[al] = np.clip(q[al], 0, 255).astype(np.uint8); res[outl] = C_LINE
    Image.fromarray(res).save(OUT + "/head_" + name + ".png")
    if name in CHK:
        ii, jj = np.mgrid[0:NPX, 0:NPX]; hcoord = (jj + 0.5 - NPX / 2) * ART; vcoord = (NPX / 2 - ii - 0.5) * ART; msk, fn = CHK[name]
        py, px, valid = fn(hcoord, vcoord); refm = msk[np.clip(py, 0, H - 1), np.clip(px, 0, W - 1)] & valid
        print("picture against sheet, %s: %.1f%%" % (name, 100.0 * (al & refm & valid).sum() / max(1, ((al | refm) & valid).sum())))
        ov = np.zeros((NPX, NPX, 3), np.uint8) + 245; ov[al & refm] = (200, 200, 200); ov[al & ~refm & valid] = (230, 60, 60); ov[~al & refm] = (60, 110, 255)
        Image.fromarray(ov).resize((NPX * 4, NPX * 4), Image.NEAREST).save(OUT + "/chk_" + name + ".png")
    return Image.fromarray(res)
ri = lambda v: np.round(v).astype(int)
CHK = {"front": (WF, lambda h, v: (ri(topF + (1.0 - (0.83 + v)) * Sh), ri(cxF + h * Sh), (0.83 + v) > 0.70)),
       "side": (WS, lambda h, v: (ri(topS + (1.0 - (0.83 + v)) * Sh), ri(sx0 + (0.022 + h - Y_FRONT) * Sh), (0.83 + v) > 0.70)),
       "back": (WB, lambda h, v: (ri(topB + (1.0 - (0.83 + v)) * Sh), ri(cxB + h * Sh), (0.83 + v) > 0.70)),
       "top": (WT, lambda h, v: (ri(ty1 - (0.022 + v - Y_FRONT) * Sh), ri(cxT + h * Sh), np.ones_like(h, bool)))}
CHKDEF = CHK
shots = [shot("front", (0, -1, 0), (-0.45, -0.8, 0.9)), shot("side", (1, 0, 0), (0.8, -0.5, 0.9)), shot("back", (0, 1, 0), (0.5, 0.8, 0.9)), shot("top", (0, -0.001, 1), (-0.4, -0.6, 1)), shot("q", (-0.62, -0.78, 0.30), (-0.2, -0.8, 0.9))]
UP = 5; ref = im.resize((int(W * UP * ART * Sh / 8 / (W / 2576.0) / 8 * 8 / (ART * Sh)), 1)) if False else im
scale = UP / (ART * Sh); ref = im.resize((int(W * scale), int(H * scale)), Image.NEAREST)
cell = NPX * UP; s = Image.new("RGB", (max(ref.width, cell * 5), ref.height + cell + 20), BGc); s.paste(ref, (0, 0))
for i, p in enumerate(shots): s.paste(p.resize((cell, cell), Image.NEAREST), (i * cell, ref.height + 10))
s.save(OUT + "/head_vs_sheet.png"); print("sheet", s.size)
