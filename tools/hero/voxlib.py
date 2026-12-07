"""Shared by the block-figure steps: grid of cubes -> mesh with outer faces only, and the checking pictures."""
import math
import numpy as np
import bpy
from mathutils import Vector

DIRS = [((1, 0, 0), [(1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1)]), ((-1, 0, 0), [(0, 0, 0), (0, 0, 1), (0, 1, 1), (0, 1, 0)]),
        ((0, 1, 0), [(0, 1, 0), (0, 1, 1), (1, 1, 1), (1, 1, 0)]), ((0, -1, 0), [(0, 0, 0), (1, 0, 0), (1, 0, 1), (0, 0, 1)]),
        ((0, 0, 1), [(0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)]), ((0, 0, -1), [(0, 0, 0), (0, 1, 0), (1, 1, 0), (1, 0, 0)])]

def grid_mesh(name, col, pal, V, origin):
    """col: int grid, -1 = empty, otherwise an index into pal (list of linear rgb)."""
    solid = col >= 0; G = solid.shape; pad = np.pad(solid, 1); VS = []; FS = []; FC = []; off = 0
    for d, q in DIRS:
        nb = pad[1 + d[0]:1 + d[0] + G[0], 1 + d[1]:1 + d[1] + G[1], 1 + d[2]:1 + d[2] + G[2]]
        I = np.argwhere(solid & ~nb); n = len(I)
        for c in q: VS.append((I + np.array(c)) * V + np.array(origin))
        FS.append(np.stack([off + np.arange(n) + j * n for j in range(4)], axis=1)); off += 4 * n
        FC.append(col[I[:, 0], I[:, 1], I[:, 2]])
    me = bpy.data.meshes.new(name); me.from_pydata(np.concatenate(VS).tolist(), [], np.concatenate(FS).tolist())
    for i, c in enumerate(pal):
        m = bpy.data.materials.new("%s_c%d" % (name, i)); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Roughness"].default_value = 1.0; me.materials.append(m)
    me.polygons.foreach_set("material_index", np.concatenate(FC).astype(np.int32)); me.update()
    ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob)
    return ob

def studio():
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 24; sc.cycles.device = "CPU"; sc.cycles.use_denoising = False
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.55
    bpy.ops.mesh.primitive_plane_add(size=8); fl = bpy.context.object
    fm = bpy.data.materials.new("floor"); fm.use_nodes = True; nt = fm.node_tree; ch = nt.nodes.new("ShaderNodeTexChecker")
    ch.inputs["Scale"].default_value = 18; ch.inputs["Color1"].default_value = (0.012, 0.012, 0.014, 1); ch.inputs["Color2"].default_value = (0.03, 0.03, 0.034, 1)
    nt.links.new(ch.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"]); nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1
    fl.data.materials.append(fm); fl.rotation_euler = (0, 0, math.radians(45))
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 3.2; sun.data.angle = 0.02; sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); cam.data.type = "ORTHO"; cam.data.ortho_scale = 1.25; sc.collection.objects.link(cam); sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y = 560, 800
    def shot(path, az, el_deg=20):
        a = math.radians(az); el = math.radians(el_deg); d = Vector((math.sin(a) * math.cos(el), -math.cos(a) * math.cos(el), math.sin(el)))
        cam.location = Vector((0, 0, 0.5)) + d * 4; cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        s = a - 0.9; sun.rotation_euler = Vector((math.sin(s), -math.cos(s), 1.1)).to_track_quat("Z", "Y").to_euler()
        sc.render.filepath = path; bpy.ops.render.render(write_still=True)
    return shot
