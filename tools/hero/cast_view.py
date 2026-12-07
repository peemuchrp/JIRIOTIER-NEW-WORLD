"""Check pictures of a coloured cube grid made by cast.py.   Run: python3 cast_view.py <cast_N.npz> <out prefix>"""
import sys
import numpy as np
import bpy
import voxlib
from PIL import Image

src, out = sys.argv[1], sys.argv[2]
bpy.ops.wm.read_factory_settings(use_empty=True)
d = np.load(src); col = d["col"].astype(int); N = col.shape[2] - 2; V = 1.0 / N; o = d["origin"]
pal = [tuple((c / 255.0) ** 2.2) for c in d["pal"]]
ob = voxlib.grid_mesh("cast", col, pal, V, (-o[0] * V, -o[1] * V, 0))
print("tris", len(ob.data.polygons) * 2)
shot = voxlib.studio(); ims = []
if len(sys.argv) > 3:                                                     # close look: two big pictures
    bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1120, 1600
    for nm, az, el in (("F", 0, 6), ("A", 35, 18)): shot("%s_%s.png" % (out, nm), az, el)
    sys.exit()
for nm, az, el in (("f", 0, 8), ("a", 35, 20), ("b", 90, 8), ("c", 145, 20), ("k", 180, 8)):
    shot("%s_%s.png" % (out, nm), az, el); ims.append(Image.open("%s_%s.png" % (out, nm)).convert("RGB"))
s = Image.new("RGB", (560 * len(ims), 800))
for i, im in enumerate(ims): s.paste(im, (i * 560, 0))
s.save(out + "_sheet.png")
