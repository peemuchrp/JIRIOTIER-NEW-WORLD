"""Sculpt the hero straight from a turnaround sheet (front | side | back, flat views on a plain background).

Shape: every height of the figure is filled from the two silhouettes - the front view gives how far the figure reaches to
the left and right, the side view how far to the front and back - and the stack is turned into one smooth surface.
Skin: the sheet's own artwork is projected back onto that surface (front art on the front, back art on the back, side art
on the flanks), so face, hair, folds and straps are the artist's, not approximations.

Run: python3 sculpt.py <sheet.jpg> <name> <out dir>"""
import sys, math, json
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
from skimage import measure
import bpy, bmesh
from mathutils import Vector

sheet, NAME, OUT = sys.argv[-3], sys.argv[-2], sys.argv[-1].rstrip("/")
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
vol = ndi.gaussian_filter(vol, (1.15, 1.15, 2.2))                        # smoother up and down, so heights do not read as stacked slices
verts, faces, _, _ = measure.marching_cubes(vol, 0.5, spacing=(STEP, STEP, STEP))
verts += np.array([xs[0], ys[0], zs[0]])

# ------------------------------------------------------------------ the sheet as a texture, outlines at the rim pushed inward
allm = MF | MS | MB
inner = ndi.binary_erosion(allm, iterations=max(2, k(3)))
_, idx = ndi.distance_transform_edt(~inner, return_indices=True)
tex = np.asarray(im).copy(); tex[~inner] = tex[idx[0][~inner], idx[1][~inner]]
tex_path = OUT + "/" + NAME + "_skin.png"; Image.fromarray(tex).save(tex_path)

# ------------------------------------------------------------------ Blender: mesh, decimate, project the art
bpy.ops.wm.read_factory_settings(use_empty=True)
me = bpy.data.meshes.new(NAME); me.from_pydata(verts.tolist(), [], faces[:, ::-1].tolist()); me.update()
ob = bpy.data.objects.new(NAME, me); bpy.context.scene.collection.objects.link(ob); bpy.context.view_layer.objects.active = ob
TARGET = 14000
dm = ob.modifiers.new("d", "DECIMATE"); dm.ratio = min(1.0, TARGET / max(1, len(me.polygons)))
bpy.ops.object.modifier_apply(modifier="d")
bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
uv = bm.loops.layers.uv.new("UVMap")
HEAD_Z = 0.70
ASYM = NAME != "body"                                                    # the armour is not mirrored: only the left flank is on the sheet
for f in bm.faces:
    n = f.normal; c = f.calc_center_median()
    h = math.hypot(n.x, n.y) or 1.0
    side = abs(n.x) / h > 0.74 and abs(n.z) < 0.85 and (c.z > HEAD_Z or (ASYM and n.x > 0 and c.z > 0.52 and abs(c.x) < 0.2))   # flanks of the head; the armoured shoulder
    for l in f.loops:
        p = l.vert.co
        if side: px = CS_ + p.y * S
        elif n.y < 0: px = CF + p.x * S
        else: px = CB - p.x * S
        l[uv].uv = (px / W, 1.0 - (GROUND - p.z * S) / H)
    f.smooth = True
bm.to_mesh(me); bm.free()
mat = bpy.data.materials.new(NAME + "_skin"); mat.use_nodes = True; nt = mat.node_tree
bs = nt.nodes["Principled BSDF"]; bs.inputs["Roughness"].default_value = 1.0
tx = nt.nodes.new("ShaderNodeTexImage"); tx.image = bpy.data.images.load(tex_path); tx.interpolation = "Closest"
nt.links.new(tx.outputs["Color"], bs.inputs["Base Color"]); me.materials.append(mat)
bpy.ops.export_scene.gltf(filepath=OUT + "/" + NAME + ".glb", export_apply=True)
print("TRIS", len(me.polygons), "S", S, "GROUND", GROUND, "CF", CF, "CS", CS_, "CB", CB)
json.dump({"S": S, "GROUND": GROUND, "CF": CF, "CS": CS_, "CB": CB, "W": W, "H": H}, open(OUT + "/" + NAME + "_meta.json", "w"))

# ------------------------------------------------------------------ renders for checking
sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 12; sc.cycles.device = "CPU"; sc.cycles.use_denoising = False
sc.render.film_transparent = True; sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.75
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 1.6; sun.data.angle = 0.3; sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); cam.data.type = "ORTHO"; cam.data.ortho_scale = 1.10; sc.collection.objects.link(cam); sc.camera = cam
sc.render.resolution_x, sc.render.resolution_y = 600, 760
ob.visible_shadow = False
def shot(name, az, el_deg):
    a = math.radians(az); el = math.radians(el_deg); d = Vector((math.sin(a) * math.cos(el), -math.cos(a) * math.cos(el), math.sin(el)))
    cam.location = Vector((0, 0, 0.5)) + d * 4; cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sun.rotation_euler = Vector((math.sin(a - 0.5), -math.cos(a - 0.5), 0.9)).to_track_quat("Z", "Y").to_euler()
    sc.render.filepath = OUT + "/" + NAME + "_" + name + ".png"; bpy.ops.render.render(write_still=True)
for nm, az, el in (("front", 0, 0), ("side", 90, 0), ("rear", 180, 0), ("q1", 35, 20), ("q2", -40, 20), ("q3", 140, 20), ("q4", 215, 20)):
    shot(nm, az, el)
