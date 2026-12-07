"""The hero drawn the way the target picture is drawn: big pixels, three tones of every colour, dark outline,
dark chequered floor with a hard shadow. Three copies of the model stand side by side (front three-quarter, side, back three-quarter).
What it does to the model is only what a game shader can do too: colour x light step, picture made small, outline on edges.

Run: python3 pixel_look.py <model.glb> <out.png> [pixels across, default 240] [camera height in degrees, default 20] [three turns, default 35,90,145]"""
import sys, math
import numpy as np
import bpy
from mathutils import Vector
from PIL import Image
from scipy import ndimage as ndi

src, out = sys.argv[1], sys.argv[2]
AW = int(sys.argv[3]) if len(sys.argv) > 3 else 240; AH = AW * 3 // 4; UP = 5
ELEV = float(sys.argv[4]) if len(sys.argv) > 4 else 20.0; TURNS = tuple(float(v) for v in sys.argv[5].split(",")) if len(sys.argv) > 5 else (35, 90, 145)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
base = [o for o in bpy.data.objects if o.type == "MESH"][0]; me = base.data
base.parent = None; base.matrix_world.identity() if False else None
teximg = next((n.image for mt in me.materials if mt and mt.use_nodes for n in mt.node_tree.nodes if n.type == "TEX_IMAGE" and n.image), None)
def mat(name, build):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree
    for n in list(nt.nodes): nt.nodes.remove(n)
    o = nt.nodes.new("ShaderNodeOutputMaterial"); build(nt, o); return m
def m_albedo(nt, o):
    if teximg: a = nt.nodes.new("ShaderNodeTexImage"); a.image = teximg
    else: a = nt.nodes.new("ShaderNodeVertexColor"); a.layer_name = me.color_attributes[0].name
    e = nt.nodes.new("ShaderNodeEmission"); nt.links.new(a.outputs["Color"], e.inputs["Color"]); nt.links.new(e.outputs[0], o.inputs["Surface"])
def m_flat(c):
    def f(nt, o):
        e = nt.nodes.new("ShaderNodeEmission"); e.inputs["Color"].default_value = (*c, 1); nt.links.new(e.outputs[0], o.inputs["Surface"])
    return f
def m_clay(nt, o):
    d = nt.nodes.new("ShaderNodeBsdfDiffuse"); d.inputs["Color"].default_value = (0.8, 0.8, 0.8, 1); nt.links.new(d.outputs[0], o.inputs["Surface"])
def m_depth(nt, o):
    c = nt.nodes.new("ShaderNodeCameraData"); mp = nt.nodes.new("ShaderNodeMapRange"); mp.inputs["From Min"].default_value = 6; mp.inputs["From Max"].default_value = 10
    e = nt.nodes.new("ShaderNodeEmission"); nt.links.new(c.outputs["View Z Depth"], mp.inputs["Value"]); nt.links.new(mp.outputs[0], e.inputs["Color"]); nt.links.new(e.outputs[0], o.inputs["Surface"])
def m_chk(nt, o):
    ch = nt.nodes.new("ShaderNodeTexChecker"); ch.inputs["Scale"].default_value = 26; ch.inputs["Color1"].default_value = (1, 1, 1, 1); ch.inputs["Color2"].default_value = (0, 0, 0, 1)
    e = nt.nodes.new("ShaderNodeEmission"); nt.links.new(ch.outputs["Color"], e.inputs["Color"]); nt.links.new(e.outputs[0], o.inputs["Surface"])
MA = mat("albedo", m_albedo); MC = mat("clay", m_clay); MD = mat("depth", m_depth); MK = mat("black", m_flat((0, 0, 0))); MW = mat("white", m_flat((1, 1, 1))); MF = mat("chk", m_chk)
sc = bpy.context.scene
heroes = []
for i, az in enumerate(TURNS):
    ob = base if i == 0 else base.copy()
    if i: sc.collection.objects.link(ob)
    ob.rotation_mode = "XYZ"; ob.rotation_euler = (0, 0, math.radians(-az)); ob.location = ((i - 1) * 0.6, 0, 0); heroes.append(ob)
for p in me.polygons: p.use_smooth = True
bpy.ops.mesh.primitive_plane_add(size=12); fl = bpy.context.object; fl.rotation_euler = (0, 0, math.radians(45))
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.use_denoising = False; sc.cycles.filter_width = 0.01; sc.view_settings.view_transform = "Standard"
sc.render.resolution_x, sc.render.resolution_y = AW, AH; sc.render.image_settings.color_depth = "16"
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; bg = w.node_tree.nodes["Background"]
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 3.0; sun.data.angle = 0.01; sc.collection.objects.link(sun)
sun.rotation_euler = Vector((-0.55, -0.75, 1.0)).to_track_quat("Z", "Y").to_euler()
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); cam.data.type = "ORTHO"; cam.data.ortho_scale = 1.78; sc.collection.objects.link(cam); sc.camera = cam
el = math.radians(ELEV); d = Vector((0, -math.cos(el), math.sin(el))); cam.location = Vector((0, 0, 0.5)) + d * 8; cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
def shoot(hm, fm, samples, world, soft=False):
    sc.cycles.filter_width = 1.1 if soft else 0.01
    me.materials.clear(); me.materials.append(hm); fl.data.materials.clear(); fl.data.materials.append(fm)
    bg.inputs[0].default_value = (1, 1, 1, 1); bg.inputs[1].default_value = world; sc.cycles.samples = samples
    sc.render.filepath = out + ".tmp.png"; bpy.ops.render.render(write_still=True)
    return np.asarray(Image.open(out + ".tmp.png").convert("RGB")).astype(np.float64) / 255.0
alb = shoot(MA, MK, 16, 0.0, True); mask = shoot(MW, MK, 1, 0.0)[:, :, 0] > 0.5; chk = shoot(MK, MF, 1, 0.0)[:, :, 0] > 0.5
dep = shoot(MD, MD, 1, 0.0)[:, :, 0]; sun.data.use_shadow = False; lit = shoot(MC, MC, 32, 0.22, True)[:, :, 0]                 # the hero is lit by which way a surface faces, not by its own shadows
sun.data.use_shadow = True; shd = shoot(MC, MC, 16, 0.22, True)[:, :, 0]                   # the floor does take the shadow
print("light inside the hero, percentiles 10..90:", np.percentile(lit[mask], [10, 30, 50, 70, 90]).round(2))
# three steps of light; a step down also slides the colour a little towards blue-violet, as painted pixel art does
a, b = np.percentile(lit[mask], [24, 58]); step = np.where(lit > b, 2, np.where(lit > a, 1, 0))
F = np.array([[0.50, 0.46, 0.56], [0.76, 0.74, 0.80], [1.0, 1.0, 1.0]])
lum = (alb * [0.3, 0.55, 0.15]).sum(2, keepdims=True); img = np.clip(alb * F[step] ** (1.0 - 0.62 * lum), 0, 1)        # light colours shade less than dark ones
# floor: two dark tones, darker in the shadow
fa = np.where(chk, 0.165, 0.125)[:, :, None] * np.array([1.0, 1.0, 1.06]); fl_lit = np.median(shd[~mask]); floor = np.where((shd > fl_lit * 0.6)[:, :, None], fa, fa * 0.45)
img = np.where(mask[:, :, None], img, floor)
# outline: the hero's own edge pixels and every jump in depth get the darkest tone
er = ndi.binary_erosion(mask, structure=np.ones((3, 3))); edge = mask & ~er
jump = np.zeros_like(mask)
for ax, sh in ((0, 1), (0, -1), (1, 1), (1, -1)): jump |= mask & ((np.roll(dep, sh, ax) - dep) < -0.010)
img = np.where(edge[:, :, None], img * 0.42, np.where(jump[:, :, None], img * 0.62, img))
im = Image.fromarray((img * 255).round().astype(np.uint8)); im.save(out.replace(".png", "_1x.png")); im.resize((AW * UP, AH * UP), Image.NEAREST).save(out)
print("saved", out, "hero pixels", int(mask.sum()))
