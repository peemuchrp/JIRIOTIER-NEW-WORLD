"""The hero as a block figure, starting simple: every body part is a small box of cubes that turns as one piece at its joint
(no bending skin), and every piece of equipment is painted cube by cube on top. 48 cubes tall.
Parts are separate objects named <part>__<slot>; slot is one of base, head, body, arms, legs, boots, cape,
so a slot can be hidden or swapped later without touching the others.

Run: python3 blocks.py <out dir>"""
import sys, math
import numpy as np
import bpy
import voxlib

a = sys.argv[1:]
if "--" in a: a = a[a.index("--") + 1:]
OUT = a[0].rstrip("/")
N = 48; V = 1.0 / N
C = {"hair": (232, 234, 236), "hair2": (178, 190, 208), "skin": (240, 190, 150), "skin2": (212, 158, 122), "lash": (58, 34, 36), "iris": (150, 68, 40), "iris2": (206, 120, 70),
     "suit": (40, 40, 48), "suit2": (62, 62, 76), "red": (190, 30, 40), "red2": (142, 22, 32), "leather": (122, 74, 46), "leather2": (88, 52, 34),
     "steel": (178, 182, 192), "steel2": (122, 128, 142), "steel3": (216, 218, 224), "ink": (26, 24, 30), "gold": (228, 182, 62), "boot": (112, 68, 44), "sole": (62, 40, 30)}
VOX = {}                                                                # (x, y, z) -> (colour, part, slot); x: hero's left is +, y: front is -, z: up
def put(x, y, z, col, part, slot): VOX[(x, y, z)] = (col, part, slot)
def box(x0, x1, y0, y1, z0, z1, col, part, slot):
    for x in range(x0, x1):
        for y in range(y0, y1):
            for z in range(z0, z1): put(x, y, z, col, part, slot)
def ring(x0, x1, y0, y1, z0, z1, col, part, slot):                       # only the outer wall of a box
    for x in range(x0, x1):
        for y in range(y0, y1):
            if x in (x0, x1 - 1) or y in (y0, y1 - 1):
                for z in range(z0, z1): put(x, y, z, col, part, slot)
def both(f):                                                            # run once for the left (+x) and once mirrored for the right
    f(1, "L"); f(-1, "R")
def mx(s, x0, x1): return (x0, x1) if s > 0 else (-x1, -x0)

# ------------------------------------------------------------------ legs and boots
def leg(s, S):
    x0, x1 = mx(s, 1, 6)
    box(x0, x1, -3, 2, 11, 16, "suit", "thigh_" + S, "base"); ring(x0, x1, -3, 2, 13, 14, "leather2", "thigh_" + S, "legs")
    box(x0, x1, -3, 2, 3, 11, "suit", "shin_" + S, "base")
    box(x0, x1, -4, 2, 5, 11, "steel", "shin_" + S, "legs")                # greave: front and sides, one cube proud at the front
    for z in range(5, 11): put(x0 + 2, -4, z, "steel3", "shin_" + S, "legs")   # ridge down the middle
    for z in (6, 9):
        for x in range(x0, x1):
            for y in range(-1, 2):
                if x in (x0, x1 - 1) or y == 1: put(x, y, z, "leather2", "shin_" + S, "legs")
    box(x0, x1, -4, -3, 5, 6, "steel2", "shin_" + S, "legs")
    box(x0 + 1, x1 - 1, -5, -3, 10, 12, "steel3", "shin_" + S, "legs")     # knee cap
    box(x0, x1, -3, 2, 3, 5, "boot", "shin_" + S, "boots")
    box(x0, x1, -5, 3, 1, 3, "boot", "foot_" + S, "boots"); box(x0, x1, -6, 3, 0, 1, "sole", "foot_" + S, "boots")
    box(x0, x1, -6, -5, 1, 2, "boot", "foot_" + S, "boots"); ring(x0, x1, -3, 3, 3, 4, "leather2", "foot_" + S, "boots")
both(leg)
# ------------------------------------------------------------------ hips, belt, pouches, cloth
box(-6, 6, -4, 3, 16, 22, "suit", "hips", "base")
ring(-7, 7, -5, 4, 12, 20, "suit2", "hips", "body")                       # coat skirt, open at the front
for x in range(-3, 4):
    for z in range(12, 20): VOX.pop((x, -5, z), None)
for x in (-7, 6):
    for y in range(-5, 4): put(x, y, 12, "steel2", "hips", "body")
ring(-7, 7, -5, 4, 20, 22, "leather", "hips", "body"); box(-1, 1, -6, -5, 20, 22, "steel3", "hips", "body"); put(-1, -6, 20, "steel2", "hips", "body")
box(7, 9, -3, 1, 16, 20, "leather", "hips", "body"); box(7, 9, -3, 1, 19, 20, "leather2", "hips", "body"); put(8, -1, 18, "steel", "hips", "body")
box(-4, -1, 4, 6, 16, 20, "leather", "hips", "body"); box(-4, -1, 4, 6, 19, 20, "leather2", "hips", "body")
box(-9, -7, -2, 1, 17, 20, "leather2", "hips", "body")
for i, x in enumerate(range(-2, 4)):                                      # red cloth at the front, torn edge
    for z in range((9, 7, 10, 8, 11, 9)[i], 20): put(x, -6, z, "red" if (x + z) % 5 else "red2", "hips", "body")
for x, z in ((0, 16), (1, 16), (0, 17), (1, 17), (0, 15), (1, 15), (-1, 16), (2, 16)): put(x, -6, z, "gold", "hips", "body")
for z in range(13, 19): put(0, -6, z, "gold", "hips", "body") if z in (14, 15, 16, 17) else None
for i, x in enumerate(range(-4, 5)):                                      # red cloth at the back
    for z in range((10, 8, 11, 9, 7, 10, 8, 11, 9)[i], 20): put(x, 4, z, "red2" if (x * 3 + z) % 4 == 0 else "red", "hips", "body")
# ------------------------------------------------------------------ chest, plate, straps
box(-6, 6, -4, 4, 22, 31, "suit", "chest", "base")
box(-4, 4, -5, -4, 24, 30, "steel", "chest", "body"); box(-3, 3, -5, -4, 23, 24, "steel2", "chest", "body"); box(-4, 4, -5, -4, 29, 30, "steel3", "chest", "body")
for z in range(24, 29): put(-1, -5, z, "ink", "chest", "body"); put(0, -5, z, "ink", "chest", "body")
for x in range(-2, 2): put(x, -5, 26, "ink", "chest", "body"); put(x, -5, 27, "ink", "chest", "body")
for x in range(-6, 6):                                                    # two straps crossing, front and back
    z = 22 + int(round((x + 6) * 0.72)); z2 = 22 + int(round((5 - x) * 0.72))
    for y in (-5, 4):
        if not (y == -5 and -4 <= x < 4 and 24 <= z < 30): put(x, y, z, "leather", "chest", "body")
        if not (y == -5 and -4 <= x < 4 and 24 <= z2 < 30): put(x, y, z2, "leather", "chest", "body")
put(-1, 4, 26, "steel", "chest", "body"); put(0, 4, 26, "steel", "chest", "body")
for x in (-6, 5):
    for y in range(-4, 4): put(x, y, 30, "leather", "chest", "body")
# pauldron: one shoulder only, the hero's left
box(5, 11, -4, 4, 27, 33, "steel", "chest", "body")
for x, y in ((5, -4), (5, 3), (10, -4), (10, 3)):
    for z in range(27, 33): VOX.pop((x, y, z), None) if z >= 31 else None
for y in (-4, 3):
    for x in range(5, 11): VOX.pop((x, y, 32), None)
for y in range(-4, 4): VOX.pop((10, y, 32), None); put(10, y, 27, "steel2", "chest", "body")
for x in range(5, 11):
    for y in (-4, 3): put(x, y, 27, "steel2", "chest", "body")
box(6, 10, -3, 3, 32, 33, "steel3", "chest", "body")
for z in range(28, 32): put(10, -1, z, "ink", "chest", "body"); put(10, 0, z, "ink", "chest", "body")
for y in range(-2, 2): put(10, y, 29, "ink", "chest", "body"); put(10, y, 30, "ink", "chest", "body")
for x in range(7, 9):                                                     # the same cross on the front face
    for z in range(28, 32): put(x, -4, z, "ink", "chest", "body")
for x in range(6, 10): put(x, -4, 29, "ink", "chest", "body"); put(x, -4, 30, "ink", "chest", "body")
# ------------------------------------------------------------------ arms
def arm(s, S):
    x0, x1 = mx(s, 6, 10)
    box(x0, x1, -2, 2, 23, 30, "suit", "upper_arm_" + S, "base");
    box(x0, x1, -2, 2, 17, 23, "suit", "fore_arm_" + S, "base"); box(x0, x1, -2, 2, 17, 23, "leather", "fore_arm_" + S, "arms")
    for z in (18, 22): ring(x0, x1, -2, 2, z, z + 1, "steel", "fore_arm_" + S, "arms")
    ring(x0, x1, -2, 2, 20, 21, "leather2", "fore_arm_" + S, "arms")
    box(x0, x1, -2, 2, 14, 17, "skin", "hand_" + S, "base"); box(x0, x1, -2, 2, 15, 17, "ink", "hand_" + S, "arms")
both(arm)
# ------------------------------------------------------------------ neck, scarf
box(-2, 2, -2, 2, 31, 33, "skin", "chest", "base")
for z, (xa, xb, ya, yb) in {30: (-6, 6, -5, 5), 31: (-7, 7, -6, 5), 32: (-6, 6, -6, 5), 33: (-5, 5, -5, 4)}.items():
    for x in range(xa, xb):
        for y in range(ya, yb):
            if (x, y, z) not in VOX or VOX[(x, y, z)][2] == "base" and VOX[(x, y, z)][0] != "skin" or z >= 31:
                if not (-2 <= x < 2 and -2 <= y < 2): put(x, y, z, "red2" if z in (30, 32) and (x + y) % 3 == 0 else "red", "chest", "cape")
for z in range(15, 31):                                                    # tails down the back, torn ends
    for x in range(1, 5):
        if z >= (16, 18, 15, 17)[x - 1]: put(x, 5, z, "red2" if x == 1 or z % 6 == 0 else "red", "chest", "cape")
for z in range(21, 31):
    for x in range(-3, 0):
        if z >= (22, 21, 23)[x + 3]: put(x, 5, z, "red2" if z % 5 == 0 else "red", "chest", "cape")
# ------------------------------------------------------------------ head, face, hair
box(-5, 5, -6, 5, 33, 45, "skin", "head", "base")
for x, y in ((-5, -6), (4, -6), (-5, 4), (4, 4)):
    for z in range(33, 45): VOX.pop((x, y, z), None)
for x in range(-5, 5):
    for y in (-6, 4): VOX.pop((x, y, 33), None)
for sx in (1, -3):                                                        # eyes: two wide, three tall
    for x in (sx, sx + 1): put(x, -6, 40, "lash", "head", "base"); put(x, -6, 39, "iris", "head", "base"); put(x, -6, 38, "iris2", "head", "base")
put(-1, -6, 35, "skin2", "head", "base"); put(0, -6, 35, "skin2", "head", "base")
def hair(x, y, z, shade=False):
    if (x, y, z) not in VOX or VOX[(x, y, z)][0] in ("hair", "hair2"): put(x, y, z, "hair2" if shade else "hair", "head", "base")
HC = (-0.5, -0.8, 40.5); HR = (7.6, 8.0, 7.4)                              # the hair as a rounded mass around the head (15 wide, 16 deep, top at 48)
def hairline(x, y):
    if y < -6: return {-5: 38, -4: 40, -3: 42, -2: 41, -1: 39, 0: 38, 1: 41, 2: 42, 3: 40, 4: 38}.get(x, 37)     # fringe: strands between and beside the eyes
    if y > 4: return 34 + (x * x + 3 * y) % 3                               # back: to the nape, uneven
    return 36 + (y + 9) % 2                                                 # sides: over the ears
for x in range(-9, 9):
    for y in range(-10, 9):
        if y < -7: continue                                                # the fringe stands only one cube off the face
        for z in range(33, 49):
            e = ((x + 0.5 - HC[0]) / HR[0]) ** 2 + ((y + 0.5 - HC[1]) / HR[1]) ** 2 + ((z + 0.5 - HC[2]) / HR[2]) ** 2
            if e > 1.0 or z < hairline(x, y): continue
            hair(x, y, z, shade=(y > -6 and z < hairline(x, y) + 2) or (y > 5 and z < 39))
for x in range(-6, 6):                                                     # a one-cube layer of hair over the whole head box, so no skin shows through
    for y in range(-7, 6):
        inside = -5 <= x < 5 and -6 <= y < 5
        for z in range(33, 46):
            if z < hairline(x, y) and not (inside and z == 45): continue
            if (inside and z == 45) or (not inside and z < 45): hair(x, y, z, shade=(y > -6 and z < hairline(x, y) + 2))
def spike(p, d, n, w):
    """a tuft: n cubes along direction d from p, w cubes thick at the root, one at the tip"""
    L = math.sqrt(sum(v * v for v in d)); d = [v / L for v in d]
    for k in range(n):
        r = max(0, round((w - 1) * (1 - k / max(1, n - 1))))
        c = [p[i] + d[i] * k for i in range(3)]
        for dx in range(-r, 1):
            for dy in range(-r, 1):
                hair(int(round(c[0])) + dx, int(round(c[1])) + dy, int(round(c[2])), shade=(d[2] < -0.2 and dy == 0 and k < n - 1))
for p, d, n, w in (((-1, -1, 46), (-0.5, -0.3, 1), 4, 3), ((3, 2, 46), (0.4, 0.3, 1), 5, 3), ((-4, 4, 45), (-0.6, 0.5, 1), 3, 2), ((5, -2, 45), (0.7, -0.4, 1), 3, 2),
                   ((7, -1, 43), (1, -0.2, 0.3), 4, 3), ((7, 4, 41), (1, 0.4, -0.1), 4, 3), ((-6, 0, 43), (-1, -0.1, 0.35), 4, 3), ((-6, 4, 40), (-1, 0.5, -0.15), 4, 3),
                   ((3, 7, 42), (0.3, 1, 0.25), 4, 3), ((-2, 7, 39), (-0.3, 1, -0.25), 4, 3), ((6, 6, 44), (0.7, 0.8, 0.5), 3, 2), ((-5, 6, 44), (-0.8, 0.7, 0.4), 3, 2),
                   ((7, -4, 40), (1, -0.4, -0.35), 3, 2), ((-6, -4, 40), (-1, -0.4, -0.35), 3, 2), ((1, 7, 36), (0.1, 0.8, -0.6), 3, 2)):
    spike(p, d, n, w)

# ------------------------------------------------------------------ meshes: one object per (part, slot), outer faces only
bpy.ops.wm.read_factory_settings(use_empty=True)
MATS = {}
def mat(c):
    if c not in MATS:
        m = bpy.data.materials.new(c); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*[(v / 255) ** 2.2 for v in C[c]], 1); b.inputs["Roughness"].default_value = 1.0; MATS[c] = m
    return MATS[c]
PIVOT = {"hips": (0, 0, 19), "chest": (0, 0, 22), "head": (0, 0, 33), "thigh_": (3.5, 0, 16), "shin_": (3.5, 0, 11), "foot_": (3.5, 0, 3),
         "upper_arm_": (8, 0, 29), "fore_arm_": (8, 0, 23), "hand_": (8, 0, 17)}
groups = {}
for (x, y, z), (c, part, slot) in VOX.items(): groups.setdefault((part, slot), {})[(x, y, z)] = c
solid = set(VOX); tris = 0
for (part, slot), vox in sorted(groups.items()):
    key = part[:-1] if part[-1] in "LR" and part[-2] == "_" else part; px, py, pz = PIVOT[key]
    if part.endswith("_R"): px = -px
    verts = []; faces = []; fmat = []; names = []
    for (x, y, z), c in vox.items():
        for d, q in voxlib.DIRS:
            nb = (x + d[0], y + d[1], z + d[2])
            if nb in vox or (nb in solid and VOX[nb][2] == "base" and slot == "base"): continue    # hidden between cubes of the same piece
            k = len(verts); verts += [((x + cx - px) * V, (y + cy - py) * V, (z + cz - pz) * V) for cx, cy, cz in q]; faces.append((k, k + 1, k + 2, k + 3))
            if c not in names: names.append(c)
            fmat.append(names.index(c))
    me = bpy.data.meshes.new(part + "__" + slot); me.from_pydata(verts, [], faces)
    for c in names: me.materials.append(mat(c))
    me.polygons.foreach_set("material_index", fmat); me.update()
    ob = bpy.data.objects.new(part + "__" + slot, me); ob.location = (px * V, py * V, pz * V); bpy.context.scene.collection.objects.link(ob); tris += 2 * len(faces)
print("cubes", len(VOX), "pieces", len(groups), "TRIS", tris, "height", max(z for _, _, z in VOX) + 1)
bpy.ops.export_scene.gltf(filepath=OUT + "/hero_blocks.glb")
shot = voxlib.studio()
for nm, az in (("a", 35), ("b", 90), ("c", 145), ("f", 0)): shot(OUT + "/blocks_" + nm + ".png", az, 24 if nm != "f" else 8)
