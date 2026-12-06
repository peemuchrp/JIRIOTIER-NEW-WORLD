class_name World
extends Node3D
## Verdant Vale, built from the files in res://world (made by tools/world_convert.py from the browser prototype's own world):
## the height field, the splat map that says what the ground is made of, every built thing as coloured meshes, and where
## trees, bushes, fires and places of interest stand. Metres; x and z run 0..256, north is -z.

const SIZE := 256.0
const CELL := 32.0
const PLANT_CELL := 16.0      # trees, bushes and grass are drawn in cells this size, so little outside the view is drawn
const TREES := ["01_Spire_Fir", "02_Young_Larch", "03_Field_Sapling", "04_High_Crown", "05_Hillside_Alder",
	"06_Meadow_Oak", "07_Forked_Elm", "08_Tiered_Pine", "09_Round_Linden", "10_Slender_Poplar"]

var data := {}
var heights: PackedFloat32Array
var water_level := -0.3
var spawn := Vector2(96, 241)
var sun: DirectionalLight3D
var sun_dir := Vector3(0.626, 0.742, -0.24)
var motes: CPUParticles3D
var crowns: Crowns
var flora: Flora
var noise_tex: ImageTexture
var splat_tex: Texture2D
var cobble_tex: Texture2D
var rng := RandomNumberGenerator.new()
var _splat: Image
var _cobble: Image
var _mats: Array[ShaderMaterial] = []
var _fires := []


func _ready() -> void:
	rng.seed = 20261206
	data = JSON.parse_string(FileAccess.get_file_as_string("res://world/world.json"))
	heights = FileAccess.get_file_as_bytes("res://world/heights.bin").to_float32_array()
	water_level = data.water
	spawn = Vector2(data.start.x, data.start.z)
	sun_dir = Vector3(data.sun_dir[0], data.sun_dir[1], data.sun_dir[2]).normalized()
	splat_tex = load("res://world/splat.png")
	cobble_tex = load("res://world/cobble.png")
	_splat = splat_tex.get_image()
	_cobble = cobble_tex.get_image()
	var n := FastNoiseLite.new()
	n.seed = 3; n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; n.frequency = 0.02; n.fractal_octaves = 4
	noise_tex = ImageTexture.create_from_image(n.get_seamless_image(256, 256))
	_load_rules()
	G.World = self
	_build_light()
	_build_terrain()
	_build_water()
	_build_static()
	# trees and bushes (crowns.js), grass and flowers (flora.js); --old-trees / --old-grass draw the earlier stand-ins
	var args := OS.get_cmdline_user_args()
	if "--old-trees" in args:
		_build_trees(); _build_bushes()
	else:
		crowns = Crowns.new(); add_child(crowns); crowns.build(self)
	if "--old-grass" in args:
		_build_grass(); _build_flowers()
	else:
		flora = Flora.new(); add_child(flora); flora.build(self)
	_build_fires()
	_build_motes()


# ---------------------------------------------------------------- shape of the land
func _h(i: int, j: int) -> float:
	return heights[clampi(i, 0, 512) + clampi(j, 0, 512) * 513]


func height(x: float, z: float) -> float:
	var fx := clampf(x * 2.0, 0.0, 511.999)
	var fz := clampf(z * 2.0, 0.0, 511.999)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	return lerpf(lerpf(_h(i, j), _h(i + 1, j), tx), lerpf(_h(i, j + 1), _h(i + 1, j + 1), tx), tz)


func normal_at(x: float, z: float) -> Vector3:
	return Vector3(height(x - 0.5, z) - height(x + 0.5, z), 1.0, height(x, z - 0.5) - height(x, z + 0.5)).normalized()


## what the ground is made of at a spot: r woodland floor, g path, b sand/shore, a paving
func ground_at(x: float, z: float) -> Color:
	return _splat.get_pixel(clampi(int(x * 2.0), 0, 511), clampi(int(z * 2.0), 0, 511))


func cobbled(x: float, z: float) -> bool:
	return _cobble.get_pixel(clampi(int(x * 4.0), 0, 1023), clampi(int(z * 4.0), 0, 1023)).r > 0.02


# ---------------------------------------------------------------- materials
func make_material(shader_path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(shader_path)
	m.set_shader_parameter("noise_tex", noise_tex)
	m.set_shader_parameter("splat_tex", splat_tex)
	_mats.append(m)
	return m


func _mesh_of(path: String) -> Mesh:
	var scene: Node = (load(path) as PackedScene).instantiate()
	var mi := _find_mesh(scene)
	var mesh := mi.mesh
	scene.free()
	return mesh


static func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r:
			return r
	return null


static func _all_meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_all_meshes(c, out)


# ---------------------------------------------------------------- light and air
func _build_light() -> void:
	sun = DirectionalLight3D.new()
	sun.basis = Basis.looking_at(-sun_dir, Vector3.UP)
	sun.light_color = Color(1, 1, 1)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 130.0
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.0
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.1, 0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.5, 0.5)
	env.ambient_light_energy = 0.3
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


# ---------------------------------------------------------------- terrain
func _build_terrain() -> void:
	var scene: Node3D = (load("res://world/terrain.glb") as PackedScene).instantiate()
	var mat := make_material("res://shaders/terrain.gdshader")
	mat.set_shader_parameter("cobble_tex", cobble_tex)
	mat.set_shader_parameter("water_level", water_level)
	var list := []
	_all_meshes(scene, list)
	for mi: MeshInstance3D in list:
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(scene)
	var body := StaticBody3D.new()
	var shape := HeightMapShape3D.new()
	shape.map_width = 513
	shape.map_depth = 513
	shape.map_data = heights
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3(0.5, 1.0, 0.5)
	body.position = Vector3(SIZE / 2, 0, SIZE / 2)
	body.add_child(cs)
	add_child(body)


func _build_water() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(SIZE, SIZE)
	mi.mesh = pm
	mi.position = Vector3(SIZE / 2, water_level, SIZE / 2)
	mi.material_override = make_material("res://shaders/water.gdshader")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# ---------------------------------------------------------------- everything built
func _build_static() -> void:
	var scene: Node3D = (load("res://world/static.glb") as PackedScene).instantiate()
	var built := make_material("res://shaders/static.gdshader")
	var natural := make_material("res://shaders/static.gdshader")
	natural.set_shader_parameter("built", false)
	var glow := ShaderMaterial.new()
	glow.shader = load("res://shaders/glow.gdshader")
	var list := []
	_all_meshes(scene, list)
	var body := StaticBody3D.new()
	add_child(body)
	for mi: MeshInstance3D in list:
		var kind := String(mi.name).get_slice("_", 0)
		if kind == "glow":
			mi.material_override = glow
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			mi.material_override = built if kind == "look" else natural
			var cs := CollisionShape3D.new()
			cs.shape = mi.mesh.create_trimesh_shape()
			body.add_child(cs)
	add_child(scene)
	# round things the prototype keeps you out of: trunks, boulders, posts
	var round := StaticBody3D.new()
	add_child(round)
	for c in data.colliders:
		var sh := CylinderShape3D.new()
		sh.radius = c[2]
		sh.height = 4.0
		var cs := CollisionShape3D.new()
		cs.shape = sh
		cs.position = Vector3(c[0], height(c[0], c[1]) + 2.0, c[1])
		round.add_child(cs)


# ---------------------------------------------------------------- trees and bushes
func _multimesh(mesh: Mesh, list: Array, mat: Material, shadows := true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i][0])
		mm.set_instance_custom_data(i, list[i][1])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


func _build_trees() -> void:
	var meshes := []
	var mats := []
	for name in TREES:
		meshes.append(_mesh_of("res://assets/trees/%s.glb" % name))
		var m := make_material("res://shaders/tree.gdshader")
		m.set_shader_parameter("atlas", load("res://assets/trees/%s.png" % name))
		mats.append(m)
	var buckets := {}
	var shade := {}
	for t in data.trees:      # [x, ground y, z, species, crown radius, autumn, palette, trunk height, size]
		var sp := int(t[3])
		var s: float = t[8] * 1.25
		var kind := 1.0 if t[5] > 0.5 else (0.5 if int(t[6]) == 1 else 0.0)
		var tint := Color(rng.randf_range(0.94, 1.05), rng.randf_range(0.96, 1.04), rng.randf_range(0.94, 1.04), kind)
		var key := Vector3i(sp, int(t[0] / PLANT_CELL), int(t[2] / PLANT_CELL))
		if not buckets.has(key):
			buckets[key] = []
		buckets[key].append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(t[0], t[1] - 0.08, t[2])), tint])
		# a tree's shadow is thrown by a plain ball where its crown is: a few dozen triangles instead of thousands
		var r: float = t[4] * 1.1
		var skey := Vector2i(int(t[0] / CELL), int(t[2] / CELL))
		if not shade.has(skey):
			shade[skey] = []
		shade[skey].append([Transform3D(Basis().scaled(Vector3(r, r * 0.8, r)), Vector3(t[0], t[1] + t[7] + r * 0.5, t[2])), Color()])
	for key in buckets:
		_multimesh(meshes[key.x], buckets[key], mats[key.x], false)
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 8
	ball.rings = 4
	for key in shade:
		_multimesh(ball, shade[key], null).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func _build_bushes() -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 10
	ball.rings = 6
	var mat := make_material("res://shaders/bush.gdshader")
	var buckets := {}
	for b in data.bushes:      # [x, y of its foot, z, radius]
		var r: float = b[3]
		var green := 1.0 if rng.randf() < 0.3 else 0.0
		var tint := Color(rng.randf_range(0.94, 1.05), rng.randf_range(0.96, 1.04), rng.randf_range(0.94, 1.04), green)
		var key := Vector2i(int(b[0] / PLANT_CELL), int(b[2] / PLANT_CELL))
		if not buckets.has(key):
			buckets[key] = []
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(r * 1.15, r * 0.9, r * 1.15))
		buckets[key].append([Transform3D(basis, Vector3(b[0], b[1] + r * 0.45, b[2])), tint])
	for key in buckets:
		_multimesh(ball, buckets[key], mat)


# ---------------------------------------------------------------- grass and flowers
func _card(w: float, h: float) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-w / 2, 0, 0), Vector3(w / 2, 0, 0), Vector3(w / 2, h, 0), Vector3(-w / 2, h, 0)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _scatter(buckets: Dictionary, mesh: Mesh, mat: Material) -> void:
	for key in buckets:
		var mmi := _multimesh(mesh, buckets[key], mat, false)
		# the cards are moved in the shader, so give each cell a box that surely holds them
		mmi.custom_aabb = AABB(Vector3(key.x * PLANT_CELL, -3, key.y * PLANT_CELL), Vector3(PLANT_CELL, 20, PLANT_CELL))


## plain turf: not path, sand, paving, cobbles, water or rock face
func open_ground(x: float, z: float, y: float) -> bool:
	if y < water_level + 0.12 or cobbled(x, z):
		return false
	var m := ground_at(x, z)
	return m.g < 0.3 and m.b < 0.3 and m.a < 0.35 and normal_at(x, z).y > 0.86


func _build_grass() -> void:
	var buckets := {}
	var step := 0.8
	var z := 1.0
	while z < SIZE - 1.0:
		var x := 1.0
		while x < SIZE - 1.0:
			var px := x + rng.randf_range(-0.38, 0.38)
			var pz := z + rng.randf_range(-0.38, 0.38)
			x += step
			var y := height(px, pz)
			if not open_ground(px, pz, y):
				continue
			var key := Vector2i(int(px / PLANT_CELL), int(pz / PLANT_CELL))
			if not buckets.has(key):
				buckets[key] = []
			var s := rng.randf_range(0.75, 1.25)
			buckets[key].append([Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3(px, y - 0.02, pz)), Color(rng.randf(), 0, 0, 0)])
		z += step
	_scatter(buckets, _card(0.44, 0.30), make_material("res://shaders/grass.gdshader"))


func _build_flowers() -> void:
	var palette := [Color(0.98, 0.96, 0.9), Color(1.0, 0.86, 0.3), Color(0.96, 0.66, 0.74), Color(0.98, 0.96, 0.9), Color(0.80, 0.68, 0.95)]
	var patch := FastNoiseLite.new()
	patch.seed = 91; patch.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; patch.frequency = 0.07
	var buckets := {}
	for i in 26000:
		var px := rng.randf_range(2, SIZE - 2)
		var pz := rng.randf_range(2, SIZE - 2)
		if patch.get_noise_2d(px, pz) < 0.42:
			continue
		var y := height(px, pz)
		if not open_ground(px, pz, y):
			continue
		var key := Vector2i(int(px / PLANT_CELL), int(pz / PLANT_CELL))
		if not buckets.has(key):
			buckets[key] = []
		var kind := int(absf(patch.get_noise_2d(px * 0.3 - 77.0, pz * 0.3 + 31.0)) * 23.0) % palette.size()
		var s := rng.randf_range(0.8, 1.2)
		buckets[key].append([Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3(px, y - 0.02, pz)), palette[kind]])
	_scatter(buckets, _card(0.26, 0.40), make_material("res://shaders/flower.gdshader"))


# ---------------------------------------------------------------- fires and lanterns
func _build_fires() -> void:
	for f in data.fires:       # [x, y, z, r, g, b, power, radius]
		_fires.append({pos = Vector3(f[0], height(f[0], f[2]) + f[1], f[2]), col = Vector3(f[3], f[4], f[5]) * f[6], rng = f[7]})


## hand the four lamps nearest to a spot to every material (see lamps() in common.gdshaderinc)
func update_lamps(focus: Vector3, flashes := []) -> void:
	_fires.sort_custom(func(a, b): return a.pos.distance_squared_to(focus) < b.pos.distance_squared_to(focus))
	var pos := PackedVector3Array()
	var col := PackedVector3Array()
	var rng_ := PackedFloat32Array()
	# bursts of light from blows and spells come first; the nearest fires fill what is left of the four
	for f in flashes:
		if pos.size() >= 4: break
		pos.append(f.pos); col.append(f.col * (f.peak * f.life / f.max * 0.5)); rng_.append(f.rng)
	var i := 0
	while pos.size() < 4:
		var f: Dictionary = _fires[i]
		pos.append(f.pos); col.append(f.col); rng_.append(f.rng)
		i += 1
	for m in _mats:
		m.set_shader_parameter("lamp_pos", pos)
		m.set_shader_parameter("lamp_col", col)
		m.set_shader_parameter("lamp_rng", rng_)


# ---------------------------------------------------------------- motes in the air
func _build_motes() -> void:
	motes = CPUParticles3D.new()
	motes.amount = 40
	motes.lifetime = 7.0
	motes.preprocess = 7.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(22, 1.6, 16)
	motes.direction = Vector3(1, 0.25, 0.3)
	motes.spread = 40.0
	motes.gravity = Vector3.ZERO
	motes.initial_velocity_min = 0.15
	motes.initial_velocity_max = 0.5
	motes.scale_amount_min = 0.6
	motes.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.088, 0.088)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(1.0, 0.97, 0.72, 0.9)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = m
	motes.mesh = q
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(motes)


# ================================================================ the prototype's ground and collision rules (world.js)
const NX := 512
const NZ := 512
const CS := 0.5
var SX := 256.0
var SZ := 256.0
var WATER := -0.3
var CH: PackedFloat32Array        # height at every cell corner, 513 x 513
var FL: PackedByteArray           # per cell: 1 water, 2 bridge deck, 4 solid (walls, houses)
var ST: PackedByteArray           # per cell: 0 walkable, 1 ledge (down only), 2 cliff face
var WK: PackedFloat32Array        # walk height on bridge decks
var colliders := []
var colGrid := {}
var start := {}
var train := {}
var arena := {}
var camp := {}
var ruin := {}
var shrines := []
var camps := []
var chests := []
const zoneNames := {"village": ["BROOKHOLLOW", "Village outside the North Gate"], "inside": ["INDOORS", "A house by the North Gate road"],
	"gate": ["LUMENFORD", "North Gate"], "meadow": ["VERDANT VALE", "Forest-edge meadow"], "forest": ["THE FOREST", "Deep wood · Area 1a"],
	"ruin": ["MOSSBOUND RUIN", "A temple lost on the hill"], "arena": ["WARDEN'S GLADE", "Lair of the Briarwarden"]}


func _load_rules() -> void:
	CH = FileAccess.get_file_as_bytes("res://world/ch.bin").to_float32_array()
	FL = FileAccess.get_file_as_bytes("res://world/fl.bin")
	ST = FileAccess.get_file_as_bytes("res://world/st.bin")
	WK = FileAccess.get_file_as_bytes("res://world/wk.bin").to_float32_array()
	WATER = data.water
	start = data.start; train = data.train; arena = data.arena; camp = data.camp; ruin = data.ruin
	camps = data.camps; chests = data.chests
	for s in data.shrines:
		var d: Dictionary = s.duplicate()
		d["restT"] = 0.0
		shrines.append(d)
	for c in data.colliders:
		addCollider(c[0], c[1], c[2])


func cell(x: float, z: float) -> int:
	if x < 0.0 or z < 0.0 or x >= SX or z >= SZ:
		return -1
	return int(x / CS) + int(z / CS) * NX


func grad(x: float, z: float) -> Dictionary:
	var fx := clampf(x / CS, 0.0, NX - 0.001)
	var fz := clampf(z / CS, 0.0, NZ - 0.001)
	var i := int(fx); var j := int(fz); var u := fx - i; var v := fz - j; var w := NX + 1
	var a := CH[i + j * w]; var b := CH[i + 1 + j * w]; var c := CH[i + (j + 1) * w]; var d := CH[i + 1 + (j + 1) * w]
	return {"x": ((b - a) * (1.0 - v) + (d - c) * v) / CS, "z": ((c - a) * (1.0 - u) + (d - b) * u) / CS}


func steep(x: float, z: float) -> int:
	var i := cell(x, z)
	return 0 if i < 0 else ST[i]


func groundY(x: float, z: float) -> float:
	var i0 := cell(x, z)
	if i0 < 0:
		return 0.0
	if FL[i0] & 2:
		return WK[i0]
	var fx := x / CS; var fz := z / CS; var i := int(fx); var j := int(fz); var u := fx - i; var v := fz - j; var w := NX + 1
	return (CH[i + j * w] * (1.0 - u) + CH[i + 1 + j * w] * u) * (1.0 - v) + (CH[i + (j + 1) * w] * (1.0 - u) + CH[i + 1 + (j + 1) * w] * u) * v


func isWater(x: float, z: float) -> bool:
	var i := cell(x, z)
	return i >= 0 and (FL[i] & 1) != 0 and (FL[i] & 2) == 0


func _side(x: float, z: float, y: float) -> bool:
	var i := cell(x, z)
	if i < 0 or (FL[i] & 4) != 0:
		return false
	return ST[i] == 0 or groundY(x, z) < y + 0.3


func _open(x: float, z: float) -> bool:
	var i := cell(x, z)
	return i >= 0 and (FL[i] & 4) == 0


## the body may overhang a drop but may not sink into a rising face
func canStand(x: float, z: float, r: float, y: float, noDrop := false) -> bool:
	var i := cell(x, z)
	if i < 0 or (FL[i] & 4) != 0:
		return false
	var st := ST[i]
	if st != 0:
		return st == 1 and not noDrop and groundY(x, z) < y + 0.03 and _open(x + r, z) and _open(x - r, z) and _open(x, z + r) and _open(x, z - r)
	if (FL[i] & 2) == 0 and groundY(x, z) > y + 0.6:
		return false
	return _side(x + r, z, y) and _side(x - r, z, y) and _side(x, z + r, y) and _side(x, z - r, y)


func addCollider(x: float, z: float, r: float) -> void:
	var c := {"x": x, "z": z, "r": r}
	var k := Vector2i(int(x / 4.0), int(z / 4.0))
	colliders.append(c)
	if not colGrid.has(k):
		colGrid[k] = []
	colGrid[k].append(c)


## is there something solid in the way of a body thrown along (nx, nz): a wall, higher ground, a rock or a trunk? A drop is not.
func solidAhead(e, nx: float, nz: float) -> bool:
	var x: float = e.x + nx * (e.r + 0.45)
	var z: float = e.z + nz * (e.r + 0.45)
	var i := cell(x, z)
	if i < 0 or (FL[i] & 4) != 0 or ST[i] == 2 or groundY(x, z) > e.y + 0.7:
		return true
	var gx := int(e.x / 4.0); var gz := int(e.z / 4.0)
	for a in range(gx - 1, gx + 2):
		for b in range(gz - 1, gz + 2):
			var list = colGrid.get(Vector2i(a, b))
			if list == null:
				continue
			for c in list:
				var dx: float = c.x - e.x; var dz: float = c.z - e.z
				if dx * nx + dz * nz > 0.0 and sqrt(dx * dx + dz * dz) < c.r + e.r * 0.7 + 0.3:
					return true
	return false


## move a circle (anything with x, z, y, r) through the height grid and around trunks and rocks; true when something blocked it
func move(e, dx: float, dz: float, noDrop := false) -> bool:
	var hit := false
	var r: float = e.r * 0.8
	var steps := maxi(1, ceili(maxf(absf(dx), absf(dz)) / 0.3))
	dx /= steps; dz /= steps
	for s in steps:
		if dx != 0.0:
			if canStand(e.x + dx, e.z, r, e.y, noDrop): e.x += dx
			else: hit = true
		if dz != 0.0:
			if canStand(e.x, e.z + dz, r, e.y, noDrop): e.z += dz
			else: hit = true
	var gx := int(e.x / 4.0); var gz := int(e.z / 4.0)
	for a in range(gx - 1, gx + 2):
		for b in range(gz - 1, gz + 2):
			var list = colGrid.get(Vector2i(a, b))
			if list == null:
				continue
			for c in list:
				var ddx: float = e.x - c.x; var ddz: float = e.z - c.z
				var rr: float = c.r + e.r * 0.7
				var d2 := ddx * ddx + ddz * ddz
				if d2 < rr * rr and d2 > 1e-6 and e.y < groundY(c.x, c.z) + 2.2:
					var d := sqrt(d2)
					var px: float = e.x + ddx / d * (rr - d); var pz: float = e.z + ddz / d * (rr - d)
					if canStand(px, pz, r, e.y, false):
						e.x = px; e.z = pz
					hit = true
	return hit


func zoneAt(x: float, z: float) -> String:
	if G.hypot(x - arena.x, z - arena.z) < 13.5: return "arena"
	if G.hypot(x - ruin.x, z - ruin.z) < 12.0: return "ruin"
	if inVillage(x, z, true): return "village"
	if z > 240.0: return "gate"
	if z > 157.0: return "meadow"
	return "forest"


# ---------------------------------------------------------------- the village's paving (blockout.js)
const VRECT := {"x0": 92.0, "x1": 238.0, "z0": 192.0, "z1": 248.0}
var plan := {}

func _segDist(x: float, z: float, a: Array, b: Array) -> float:
	var dx: float = b[0] - a[0]
	var dz: float = b[1] - a[1]
	var l2 := dx * dx + dz * dz
	if l2 == 0.0: l2 = 1e-9
	var t := clampf(((x - a[0]) * dx + (z - a[1]) * dz) / l2, 0.0, 1.0)
	return G.hypot(x - (a[0] + dx * t), z - (a[1] + dz * t))

## metres inside the paving (negative: outside)
func paved(x: float, z: float) -> float:
	if plan.is_empty():
		plan = JSON.parse_string(FileAccess.get_file_as_string("res://world/plan.json"))
	var d := -1e9
	for k in plan.lanes:
		var l: Dictionary = plan.lanes[k]
		var best := 1e9
		for i in range(1, l.pts.size()):
			best = minf(best, _segDist(x, z, l.pts[i - 1], l.pts[i]))
		d = maxf(d, l.hw - best)
	for s in plan.squares:
		d = maxf(d, s[2] - G.hypot(x - s[0], z - s[1]))
	return d

## the village's own view: in once the hero stands on the paving east of the road, out once he is well off it
func inVillage(x: float, z: float, was := false) -> bool:
	if x < VRECT.x0 or x > VRECT.x1 or z < VRECT.z0 or z > VRECT.z1: return false
	var d := paved(x, z)
	return (d > -7.0 and x > 98.5) if was else (d > 0.5 and x > 103.0)


# ---------------------------------------------------------------- the thorn gate of the Warden's glade
var gateOn := false
var gate: Node3D

func _build_gate() -> void:
	gate = Node3D.new()
	gate.position = Vector3(96, groundY(96, 36.2), 36.2)
	var w := 5.4
	var cols := [0x3d2f3a, 0x2f2530, 0xc45cff]
	var mats := []
	for c in cols:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = G.col(c)
		mats.append(m)
	for i in 9:
		var c := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.34
		cm.height = 2.2 + fmod(i * 0.618 + 0.3, 1.0) * 1.4
		cm.radial_segments = 5
		cm.rings = 1
		c.mesh = cm
		c.material_override = mats[0]
		c.position = Vector3(-w / 2 + (i + 0.5) * w / 9, 1.1, (fmod(i * 0.53, 1.0) - 0.5) * 0.8)
		c.rotation = Vector3((fmod(i * 0.71, 1.0) - 0.5) * 0.5, 0, (fmod(i * 0.29, 1.0) - 0.5) * 0.7)
		gate.add_child(c)
	for q in [[Vector3(w, 0.5, 1.0), 0.25, 1], [Vector3(w, 0.12, 0.3), 0.6, 2]]:
		var bx := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = q[0]
		bx.mesh = bm
		bx.material_override = mats[q[2]]
		bx.position.y = q[1]
		gate.add_child(bx)
	gate.visible = false
	add_child(gate)

func setGate(on: bool) -> void:
	if gate == null: _build_gate()
	gateOn = on
	gate.visible = on
	var x := 92.0
	while x <= 100.0:
		var z := 35.5
		while z <= 37.0:
			var i := cell(x, z)
			if i >= 0:
				if on: FL[i] = FL[i] | 4
				elif not (FL[i] & 1): FL[i] = FL[i] & ~4
			z += 0.5
		x += 0.5
