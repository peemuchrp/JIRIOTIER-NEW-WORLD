class_name Flora
extends Node3D
## The grass field and its flowers as the prototype draws them (flora.js): a field of small soft tufts that follows the
## camera. Every tuft stands on a fixed spot of the world: the spots are the cells of a lattice 0.3 m apart, and the
## vertex shader (shaders/flora_grass.gdshader) works out for each card which cell it draws, where in the cell the tuft
## stands, how high the ground is there, whether grass grows there at all, and its colour and light. This script only
## tells the shader, once a frame, which window of the lattice covers the picture; no tuft is ever touched from here.

const STRIP := 64                 # tufts in one mesh; the field is this mesh drawn many times
const STRIPS := 4096              # room for 262 144 tufts: the widest view at the flattest tilt, at any heading
const BANDS := 12

var quality := 2                  # 2 is the prototype's default; lower thins the field for slow devices
var mat: ShaderMaterial
var mm: MultiMesh
var short := false                # the view needs more tufts than the field has (tests)
var count := 0                    # tufts laid out this frame (in view or not)

var _info := {}
var _sheet: Image
var _tufts := {}                  # "6x4" -> [ImageTexture, how tall each of its four tufts is], made when a zoom first asks for it
var _size := Vector2i.ZERO
var _h_lo := 0.0
var _h_hi := 0.0


func build(world: World) -> void:
	_info = JSON.parse_string(FileAccess.get_file_as_string("res://world/flora.json"))
	_h_lo = _info.h_lo
	_h_hi = _info.h_hi
	_sheet = (load("res://world/flora_tufts.png") as Texture2D).get_image()
	if _sheet.get_format() != Image.FORMAT_RGBA8: _sheet.convert(Image.FORMAT_RGBA8)
	# corner heights straight from the world's own table, so tufts stand exactly on the ground
	var n := int(_info.nx) + 1
	var himg := Image.create_from_data(n, n, false, Image.FORMAT_RF, FileAccess.get_file_as_bytes("res://world/ch.bin"))

	mat = world.make_material("res://shaders/flora_grass.gdshader")
	mat.set_shader_parameter("height_tex", ImageTexture.create_from_image(himg))
	mat.set_shader_parameter("mask_tex", load("res://world/flora_mask.png"))
	mat.set_shader_parameter("ruin_tex", load("res://world/flora_ruin.png"))
	mat.set_shader_parameter("ruin_box", Vector3(_info.ruin.x0, _info.ruin.z0, _info.ruin.size))
	mat.set_shader_parameter("land_cell", float(_info.cs))
	mat.set_shader_parameter("ref_k", float(_info.ref_k))
	mat.set_shader_parameter("sun_dir", world.sun_dir)

	# one mesh of 64 cards; z carries the card's number within it
	var vert := PackedVector3Array()
	var idx := PackedInt32Array()
	for k in STRIP:
		vert.append_array([Vector3(-0.5, 0, k), Vector3(0.5, 0, k), Vector3(0.5, 1, k), Vector3(-0.5, 1, k)])
		idx.append_array([k * 4, k * 4 + 1, k * 4 + 2, k * 4, k * 4 + 2, k * 4 + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vert
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, mat)

	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = STRIPS
	var buf := PackedFloat32Array()
	buf.resize(STRIPS * 16)
	for i in STRIPS:
		buf[i * 16] = 1.0; buf[i * 16 + 5] = 1.0; buf[i * 16 + 10] = 1.0
		buf[i * 16 + 12] = float(i * STRIP)        # custom data: the number of the strip's first card
	mm.buffer = buf
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-64, -64, -64), Vector3(World.SIZE + 128, 256, World.SIZE + 128))
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mmi)


## the tuft picture for this pixel scale, as the prototype painted it: one picture pixel is one texel
func _tuft_tex(gw: int, gh: int):
	var key := "%dx%d" % [gw, gh]
	if not _tufts.has(key):
		if not _info.tufts.has(key):
			return null
		var img := _sheet.get_region(Rect2i(0, int(_info.tufts[key]), gw * 4, gh))
		# the short tufts fill only the lower part of their picture: their cards are cut to it, so fewer empty pixels are drawn
		var top := Vector4.ZERO
		for v in 4:
			var rows := 0
			for y in gh:
				for x in gw:
					if img.get_pixel(v * gw + x, y).a > 0.5:
						rows = maxi(rows, gh - y)
			top[v] = float(rows) / gh
		_tufts[key] = [ImageTexture.create_from_image(img), top]
	return _tufts[key]


func update(_dt: float, time: float) -> void:
	if mat == null or G.R == null or G.R.camera == null: return
	var cam: Camera3D = G.R.camera
	var vp: Vector2i = G.R.viewport.size
	var texel := cam.size / float(vp.y)
	var ppm := 1.0 / texel
	# a tuft keeps its size in metres at every zoom, rounded to whole texels; only its picture changes
	var gw := maxi(4, 2 * roundi(float(_info.mw) * ppm / 2.0))
	var gh := maxi(3, roundi(float(_info.mh) * ppm))
	if Vector2i(gw, gh) != _size:
		var tex = _tuft_tex(gw, gh)
		if tex != null:
			_size = Vector2i(gw, gh)
			mat.set_shader_parameter("tuft_tex", tex[0])
			mat.set_shader_parameter("tuft_top", tex[1])
	var tw := _size.x * texel
	var th := _size.y * texel

	# the ground the camera can show (flora.js updateGrass): across, the picture's width; along the view, from the nearest
	# ground that can still reach the bottom edge (at the highest grass, with a tuft's height) to the farthest that can
	# reach the top (at the lowest grass). The shader then keeps only the tufts that land on the picture.
	var b := cam.global_transform.basis
	var c := cam.global_position - b.z * 90.0
	var pitch: float = G.R.pitch
	var yaw: float = G.R.yaw
	var sw := vp.x * texel * 0.5 + 0.3
	var sh := vp.y * texel * 0.5 + 0.3
	var sp := sin(pitch)
	var cp := cos(pitch)
	var d_near := (-sh - th * 1.2 - (_h_hi - c.y) * cp) / sp - 0.6
	var d_far := (sh - (_h_lo - c.y) * cp) / sp + 0.6
	var hw := sw + 0.6
	var f := Vector2(-sin(yaw), -cos(yaw))
	var r := Vector2(cos(yaw), -sin(yaw))
	var mid := Vector2(c.x, c.z) + f * (d_near + d_far) * 0.5
	var hd := (d_far - d_near) * 0.5
	var step: float = _info.step[clampi(quality, 0, 2)]      # lattice spacing: 0.3 m, wider on the lower qualities
	# that ground is a rectangle lying at the camera's heading; the lattice lies with the world. The rectangle is cut into
	# twelve bands of lattice rows and each band gets the cells from its own left end to its own right end, so that at a
	# slant few cards fall outside the view (one box around it all would need twice the cards)
	var lim := int(World.SIZE / step)
	var q: Array[Vector2] = [mid - r * hw - f * hd, mid + r * hw - f * hd, mid + r * hw + f * hd, mid - r * hw + f * hd]
	var z_lo := clampi(floori(minf(minf(q[0].y, q[1].y), minf(q[2].y, q[3].y)) / step), 0, lim)
	var z_hi := clampi(floori(maxf(maxf(q[0].y, q[1].y), maxf(q[2].y, q[3].y)) / step), 0, lim)
	var per := ceili((z_hi - z_lo + 1) / float(BANDS))
	var bands := PackedVector4Array()
	var total := 0
	for i in BANDS:
		var r0 := z_lo + i * per
		var rows := clampi(z_hi - r0 + 1, 0, per)
		var za := r0 * step
		var zb := (r0 + rows) * step
		var xa := 1e9
		var xb := -1e9
		for k in 4:      # the rectangle's edges, cut to this band
			var p0 := q[k]
			var p1 := q[(k + 1) % 4]
			var dz := p1.y - p0.y
			var t0 := 0.0
			var t1 := 1.0
			if absf(dz) < 1e-6:
				if p0.y < za or p0.y > zb: continue
			else:
				t0 = clampf((za - p0.y) / dz, 0.0, 1.0)
				t1 = clampf((zb - p0.y) / dz, 0.0, 1.0)
				if t0 == t1: continue
			var x0 := p0.x + (p1.x - p0.x) * t0
			var x1 := p0.x + (p1.x - p0.x) * t1
			xa = minf(xa, minf(x0, x1)); xb = maxf(xb, maxf(x0, x1))
		var c0 := clampi(floori(xa / step), 0, lim)
		var c1 := clampi(floori(xb / step), 0, lim)
		if xa > xb or rows == 0:
			rows = 0; c1 = c0
		bands.append(Vector4(c0, c1 - c0 + 1, total, r0))
		total += (c1 - c0 + 1) * rows
	short = total > STRIPS * STRIP
	count = mini(total, STRIPS * STRIP)
	mm.visible_instance_count = ceili(count / float(STRIP))

	mat.set_shader_parameter("band", bands)
	mat.set_shader_parameter("cards", float(count))
	mat.set_shader_parameter("cell", step)
	mat.set_shader_parameter("view_mid", c)
	mat.set_shader_parameter("view_half", Vector2(sw + tw * 0.6, sh))
	mat.set_shader_parameter("tuft", Vector2(tw, th))
	mat.set_shader_parameter("ppm", ppm)
	mat.set_shader_parameter("snap_off", Vector2(fposmod(vp.x * 0.5, 1.0), fposmod(vp.y * 0.5, 1.0)))
	mat.set_shader_parameter("lean", 0.6 * cp / maxf(sp, 0.05))
	mat.set_shader_parameter("wind_time", floorf(time * 12.0) / 12.0)
	var p = G.Player
	if p != null:
		mat.set_shader_parameter("hero", Vector3(p.x, p.visY, p.z))
