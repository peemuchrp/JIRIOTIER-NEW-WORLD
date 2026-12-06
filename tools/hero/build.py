"""Trial: hero built from numbers. Body = stacked rings; every piece of clothing is its own mesh.
Units: 1.0 = full height incl. hair. +Z up, the hero faces -Y, +X is the hero's left."""
import bpy, bmesh, math, random, sys
from mathutils import Vector, Matrix

OUT = sys.argv[sys.argv.index("--") + 1]
random.seed(7)
bpy.ops.wm.read_factory_settings(use_empty=True)

PAL = {"suit": (0.035, 0.035, 0.045), "skin": (0.80, 0.52, 0.40), "hair": (0.80, 0.82, 0.86), "hair2": (0.55, 0.58, 0.66),
       "leather": (0.20, 0.09, 0.045), "leather2": (0.11, 0.05, 0.03), "red": (0.42, 0.03, 0.04), "red2": (0.22, 0.015, 0.03),
       "steel": (0.62, 0.64, 0.68), "steel2": (0.30, 0.32, 0.38), "ink": (0.02, 0.02, 0.025), "gold": (0.65, 0.45, 0.12),
       "eye": (0.30, 0.12, 0.04)}
MATS = {}
def mat(n):
    if n not in MATS:
        m = bpy.data.materials.new(n); m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*PAL[n], 1); b.inputs["Roughness"].default_value = 1.0
        MATS[n] = m
    return MATS[n]

COLS = {}
def obj(bm, name, m, col):
    me = bpy.data.meshes.new(name); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); me.materials.append(mat(m))
    if col not in COLS:
        COLS[col] = bpy.data.collections.new(col); bpy.context.scene.collection.children.link(COLS[col])
    COLS[col].objects.link(o); return o

def frame(d):
    d = d.normalized(); up = Vector((0, -1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))
    u = d.cross(up).normalized(); v = u.cross(d).normalized(); return u, v

def loft(name, m, col, rings, seg=10, caps=True, a0=0.0, a1=math.tau):
    """rings: [(centre Vector, rx, ry)] ; cross-section axes follow the path. a0..a1 = open arc if not a full turn."""
    bm = bmesh.new(); rows = []; full = abs(a1 - a0 - math.tau) < 1e-6
    n = seg if full else seg + 1
    for i, (c, rx, ry) in enumerate(rings):
        c = Vector(c)
        d = Vector(rings[min(i + 1, len(rings) - 1)][0]) - Vector(rings[max(i - 1, 0)][0])
        u, v = frame(d)
        rows.append([bm.verts.new(c + u * math.cos(a0 + (a1 - a0) * k / seg) * rx + v * math.sin(a0 + (a1 - a0) * k / seg) * ry) for k in range(n)])
    for i in range(len(rows) - 1):
        for k in range(n if full else n - 1):
            bm.faces.new((rows[i][k], rows[i][(k + 1) % n], rows[i + 1][(k + 1) % n], rows[i + 1][k]))
    if caps and full:
        bm.faces.new(rows[0][::-1]); bm.faces.new(rows[-1])
    return obj(bm, name, m, col)

def ball(name, m, col, c, s, seg=10, rings=7):
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1)
    bmesh.ops.scale(bm, vec=s, verts=bm.verts); bmesh.ops.translate(bm, vec=c, verts=bm.verts); return obj(bm, name, m, col)

def box(name, m, col, c, s, rot=None):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1); bmesh.ops.scale(bm, vec=s, verts=bm.verts)
    if rot: bmesh.ops.rotate(bm, matrix=rot, verts=bm.verts)
    bmesh.ops.translate(bm, vec=c, verts=bm.verts); return obj(bm, name, m, col)

def thick(o, t):
    md = o.modifiers.new("t", "SOLIDIFY"); md.thickness = t; md.offset = 1; return o

# ---------------------------------------------------------------- measurements (read off the concept sheet)
TORSO = [(0.415, 0.080, 0.058), (0.455, 0.094, 0.066), (0.50, 0.086, 0.058), (0.545, 0.082, 0.056), (0.60, 0.100, 0.066),
         (0.66, 0.112, 0.068), (0.695, 0.100, 0.060), (0.715, 0.050, 0.044), (0.75, 0.034, 0.034)]
HIP, KNEE, ANK = (0.050, 0.0, 0.435), (0.058, -0.008, 0.245), (0.062, 0.006, 0.055)
SHO, ELB, WRI, HAND = (0.118, 0.0, 0.672), (0.160, 0.006, 0.545), (0.178, -0.016, 0.435), (0.184, -0.022, 0.395)
HEAD = (0.0, -0.004, 0.835)
def mir(p, s): return (p[0] * s, p[1], p[2])
def lerp(a, b, t): return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))
def torso_r(z):
    for a, b in zip(TORSO, TORSO[1:]):
        if a[0] <= z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0]); return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t
    return TORSO[0][1:]

# ---------------------------------------------------------------- 1 body + bodysuit + head + hair
loft("torso", "suit", "base", [((0, 0, z), rx, ry) for z, rx, ry in TORSO], seg=12)
for s, sd in ((1, "L"), (-1, "R")):
    loft("leg" + sd, "suit", "base", [(mir(HIP, s), 0.056, 0.058), (mir(lerp(HIP, KNEE, .5), s), 0.050, 0.052), (mir(KNEE, s), 0.042, 0.044),
                                      (mir(lerp(KNEE, ANK, .4), s), 0.041, 0.044), (mir(ANK, s), 0.030, 0.032)])
    ball("foot" + sd, "suit", "base", (0.064 * s, -0.030, 0.028), (0.036, 0.066, 0.028))
    loft("arm" + sd, "suit", "base", [(mir(SHO, s), 0.040, 0.040), (mir(lerp(SHO, ELB, .5), s), 0.035, 0.035), (mir(ELB, s), 0.030, 0.030),
                                      (mir(lerp(ELB, WRI, .4), s), 0.031, 0.031), (mir(WRI, s), 0.024, 0.024)])
    ball("hand" + sd, "skin", "base", mir(HAND, s), (0.027, 0.030, 0.036), 8, 5)
    ball("ear" + sd, "skin", "base", (0.094 * s, 0.0, 0.825), (0.012, 0.018, 0.022), 6, 4)
    box("eye" + sd, "eye", "base", (0.040 * s, -0.097, 0.822), (0.026, 0.012, 0.022))
    box("brow" + sd, "hair2", "base", (0.040 * s, -0.099, 0.842), (0.034, 0.010, 0.007), Matrix.Rotation(-0.25 * s, 3, "Y"))
ball("head", "skin", "base", HEAD, (0.096, 0.098, 0.100), 12, 8)
ball("hair_cap", "hair", "base", (0, 0.012, 0.862), (0.108, 0.112, 0.100), 12, 8)
def spike(i, base, dirv, ln, w, m="hair"):
    b = Vector(base); d = Vector(dirv).normalized(); u, v = frame(d)
    bm = bmesh.new(); ring = [bm.verts.new(b + (u * math.cos(k * math.tau / 4) + v * math.sin(k * math.tau / 4)) * w) for k in range(4)]
    tip = bm.verts.new(b + d * ln)
    for k in range(4): bm.faces.new((ring[k], ring[(k + 1) % 4], tip))
    bm.faces.new(ring[::-1]); obj(bm, "hair_spike%d" % i, m, "base")
i = 0
for ring_z, cnt, tilt, ln in ((0.045, 12, 0.10, 0.085), (0.0, 13, -0.35, 0.095), (-0.04, 11, -0.9, 0.085), (0.085, 6, 0.9, 0.075)):
    for k in range(cnt):
        a = k * math.tau / cnt + random.uniform(-.2, .2)
        front = math.sin(a) < -0.25
        if front and ring_z <= 0: continue                                  # keep the face clear
        r = math.sqrt(max(0.0, 1 - (ring_z / 0.10) ** 2))
        base = (math.cos(a) * 0.098 * r, 0.012 + math.sin(a) * 0.102 * r, 0.862 + ring_z)
        dirv = (math.cos(a), math.sin(a), (0.9 if front else tilt) + random.uniform(-.15, .15))
        spike(i, base, dirv, ln * random.uniform(.8, 1.25) * (0.7 if front else 1.0), 0.042, "hair" if (k + i) % 4 else "hair2"); i += 1
for k, (x, ln) in enumerate(((-0.075, .06), (-0.04, .04), (0.0, .055), (0.04, .04), (0.075, .06))):      # fringe over the brow
    spike(100 + k, (x, -0.088, 0.915), (x * 0.6, -0.45, -1), ln, 0.026, "hair" if k % 2 else "hair2")

# ---------------------------------------------------------------- 2 belt, cross straps, tabard, boots
def band(name, m, col, z0, z1, grow, seg=12, a0=0.0, a1=math.tau, th=0.008):
    rs = []
    for z in (z0, z1):
        rx, ry = torso_r(z); rs.append(((0, 0, z), rx + grow, ry + grow))
    return thick(loft(name, m, col, rs, seg, caps=False, a0=a0, a1=a1), th)
band("belt", "leather", "st2", 0.452, 0.486, 0.006)
box("buckle", "steel", "st2", (0.0, -0.079, 0.469), (0.034, 0.012, 0.040))
box("pouchL", "leather2", "st2", (0.082, -0.040, 0.440), (0.040, 0.034, 0.052), Matrix.Rotation(0.5, 3, "Z"))
box("pouchR", "leather2", "st2", (-0.090, -0.030, 0.442), (0.034, 0.034, 0.046), Matrix.Rotation(-0.6, 3, "Z"))
box("charm", "gold", "st2", (0.038, -0.082, 0.415), (0.008, 0.006, 0.030)); box("charm2", "gold", "st2", (0.038, -0.082, 0.420), (0.020, 0.006, 0.008))
for s, sd in ((1, "L"), (-1, "R")):                                    # strap from one shoulder to the opposite hip
    rs = [((0.004 * s, 0, 0.59), 0.118, 0.076), ((0.0, 0, 0.60), 0.118, 0.076)]
    o = thick(loft("strap" + sd, "leather", "st2", [((0, 0, -0.011), 0.112, 0.074), ((0, 0, 0.011), 0.112, 0.074)], 12, caps=False), 0.007)
    o.matrix_world = Matrix.Translation((0, 0, 0.585)) @ Matrix.Rotation(0.62 * s, 4, "Y")
    box("strapRing" + sd, "steel", "st2", (0.0, -0.074, 0.592), (0.024, 0.010, 0.024)) if s > 0 else None
def cloth(name, m, a0, a1, z_top, z_bot, flare, seg=7, rows=5):
    bm = bmesh.new(); grid = []
    for r in range(rows + 1):
        t = r / rows; row = []
        for k in range(seg + 1):
            a = a0 + (a1 - a0) * k / seg; z = z_top + (z_bot - z_top) * t
            if r == rows: z += random.choice((0.0, 0.03, 0.055, 0.015))            # torn hem
            rx, ry = torso_r(max(z_top, 0.42)); g = 0.014 + flare * t
            row.append(bm.verts.new((math.cos(a) * (rx + g), math.sin(a) * (ry + g), z)))
        grid.append(row)
    for r in range(rows):
        for k in range(seg): bm.faces.new((grid[r][k], grid[r][k + 1], grid[r + 1][k + 1], grid[r + 1][k]))
    return thick(obj(bm, name, m, "st2"), 0.008)
cloth("tabard_front", "red", math.radians(-100), math.radians(-48), 0.455, 0.215, 0.012, seg=5)
cloth("tabard_back", "red2", math.radians(35), math.radians(100), 0.455, 0.19, 0.016, seg=5)
for s, sd in ((1, "L"), (-1, "R")):
    loft("boot" + sd, "leather", "st2", [(mir(lerp(KNEE, ANK, .62), s), 0.046, 0.048), (mir(ANK, s), 0.040, 0.044), ((0.062 * s, 0.004, 0.02), 0.040, 0.046)])
    ball("bootFoot" + sd, "leather", "st2", (0.064 * s, -0.034, 0.032), (0.044, 0.078, 0.034))
    box("bootSole" + sd, "leather2", "st2", (0.064 * s, -0.030, 0.008), (0.084, 0.150, 0.016))

# ---------------------------------------------------------------- 3 bracers, gloves, greaves
for s, sd in ((1, "L"), (-1, "R")):
    a, b = mir(lerp(ELB, WRI, .12), s), mir(lerp(ELB, WRI, .95), s)
    loft("bracer" + sd, "leather", "st3", [(a, 0.040, 0.040), (lerp(a, b, .5), 0.038, 0.038), (b, 0.033, 0.033)], 8)
    for t, nm in ((0.12, "a"), (0.82, "b")):
        p, q = lerp(a, b, t), lerp(a, b, t + 0.14); loft("bracerBand" + nm + sd, "steel", "st3", [(p, 0.044, 0.044), (q, 0.042, 0.042)], 8)
    ball("glove" + sd, "ink", "st3", mir((HAND[0], HAND[1], HAND[2] + 0.012), s), (0.031, 0.034, 0.028), 8, 5)
    k, a2 = mir(KNEE, s), mir(lerp(KNEE, ANK, .68), s)
    loft("greave" + sd, "steel", "st3", [(mir(lerp(KNEE, ANK, .06), s), 0.050, 0.054), (mir(lerp(KNEE, ANK, .35), s), 0.050, 0.054), (a2, 0.042, 0.046)], 8)
    ball("kneecap" + sd, "steel", "st3", (k[0], k[1] - 0.030, k[2] + 0.006), (0.040, 0.030, 0.044), 8, 5)
    loft("greaveStrap" + sd, "leather2", "st3", [(mir(lerp(KNEE, ANK, .30), s), 0.053, 0.057), (mir(lerp(KNEE, ANK, .38), s), 0.053, 0.057)], 8)

# ---------------------------------------------------------------- 4 scarf
loft("scarf_wrap", "red", "st4", [((0.0, 0.0, 0.690), 0.074, 0.062), ((0.0, -0.004, 0.715), 0.092, 0.080), ((0.0, -0.006, 0.742), 0.094, 0.084), ((0.0, 0.0, 0.765), 0.070, 0.066)], 10)
def tail(name, pts, w, m):
    bm = bmesh.new(); rows = []
    for j, (p, sc) in enumerate(pts):
        p = Vector(p); rows.append((bm.verts.new(p - Vector((w * sc, 0, 0))), bm.verts.new(p + Vector((w * sc, 0, random.uniform(-.02, .02) if j == len(pts) - 1 else 0)))))
    for a, b in zip(rows, rows[1:]): bm.faces.new((a[0], a[1], b[1], b[0]))
    return thick(obj(bm, name, m, "st4"), 0.012)
tail("scarf_tail", [((0.055, 0.060, 0.735), 1.0), ((0.070, 0.105, 0.66), 1.15), ((0.080, 0.125, 0.56), 1.1), ((0.086, 0.135, 0.47), 0.8)], 0.036, "red")
tail("scarf_tail2", [((0.030, 0.070, 0.730), 0.8), ((0.035, 0.112, 0.64), 0.9), ((0.036, 0.128, 0.55), 0.6)], 0.030, "red2")

# ---------------------------------------------------------------- 5 pauldrons + chest emblem
for s, sd in ((1, "L"), (-1, "R")):
    c = (0.132 * s, 0.0, 0.672)
    ball("pauldron" + sd, "steel", "st5", c, (0.062, 0.060, 0.056), 10, 6)
    ball("pauldronRim" + sd, "steel2", "st5", (c[0] + 0.012 * s, 0, c[2] - 0.040), (0.058, 0.056, 0.022), 10, 4)
    R = Matrix.Rotation(-0.55 * s, 3, "Y")
    box("crossV" + sd, "ink", "st5", (c[0] + 0.050 * s, 0, c[2] + 0.004), (0.012, 0.016, 0.060), R)
    box("crossH" + sd, "ink", "st5", (c[0] + 0.050 * s, 0, c[2] + 0.008), (0.012, 0.056, 0.016), R)
bm = bmesh.new()                                                       # shield-shaped chest plate
vs = [bm.verts.new(p) for p in ((-0.040, -0.074, 0.640), (0.040, -0.074, 0.640), (0.044, -0.078, 0.600), (0.0, -0.078, 0.548), (-0.044, -0.078, 0.600))]
bm.faces.new(vs); thick(obj(bm, "chest_plate", "steel", "st5"), 0.012)
box("chestCrossV", "ink", "st5", (0, -0.092, 0.598), (0.012, 0.008, 0.052)); box("chestCrossH", "ink", "st5", (0, -0.092, 0.606), (0.040, 0.008, 0.012))

for o in bpy.data.objects:
    for p in o.data.polygons: p.use_smooth = False

# ---------------------------------------------------------------- export + renders
bpy.ops.export_scene.gltf(filepath=OUT + "/hero_trial.glb", export_apply=True)
print("TRIS", sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" for p in o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.polygons))

sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 12; sc.cycles.device = "CPU"; sc.cycles.use_denoising = False
sc.render.film_transparent = False; sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (0.10, 0.11, 0.13, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 3.0
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 4.0; sun.data.angle = 0.02; sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); cam.data.type = "ORTHO"; cam.data.ortho_scale = 1.12; sc.collection.objects.link(cam); sc.camera = cam
gm = bmesh.new(); bmesh.ops.create_grid(gm, size=3); g = obj(gm, "ground", "suit", "ground"); PAL["ground"] = (0.03, 0.033, 0.04); g.data.materials[0] = mat("ground")
sc.render.resolution_x, sc.render.resolution_y = 300, 380
def shot(name, az, stages):
    for n, c in COLS.items():
        if n.startswith("st"):
            for o in c.objects: o.hide_render = n not in stages
    a = math.radians(az); el = math.radians(24); d = Vector((math.sin(a) * math.cos(el), -math.cos(a) * math.cos(el), math.sin(el)))
    cam.location = Vector((0, 0, 0.5)) + d * 4; cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sun.rotation_euler = (Vector((math.sin(a - 0.9), -math.cos(a - 0.9), 1.3))).to_track_quat("Z", "Y").to_euler()
    sc.render.filepath = OUT + "/" + name + ".png"; bpy.ops.render.render(write_still=True)
ST = ["st2", "st3", "st4", "st5"]
for i in range(5): shot("stage%d" % (i + 1), 28, ST[:i])
shot("back", 208, ST); shot("side", 90, ST); shot("front", 0, ST)
