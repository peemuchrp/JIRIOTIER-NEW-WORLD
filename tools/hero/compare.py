"""Side-by-side sheet: concept (top), 3D render (middle), the render as outlined pixel art at the concept's grain (bottom).
Run: python3 compare.py <concept image> <render dir> <out png>"""
import sys
from PIL import Image, ImageFilter, ImageChops

concept, O, out = sys.argv[1], sys.argv[2].rstrip("/") + "/", sys.argv[3]
c = Image.open(concept).convert("RGB")
K = 345 / 360                                        # our 1.0 unit is 345 px in a 380 px cell; the concept hero is 360 px
cells = [(60, 230, 250, 630), (295, 230, 485, 630), (530, 230, 720, 630), (765, 230, 965, 630), (985, 230, 1160, 630), (1150, 230, 1310, 630)]
ours = ["stage1", "stage2", "stage3", "stage4", "stage5", "back"]
BG = (44, 52, 60)

def pixel(im, grain=3):
    """shrink to the concept's pixel grain, posterise, add a dark outline, blow back up"""
    w, h = im.width // grain, im.height // grain
    small = im.resize((w, h), Image.BOX)
    a = small.getchannel("A").point(lambda v: 255 if v > 110 else 0)
    rgb = small.convert("RGB").quantize(28, method=Image.Quantize.MEDIANCUT).convert("RGB")
    grown = a.filter(ImageFilter.MaxFilter(3))
    edge = ImageChops.subtract(grown, a)
    res = Image.new("RGB", (w, h), BG)
    res.paste((14, 12, 18), mask=edge); res.paste(rgb, mask=a)
    return res.resize((w * grain, h * grain), Image.NEAREST)

s = Image.new("RGB", (1800, 1210), BG)
for i, (cell, n) in enumerate(zip(cells, ours)):
    im = c.crop(cell); im = im.resize((int(im.width * K), int(im.height * K)), Image.LANCZOS)
    s.paste(im, (i * 300 + (300 - im.width) // 2, 14))
    r = Image.open(O + n + ".png").convert("RGBA").resize((300, 380), Image.LANCZOS)
    flat = Image.new("RGB", (300, 380), BG); flat.paste(r, mask=r.getchannel("A")); s.paste(flat, (i * 300, 410))
    s.paste(pixel(r), (i * 300, 820))
s.save(out)
