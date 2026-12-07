# read the GLB by hand (untrusted file: only numbers are taken out of it)
import sys, json, struct, numpy as np
src, out = sys.argv[1], sys.argv[2]
b = open(src, "rb").read()
assert b[:4] == b"glTF"
n = struct.unpack("<I", b[12:16])[0]
J = json.loads(b[20:20 + n]); o = 20 + n
m = struct.unpack("<I", b[o:o + 4])[0]; BIN = memoryview(b)[o + 8:o + 8 + m]
print({k: len(v) for k, v in J.items() if isinstance(v, list)})
print(J["nodes"][:3], J["meshes"][0], J.get("materials"))
def acc(i):
    a = J["accessors"][i]; bv = J["bufferViews"][a["bufferView"]]
    dt = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}[a["componentType"]]
    k = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    assert not bv.get("byteStride") or bv["byteStride"] == np.dtype(dt).itemsize * k
    return np.frombuffer(BIN, dt, a["count"] * k, off).reshape(-1, k)
p = J["meshes"][0]["primitives"][0]; print(p)
V = acc(p["attributes"]["POSITION"]).astype(np.float64); F = acc(p["indices"]).reshape(-1, 3).astype(np.int64)
M = None
for nd in J["nodes"]:
    if "matrix" in nd: M = np.array(nd["matrix"]).reshape(4, 4).T
if M is not None: V = V @ M[:3, :3].T + M[:3, 3]
V = np.stack([V[:, 0], -V[:, 2], V[:, 1]], 1)          # y-up -> z-up, front = -Y
print("verts", V.shape, "tris", F.shape, V.min(0), V.max(0))
lo = V.min(0); hi = V.max(0); H = hi[2] - lo[2]
V = (V - [(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]]) / H   # feet on 0, height 1
np.savez_compressed(out, V=V.astype(np.float32), F=F.astype(np.int32))
print("unit box", V.min(0), V.max(0))
