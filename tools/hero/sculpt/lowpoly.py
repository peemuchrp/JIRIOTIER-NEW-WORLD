"""Game-weight smooth model from the painted sculpt: paint every point with its material colour (darker in grooves),
then melt the 1.9 million triangles down to a chosen number.

Run: python3 lowpoly.py <sculpt.npz> <material of every point .npy> <groove .npz with H> <out.glb> <triangles> [picture prefix]"""
import sys
import numpy as np
import bpy
sys.path.insert(0, __file__.rsplit("/", 2)[0])
import voxlib
from scipy import ndimage as ndi

src, mat, grv, out, target = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], int(sys.argv[5])
BASE = [(226, 229, 236), (232, 180, 146), (158, 38, 46), (56, 52, 64), (112, 74, 54), (190, 192, 200), (214, 170, 70), (70, 36, 30)]   # hair skin red dark brown steel gold eye
bpy.ops.wm.read_factory_settings(use_empty=True)
d = np.load(src); P = d["V"].astype(np.float32); F = d["F"].astype(np.int32); vc = np.load(mat).astype(int); H = np.load(grv)["H"].astype(np.float64)
import os
if os.path.exists(mat.replace("_vc.npy", "_P.npy")): P = np.load(mat.replace("_vc.npy", "_P.npy")).astype(np.float32)        # positions as the painting step left them
# the face is a clean plate of its own (built below); what is left of the sculpted face steps back behind it
FB = 0.004; fraw = np.load(mat.replace("_vc.npy", "_face.npy")).astype(np.float64); fmap = ndi.gaussian_filter(fraw, 3.5); fnear = ndi.gaussian_filter(fraw, 1.0)
FX, FZ0, FZ1 = 0.074, 0.716, 0.800
def plate_y(x, z):                                                        # smooth over the eyes and nose, hugging the real face towards the cheeks and chin
    i = np.clip((np.abs(x) / FB).astype(int), 0, fmap.shape[0] - 1); j = np.clip((z / FB).astype(int), 0, fmap.shape[1] - 1)
    t = np.clip(np.minimum((FX - np.abs(x)) / 0.022, (z - FZ0) / 0.022), 0, 1); t = t * t * (3 - 2 * t)
    return (fmap[i, j] - 0.006) * t + (fnear[i, j] - 0.0025) * (1 - t)
inw = (np.abs(P[:, 0]) < FX + 0.004) & (P[:, 2] > FZ0 - 0.004) & (P[:, 2] < FZ1) & np.isin(vc, [1, 7]) & (P[:, 1] < -0.03)
py_ = plate_y(P[:, 0], P[:, 2]); P[inw, 1] = np.maximum(P[inw, 1], py_[inw] + 0.005).astype(np.float32); vc[vc == 7] = 1
# the fringe is trimmed so the face shows from a camera that looks down: the locks in front of the face are pushed up to a brow line
# and pulled back towards the forehead (whole locks at a time, so none is torn)
L = np.load(grv)["L"]; ax = np.abs(P[:, 0]); line = 0.800 - 0.22 * np.clip(ax - 0.05, 0, 1)
def ramp(v, lo, hi): t = np.clip((v - lo) / (hi - lo), 0, 1); return t * t * (3 - 2 * t)
hairv = vc == 0
zone = hairv * (1 - ramp(ax, 0.088, 0.112)) * (1 - ramp(P[:, 1], -0.055, -0.02)) * (P[:, 2] < line)
wp = np.zeros(L.max() + 1); np.maximum.at(wp, L, zone)
wgt = wp[L] * hairv * (P[:, 2] < line) * (1 - ramp(P[:, 1], -0.03, 0.01)) * (1 - ramp(ax, 0.12, 0.16))
P[:, 2] += (wgt * ((line - (line - P[:, 2]) * 0.12) - P[:, 2])).astype(np.float32)
face = (vc == 1) & (ax > 0.02) & (ax < 0.05) & (P[:, 2] > 0.77) & (P[:, 2] < 0.79) & (P[:, 1] < -0.03); yb = np.percentile(P[face, 1], 30) - 0.012
pull = hairv * (1 - ramp(ax, 0.09, 0.13)) * (1 - ramp(P[:, 2], line, line + 0.10)) * (P[:, 2] > line - 0.03) * (P[:, 1] < yb)
P[:, 1] += (pull * 0.8 * (yb - P[:, 1])).astype(np.float32)
print("face front", round(float(yb + 0.012), 3), "locks lifted", int((wp > 0.5).sum()))
VN0 = np.load(src.replace('.npz', '_vn.npy')).astype(np.float64)
shade = np.clip(1.0 - H * 900, 0.72, 1.08) * (0.88 + 0.12 * VN0[:, 2]); shade[(vc == 1) & (P[:, 2] > 0.70)] = 1.0; shade[vc == 7] = 1.0          # painted light: grooves and undersides darker; the face stays clean
rgb = (np.array(BASE, float)[vc] / 255.0) ** 2.2 * shade[:, None] ** 2.2
t = np.clip(0.30 + 0.70 * (VN0[:, 2] * 0.5 + 0.5) - H * 700, 0, 1)[:, None]; hr = ((np.array([168, 178, 204.0]) / 255) ** 2.2) * (1 - t) + ((np.array([240, 242, 246.0]) / 255) ** 2.2) * t
rgb[vc == 0] = hr[vc == 0]                                                 # hair: white on top, grey-blue underneath and between the locks
me = bpy.data.meshes.new("hero"); me.vertices.add(len(P)); me.vertices.foreach_set("co", P.ravel())
me.loops.add(len(F) * 3); me.loops.foreach_set("vertex_index", F.ravel())
me.polygons.add(len(F)); me.polygons.foreach_set("loop_start", np.arange(len(F), dtype=np.int32) * 3); me.polygons.foreach_set("loop_total", np.full(len(F), 3, np.int32))
me.update(); me.validate()
ca = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT"); ca.data.foreach_set("color", np.concatenate([rgb, np.ones((len(P), 1))], 1).astype(np.float32).ravel())
ob = bpy.data.objects.new("hero", me); bpy.context.scene.collection.objects.link(ob); bpy.context.view_layer.objects.active = ob; ob.select_set(True)
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.remove_doubles(threshold=1e-5); bpy.ops.object.mode_set(mode="OBJECT")
md = ob.modifiers.new("melt", "DECIMATE"); md.ratio = target / len(me.polygons); bpy.ops.object.modifier_apply(modifier="melt")
for p in me.polygons: p.use_smooth = True
print("tris", len(me.polygons), "verts", len(me.vertices))
np.savez_compressed(out.replace(".glb", "_src.npz"), P=P.astype(np.float32), vc=vc.astype(np.int8), L=L.astype(np.int32))   # for the rigging step: material and piece of every sculpt point
# colours go into a picture wrapped round the model, so small things (eyes, buckles) survive however few triangles are left
from scipy.spatial import cKDTree
from scipy import ndimage as ndi
from PIL import Image
TS = 1024
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.quads_convert_to_tris(); bpy.ops.uv.smart_project(island_margin=0.003); bpy.ops.uv.pack_islands(margin=0.003); bpy.ops.object.mode_set(mode="OBJECT")
nl = len(me.loops); uv = np.zeros(nl * 2); me.uv_layers.active.data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
uv[:, 1] = 0.135 + uv[:, 1] * 0.865; me.uv_layers.active.data.foreach_set("uv", uv.ravel()); uv = uv * TS       # the bottom strip of the picture is kept for the face
li = np.zeros(nl, np.int32); me.loops.foreach_get("vertex_index", li); co = np.zeros(len(me.vertices) * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)[li]
pos = np.zeros((TS, TS, 3)); nrm = np.zeros((TS, TS, 3)); hit = np.zeros((TS, TS), bool)
for t in range(nl // 3):
    a_, b_, c_ = uv[3 * t:3 * t + 3]; x0, y0 = np.floor(np.minimum(np.minimum(a_, b_), c_)).astype(int) - 1; x1, y1 = np.ceil(np.maximum(np.maximum(a_, b_), c_)).astype(int) + 1
    x0, y0 = max(x0, 0), max(y0, 0); x1, y1 = min(x1, TS - 1), min(y1, TS - 1)
    if x1 < x0 or y1 < y0: continue
    gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5); den = (b_[1] - c_[1]) * (a_[0] - c_[0]) + (c_[0] - b_[0]) * (a_[1] - c_[1])
    if abs(den) < 1e-9: continue
    w0 = ((b_[1] - c_[1]) * (gx - c_[0]) + (c_[0] - b_[0]) * (gy - c_[1])) / den; w1 = ((c_[1] - a_[1]) * (gx - c_[0]) + (a_[0] - c_[0]) * (gy - c_[1])) / den; w2 = 1 - w0 - w1
    ins = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
    yy, xx = np.where(ins); pos[yy + y0, xx + x0] = w0[ins][:, None] * co[3 * t] + w1[ins][:, None] * co[3 * t + 1] + w2[ins][:, None] * co[3 * t + 2]; hit[yy + y0, xx + x0] = True
    tn = np.cross(co[3 * t + 1] - co[3 * t], co[3 * t + 2] - co[3 * t]); nrm[yy + y0, xx + x0] = tn / (np.linalg.norm(tn) + 1e-12)
VN = np.load(src.replace('.npz', '_vn.npy'))
tree = cKDTree(P); _, nk = tree.query(pos[hit], k=12, workers=-1)                  # nearest point of the sculpt that faces the same way (not a layer hidden underneath)
agree = (VN[nk] * nrm[hit][:, None, :]).sum(2) > 0.2; first = agree.argmax(1); near = nk[np.arange(len(nk)), np.where(agree.any(1), first, 0)]
srgb = np.clip(rgb, 0, 1) ** (1 / 2.2); tex = np.zeros((TS, TS, 3)); tex[hit] = srgb[near]
idx = ndi.distance_transform_edt(~hit, return_distances=False, return_indices=True); tex = tex[idx[0], idx[1]]          # spread over the gaps between islands
# the face plate: a smooth patch over the face window, its picture drawn by hand in the reserved strip (256 x 128 texels)
from PIL import ImageDraw
FW, FH = 256, 128; SKIN = BASE[1]; face = Image.new("RGB", (FW * 4, FH * 4), SKIN); dr = ImageDraw.Draw(face)
def fx(x): return (x + FX) / (2 * FX) * FW * 4
def fz(z): return (FZ1 - z) / (FZ1 - FZ0) * FH * 4
for sx in (-1, 1):
    cx, cz, hw, hh = sx * 0.0340, 0.7745, 0.0185, 0.0165
    dr.ellipse([fx(cx - hw), fz(cz + hh), fx(cx + hw), fz(cz - hh)], fill=(40, 20, 22))                                   # lash and outline
    dr.ellipse([fx(cx - hw * 0.80), fz(cz + hh * 0.55), fx(cx + hw * 0.80), fz(cz - hh * 0.88)], fill=(140, 54, 38))      # iris
    dr.ellipse([fx(cx - hw * 0.45), fz(cz + hh * 0.35), fx(cx + hw * 0.45), fz(cz - hh * 0.55)], fill=(60, 24, 24))       # pupil
    dr.ellipse([fx(cx - sx * hw * 0.2 - hw * 0.60), fz(cz + hh * 0.55), fx(cx - sx * hw * 0.2 - hw * 0.16), fz(cz + hh * 0.10)], fill=(250, 238, 226))   # light
dr.line([fx(-0.007), fz(0.7400), fx(0.007), fz(0.7400)], fill=(170, 108, 90), width=5)                                       # mouth
face = face.resize((FW, FH), Image.LANCZOS); timg = (tex[::-1] * 255).round().astype(np.uint8); timg[TS - FH:TS, 0:FW] = np.asarray(face)
tpath = out.replace(".glb", "_tex.png"); Image.fromarray(timg).save(tpath)
GXN, GZN = 20, 14; gx = np.linspace(-FX, FX, GXN + 1); gz = np.linspace(FZ0, FZ1, GZN + 1); PV = []; PUV = []
for j in range(GZN + 1):
    for i in range(GXN + 1):
        edge = i in (0, GXN) or j in (0, GZN)
        PV.append((gx[i], float(plate_y(np.array([gx[i]]), np.array([gz[j]]))[0]) + (0.006 if edge else 0.0), gz[j])); PUV.append((i / GXN * FW / TS, (FH - j / GZN * FH) / TS))
PF = [(j * (GXN + 1) + i, j * (GXN + 1) + i + 1, (j + 1) * (GXN + 1) + i + 1, (j + 1) * (GXN + 1) + i) for j in range(GZN) for i in range(GXN)]
pm = bpy.data.meshes.new("faceplate"); pm.from_pydata(PV, [], PF); ul = pm.uv_layers.new(name=me.uv_layers.active.name)
for lp in pm.loops: ul.data[lp.index].uv = (PUV[lp.vertex_index][0], 1.0 - (1.0 - PUV[lp.vertex_index][1]))
for p in pm.polygons: p.use_smooth = True
po = bpy.data.objects.new("faceplate", pm); bpy.context.scene.collection.objects.link(po)
img = bpy.data.images.load(tpath); img.pack()
m = bpy.data.materials.new("paint"); m.use_nodes = True; nt = m.node_tree; a = nt.nodes.new("ShaderNodeTexImage"); a.image = img
nt.links.new(a.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"]); nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9; me.materials.append(m)
pm.materials.append(m); bpy.ops.object.select_all(action="DESELECT"); po.select_set(True); ob.select_set(True); bpy.context.view_layer.objects.active = ob; bpy.ops.object.join(); me = ob.data
print("texture", TS, "texels used", int(hit.sum()), "tris with the face plate", sum(len(p.vertices) - 2 for p in me.polygons))
me.color_attributes.remove(me.color_attributes["Col"])
bpy.ops.export_scene.gltf(filepath=out)
if len(sys.argv) > 6:
    from PIL import Image
    shot = voxlib.studio(); ims = []
    for nm, az, el in (("f", 0, 8), ("a", 35, 20), ("b", 90, 8), ("c", 145, 20), ("k", 180, 8)):
        shot("%s_%s.png" % (sys.argv[6], nm), az, el); ims.append(Image.open("%s_%s.png" % (sys.argv[6], nm)).convert("RGB"))
    s = Image.new("RGB", (560 * len(ims), 800))
    for i, im in enumerate(ims): s.paste(im, (i * 560, 0))
    s.save(sys.argv[6] + "_sheet.png")
