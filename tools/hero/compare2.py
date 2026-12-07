"""Straight-on check against the turnaround sheets: sheet view | our render, for front, side and back; body row and full-armour row.
Run: python3 compare2.py <ref dir> <render dir> <out png>"""
import sys, json
from PIL import Image
ref, O, out = sys.argv[1].rstrip("/") + "/", sys.argv[2].rstrip("/") + "/", sys.argv[3]
m = json.load(open(sys.argv[4])); S, G = m["scale_px"], m["ground_y"]
PX = 760 / 1.10                                      # our render: pixels per 1.0 unit
BG = (206, 212, 224); CW, CH = 400, 760
sheet = Image.new("RGB", (CW * 6, CH * 2), BG)
for row, (img, tag) in enumerate((("body_turnaround.jpg", "body"), ("full_turnaround.jpg", "full"))):
    c = Image.open(ref + img).convert("RGB"); K = c.width / 2000.0
    for i, (cx, nm) in enumerate(((400, "front"), (1022, "side"), (1602, "rear"))):
        w = CW * S / PX; x0 = cx * K - w / 2; y0 = G - 1.05 * S
        cell = c.crop((int(x0), int(y0), int(x0 + w), int(y0 + 1.10 * S))).resize((CW, CH), Image.LANCZOS)
        sheet.paste(cell, (i * 2 * CW, row * CH))
        r = Image.open(O + tag + "_" + nm + ".png").convert("RGBA").crop((300 - CW // 2, 0, 300 + CW // 2, 760))
        flat = Image.new("RGB", (CW, CH), BG); flat.paste(r, mask=r.getchannel("A")); sheet.paste(flat, (i * 2 * CW + CW, row * CH))
sheet.resize((CW * 6 * 3 // 4, CH * 2 * 3 // 4), Image.LANCZOS).save(out)
