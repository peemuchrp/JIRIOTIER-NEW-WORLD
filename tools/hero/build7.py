"""Hero, modelled from the turnaround sheets in ref/ (body shape from bodymesh.py, everything else built piece by piece).
Units: 1.0 = full height incl. hair. +Z up, the hero faces -Y, +X is the hero's left.
Collections: base (body, head, hair) and st2..st5 (equipment stages); every piece is its own mesh.
Run: python3 build3.py -- <out dir>"""
import bpy, bmesh, math, random, sys
from mathutils import Vector, Matrix

OUT = sys.argv[sys.argv.index("--") + 1]
random.seed(11)
bpy.ops.wm.read_factory_settings(use_empty=True)

PAL = {"suit": (0.040, 0.040, 0.052), "suit2": (0.075, 0.075, 0.095), "skin": (0.96, 0.62, 0.43), "hair": (0.80, 0.81, 0.83), "hair2": (0.56, 0.61, 0.71),
       "leather": (0.23, 0.105, 0.05), "leather2": (0.12, 0.055, 0.03), "red": (0.45, 0.035, 0.045), "red2": (0.24, 0.016, 0.03),
       "steel": (0.54, 0.56, 0.61), "steel2": (0.33, 0.35, 0.42), "ink": (0.022, 0.022, 0.03), "gold": (0.70, 0.48, 0.12),
       "eye": (0.26, 0.09, 0.03), "ground": (0.03, 0.033, 0.04)}
MATS = {}
def mat(n):
    if n not in MATS:
        m = bpy.data.materials.new(n); m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*PAL[n], 1); b.inputs["Roughness"].default_value = 1.0
        MATS[n] = m
    return MATS[n]

COLS = {}
def obj(bm, name, m, col, smooth=False, sub=0):
    me = bpy.data.meshes.new(name); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); me.materials.append(mat(m))
    for p in me.polygons: p.use_smooth = smooth
    if sub: o.modifiers.new("s", "SUBSURF").levels = sub; o.modifiers["s"].render_levels = sub
    if col not in COLS:
        COLS[col] = bpy.data.collections.new(col); bpy.context.scene.collection.children.link(COLS[col])
    COLS[col].objects.link(o); return o

def V(p): return Vector(p)
def mir(p, s): return (p[0] * s, p[1], p[2])
def lerp(a, b, t): return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))

def frame(d, hint=None):
    d = d.normalized(); up = V(hint) if hint is not None else (V((0, -1, 0)) if abs(d.y) < 0.9 else V((1, 0, 0)))
    u = d.cross(up)
    if u.length < 1e-5: u = d.cross(V((1, 0, 0)))
    u.normalize(); v = u.cross(d).normalized(); return u, v

def loft(name, m, col, rings, seg=12, caps=True, a0=0.0, a1=math.tau, smooth=False, sub=0, hint=None):
    """rings: [(centre, rx, ry)]; cross-sections follow the path. a0..a1 gives an open arc instead of a full turn."""
    bm = bmesh.new(); rows = []; full = abs(a1 - a0 - math.tau) < 1e-6; n = seg if full else seg + 1
    for i, (c, rx, ry) in enumerate(rings):
        c = V(c); d = V(rings[min(i + 1, len(rings) - 1)][0]) - V(rings[max(i - 1, 0)][0]); u, v = frame(d, hint)
        rows.append([bm.verts.new(c + u * math.cos(a0 + (a1 - a0) * k / seg) * rx + v * math.sin(a0 + (a1 - a0) * k / seg) * ry) for k in range(n)])
    for i in range(len(rows) - 1):
        for k in range(n if full else n - 1):
            bm.faces.new((rows[i][k], rows[i][(k + 1) % n], rows[i + 1][(k + 1) % n], rows[i + 1][k]))
    if caps and full:
        bm.faces.new(rows[0][::-1]); bm.faces.new(rows[-1])
    return obj(bm, name, m, col, smooth, sub)

def ball(name, m, col, c, s, seg=12, rings=8, smooth=False, sub=0, rot=None):
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1)
    bmesh.ops.scale(bm, vec=s, verts=bm.verts)
    if rot: bmesh.ops.rotate(bm, matrix=rot, verts=bm.verts)
    bmesh.ops.translate(bm, vec=c, verts=bm.verts); return obj(bm, name, m, col, smooth, sub)

def box(name, m, col, c, s, rot=None):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1); bmesh.ops.scale(bm, vec=s, verts=bm.verts)
    if rot: bmesh.ops.rotate(bm, matrix=rot, verts=bm.verts)
    bmesh.ops.translate(bm, vec=c, verts=bm.verts); return obj(bm, name, m, col)

def thick(o, t, off=1):
    md = o.modifiers.new("t", "SOLIDIFY"); md.thickness = t; md.offset = off; return o

def face_to(n):
    """rotation taking +Z onto direction n"""
    return V((0, 0, 1)).rotation_difference(V(n).normalized()).to_matrix()

# ================================================================ measurements (concept: 360 px tall, ground y=600)
# Values below come from measure.py run on ref/body_turnaround.jpg (front view = widths, side view = depths); see body.json
TORSO = [(0.305, 0.050, 0.046), (0.345, 0.100, 0.074), (0.380, 0.113, 0.078), (0.415, 0.106, 0.077), (0.470, 0.091, 0.076), (0.510, 0.088, 0.080), (0.547, 0.100, 0.080),
         (0.590, 0.124, 0.083), (0.622, 0.134, 0.075), (0.641, 0.114, 0.064), (0.660, 0.097, 0.053), (0.679, 0.062, 0.044), (0.705, 0.046, 0.042)]
HIP, KNEE, ANK = (0.064, 0.0, 0.350), (0.078, -0.006, 0.226), (0.094, 0.002, 0.070)
SHO, ELB, WRI, HAND = (0.128, 0.0, 0.612), (0.172, 0.004, 0.520), (0.236, -0.012, 0.422), (0.262, -0.022, 0.372)
HC = V((0.0, -0.004, 0.795)); HR = 0.102                               # skull centre and radius: chin 0.687, face 0.205 wide
def torso_r(z):
    for a, b in zip(TORSO, TORSO[1:]):
        if a[0] <= z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0]); return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t
    return TORSO[0][1:]

# ================================================================ base: bodysuit, head, hair
# ---- body: the shape filled from the front and side silhouettes of ref/body_turnaround.jpg (bodymesh.py), in plain colours
import os, numpy as np
_d = np.load(os.path.join(os.path.dirname(os.path.abspath(__file__)), "body_mesh.npz"))
me = bpy.data.meshes.new("body"); me.from_pydata(_d["verts"].tolist(), [], _d["faces"][:, ::-1].tolist()); me.update()
body = bpy.data.objects.new("body", me); me.materials.append(mat("suit")); me.materials.append(mat("skin"))
COLS["base"] = bpy.data.collections.new("base"); bpy.context.scene.collection.children.link(COLS["base"]); COLS["base"].objects.link(body)
bpy.context.view_layer.objects.active = body
dm = body.modifiers.new("d", "DECIMATE"); dm.ratio = 5200 / len(me.polygons); bpy.ops.object.modifier_apply(modifier="d")
arm_dir = (V(WRI) - V(ELB)).normalized()
for p in me.polygons:
    c = p.center; p.use_smooth = True
    if (V((abs(c.x), c.y, c.z)) - V(WRI)).dot(arm_dir) > -0.006 and abs(c.x) > 0.19: p.material_index = 1     # hands are bare

# ---- head: skull, jaw, ears, and a face laid onto the surface
HEAD_E = (HC, V((HR, HR * 1.04, HR))); JAW_E = (HC + V((0, -0.010, -0.060)), V((0.072, 0.078, 0.052)))
ball("head", "skin", "base", HEAD_E[0], HEAD_E[1], 16, 12, True, 1)
ball("jaw", "skin", "base", JAW_E[0], JAW_E[1], 12, 8, True, 1)
def ysurf(x, z):
    """front surface of the face at (x, z)"""
    best = 1.0
    for c, r in (HEAD_E, JAW_E):
        q = 1 - ((x - c.x) / r.x) ** 2 - ((z - c.z) / r.z) ** 2
        if q > 0: best = min(best, c.y - r.y * math.sqrt(q))
    return best if best < 1.0 else HC.y
def patch(name, m, outline, layer):
    """a flat shape painted onto the face: outline is [(x, z)], it is laid on the surface and lifted a hair by layer"""
    bm = bmesh.new(); cx = sum(p[0] for p in outline) / len(outline); cz = sum(p[1] for p in outline) / len(outline)
    mk = lambda x, z: bm.verts.new((x, ysurf(x, z) - 0.0016 * layer, z))
    c = mk(cx, cz); mids = [mk(cx + (x - cx) * 0.5, cz + (z - cz) * 0.5) for x, z in outline]; rim = [mk(x, z) for x, z in outline]; n = len(outline)
    for i in range(n):
        j = (i + 1) % n; f1 = bm.faces.new((c, mids[i], mids[j])); f2 = bm.faces.new((mids[i], rim[i], rim[j], mids[j]))
    bm.normal_update()
    for f in bm.faces:
        if f.normal.y > 0: f.normal_flip()
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new(name, me); me.materials.append(mat(m))
    for p in me.polygons: p.use_smooth = True
    COLS["base"].objects.link(o); o.visible_shadow = False; return o
def oval(cx, cz, rx, rz, n=14, p=2.4):
    out = []
    for i in range(n):
        a = i * math.tau / n; ca, sa = math.cos(a), math.sin(a)
        out.append((cx + rx * math.copysign(abs(ca) ** (2 / p), ca), cz + rz * math.copysign(abs(sa) ** (2 / p), sa)))
    return out
PAL.update({"white": (0.90, 0.88, 0.86), "iris": (0.34, 0.055, 0.045), "pupil": (0.10, 0.02, 0.025), "iris2": (0.62, 0.20, 0.10), "brow": (0.30, 0.33, 0.42), "lip": (0.52, 0.24, 0.18), "skin2": (0.62, 0.34, 0.25)})
EZ = HC.z - 0.034
for s, sd in ((1, "L"), (-1, "R")):
    ex = 0.047 * s
    ball("ear" + sd, "skin", "base", ((HR - 0.001) * s, 0.012, HC.z - 0.030), (0.012, 0.020, 0.028), 8, 6, True)
    patch("eyeWhite" + sd, "white", oval(ex, EZ, 0.027, 0.018), 1)
    patch("iris" + sd, "iris", oval(ex - 0.002 * s, EZ, 0.019, 0.019, p=2.8), 2)
    patch("irisLow" + sd, "iris2", oval(ex - 0.002 * s, EZ - 0.010, 0.012, 0.006), 3)
    patch("pupil" + sd, "pupil", oval(ex - 0.002 * s, EZ + 0.003, 0.009, 0.010), 3)
    patch("glint" + sd, "white", oval(ex - 0.002 * s - 0.008, EZ + 0.009, 0.005, 0.005, 8), 4)
    lash = [(ex + t * 0.030 * s, EZ + 0.0225 - 0.007 * t * t + (0.003 if t > 0.6 else 0)) for t in (-1, -0.6, -0.2, 0.2, 0.6, 1)]
    lash += [(ex + t * 0.031 * s, EZ + 0.0165 - 0.006 * t * t - (0.007 if t > 0.9 else 0)) for t in (1, 0.6, 0.2, -0.2, -0.6, -1)]
    patch("lash" + sd, "ink", lash, 4)
    patch("brow" + sd, "brow", [(ex - 0.026 * s, EZ + 0.035), (ex, EZ + 0.042), (ex + 0.028 * s, EZ + 0.046), (ex + 0.029 * s, EZ + 0.042), (ex, EZ + 0.038), (ex - 0.025 * s, EZ + 0.031)], 2)
patch("mouth", "lip", [(-0.010, HC.z - 0.079), (0, HC.z - 0.0805), (0.010, HC.z - 0.079), (0.010, HC.z - 0.0825), (0, HC.z - 0.084), (-0.010, HC.z - 0.0825)], 1)
patch("nose", "skin2", oval(0.003, HC.z - 0.058, 0.004, 0.005, 8), 1)

# ---- hair, from ref/head_views.jpg: a full mass (0.316 wide, 0.32 deep, top at 0.965) covered by long flat locks
#      that start at the crown and sweep one way round the head, in three layers; the fringe falls over the brow
HM = HC + V((0.0, 0.034, 0.046)); HS = V((0.130, 0.146, 0.118))
def hs(az, el, k=1.0):
    a, e = math.radians(az), math.radians(el)
    return HM + V((math.cos(a) * math.cos(e) * HS.x, math.sin(a) * math.cos(e) * HS.y, math.sin(e) * HS.z)) * k
bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=12, radius=1)
bmesh.ops.scale(bm, vec=HS, verts=bm.verts); bmesh.ops.translate(bm, vec=HM, verts=bm.verts)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if (v.co.y < HC.y - 0.030 and v.co.z < HC.z + 0.052) or v.co.z < HC.z - 0.066], context="VERTS")
obj(bm, "hair_mass", "hair2", "base", True, 1).visible_shadow = False
def tube(name, pts, widths, m, th=0.3, seg=6):
    """a lock through pts: flat (th = thickness / width), lying on the hair mass, ending in a point"""
    bm = bmesh.new(); rows = []; n = len(pts)
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]); nrm = (p - HM).normalized(); side = d.cross(nrm)
        if side.length < 1e-6: side = V((1, 0, 0))
        side.normalize(); nrm = side.cross(d).normalized()
        rows.append([bm.verts.new(p + (side * math.cos(k * math.tau / seg) + nrm * math.sin(k * math.tau / seg) * th) * widths[i]) for k in range(seg)])
    for i in range(n - 1):
        for k in range(seg): bm.faces.new((rows[i][k], rows[i][(k + 1) % seg], rows[i + 1][(k + 1) % seg], rows[i + 1][k]))
    bm.faces.new(rows[0][::-1]); bm.faces.new(rows[-1])
    o = obj(bm, name, m, "base", True, 0); o.visible_shadow = False; return o
def leaf(name, az, el0, el1, swirl, W, out, m, droop=0.0, n=9, th=0.30):
    pts, ws = [], []
    for i in range(n):
        t = i / (n - 1)
        pts.append(hs(az - swirl * (1 - t), el0 + (el1 - el0) * t, 1.04 + out * t ** 3.2) + V((0, 0, droop * t * t)))
        ws.append(W * max(0.03, math.sin(math.pi * (0.14 + 0.86 * t)) ** 0.7))
    return tube(name, pts, ws, m, th)
n = 0
for k in range(9):                                                     # under layer: nape and behind the ears, tips down and out
    leaf("hair_low%d" % n, 2 + k * 22 + random.uniform(-5, 5), 18, -44 + random.uniform(-5, 5), 14, 0.048, 0.42, "hair2", droop=-0.026); n += 1
for k in range(12):                                                    # middle layer: the widest tips, at ear height
    az = -44 + k * 24.5 + random.uniform(-5, 5)
    leaf("hair_mid%d" % n, az, 56, -6 + random.uniform(-9, 9), 36, 0.058, 0.46, "hair" if k % 4 else "hair2", droop=-0.004); n += 1
for k in range(9):                                                     # top layer: from the crown, swept round
    az = -100 + k * 40 + random.uniform(-7, 7)
    leaf("hair_top%d" % n, az, 84, 26 + random.uniform(-8, 8), 62, 0.064, 0.34, "hair", droop=0.010); n += 1
for az, el1, out, W in ((150, 68, 0.50, 0.034), (112, 62, 0.40, 0.032), (46, 66, 0.30, 0.030)):
    leaf("hair_ahoge%d" % n, az, 84, el1, 70, W, out, "hair", th=0.5); n += 1
def face_pt(az, z, k=1.07):
    a = math.radians(az); r = math.sqrt(max(1e-6, HR * HR - min(HR * 0.95, abs(z - HC.z)) ** 2))
    return V((HC.x + math.cos(a) * r * k, HC.y + math.sin(a) * r * 1.04 * k, z))
def strand(name, az, tip_z, W, m, daz=6.0):
    r0, mid, tip = hs(az, 34, 0.98), face_pt(az, HC.z + 0.074, 1.17), face_pt(az + daz, tip_z, 1.07)
    pts = [r0 * (1 - t) ** 2 + mid * 2 * t * (1 - t) + tip * t * t for t in (i / 7 for i in range(8))]
    return tube(name, pts, [W * max(0.03, math.sin(math.pi * (0.2 + 0.8 * i / 7)) ** 0.7) for i in range(8)], m, 0.36)
for az, tip_z, W, m, daz in ((-178, HC.z - 0.080, 0.030, "hair2", 4), (-160, HC.z - 0.020, 0.034, "hair", 6), (-140, HC.z + 0.030, 0.036, "hair", 8), (-118, HC.z + 0.036, 0.030, "hair", 8),
                             (-97, HC.z - 0.034, 0.024, "hair", 5), (-80, HC.z + 0.034, 0.028, "hair", -6), (-60, HC.z + 0.036, 0.032, "hair", -8), (-40, HC.z + 0.028, 0.036, "hair", -8),
                             (-20, HC.z - 0.020, 0.034, "hair", -6), (-2, HC.z - 0.080, 0.030, "hair2", -4)):
    strand("hair_fringe%d" % n, az, tip_z, W, m, daz); n += 1


def shell(name, m, col, pred, off, smooth=True):
    """a piece of clothing made from the body itself: the faces where pred(centre) holds, pushed out by off"""
    bm = bmesh.new(); bm.from_mesh(body.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not pred(f.calc_center_median())], context="FACES")
    bm.normal_update()
    for v in bm.verts: v.co += v.normal * off
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new(name, me); me.materials.append(mat(m))
    for p in me.polygons: p.use_smooth = smooth; p.material_index = 0
    md = o.modifiers.new("t", "SOLIDIFY"); md.thickness = off; md.offset = -1
    if col not in COLS:
        COLS[col] = bpy.data.collections.new(col); bpy.context.scene.collection.children.link(COLS[col])
    COLS[col].objects.link(o); return o
def arm_t(c):
    """position along the forearm: 0 at the elbow, 1 at the wrist (either arm)"""
    p = V((abs(c.x), c.y, c.z)); a = V(ELB); d = V(WRI) - a
    return (p - a).dot(d) / d.length_squared if abs(c.x) > 0.13 else -9.0
shell("boots", "leather", "st2", lambda c: c.z < 0.092, 0.012)
shell("boot_soles", "leather2", "st2", lambda c: c.z < 0.016, 0.018, False)
shell("gloves", "ink", "st3", lambda c: 0.97 < arm_t(c) < 1.30, 0.006)
BV = np.array([v.co[:] for v in body.data.vertices])
def fit(name, m, col, A, B, ts, off, seg=10):
    """a clean sleeve round a limb from A to B: at each t its radius is read off the body there, plus off"""
    A, B = V(A), V(B); d = (B - A); ln = d.length; d = d / ln; rings = []
    rel = BV - np.array(A[:]); along = rel @ np.array(d[:]); rad = np.linalg.norm(rel - np.outer(along, np.array(d[:])), axis=1)
    dn = np.array(d[:]); cs, rs_ = [], []
    for t in ts:
        sel = (np.abs(along - t * ln) < 0.020) & (rad < 0.075)
        flat = rel[sel] - np.outer(along[sel], dn); c = flat.mean(axis=0)
        cs.append(c); rs_.append(float(np.percentile(np.linalg.norm(flat - c, axis=1), 85)))
    cs = np.array(cs); tt = np.array(ts)
    if len(ts) > 2:                                                     # a straight sleeve: centres on a fitted line, radii smoothed
        cs = np.stack([np.polyval(np.polyfit(tt, cs[:, k], 1), tt) for k in range(3)], axis=1)
        rs_ = [0.25 * rs_[max(i - 1, 0)] + 0.5 * rs_[i] + 0.25 * rs_[min(i + 1, len(rs_) - 1)] for i in range(len(rs_))]
    else: cs[:] = cs.mean(axis=0); rs_ = [max(rs_)] * len(rs_)
    for t, c, r in zip(ts, cs, rs_): rings.append((A + d * (t * ln) + V(c.tolist()), r + off, r + off))
    return loft(name, m, col, rings, seg)
for s_, sd in ((1, "L"), (-1, "R")):
    e, w_ = mir(ELB, s_), mir(WRI, s_)
    fit("bracer" + sd, "leather", "st3", e, w_, (0.08, 0.25, 0.45, 0.65, 0.85, 0.96), 0.010)
    fit("bracerBandA" + sd, "steel", "st3", e, w_, (0.06, 0.20), 0.016); fit("bracerBandB" + sd, "steel", "st3", e, w_, (0.82, 0.97), 0.015)
    fit("bracerStrap" + sd, "leather2", "st3", e, w_, (0.46, 0.57), 0.014)
    kn, an = mir(KNEE, s_), mir(ANK, s_)
    fit("greave" + sd, "steel", "st3", kn, an, (-0.04, 0.15, 0.35, 0.55, 0.75, 0.92), 0.010)
    fit("greaveTop" + sd, "steel2", "st3", kn, an, (-0.05, 0.04), 0.014); fit("greaveStrap" + sd, "leather2", "st3", kn, an, (0.44, 0.54), 0.014)
    fit("bootCuff2" + sd, "leather2", "st2", kn, an, (0.84, 0.98), 0.017)
    fit("cuff" + sd, "suit", "base", e, w_, (0.90, 1.0), 0.004)

# ================================================================ stage 2: belt, cross straps, pouches, tabard, boots
def band(name, m, col, z0, z1, grow, seg=14, th=0.010):
    rs = []
    for z in (z0, z1):
        rx, ry = torso_r(z); rs.append(((0, 0, z), rx + grow, ry + grow))
    return thick(loft(name, m, col, rs, seg, caps=False), th)
band("belt", "leather", "st2", 0.425, 0.468, 0.008)
box("buckle", "steel", "st2", (-0.012, -0.090, 0.446), (0.046, 0.014, 0.050)); box("buckle_in", "leather2", "st2", (-0.012, -0.096, 0.446), (0.024, 0.008, 0.028))
box("pouchA", "leather", "st2", (0.086, -0.072, 0.418), (0.058, 0.040, 0.066), Matrix.Rotation(0.75, 3, "Z"))
box("pouchA_flap", "leather2", "st2", (0.090, -0.078, 0.443), (0.064, 0.044, 0.022), Matrix.Rotation(0.75, 3, "Z"))
box("pouchB", "leather", "st2", (0.126, -0.020, 0.420), (0.044, 0.040, 0.058), Matrix.Rotation(1.35, 3, "Z"))
box("pouchC", "leather2", "st2", (-0.120, 0.030, 0.420), (0.040, 0.044, 0.054), Matrix.Rotation(-1.2, 3, "Z"))
box("charm_v", "gold", "st2", (0.034, -0.096, 0.392), (0.008, 0.008, 0.034)); box("charm_h", "gold", "st2", (0.034, -0.096, 0.398), (0.022, 0.008, 0.008))
for s, sd in ((1, "L"), (-1, "R")):                                    # straps: over one shoulder, under the other arm
    o = thick(loft("strap" + sd, "leather", "st2", [((0, 0, -0.014), 0.116, 0.090), ((0, 0, 0.014), 0.116, 0.090)], 14, caps=False), 0.009)
    o.matrix_world = Matrix.Translation((0, 0, 0.545)) @ Matrix.Rotation(0.62 * s, 4, "Y")
box("strap_buckle", "steel", "st2", (0.0, -0.092, 0.548), (0.036, 0.012, 0.036), Matrix.Rotation(0.78, 3, "Y"))
box("strap_buckle_in", "leather2", "st2", (0.0, -0.097, 0.548), (0.019, 0.008, 0.019), Matrix.Rotation(0.78, 3, "Y"))
def cloth(name, m, col, a0, a1, z_top, hem0, hem1, flare, seg=6, rows=5, rag=0.03, lean=0.0, th=0.009):
    """a hanging panel round the hips: hem slopes from hem0 (at a0) to hem1 (at a1) and is torn"""
    bm = bmesh.new(); grid = []
    for r in range(rows + 1):
        t = r / rows; row = []
        for k in range(seg + 1):
            f = k / seg; a = a0 + (a1 - a0) * f; zb = hem0 + (hem1 - hem0) * f
            if r == rows: zb += random.choice((0.0, rag, rag * 1.8, rag * 0.5)) * (0.4 if k in (0, seg) else 1.0)
            z = z_top + (zb - z_top) * t; rx, ry = torso_r(0.40); g = 0.012 + flare * t
            row.append(bm.verts.new((math.cos(a) * (rx + g) + lean * t, math.sin(a) * (ry + g), z)))
        grid.append(row)
    for r in range(rows):
        for k in range(seg): bm.faces.new((grid[r][k], grid[r][k + 1], grid[r + 1][k + 1], grid[r + 1][k]))
    return thick(obj(bm, name, m, col), th)
cloth("tabard_front", "red", "st2", math.radians(-88), math.radians(-18), 0.432, 0.250, 0.170, 0.022, lean=0.020)
cloth("tabard_back", "red2", "st2", math.radians(20), math.radians(84), 0.432, 0.190, 0.240, 0.022, seg=5)
cloth("coat_R", "suit2", "st2", math.radians(-172), math.radians(-112), 0.432, 0.330, 0.300, 0.014, seg=3, rows=2, rag=0.0)
cloth("coat_R_trim", "steel", "st2", math.radians(-116), math.radians(-109), 0.432, 0.300, 0.296, 0.016, seg=1, rows=2, rag=0.0, th=0.011)
cloth("coat_back", "suit2", "st2", math.radians(118), math.radians(200), 0.432, 0.310, 0.330, 0.014, seg=3, rows=2, rag=0.0)

# ================================================================ stage 3: bracers, gloves, greaves, suit trim
for s, sd in ((1, "L"), (-1, "R")):
    a, b = mir(lerp(ELB, WRI, .05), s), mir(lerp(ELB, WRI, .92), s)
    sh0, sh1, sh2 = mir(lerp(KNEE, ANK, .02), s), mir(lerp(KNEE, ANK, .34), s), mir(lerp(KNEE, ANK, .80), s)
    k = mir(KNEE, s)
    ball("kneecap" + sd, "steel", "st3", (k[0], k[1] - 0.034, k[2] + 0.012), (0.043, 0.032, 0.052), 8, 5)
    box("greaveRidge" + sd, "steel2", "st3", (lerp(sh0, sh2, .5)[0], lerp(sh0, sh2, .5)[1] - 0.060, lerp(sh0, sh2, .5)[2]), (0.012, 0.012, 0.110))
    loft("kneeStrap" + sd, "leather2", "st3", [(mir(lerp(HIP, KNEE, .86), s), 0.049, 0.053), (mir(lerp(HIP, KNEE, .96), s), 0.047, 0.051)], 8)
for s in (1, -1):                                                      # the pale seams down the chest of the suit
    box("seam%d" % s, "steel2", "st3", (0.044 * s, -0.080, 0.500), (0.007, 0.010, 0.090))

# ================================================================ stage 4: scarf
for i, (z, rx, ry, tx, ty) in enumerate(((0.640, 0.142, 0.102, 0.24, 0.0), (0.672, 0.124, 0.096, -0.12, 0.07), (0.700, 0.100, 0.084, 0.10, -0.06))):
    o = loft("scarf_wrap%d" % i, "red" if i != 1 else "red2", "st4", [((0, 0, -0.022), rx * 0.80, ry * 0.80), ((0, 0, -0.010), rx, ry), ((0, 0, 0.010), rx, ry), ((0, 0, 0.022), rx * 0.80, ry * 0.80)], 12)
    o.matrix_world = Matrix.Translation((0, -0.004, z)) @ Matrix.Rotation(tx, 4, "X") @ Matrix.Rotation(ty, 4, "Y")
ball("scarf_knot", "red2", "st4", (0.062, 0.062, 0.668), (0.034, 0.030, 0.034), 8, 5)
def tail(name, pts, m):
    bm = bmesh.new(); rows = []
    for j, (p, w) in enumerate(pts):
        p = V(p); e = V((0.75, -0.66, 0)) * w; dz = random.uniform(-.03, .03) if j == len(pts) - 1 else 0
        rows.append((bm.verts.new(p - e), bm.verts.new(p + V((0, 0, dz * 0.4))), bm.verts.new(p + e + V((0, 0, dz)))))
    for a, b in zip(rows, rows[1:]):
        bm.faces.new((a[0], a[1], b[1], b[0])); bm.faces.new((a[1], a[2], b[2], b[1]))
    return thick(obj(bm, name, m, "st4"), 0.014)
tail("scarf_tail", [((0.060, 0.070, 0.665), 0.024), ((0.078, 0.100, 0.600), 0.032), ((0.088, 0.116, 0.520), 0.036), ((0.094, 0.124, 0.450), 0.032), ((0.098, 0.128, 0.400), 0.020)], "red")
tail("scarf_tail2", [((0.040, 0.078, 0.662), 0.020), ((0.048, 0.108, 0.592), 0.026), ((0.052, 0.122, 0.530), 0.022), ((0.054, 0.128, 0.480), 0.012)], "red2")

# ================================================================ stage 5: pauldrons, chest plate
for s, sd in ((1, "L"),):                                              # one pauldron only: the hero's left shoulder
    c = V((0.142 * s, 0.0, 0.628)); tilt = Matrix.Rotation(-0.42 * s, 3, "Y")
    ball("pauldron" + sd, "steel", "st5", c, (0.068, 0.068, 0.046), 10, 6, False, 0, tilt)
    ball("pauldronLow" + sd, "steel", "st5", c + V((0.022 * s, 0, -0.040)), (0.060, 0.062, 0.036), 10, 5, False, 0, Matrix.Rotation(-0.75 * s, 3, "Y"))
    ball("pauldronRim" + sd, "steel2", "st5", c + V((0.030 * s, 0, -0.066)), (0.054, 0.056, 0.014), 10, 4, False, 0, Matrix.Rotation(-0.75 * s, 3, "Y"))
    for nn, tag in ((V((0.62 * s, -0.55, 0.56)), "f"), (V((0.62 * s, 0.55, 0.56)), "b")):      # the black cross, front and back of each plate
        nn.normalize(); Rm = face_to(nn); p = c + V((nn.x * 0.066, nn.y * 0.066, nn.z * 0.045))
        up = (V((0, 0, 1)) - nn * nn.z).normalized(); sdv = nn.cross(up).normalized()
        Rb = Matrix((sdv, up, nn)).transposed()
        box("crossV" + tag + sd, "ink", "st5", p, (0.016, 0.058, 0.012), Rb); box("crossH" + tag + sd, "ink", "st5", p + up * 0.004, (0.052, 0.016, 0.012), Rb)
bm = bmesh.new()
vs = [bm.verts.new(p) for p in ((-0.050, -0.084, 0.612), (0.050, -0.084, 0.612), (0.054, -0.090, 0.556), (0.0, -0.090, 0.490), (-0.054, -0.090, 0.556))]
bm.faces.new(vs); thick(obj(bm, "chest_plate", "steel", "st5"), 0.014)
box("chestCrossV", "ink", "st5", (0, -0.106, 0.552), (0.014, 0.008, 0.060)); box("chestCrossH", "ink", "st5", (0, -0.106, 0.561), (0.046, 0.008, 0.014))
for s, sd in ((1, "L"), (-1, "R")):
    box("collar" + sd, "steel", "st5", (0.074 * s, -0.052, 0.626), (0.064, 0.016, 0.046), Matrix.Rotation(-0.5 * s, 3, "Z") @ Matrix.Rotation(-0.5 * s, 3, "Y"))

# ================================================================ export + renders
bpy.ops.export_scene.gltf(filepath=OUT + "/hero.glb", export_apply=True)
dg = bpy.context.evaluated_depsgraph_get()
print("TRIS", sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" for p in o.evaluated_get(dg).data.polygons), "PIECES", len(bpy.data.objects))

sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 16; sc.cycles.device = "CPU"; sc.cycles.use_denoising = False
sc.render.film_transparent = True; sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.20, 0.22, 0.27, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 1.5
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 2.3; sun.data.use_shadow = False; sun.data.angle = 0.05; sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); cam.data.type = "ORTHO"; cam.data.ortho_scale = 1.10; sc.collection.objects.link(cam); sc.camera = cam
sc.render.resolution_x, sc.render.resolution_y = 600, 760
def shot(name, az, stages, el_deg=20):
    cam.data.ortho_scale = 1.10
    for nm, c in COLS.items():
        if nm.startswith("st"):
            for o in c.objects: o.hide_render = nm not in stages
    a = math.radians(az); el = math.radians(el_deg); d = V((math.sin(a) * math.cos(el), -math.cos(a) * math.cos(el), math.sin(el)))
    cam.location = V((0, 0, 0.5)) + d * 4; cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sun.rotation_euler = V((math.sin(a - 0.55), -math.cos(a - 0.55), 0.75)).to_track_quat("Z", "Y").to_euler()
    sc.render.filepath = OUT + "/" + name + ".png"; bpy.ops.render.render(write_still=True)
ST = ["st2", "st3", "st4", "st5"]
for i in range(5): shot("stage%d" % (i + 1), 30, ST[:i])
shot("back", 205, ST)
import os as _os
if _os.environ.get("HEADDBG"):
    cam.data.ortho_scale = 0.45
    for hide in (False, True):
        for o in bpy.data.objects:
            if o.name.startswith("hair"): o.hide_render = hide
        for nm_, c_ in COLS.items():
            if nm_.startswith("st"):
                for o in c_.objects: o.hide_render = True
        d = V((math.sin(0.4), -math.cos(0.4), 0.2)).normalized(); cam.location = V((0, 0, 0.82)) + d * 4; cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = OUT + "/dbg%d.png" % hide; bpy.ops.render.render(write_still=True)
    sys.exit(0)
for nm, az in (("front", 0), ("side", 90), ("rear", 180)):
    shot("full_" + nm, az, ST, 0); shot("body_" + nm, az, [], 0)
