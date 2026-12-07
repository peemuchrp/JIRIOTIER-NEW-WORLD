"""Turn the modelled hero into a block (voxel) figure: every piece is sampled into a grid of small cubes that keep the
piece's colour, the inside is filled, and only the outer faces are kept.

Run: python3 voxel.py <hero.glb> <out dir> [blocks per height, default 96]"""
import sys, math
import numpy as np
from scipy import ndimage as ndi
import bpy
from mathutils import Vector

a = sys.argv[1:]
if "--" in a: a = a[a.index("--") + 1:]
SRC, OUT = a[0], a[1].rstrip("/"); N = int(a[2]) if len(a) > 2 else 96
V = 1.0 / N
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
FACE = ("eyeWhite", "iris", "pupil", "glint", "lash", "brow", "mouth")
def prio(n):
    if n == "body": return 0
    if n in ("head", "jaw") or n.startswith("ear") or n == "nose": return 1
    if n.startswith(FACE): return 9
    if n.startswith(("cross", "chestCross", "charm", "buckle", "strap_buckle", "bracerBand", "seam", "coat_R_trim")): return 6
    if n.startswith(("pauldron", "chest_plate", "collar", "scarf", "pouch", "belt")): return 5
    if n.startswith("hair"): return 4
    return 3
X0, Y0 = -0.40, -0.30
G = (int(0.80 / V) + 1, int(0.60 / V) + 1, N + 6)
pr = np.full(G, -1, np.int8); col = np.zeros(G, np.int16)
pal = []; pal_ix = {}
for ob in bpy.data.objects:
    if ob.type != "MESH": continue
    me = ob.data; me.calc_loop_triangles(); M = ob.matrix_world; p = prio(ob.name)
    vs = np.array([M @ v.co for v in me.vertices])
    for t in me.loop_triangles:
        m = me.materials[t.material_index]; c = tuple(round(x, 4) for x in m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value[:3])
        if c not in pal_ix: pal_ix[c] = len(pal); pal.append(c)
        A, B, C = vs[t.vertices[0]], vs[t.vertices[1]], vs[t.vertices[2]]
        n = int(max(np.linalg.norm(B - A), np.linalg.norm(C - A), np.linalg.norm(C - B)) / (V * 0.4)) + 1
        u, w = np.meshgrid(np.arange(n + 1) / n, np.arange(n + 1) / n); k = (u + w) <= 1.0
        P = A + np.outer(u[k], B - A) + np.outer(w[k], C - A)
        I = np.floor((P - np.array([X0, Y0, 0.0])) / V).astype(int)
        ok = ((I >= 0) & (I < np.array(G))).all(axis=1); I = I[ok]
        cur = pr[I[:, 0], I[:, 1], I[:, 2]]; win = p >= cur; I = I[win]
        pr[I[:, 0], I[:, 1], I[:, 2]] = p; col[I[:, 0], I[:, 1], I[:, 2]] = pal_ix[c]
shell = pr >= 0
lab, _ = ndi.label(~shell); outside = lab == lab[0, 0, 0]
solid = ~outside
# the few inner cubes that end up showing take the colour of the nearest shell cube
_, idx = ndi.distance_transform_edt(~shell, return_indices=True); col = col[idx[0], idx[1], idx[2]]
print("cubes", int(solid.sum()), "colours", len(pal))

# ---------------------------------------------------------------- outer faces only
DIRS = [((1, 0, 0), [(1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1)]), ((-1, 0, 0), [(0, 0, 0), (0, 0, 1), (0, 1, 1), (0, 1, 0)]),
        ((0, 1, 0), [(0, 1, 0), (0, 1, 1), (1, 1, 1), (1, 1, 0)]), ((0, -1, 0), [(0, 0, 0), (1, 0, 0), (1, 0, 1), (0, 0, 1)]),
        ((0, 0, 1), [(0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)]), ((0, 0, -1), [(0, 0, 0), (0, 1, 0), (1, 1, 0), (1, 0, 0)])]
pad = np.pad(solid, 1)
verts = []; faces = []; fcol = []
for d, q in DIRS:
    nb = pad[1 + d[0]:1 + d[0] + G[0], 1 + d[1]:1 + d[1] + G[1], 1 + d[2]:1 + d[2] + G[2]]
    I = np.argwhere(solid & ~nb)
    for c in q: verts.append((I + np.array(c)) * V + np.array([X0, Y0, 0.0]))
    b = len(faces) * 0
    fcol.append(col[I[:, 0], I[:, 1], I[:, 2]])
nf = [len(f) for f in fcol]
VS = []; FS = []; off = 0
for i in range(6):
    quad = verts[i * 4:i * 4 + 4]; n = nf[i]
    VS.append(np.concatenate(quad)); FS.append(np.stack([off + np.arange(n) + j * n for j in range(4)], axis=1)); off += 4 * n
VS = np.concatenate(VS); FS = np.concatenate(FS); FC = np.concatenate(fcol)
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
me = bpy.data.meshes.new("hero_vox"); me.from_pydata(VS.tolist(), [], FS.tolist())
for c in pal:
    m = bpy.data.materials.new("c%d" % len(me.materials)); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Roughness"].default_value = 1.0; me.materials.append(m)
me.polygons.foreach_set("material_index", FC.astype(np.int32)); me.update()
ob = bpy.data.objects.new("hero_vox", me); bpy.context.scene.collection.objects.link(ob)
bpy.context.view_layer.objects.active = ob; ob.select_set(True)
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.remove_doubles(threshold=V * 0.01); bpy.ops.object.mode_set(mode="OBJECT")
print("QUADS", len(me.polygons), "TRIS", 2 * len(me.polygons))
bpy.ops.export_scene.gltf(filepath=OUT + "/hero_vox.glb")

# ---------------------------------------------------------------- pictures: three turns on a dark chequered floor
sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 24; sc.cycles.device = "CPU"; sc.cycles.use_denoising = False
sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.55
bpy.ops.mesh.primitive_plane_add(size=8); fl = bpy.context.object
fm = bpy.data.materials.new("floor"); fm.use_nodes = True; nt = fm.node_tree; ch = nt.nodes.new("ShaderNodeTexChecker")
ch.inputs["Scale"].default_value = 18; ch.inputs["Color1"].default_value = (0.012, 0.012, 0.014, 1); ch.inputs["Color2"].default_value = (0.03, 0.03, 0.034, 1)
nt.links.new(ch.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"]); nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1; fl.data.materials.append(fm)
fl.rotation_euler = (0, 0, math.radians(45))
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 3.2; sun.data.angle = 0.02; sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); cam.data.type = "ORTHO"; cam.data.ortho_scale = 1.25; sc.collection.objects.link(cam); sc.camera = cam
sc.render.resolution_x, sc.render.resolution_y = 640, 900
def shot(name, az, el_deg=28):
    a = math.radians(az); el = math.radians(el_deg); d = Vector((math.sin(a) * math.cos(el), -math.cos(a) * math.cos(el), math.sin(el)))
    cam.location = Vector((0, 0, 0.47)) + d * 4; cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    s = a - 0.9; sun.rotation_euler = Vector((math.sin(s), -math.cos(s), 1.1)).to_track_quat("Z", "Y").to_euler()
    sc.render.filepath = OUT + "/vox_" + name + ".png"; bpy.ops.render.render(write_still=True)
for nm, az in (("a", -35), ("b", -90), ("c", 150)): shot(nm, az)
