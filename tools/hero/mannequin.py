"""The bare mannequin, built the way the clip describes: the body sheet is turned into numbers (width from the front view,
depth from the side view), and every body part is a stack of rings through those numbers. The result is laid over the sheet
and scored before anything else is built on it.

Parts (each its own mesh, named for the bone that will move it): trunk, neck, head, arm_L/R (upper arm, forearm, hand in one
stack along the arm), thumb_L/R, leg_L/R (thigh, shin, foot), ear_L/R.

Run: python3 mannequin.py <body sheet.jpg> <out dir>"""
import sys, math, json
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
import bpy
from mathutils import Vector

a = sys.argv[1:]
if "--" in a: a = a[a.index("--") + 1:]
sheet, OUT = a[0], a[1].rstrip("/")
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
SKIN = (A[:, :, 0] > 190) & (A[:, :, 0] - A[:, :, 2] > 45) & (A[:, :, 1] > 130) & fig
def frow(z): return [((r[0] - CF) / S, (r[1] + 1 - CF) / S) for r in runs(MF[int(round(GROUND - z * S))])]
def srow(z):
    r = runs(MS[int(round(GROUND - z * S))])
    if not r: return None
    b = max(r, key=lambda q: q[1] - q[0]); return (b[0] - CS_) / S, (b[1] + 1 - CS_) / S
def fmask(x, z):
    px, py = int(round(CF + x * S)), int(round(GROUND - z * S))
    return 0 <= px < W and 0 <= py < H and bool(MF[py, px])
def sm(v, s=2.0): return ndi.gaussian_filter1d(np.asarray(v, float), s, mode="nearest")

DZ = 0.006
# ------------------------------------------------------------------ numbers: trunk
zs = np.arange(0.20, 0.70, DZ); cen = {}
for z in zs:
    c = [r for r in frow(z) if r[0] < -0.012 and r[1] > 0.012]
    if c: cen[round(float(z), 4)] = c[0]
ZC = min(cen)                                                           # crotch: lowest height with one piece across the middle
arm_sep = [z for z in zs if ZC < z < 0.62 and len(frow(z)) >= 3]; ARMPIT = max(arm_sep)
CHIN, SHW = 0.687, 0.140
tz = np.arange(ZC, CHIN + 0.012, DZ); th = []; tf = []; tb = []
for z in tz:
    x0, x1 = cen.get(round(float(z), 4), (-0.05, 0.05)); h = 0.5 * (x1 - x0)
    if z > ARMPIT: h = min(h, SHW)
    y0, y1 = srow(z); th.append(h); tf.append(y0); tb.append(y1)
th, tf, tb = np.array(th), np.array(tf), np.array(tb)
lo = tz < 0.48                                                          # the hand hangs in front of the hips in the side view: bridge over it
f_leg = srow(0.30)[0]; f_waist = tf[np.argmin(np.abs(tz - 0.48))]
tf[lo] = np.maximum(tf[lo], np.interp(tz[lo], [0.30, 0.48], [f_leg, f_waist]))
neck = (th < 0.058) & (tz > 0.60)
th, tf, tb = sm(th, 2.2), sm(tf, 3), sm(tb, 3)
# ------------------------------------------------------------------ numbers: leg (both measured, averaged, mirrored)
lz = np.arange(0.004, ZC + 0.0001, DZ); lc = []; lh = []; lf = []; lb = []
for z in lz:
    rr = [r for r in frow(z) if abs(0.5 * (r[0] + r[1])) < 0.15 and not (r[0] < -0.012 and r[1] > 0.012)]
    L = [r for r in rr if r[0] + r[1] > 0]; R = [r for r in rr if r[0] + r[1] < 0]
    if z < 0.30: pass
    else: L = [r for r in L if 0.5 * (r[0] + r[1]) < 0.115]; R = [r for r in R if 0.5 * (r[0] + r[1]) > -0.115]
    if not L or not R:
        x0, x1 = cen.get(round(float(z), 4), (-0.1, 0.1)); L = [(0.004, x1)]; R = [(x0, -0.004)]
    l, r = max(L, key=lambda q: q[1] - q[0]), max(R, key=lambda q: q[1] - q[0])
    lc.append(0.5 * (0.5 * (l[0] + l[1]) - 0.5 * (r[0] + r[1]))); lh.append(0.25 * ((l[1] - l[0]) + (r[1] - r[0])))
    y0, y1 = srow(z); lf.append(y0); lb.append(y1)
lc, lh, lf, lb = sm(lc, 2.5), sm(lh, 2.5), sm(lf, 2), sm(lb, 2)
# ------------------------------------------------------------------ numbers: arm, measured across its own axis
SHO, ELB, WRI = np.array([0.128, 0.612]), np.array([0.172, 0.520]), np.array([0.236, 0.422])
d2 = (WRI - ELB) / np.linalg.norm(WRI - ELB); TIP = WRI + d2 * 0.11
pts = [SHO + (SHO - ELB) / np.linalg.norm(SHO - ELB) * 0.035, SHO, ELB, WRI, TIP]; ay_key = [0.004, 0.004, -0.004, -0.028, -0.048]
ac = []; ar = []; ayc = []; aseg = []
for i in range(len(pts) - 1):
    p0, p1 = pts[i], pts[i + 1]; L = np.linalg.norm(p1 - p0); d = (p1 - p0) / L; n = np.array([-d[1], d[0]])
    if n[0] < 0: n = -n                                                  # outward
    for t in np.arange(0, L, 0.005):
        p = p0 + d * t
        if not fmask(p[0], p[1]): continue
        o = 0.0
        while o < 0.08 and fmask(*(p + n * (o + 0.001))): o += 0.001
        q = 0.0
        while q < 0.08 and fmask(*(p - n * (q + 0.001))): q += 0.001
        if q > 1.25 * o: q = o                                            # the inner side runs into the trunk
        ac.append(p + n * (o - q) / 2); ar.append((o + q) / 2); ayc.append(ay_key[i] + (ay_key[i + 1] - ay_key[i]) * t / L); aseg.append(i)
ac = np.array(ac); ac[:, 0] = sm(ac[:, 0], 1.5); ac[:, 1] = sm(ac[:, 1], 1.5); ar = sm(ar, 2.5); aseg = np.array(aseg)
# ------------------------------------------------------------------ numbers: head (the lower face is on the sheet, the skull is under the hair)
hz = np.arange(CHIN - 0.004, 0.76, DZ); fw = []; ff = []
for z in hz:
    py = int(round(GROUND - z * S)); r = runs((SKIN & MF)[py]); fw.append(max((q[1] - q[0] for q in r), default=0) / S / 2)
    ff.append(srow(z)[0])
fw, ff = np.array(fw), np.array(ff)
FACE_HALF = float(np.percentile(fw, 90)); FACE_FRONT = float(np.median(ff[hz > 0.72]))
HEAD_TOP = 0.928; HZC = 0.5 * (CHIN + HEAD_TOP) + 0.006; HRZ = HEAD_TOP - HZC; HRX = 0.102; HDEPTH = 0.232
print("S %.0f GROUND %d crotch %.3f armpit %.3f face_half %.3f face_front %.3f" % (S, GROUND, ZC, ARMPIT, FACE_HALF, FACE_FRONT))

# ------------------------------------------------------------------ meshes: a stack of rings
bpy.ops.wm.read_factory_settings(use_empty=True)
mat = bpy.data.materials.new("mannequin"); mat.use_nodes = True
mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.72, 0.50, 0.38, 1); mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
SEG = 20
def stack(name, rings, cap=True):
    """rings: list of (centre Vector, u Vector, v Vector, expo) - a rounded outline centre + cos*u + sin*v, squarer for larger expo"""
    vs = []; fs = []
    for c, u, v, e in rings:
        for j in range(SEG):
            t = 2 * math.pi * j / SEG; ct, st = math.cos(t), math.sin(t)
            f = (abs(ct) ** e + abs(st) ** e) ** (-1.0 / e); vs.append(tuple(c + u * (ct * f) + v * (st * f)))
    n = len(rings)
    for i in range(n - 1):
        for j in range(SEG):
            j2 = (j + 1) % SEG; fs.append((i * SEG + j, i * SEG + j2, (i + 1) * SEG + j2, (i + 1) * SEG + j))
    if cap:
        fs.append(tuple(range(SEG - 1, -1, -1))); fs.append(tuple((n - 1) * SEG + j for j in range(SEG)))
    me = bpy.data.meshes.new(name); me.from_pydata(vs, [], fs); me.update()
    for p in me.polygons: p.use_smooth = True
    me.materials.append(mat); ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    import bmesh; bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    return ob
def asym(cx, x_half, yf, yb, z, e):
    """a level ring between front yf and back yb; front and back halves keep their own depth"""
    return (Vector((cx, 0.5 * (yf + yb), z)), Vector((x_half, 0, 0)), Vector((0, 0.5 * (yb - yf), 0)), e)
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
# trunk (closed below with three shrinking rings inside the legs) and neck
rings = [asym(0, th[0] * s, tf[0] * s + 0.01 * (1 - s), tb[0] * s + 0.01 * (1 - s), tz[0] - dz, 2.4) for s, dz in ((0.3, 0.016), (0.6, 0.010), (0.9, 0.004))]
rings += [asym(0, th[i], tf[i], tb[i], tz[i], 2.5) for i in range(len(tz)) if not neck[i]]
stack("trunk", rings)
ni = np.flatnonzero(neck); nh = float(np.min(th[ni])); nyc = float(np.mean(0.5 * (tf[ni] + tb[ni]))) 
stack("neck", [(Vector((0, 0.012, z)), X * (nh * 1.0), Y * (nh * 0.95), 2.0) for z in np.arange(float(tz[ni].min()) - 0.02, CHIN + 0.03, DZ)])
# legs
for s, nm in ((1, "leg_L"), (-1, "leg_R")):
    rings = [asym(s * lc[i], lh[i], lf[i], lb[i], lz[i], 2.3 if lz[i] > 0.07 else 2.8) for i in range(len(lz))]
    for j, dz in enumerate((0.012, 0.024, 0.034)):                       # run up inside the hips
        i = len(lz) - 1; f = 1 - 0.18 * (j + 1); rings.append(asym(s * lc[i], lh[i] * f, lf[i] * f, lb[i] * f, lz[i] + dz, 2.3))
    stack(nm, rings)
# arms: rings across the arm's own axis
for s, nm in ((1, "arm_L"), (-1, "arm_R")):
    rings = []
    for i in range(len(ac)):
        j0, j1 = max(0, i - 2), min(len(ac) - 1, i + 2); d = ac[j1] - ac[j0]; d = d / np.linalg.norm(d)
        ax = Vector((s * d[0], 0, d[1])); u = Vector((s * -d[1], 0, d[0])) * -1; hand = aseg[i] == 3
        depth = ar[i] * (0.62 if hand else 0.95)
        rings.append((Vector((s * ac[i][0], ayc[i], ac[i][1])), u * ar[i], Y * depth, 2.6 if hand else 2.1))
    last = rings[-1]; fd = Vector((s * (d2[0] * 0.35 - 0.30), -0.10, d2[1] * 0.35 - 1.0)).normalized()     # fingers hang down and curl in
    for t_, r_ in ((0.012, 0.95), (0.026, 0.85), (0.038, 0.55)): rings.append((last[0] + fd * t_, last[1] * r_, last[2] * r_, 2.4))
    stack(nm, rings)
    w = WRI + d2 * 0.022; base = Vector((s * (w[0] - 0.012), -0.052, w[1])); tip = base + Vector((s * 0.004, -0.012, -0.034))   # thumb: a short capsule on the front edge of the hand
    ax = (tip - base); side = ax.cross(Y).normalized(); fw_ = ax.cross(side).normalized()
    stack("thumb_" + nm[-1], [(base + ax * t, side * (0.0095 * r), fw_ * (0.0095 * r), 2.0) for t, r in ((-0.15, 0.6), (0, 1), (0.5, 1), (0.85, 0.85), (1.0, 0.45))])
# head: level rings; the face follows the sheet below the eyes, the skull is a rounded ball above
rings = []
for z in np.arange(CHIN - 0.004, HEAD_TOP + 0.0001, 0.005):
    u = (z - HZC) / HRZ; u = max(-0.999, min(0.999, u))
    ball = (1 - abs(u) ** 2.0) ** 0.5 if u > 0 else (1 - abs(u) ** 2.6) ** (1 / 2.0)
    hx = HRX * ball
    if z < 0.76:
        m = float(np.interp(z, hz, sm(fw, 1.5)))
    front = FACE_FRONT + (1 - ball) * (0.06 if u > 0 else 0.035)
    if z < 0.76: front = max(front, float(np.interp(z, hz, sm(ff, 1.5))) + 0.004)
    back = FACE_FRONT + HDEPTH - (1 - ball) * (0.10 if u > 0 else 0.13)
    if back - front < 0.01: back = front + 0.01
    rings.append(asym(0, max(hx, 0.012), front, back, z, 2.0))
stack("head", rings)
for s in (1, -1):
    c = Vector((s * (HRX - 0.002), FACE_FRONT + 0.125, HZC - 0.028))
    stack("ear_" + ("L" if s > 0 else "R"), [(c + Z * (0.021 * t), X * (0.013 * r), Y * (0.015 * r), 2.0) for t, r in ((-1, 0.3), (-0.6, 0.8), (0, 1), (0.6, 0.85), (1, 0.3))])
tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
bpy.ops.export_scene.gltf(filepath=OUT + "/mannequin.glb")

# ------------------------------------------------------------------ pictures, and the score against the sheet
sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 16; sc.cycles.device = "CPU"; sc.cycles.use_denoising = False
sc.render.film_transparent = True; sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.7
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 2.2; sun.data.angle = 0.3; sun.data.use_shadow = False; sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); cam.data.type = "ORTHO"; cam.data.ortho_scale = 1.2; sc.collection.objects.link(cam); sc.camera = cam
sc.render.resolution_x, sc.render.resolution_y = 900, 1200           # 1000 px per unit, z = 1.1 at the top row
def shot(name, az, el_deg=0):
    a_ = math.radians(az); el = math.radians(el_deg); d = Vector((math.sin(a_) * math.cos(el), -math.cos(a_) * math.cos(el), math.sin(el)))
    cam.location = Vector((0, 0, 0.5)) + d * 4; cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sun.rotation_euler = Vector((math.sin(a_ - 0.6), -math.cos(a_ - 0.6), 0.8)).to_track_quat("Z", "Y").to_euler()
    sc.render.filepath = OUT + "/man_" + name + ".png"; bpy.ops.render.render(write_still=True)
for nm, az, el in (("front", 0, 0), ("side", 90, 0), ("back", 180, 0), ("q1", 35, 15), ("q2", 145, 15)): shot(nm, az, el)
def check(name, mask, c, sign):
    r = np.asarray(Image.open(OUT + "/man_" + name + ".png"))[:, :, 3] > 128
    ys, xs = np.mgrid[0:1200, 0:900]; zz = 1.1 - (ys + 0.5) / 1000.0; hh = (xs + 0.5 - 450) / 1000.0 * sign
    px = np.clip(np.round(c + hh * S).astype(int), 0, W - 1); py = np.clip(np.round(GROUND - zz * S).astype(int), 0, H - 1)
    ref = mask[py, px] & (zz > 0)
    body = zz < CHIN - 0.004                                             # the head is under the hair on this sheet, so it cannot be scored here
    sc_ = float((r & ref & body).sum() / max(1, ((r | ref) & body).sum()))
    o = np.zeros((1200, 900, 3), np.uint8) + 245
    o[r & ref] = (205, 205, 205); o[r & ~ref] = (230, 60, 60); o[~r & ref] = (60, 110, 255)
    Image.fromarray(o).save(OUT + "/man_check_" + name + ".png"); return sc_
sf = check("front", MF, CF, 1); ss = check("side", MS, CS_, 1)
print("TRIS", tris, "match below the chin: front %.1f%%  side %.1f%%" % (sf * 100, ss * 100))
json.dump({"tris": tris, "match_front": sf, "match_side": ss, "crotch": float(ZC), "armpit": float(ARMPIT)}, open(OUT + "/mannequin.json", "w"))
