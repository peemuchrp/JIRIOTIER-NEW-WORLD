"""Game-weight smooth model from the painted sculpt: paint every point with its material colour (darker in grooves),
then melt the 1.9 million triangles down to a chosen number.

Run: python3 lowpoly.py <sculpt.npz> <material of every point .npy> <groove .npz with H> <out.glb> <triangles> [picture prefix]"""
import sys
import numpy as np
import bpy
sys.path.insert(0, __file__.rsplit("/", 2)[0])
import voxlib

src, mat, grv, out, target = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], int(sys.argv[5])
BASE = [(232, 235, 240), (244, 196, 160), (182, 34, 44), (46, 46, 56), (126, 80, 52), (176, 184, 198), (228, 182, 62), (118, 44, 36)]   # hair skin red dark brown steel gold eye
bpy.ops.wm.read_factory_settings(use_empty=True)
d = np.load(src); P = d["V"].astype(np.float32); F = d["F"].astype(np.int32); vc = np.load(mat).astype(int); H = np.load(grv)["H"].astype(np.float64)
rgb = (np.array(BASE, float)[vc] / 255.0) ** 2.2 * np.clip(1.0 - H * 1500, 0.45, 1.25)[:, None] ** 2.2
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
m = bpy.data.materials.new("paint"); m.use_nodes = True; nt = m.node_tree; a = nt.nodes.new("ShaderNodeVertexColor"); a.layer_name = "Col"
nt.links.new(a.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"]); nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9; me.materials.append(m)
me.color_attributes.active_color = me.color_attributes["Col"]; me.color_attributes.render_color_index = 0
bpy.ops.export_scene.gltf(filepath=out, export_vertex_color="ACTIVE", export_all_vertex_colors=True)
if len(sys.argv) > 6:
    from PIL import Image
    shot = voxlib.studio(); ims = []
    for nm, az, el in (("f", 0, 8), ("a", 35, 20), ("b", 90, 8), ("c", 145, 20), ("k", 180, 8)):
        shot("%s_%s.png" % (sys.argv[6], nm), az, el); ims.append(Image.open("%s_%s.png" % (sys.argv[6], nm)).convert("RGB"))
    s = Image.new("RGB", (560 * len(ims), 800))
    for i, im in enumerate(ims): s.paste(im, (i * 560, 0))
    s.save(sys.argv[6] + "_sheet.png")
