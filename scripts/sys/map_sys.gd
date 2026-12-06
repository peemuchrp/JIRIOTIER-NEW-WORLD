class_name MapSys
extends RefCounted
## The corner minimap and the chapter map in the menu. Both are painted from the same grid the game walks on:
## one map pixel is one half-metre cell, so what the map shows is exactly where things are.

const FC := 4                   # fog cells are 4 m
const FW := 64
const FH := 64
const MS := 88                  # the minimap is 88 px = 44 m across
const PAD := 28

var LABELS := [["LUMENFORD", 96, 248.5], ["VERDANT VALE", 110, 214], ["Knoll", 60, 191], ["Mirror Pond", 153, 214.5],
	["THE FOREST", 132, 104], ["MOSSBOUND RUIN", 38, 78], ["WARDEN'S GLADE", 96, 9]]

var base: Image                 # the painted land, one pixel per cell (512 x 512)
var base_tex: ImageTexture
var fog := PackedByteArray()    # 64 x 64, 1 = seen
var fogC: Image                 # the fog as a picture, stretched smoothly over the land (512 x 512)
var fog_tex: ImageTexture
var fogDirty := true
var lastFogCell := -1
var H := PackedFloat32Array()   # height of every cell (world.js W.H)
var treePts := []               # x, z, crown radius, kind (0 leaf, 1 pine, 2 autumn)
var font: Font                  # lettering on both maps; ThemeDB's fallback font unless set
var clipMarks := true           # leave out minimap marks whose middle is outside the 88 px window (the canvas cut them off)

var _d := PackedByteArray()


static func _lerp(a: float, b: float, t: float) -> float:
	return a + (b - a) * t


## Math.round: halves go up
static func _round(v: float) -> int:
	return int(floor(v + 0.5))


## what a canvas pixel does with a fraction: nearest whole number, halves to the even one, held to 0..255
static func _byte(v: float) -> int:
	if v <= 0.0:
		return 0
	if v >= 255.0:
		return 255
	var f := floorf(v)
	var d := v - f
	var n := int(f)
	if d > 0.5 or (d == 0.5 and (n & 1) == 1):
		n += 1
	return n


## G.hash2 (util.js): the same speckle for the same cell, every time
static func hash2(x: int, y: int) -> float:
	var m := 0xFFFFFFFF
	var h: int = (((x & m) * 374761393) + ((y & m) * 668265263)) & m
	h = ((h ^ (h >> 13)) * 1274126177) & m
	h ^= h >> 16
	return float(h) / 4294967296.0


func _put(i: int, r: int, g: int, b: int) -> void:
	i *= 4
	_d[i] = r; _d[i + 1] = g; _d[i + 2] = b; _d[i + 3] = 255


## Cell heights. The corner grid is the mean of the cells round each corner, so the cells come back out of it exactly;
## every height in the vale is a multiple of 2.5 cm, which removes the last rounding.
func _cellHeights(W) -> PackedFloat32Array:
	var wh = W.get("H")
	if wh != null and wh.size() == W.NX * W.NZ:
		return wh
	var NX: int = W.NX
	var NZ: int = W.NZ
	var w := NX + 1
	var C: PackedFloat32Array = W.CH
	var out := PackedFloat64Array()
	out.resize(NX * NZ)
	for j in NZ:
		for i in NX:
			var s := 0.0
			var n := 1
			if i > 0:
				s += out[i - 1 + j * NX]; n += 1
			if j > 0:
				s += out[i + (j - 1) * NX]; n += 1
			if i > 0 and j > 0:
				s += out[i - 1 + (j - 1) * NX]; n += 1
			out[i + j * NX] = roundf((C[i + j * w] * n - s) / 0.025) * 0.025
	var res := PackedFloat32Array()
	res.resize(NX * NZ)
	for i in NX * NZ:
		res[i] = out[i]
	return res


## the paint masks per cell: forest, path, sand / shallows, stone (world.js W.SP)
func _masks(W) -> PackedByteArray:
	var sp = W.get("SP")
	if sp != null and sp.size() == W.NX * W.NZ * 4:
		return sp
	var img: Image = W.get("_splat")
	if img == null:
		var out := PackedByteArray()
		out.resize(W.NX * W.NZ * 4)
		return out
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	return img.get_data()


## where tree crowns show on the map (world.js W.treePts)
func _trees(W) -> Array:
	var tp = W.get("treePts")
	if tp != null:
		return tp
	var out := []
	var data = W.get("data")
	if data == null or not data.has("trees"):
		return out
	for t in data.trees:      # [x, ground y, z, species, crown radius, autumn, palette, trunk height, size]
		out.append(t[0]); out.append(t[2]); out.append(t[4] * 1.05); out.append(2 if int(t[6]) == 2 else 0)
	return out


func build() -> void:
	var W = G.World
	var NX: int = W.NX
	var NZ: int = W.NZ
	var CS: float = W.CS
	if font == null:
		font = ThemeDB.fallback_font
	H = _cellHeights(W)
	var SP := _masks(W)
	var FL: PackedByteArray = W.FL
	var ST: PackedByteArray = W.ST
	var WATER: float = W.WATER
	_d = PackedByteArray()
	_d.resize(NX * NZ * 4)
	for cz in NZ:
		for cx in NX:
			var i := cx + cz * NX
			var fl := FL[i]
			var h := H[i]
			var st := ST[i]
			var n := hash2(cx, cz)
			var n2 := hash2(cx >> 2, cz >> 2)
			var r := 0.0
			var g := 0.0
			var b := 0.0
			if fl & 2:
				var plank := cz % 3 == 0
				r = 108.0 if plank else 146.0; g = 70.0 if plank else 98.0; b = 40.0 if plank else 58.0
			elif fl & 1:
				var t := G.clamp((WATER - h) / 1.1, 0.0, 1.0)
				r = _lerp(104.0, 24.0, t); g = _lerp(224.0, 96.0, t); b = _lerp(206.0, 168.0, t)
				if t < 0.12:
					r = 214.0; g = 244.0; b = 232.0
				elif n > 0.96:
					r += 26.0; g += 22.0; b += 16.0
			elif st:
				var gr: Dictionary = W.grad((cx + 0.5) * CS, (cz + 0.5) * CS)
				var k := G.clamp(0.92 - gr.z * 0.2 - gr.x * 0.07, 0.56, 1.18)
				r = 146.0 * k; g = 132.0 * k; b = 118.0 * k
				if n > 0.8:
					r *= 0.88; g *= 0.88; b *= 0.88
			else:
				var f := SP[i * 4]
				var pa := SP[i * 4 + 1]
				var sa := SP[i * 4 + 2]
				var sn := SP[i * 4 + 3]
				if sn > 128:
					var k := 0.9 if n > 0.7 else 1.0
					r = 158.0 * k; g = 160.0 * k; b = 152.0 * k
				elif pa > 128:
					var k := 0.92 if n > 0.8 else 1.0
					r = 206.0 * k; g = 160.0 * k; b = 100.0 * k
				elif sa > 108:
					r = 226.0; g = 206.0; b = 144.0
				elif f > 140:
					var k := 0.9 + n2 * 0.2
					r = 44.0 * k; g = 118.0 * k; b = 66.0 * k
				else:
					var k := 0.9 + n2 * 0.22 + (0.08 if n > 0.9 else 0.0)
					r = 98.0 * k; g = 172.0 * k; b = 62.0 * k
				if (fl & 4) and h >= 4.4:       # the high rim of the vale: unbroken canopy
					var k := 0.82 + n2 * 0.16
					r = 30.0 * k; g = 86.0 * k; b = 54.0 * k
				elif h >= 4.9:
					r *= 1.12; g *= 1.1; b *= 1.08
				elif h >= 2.4:
					r *= 1.06; g *= 1.05; b *= 1.03
				if cz > NZ - 18 and (fl & 4):   # Lumenford's wall
					r = 132.0; g = 130.0; b = 128.0
					if (cx + cz) % 4 == 0:
						r = 104.0; g = 102.0; b = 102.0
			_put(i, _byte(minf(255.0, r)), _byte(minf(255.0, g)), _byte(minf(255.0, b)))
	# tree crowns, largest first so small ones stay visible
	var T := _trees(W)
	treePts = T
	var order := []
	var ti := 0
	while ti < T.size():
		order.append(ti)
		ti += 4
	order.sort_custom(func(a, b): return T[a + 1] < T[b + 1] if T[a + 1] != T[b + 1] else a < b)
	var PAL := [[[38, 122, 58], [78, 168, 76], [24, 88, 48]], [[26, 96, 74], [52, 132, 96], [18, 68, 56]], [[214, 150, 58], [244, 196, 96], [168, 104, 44]]]
	for i in order:
		var pi := int(T[i + 3])
		var p: Array = PAL[pi] if pi >= 0 and pi < PAL.size() else PAL[0]
		_disc(T[i], T[i + 1], T[i + 2] * 0.82, p[0], p[1], p[2], NX, NZ)
	# the few built things
	var camp: Dictionary = W.camp
	var ruin: Dictionary = W.ruin
	var arena: Dictionary = W.arena
	_box(camp.x - 4.2, camp.z - 1.5, 7, 6, [176, 64, 52], NX, NZ)
	_box(camp.x - 4.2, camp.z - 1.5, 7, 1, [222, 110, 84], NX, NZ)
	_box(camp.x, camp.z, 2, 2, [255, 170, 60], NX, NZ)
	for q in [[-5, -4], [5, -4], [-5, 4], [5, 4], [-2, -6.5], [2, -6.5]]:
		_box(ruin.x + q[0], ruin.z + q[1], 2, 2, [208, 206, 196], NX, NZ)
	_box(ruin.x - 7.5, ruin.z, 2, 9, [196, 194, 184], NX, NZ)
	_box(ruin.x + 7.5, ruin.z + 1, 2, 7, [196, 194, 184], NX, NZ)
	for k in 9:
		var a := -0.35 + k / 8.0 * (PI + 0.7) + PI
		_box(arena.x + cos(a) * 11.6, arena.z + sin(a) * 11.6 * 0.92, 3, 3, [120, 128, 124], NX, NZ)
	base = Image.create_from_data(NX, NZ, false, Image.FORMAT_RGBA8, _d)
	base_tex = ImageTexture.create_from_image(base)
	_d = PackedByteArray()
	fog = PackedByteArray()
	fog.resize(FW * FH)
	fogC = Image.create(NX, NZ, false, Image.FORMAT_RGBA8)
	fog_tex = ImageTexture.create_from_image(fogC)
	fogDirty = true


func _disc(x: float, z: float, rad: float, c: Array, hi: Array, lo: Array, NX: int, NZ: int) -> void:
	var cx := _round(x * 2.0)
	var cz := _round(z * 2.0)
	var R: int = max(1, _round(rad * 2.0))
	var r2 := R * R + 1
	for dz in range(-R, R + 1):
		for dx in range(-R, R + 1):
			if dx * dx + dz * dz > r2:
				continue
			var px := cx + dx
			var pz := cz + dz
			if px < 0 or pz < 0 or px >= NX or pz >= NZ:
				continue
			var col: Array = hi if (dz < -R * 0.2 and dx < R * 0.4) else (lo if dz > R * 0.45 else c)
			_put(px + pz * NX, col[0], col[1], col[2])


func _box(x: float, z: float, w: int, hh: int, c: Array, NX: int, NZ: int) -> void:
	for dz in hh:
		for dx in w:
			var px := _round(x * 2.0 - w / 2.0) + dx
			var pz := _round(z * 2.0 - hh / 2.0) + dz
			if px >= 0 and pz >= 0 and px < NX and pz < NZ:
				_put(px + pz * NX, c[0], c[1], c[2])


# ---------- fog of war ----------
func paintFog() -> void:
	var d := PackedByteArray()
	d.resize(FW * FH * 4)
	for i in fog.size():
		d[i * 4] = 9; d[i * 4 + 1] = 20; d[i * 4 + 2] = 17; d[i * 4 + 3] = 0 if fog[i] else 214
	var im := Image.create_from_data(FW, FH, false, Image.FORMAT_RGBA8, d)
	im.resize(G.World.NX, G.World.NZ, Image.INTERPOLATE_BILINEAR)     # the fog's edges are soft, as when the canvas stretched it
	fogC = im
	fog_tex.update(im)
	fogDirty = false


func reveal(x: float, z: float, rad: float = 0.0) -> void:
	var cx := int(x / FC)
	var cz := int(z / FC)
	var key := cx + cz * FW
	if key == lastFogCell and rad == 0.0:
		return
	lastFogCell = key
	var R := rad if rad != 0.0 else 15.0
	var n := int(ceil(R / FC))
	for dz in range(-n, n + 1):
		for dx in range(-n, n + 1):
			var fx := cx + dx
			var fz := cz + dz
			if fx < 0 or fz < 0 or fx >= FW or fz >= FH:
				continue
			if G.hypot((fx + 0.5) * FC - x, (fz + 0.5) * FC - z) > R:
				continue
			if not fog[fx + fz * FW]:
				fog[fx + fz * FW] = 1
				fogDirty = true


func seen(x: float, z: float) -> bool:
	var fx := int(x / FC)
	var fz := int(z / FC)
	return fx >= 0 and fz >= 0 and fx < FW and fz < FH and fog[fx + fz * FW] != 0


func reset() -> void:
	fog.fill(0)
	fogDirty = true
	lastFogCell = -1


## the fog as text for the save: eight cells to a byte, lowest bit first, then base64
func pack() -> String:
	var s := PackedByteArray()
	var i := 0
	while i < fog.size():
		var b := 0
		for k in 8:
			if fog[i + k]:
				b |= 1 << k
		s.append(b)
		i += 8
	return Marshalls.raw_to_base64(s)


func unpack(str) -> void:
	reset()
	if str == null or not (str is String) or str == "":
		return
	var s := Marshalls.base64_to_raw(str)      # a damaged save simply starts unexplored
	var ow := 48 if s.size() * 8 == 48 * FH else FW   # a save from the 192 m map: its rows were 48 cells wide
	for i in s.size():
		var b := s[i]
		for k in 8:
			if b & (1 << k):
				var j := i * 8 + k
				@warning_ignore("integer_division")
				var t := (j % ow) + (j / ow) * FW
				if t < fog.size():
					fog[t] = 1


# ---------- markers shared by both maps ----------
func goal():
	var b = G.Enemies.boss
	if not _truthy(G.save.get("bossDead")) and b != null and b.alive:
		return {"x": 96, "z": 37, "n": "Warden's Glade"}
	return null


static func _truthy(v) -> bool:
	if v == null:
		return false
	if v is bool:
		return v
	if v is int or v is float:
		return v != 0
	if v is String:
		return v != ""
	return true


func _dia(c: CanvasItem, x: float, y: float, r: float, fill: Color, line = null) -> void:
	var pts := PackedVector2Array([Vector2(x, y - r), Vector2(x + r, y), Vector2(x, y + r), Vector2(x - r, y)])
	c.draw_colored_polygon(pts, fill)
	if line != null:
		pts.append(pts[0])
		c.draw_polyline(pts, line, 1.0)


func _shrineOn(s) -> bool:
	var sv = G.save.get("seen")
	return sv is Dictionary and _truthy(sv.get(s.id))


func _inMini(x: float, y: float, cs: float, sn: float) -> bool:
	if not clipMarks:
		return true
	var h := MS / 2.0
	var sx := h + (x - h) * cs - (y - h) * sn
	var sy := h + (x - h) * sn + (y - h) * cs
	return sx >= 0.0 and sy >= 0.0 and sx <= MS and sy <= MS


## shrines and unopened chests; `mini` holds [cos, sin] of the minimap's turn so marks off its window are left out
func _marks(c: CanvasItem, ox: float, oz: float, k: float, big: bool, mini = null) -> void:
	var W = G.World
	for s in W.shrines:
		if not seen(s.x, s.z):
			continue
		var sx: float = (s.x * 2.0 - ox) * k
		var sy: float = (s.z * 2.0 - oz) * k
		if mini != null and not _inMini(sx, sy, mini[0], mini[1]):
			continue
		_dia(c, sx, sy, 6.0 if big else 4.0, Color("#58e8d8") if _shrineOn(s) else Color("#2c6a66"), Color("#06100e"))
	for ch in W.chests:
		if _truthy(ch.get("open")) or not seen(ch.x, ch.z):
			continue
		var x: float = (ch.x * 2.0 - ox) * k
		var y: float = (ch.z * 2.0 - oz) * k
		if mini != null and not _inMini(x, y, mini[0], mini[1]):
			continue
		var s := 4.0 if big else 3.0
		c.draw_rect(Rect2(x - s - 1, y - s, s * 2 + 2, s * 2 + 1), Color("#06100e"))
		c.draw_rect(Rect2(x - s, y - s + 1, s * 2, s * 2 - 1), Color("#ffd35a"))
		c.draw_rect(Rect2(x - s, y, s * 2, 1), Color("#8a5a1c"))


# ---------- minimap ----------
## Call as the game does (every fourth frame): the hero uncovers the map round him. Then ask the minimap to redraw.
func drawMini(_time: float = 0.0) -> void:
	if base == null:
		return
	var P = G.Player
	reveal(P.x, P.z)
	if fogDirty:
		paintFog()


## Paints the minimap into `rect` of `ci` (88 px stretched over the rect). Call from the item's _draw.
## The item should draw textures unsmoothed (texture_filter = nearest) and may clip its contents.
func paintMini(ci: CanvasItem, rect: Rect2, time: float) -> void:
	if base == null:
		return
	var P = G.Player
	var c := ci
	var ox := float(_round(P.x * 2.0 - MS / 2.0))
	var oz := float(_round(P.z * 2.0 - MS / 2.0))
	if fogDirty:
		paintFog()
	var T0 := Transform2D(0.0, rect.size / float(MS), 0.0, rect.position)
	c.draw_set_transform_matrix(T0)
	c.draw_rect(Rect2(0, 0, MS, MS), Color("#07100e"))
	# the minimap turns with the camera, so up on the map is always up on the screen
	var th := 0.0
	if G.R != null and G.R.yaw != null:
		th = G.R.yaw
	var cs := cos(th)
	var sn := sin(th)
	var half := Vector2(MS / 2.0, MS / 2.0)
	var TR := T0 * Transform2D(th, half) * Transform2D(0.0, -half)
	c.draw_set_transform_matrix(TR)
	# the land and the fog over it: the part of the window that lies on the map
	var win := PackedVector2Array()
	for q in [Vector2(0, 0), Vector2(MS, 0), Vector2(MS, MS), Vector2(0, MS)]:
		win.append(half + (q - half).rotated(-th))
	var NX: float = G.World.NX
	var NZ: float = G.World.NZ
	var land := PackedVector2Array([Vector2(-ox, -oz), Vector2(NX - ox, -oz), Vector2(NX - ox, NZ - oz), Vector2(-ox, NZ - oz)])
	for poly in Geometry2D.intersect_polygons(win, land):
		if poly.size() < 3:
			continue
		var area := 0.0
		for i in poly.size():
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			area += a.x * b.y - b.x * a.y
		if absf(area) < 0.5:
			continue
		var uv := PackedVector2Array()
		for p in poly:
			uv.append(Vector2((p.x + ox) / NX, (p.y + oz) / NZ))
		c.draw_colored_polygon(poly, Color.WHITE, uv, base_tex)
		c.draw_colored_polygon(poly, Color.WHITE, uv, fog_tex)
	_marks(c, ox, oz, 1.0, false, [cs, sn])
	var L = G.Loot.list if G.Loot != null else null
	if L != null:
		for o in L:
			if not o.on:
				continue
			var lx := float(_round(o.x * 2.0 - ox))
			var ly := float(_round(o.z * 2.0 - oz))
			if not _inMini(lx, ly, cs, sn):
				continue
			c.draw_rect(Rect2(lx - 1, ly - 1, 2, 2), Color("#ffffff"))
	var E = G.Enemies.list
	for e in E:
		if not e.alive or not e.active or e.st == "sleep":
			continue
		var x := float(_round(e.x * 2.0 - ox))
		var y := float(_round(e.z * 2.0 - oz))
		var s := 3.0 if _truthy(e.T.get("boss")) else 1.0
		if x < -PAD or y < -PAD or x > MS + PAD or y > MS + PAD:
			continue
		if not _inMini(x, y, cs, sn):
			continue
		c.draw_rect(Rect2(x - s - 1, y - s - 1, s * 2 + 3, s * 2 + 3), Color("#1a0606"))
		c.draw_rect(Rect2(x - s, y - s, s * 2 + 1, s * 2 + 1), Color("#ff5148") if _truthy(e.aggro) else Color("#c98a3c"))
	c.draw_set_transform_matrix(T0)
	var g = goal()
	if g != null:
		var gx: float = g.x * 2.0 - P.x * 2.0
		var gz: float = g.z * 2.0 - P.z * 2.0
		var x: float = MS / 2.0 + gx * cs - gz * sn
		var y: float = MS / 2.0 + gx * sn + gz * cs
		var m := 7.0
		var far := x < m or y < m or x > MS - m or y > MS - m
		x = G.clamp(x, m, MS - m); y = G.clamp(y, m, MS - m)
		_dia(c, x, y, 4.0 if far else 5.0 + sin(time * 5.0) * 1.0, Color("#ffb347"), Color("#1a0f02"))
	# north, on the rim
	var nx := float(_round(MS / 2.0 + sn * 36.0))
	var ny := float(_round(MS / 2.0 - cs * 36.0))
	c.draw_rect(Rect2(nx - 5, ny - 6, 10, 12), Color("#07100e"))
	_text(c, "N", nx, ny + 1.0, 10, Color("#f0e8d2"))
	# the hero: an arrow that turns with him
	c.draw_set_transform_matrix(T0 * Transform2D(PI - P.yaw + th, half))
	var arrow := PackedVector2Array([Vector2(0, -6), Vector2(4.5, 5), Vector2(0, 2.5), Vector2(-4.5, 5)])
	var ring := PackedVector2Array(arrow)
	ring.append(arrow[0])
	c.draw_polyline(ring, Color("#06100e"), 1.5)
	c.draw_colored_polygon(arrow, Color("#ffffff"))
	c.draw_set_transform_matrix(Transform2D.IDENTITY)


## the frame round the minimap (the page drew it as a 3 px border): call with the same rect as paintMini
func paintRim(ci: CanvasItem, rect: Rect2) -> void:
	var s := rect.size.x / float(MS)
	ci.draw_rect(rect.grow(1.5 * s), Color("#06100d"), false, 3.0 * s)
	ci.draw_rect(rect.grow(3.0 * s + 0.5), Color("#456556"), false, 1.0)


## text centred on a point
func _text(c: CanvasItem, t: String, x: float, y: float, size: int, col: Color, outline := false) -> void:
	var f := font if font != null else ThemeDB.fallback_font
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := Vector2(x - w / 2.0, y + (f.get_ascent(size) - f.get_descent(size)) / 2.0)
	if outline:
		for o in [Vector2(0, 1), Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1)]:
			c.draw_string(f, p + o, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.BLACK)
	c.draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


# ---------- chapter map (menu tab) ----------
## Call when the map tab opens, as the game does: brings the fog picture up to date.
func drawFull(_cv = null) -> void:
	if base == null:
		return
	if fogDirty:
		paintFog()


## Paints the whole vale into `rect` of `ci` (as wide as the rect, square), with the place names, shrines, chests,
## the objective and the hero that the menu laid over it. `selShrine` is the id of the shrine picked for travel.
func paintFull(ci: CanvasItem, rect: Rect2, time: float, selShrine = "") -> void:
	if base == null:
		return
	var W = G.World
	var P = G.Player
	var c := ci
	var k: float = rect.size.x / float(W.NX)
	var full := Rect2(rect.position, Vector2(rect.size.x, rect.size.x * W.NZ / float(W.NX)))
	if fogDirty:
		paintFog()
	c.draw_texture_rect(base_tex, full, false)
	c.draw_texture_rect(fog_tex, full, false)
	c.draw_set_transform_matrix(Transform2D(0.0, rect.position))
	_marks(c, 0.0, 0.0, k, true)
	var g = goal()
	if g != null:
		_dia(c, g.x * 2.0 * k, g.z * 2.0 * k, 7.0, Color("#ffb347"), Color("#1a0f02"))
	# what the menu laid over the picture
	for l in LABELS:
		if seen(l[1], l[2]):
			var big: bool = l[0] == l[0].to_upper()
			_text(c, l[0], l[1] * 2.0 * k, l[2] * 2.0 * k, 12 if big else 10, Color.WHITE, true)
	for s in W.shrines:
		if not seen(s.x, s.z) or selShrine == null or s.id != selShrine:
			continue
		c.draw_set_transform_matrix(Transform2D(0.0, rect.position) * Transform2D(PI / 4.0, Vector2(s.x * 2.0 * k, s.z * 2.0 * k)))
		c.draw_rect(Rect2(-11, -11, 22, 22), Color.WHITE, false, 2.0)
	if g != null:      # the objective beats: a square on its corner that grows and fades every 1.4 s
		var u := fmod(time, 1.4) / 1.4
		var e := 1.0 - (1.0 - u) * (1.0 - u)
		if G.reduceMotion:
			e = 0.0; u = 0.0
		var sc := 1.0 if G.reduceMotion else 0.4 + 0.9 * e
		c.draw_set_transform_matrix(Transform2D(0.0, rect.position) * Transform2D(PI / 4.0, Vector2(sc, sc), 0.0, Vector2(g.x * 2.0 * k, g.z * 2.0 * k)))
		c.draw_rect(Rect2(-12, -12, 24, 24), Color(Color("#ffb347"), 1.0 - e), false, 2.0)
	# you: a ring that spreads every 1.6 s, and an arrow that turns with the hero
	var here := Vector2(P.x * 2.0 * k, P.z * 2.0 * k)
	c.draw_set_transform_matrix(Transform2D(0.0, rect.position))
	if G.reduceMotion:
		c.draw_arc(here, 15.0, 0.0, TAU, 40, Color.WHITE, 2.0)
	else:
		var u := fmod(time, 1.6) / 1.6
		var e := 1.0 - (1.0 - u) * (1.0 - u)
		c.draw_arc(here, 15.0 * (0.3 + 0.9 * e), 0.0, TAU, 40, Color(1, 1, 1, 1.0 - e), 2.0 * (0.3 + 0.9 * e))
	var deg := roundf((PI - P.yaw) * 57.3)
	c.draw_set_transform_matrix(Transform2D(0.0, rect.position) * Transform2D(deg_to_rad(deg), here))
	var arrow := PackedVector2Array([Vector2(0, -10), Vector2(8, 10), Vector2(0, 5.2), Vector2(-8, 10)])
	var ring := PackedVector2Array(arrow)
	ring.append(arrow[0])
	c.draw_polyline(ring, Color(0, 0, 0, 0.7), 3.0)
	c.draw_colored_polygon(arrow, Color.WHITE)
	c.draw_set_transform_matrix(Transform2D.IDENTITY)
