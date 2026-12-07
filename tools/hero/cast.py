"""Block figure cast from a painted sculpt: the sculpt gives the shape, its painted pieces give the colours.

  shape   - the sculpt's surface points are dropped into a grid of cubes (N cubes tall) and the inside is filled
  colours - every outer cube takes the material most of its points have (hair, skin, red cloth, dark cloth, leather, steel, eye)
            and one of three tones of it: light where the surface faces up or forward, dark in grooves and underneath

Run: python3 cast.py <sculpt.npz: V (unit height, feet on 0, front -Y), F> <normals.npy> <material of every point .npy> <groove depth .npz with H> <out dir> [N]
Writes <out>/cast_<N>.npz: col (int grid, -1 empty, else index into pal), pal (sRGB), origin (grid index of the point on the floor under the middle)."""
import sys
import numpy as np
from scipy import ndimage as ndi

SRC, NRM, MAT, GRV, OUT = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5].rstrip("/")
N = int(sys.argv[6]) if len(sys.argv) > 6 else 96
TONES = {"hair": [(176, 186, 204), (224, 228, 234), (247, 248, 249)], "skin": [(206, 150, 118), (240, 190, 150), (252, 214, 180)], "red": [(120, 22, 34), (176, 32, 44), (208, 54, 58)],
         "dark": [(28, 28, 36), (44, 44, 54), (66, 66, 80)], "brown": [(84, 52, 34), (122, 78, 50), (152, 102, 66)], "steel": [(112, 120, 136), (168, 176, 190), (216, 220, 228)],
         "gold": [(170, 120, 40), (228, 182, 62), (250, 220, 120)], "eye": [(70, 26, 24), (120, 44, 36), (160, 70, 50)]}
CLS = ["hair", "skin", "red", "dark", "brown", "steel", "gold", "eye"]
PAL = np.array([t for c in CLS for t in TONES[c]], float)

d = np.load(SRC); P = d["V"].astype(np.float64); VN = np.load(NRM).astype(np.float64); vc = np.load(MAT).astype(int); H = np.load(GRV)["H"].astype(np.float64)
light = 0.5 + 0.38 * VN[:, 2] - 0.22 * VN[:, 1] + 0.10 * VN[:, 0] - np.clip(H * 900, -0.25, 0.45)
GX = int(np.ceil(np.abs(P[:, 0]).max() * N)) + 2; GY = int(np.ceil(np.abs(P[:, 1]).max() * N)) + 2; GZ = N + 2
I = np.floor(P * N).astype(int) + [GX, GY, 0]; I[:, 2] = np.clip(I[:, 2], 0, GZ - 1)
shape = (2 * GX, 2 * GY, GZ); flat = np.ravel_multi_index(I.T, shape)
cnt = np.zeros((np.prod(shape), len(CLS))); np.add.at(cnt, (flat, vc), 1)
lsum = np.bincount(flat, light, np.prod(shape)); n = cnt.sum(1)
occ = (n > 0).reshape(shape); solid = ndi.binary_fill_holes(occ)
mat = cnt.argmax(1); lit = lsum / np.maximum(n, 1)
tone = np.ones(len(lit), int)                                             # three tones of every material, by rank within the material
for k in range(len(CLS)):
    m = (n > 0) & (mat == k)
    if m.any(): a, b = np.quantile(lit[m], [0.22, 0.62]); tone[m] = np.where(lit[m] < a, 0, np.where(lit[m] < b, 1, 2))
col = np.where(n > 0, mat * 3 + tone, -1).reshape(shape)
idx = ndi.distance_transform_edt(col < 0, return_distances=False, return_indices=True)         # inside cubes: colour of the nearest outer one
col = np.where(solid, col[idx[0], idx[1], idx[2]], -1)
np.savez_compressed("%s/cast_%d.npz" % (OUT, N), col=col.astype(np.int8), pal=PAL, origin=np.array([GX, GY, 0]))
print("grid", shape, "cubes", int(solid.sum()), "saved", "%s/cast_%d.npz" % (OUT, N))
