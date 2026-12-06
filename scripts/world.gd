class_name World
extends Node3D
## Builds the vale in code: terrain, water, the ruin, trees, grass, flowers, light. One seed, so it is the same every run.

const HALF := 100            # the terrain runs -HALF..HALF metres, one vertex per metre
const WATER_LEVEL := -0.5
const PLAY_RADIUS := 58.0
const RUIN := Vector2(-20, -14)
const POND := Vector2(20, 12)
const SPAWN := Vector2(4, 32)
const PATHS := [
	[Vector2(4, 60), Vector2(4, 34), Vector2(2, 18), Vector2(-4, 6), Vector2(-12, -3), Vector2(-17, -9)],
	[Vector2(-4, 6), Vector2(6, 7), Vector2(13, 10)],
]
const STREAM := [Vector2(24, 15), Vector2(34, 30), Vector2(43, 52), Vector2(50, 78), Vector2(54, 100)]
const TREES := ["01_Spire_Fir", "02_Young_Larch", "03_Field_Sapling", "04_High_Crown", "05_Hillside_Alder",
	"06_Meadow_Oak", "07_Forked_Elm", "08_Tiered_Pine", "09_Round_Linden", "10_Slender_Poplar"]
## [piece, x, z from the ruin's middle, yaw]
const RUIN_LAYOUT := [
	["12_Crumbling_Wall", -5.7, -4.9, PI / 2], ["11_Curtain_Wall", -5.7, -0.9, -PI / 2], ["13_Courtyard_Corner", 6.9, -6.0, 0.0],
	["14_Fluted_Column", -2.4, -2.95, 0.3], ["15_Gate_Pier", 2.4, -2.95, 0.0], ["15_Gate_Pier", -2.4, -0.55, PI],
	["14_Fluted_Column", 2.4, -0.55, 1.2], ["16_Fallen_Column", 5.0, -1.9, 0.15], ["21_Masonry_Fall", 7.0, -0.5, 0.9],
	["09_Watchtower_Shell", -7.3, 4.3, PI * 0.75], ["01_Tideglass_Obelisk", 3.6, -9.2, -0.45], ["19_Sunken_Dial", 0.2, 3.4, 0.0],
	["07_Processional_Arch", 0.0, 8.6, 0.0], ["17_Chapel_Steps", 0.0, -6.4, 0.0], ["20_Offering_Altar", 0.0, -8.6, 0.0],
	["18_Fractured_Paving", 3.0, 2.0, 0.6], ["10_Cloister_Window", 7.6, 3.6, -PI / 2],
]
## landmarks out in the meadow: [piece, world x, world z, yaw]
const LANDMARKS := [
	["04_Split_Watchstone", 9.0, 24.0, 0.4], ["05_Moonwatch_Marker", 27.0, 3.0, -0.6], ["02_Sunkeeper_Stele", -8.0, 14.0, 0.9],
	["03_Grove_Oathstone", -30.0, 12.0, 0.2], ["06_Fallen_Inscription", 12.0, -14.0, 1.3], ["08_Shattered_Arch", 18.0, -24.0, 0.5],
	["16_Fallen_Column", -3.0, 26.0, 1.1], ["21_Masonry_Fall", 30.0, 24.0, 2.0],
]
const GLOW := {"01_Tideglass_Obelisk": Color(0.35, 0.95, 0.9), "19_Sunken_Dial": Color(0.35, 0.95, 0.9),
	"04_Split_Watchstone": Color(0.4, 0.95, 0.7), "05_Moonwatch_Marker": Color(0.55, 0.65, 1.0), "02_Sunkeeper_Stele": Color(1.0, 0.75, 0.35)}

var noise := FastNoiseLite.new()
var grove := FastNoiseLite.new()
var noise_tex: ImageTexture
var rng := RandomNumberGenerator.new()
var sun: DirectionalLight3D
var _mats: Array[ShaderMaterial] = []


func _ready() -> void:
	rng.seed = 20261206
	noise.seed = 7; noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; noise.frequency = 0.018
	noise.fractal_octaves = 3
	grove.seed = 91; grove.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; grove.frequency = 0.03
	_make_noise_texture()
	_build_light()
	_build_terrain()
	_build_water()
	_build_ruins()
	_build_trees()
	_build_grass()
	_build_flowers()
	_build_motes()


# ---------------------------------------------------------------- shape of the land
static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _line_dist(p: Vector2, pts: Array) -> float:
	var d := 1e9
	for i in pts.size() - 1:
		d = minf(d, _seg_dist(p, pts[i], pts[i + 1]))
	return d


func path_dist(p: Vector2) -> float:
	return minf(_line_dist(p, PATHS[0]), _line_dist(p, PATHS[1]))


func height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var d := p.length()
	var h := 0.85 + noise.get_noise_2d(x, z) * 0.9
	h += smoothstep(60.0, 96.0, d) * 10.0 * (0.75 + 0.25 * noise.get_noise_2d(x * 2.0 + 300.0, z * 2.0))
	var pl := 1.0 - smoothstep(11.5, 17.0, p.distance_to(RUIN))
	h = lerpf(h, 2.9, pl)
	var st := 1.0 - smoothstep(1.2, 4.2, _line_dist(p, STREAM))
	h = lerpf(h, -1.05, st)
	var po := 1.0 - smoothstep(3.5, 9.5, p.distance_to(POND))
	h = lerpf(h, -1.5, po)
	return h


func normal_at(x: float, z: float) -> Vector3:
	return Vector3(height(x - 0.5, z) - height(x + 0.5, z), 1.0, height(x, z - 0.5) - height(x, z + 0.5)).normalized()


# ---------------------------------------------------------------- materials
func _make_noise_texture() -> void:
	var n := FastNoiseLite.new()
	n.seed = 3; n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; n.frequency = 0.02; n.fractal_octaves = 4
	var img := n.get_seamless_image(256, 256)
	noise_tex = ImageTexture.create_from_image(img)


func make_material(shader_path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(shader_path)
	m.set_shader_parameter("noise_tex", noise_tex)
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


# ---------------------------------------------------------------- light and air
func _build_light() -> void:
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46, -38, 0)
	sun.light_color = Color(1.0, 0.95, 0.82)
	sun.light_energy = 0.8
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 90.0
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.2
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.1, 0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.58, 0.82)      # the shade is cool blue, the sun warm
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


# ---------------------------------------------------------------- terrain
func _build_terrain() -> void:
	var n := HALF * 2 + 1
	var verts := PackedVector3Array(); verts.resize(n * n)
	var norms := PackedVector3Array(); norms.resize(n * n)
	var cols := PackedColorArray(); cols.resize(n * n)
	var heights := PackedFloat32Array(); heights.resize(n * n)
	for j in n:
		for i in n:
			var x := float(i - HALF)
			var z := float(j - HALF)
			var h := height(x, z)
			var k := j * n + i
			verts[k] = Vector3(x, h, z)
			norms[k] = normal_at(x, z)
			heights[k] = h
			var p := Vector2(x, z)
			var path := 1.0 - smoothstep(0.9, 2.1, path_dist(p))
			var paved := 1.0 - smoothstep(9.0, 11.5, p.distance_to(RUIN))
			cols[k] = Color(path, paved, 0.0)
	var idx := PackedInt32Array()
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			idx.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := make_material("res://shaders/terrain.gdshader")
	mat.set_shader_parameter("water_level", WATER_LEVEL)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var body := StaticBody3D.new()
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = heights
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


func _build_water() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(HALF * 2, HALF * 2)
	mi.mesh = pm
	mi.position.y = WATER_LEVEL
	mi.material_override = make_material("res://shaders/water.gdshader")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# ---------------------------------------------------------------- the ruin
func _build_ruins() -> void:
	var cache := {}
	var all := []
	for l in RUIN_LAYOUT:
		all.append([l[0], RUIN.x + l[1], RUIN.y + l[2], l[3]])
	all.append_array(LANDMARKS)
	var body := StaticBody3D.new()
	add_child(body)
	for l in all:
		var piece: String = l[0]
		if not cache.has(piece):
			var mesh := _mesh_of("res://assets/ruins/%s.glb" % piece)
			var mat := make_material("res://shaders/toon.gdshader")
			mat.set_shader_parameter("albedo_tex", load("res://assets/ruins/%s.png" % piece))
			var e := "res://assets/ruins/%s_e.png" % piece
			if ResourceLoader.exists(e):
				mat.set_shader_parameter("emission_tex", load(e))
				mat.set_shader_parameter("emission_power", 2.2)
			cache[piece] = [mesh, mat, mesh.create_trimesh_shape()]
		var c: Array = cache[piece]
		var pos := Vector3(l[1], height(l[1], l[2]) - 0.05, l[2])
		var mi := MeshInstance3D.new()
		mi.mesh = c[0]
		mi.material_override = c[1]
		mi.position = pos
		mi.rotation.y = l[3]
		add_child(mi)
		var cs := CollisionShape3D.new()
		cs.shape = c[2]
		cs.position = pos
		cs.rotation.y = l[3]
		body.add_child(cs)
		if GLOW.has(piece):
			var lamp := OmniLight3D.new()
			lamp.light_color = GLOW[piece]
			lamp.light_energy = 1.0
			lamp.omni_range = 4.0
			lamp.position = pos + Vector3(0, 1.4, 0)
			add_child(lamp)


# ---------------------------------------------------------------- trees
func _tree_ok(p: Vector2) -> bool:
	if absf(p.x) > HALF - 3 or absf(p.y) > HALF - 3:
		return false
	if path_dist(p) < 3.2 or p.distance_to(POND) < 11.5 or _line_dist(p, STREAM) < 5.0:
		return false
	if p.distance_to(RUIN) < 16.5 or p.distance_to(SPAWN) < 6.0:
		return false
	for l in LANDMARKS:
		if p.distance_to(Vector2(l[1], l[2])) < 4.0:
			return false
	return true


func _build_trees() -> void:
	var meshes := []
	var mats := []
	for name in TREES:
		meshes.append(_mesh_of("res://assets/trees/%s.glb" % name))
		var m := make_material("res://shaders/tree.gdshader")
		m.set_shader_parameter("atlas", load("res://assets/trees/%s.png" % name))
		mats.append(m)
	var broad := [5, 6, 4, 8, 3]     # oak, elm, alder, linden, high crown
	var conifer := [0, 1, 7]
	# bucket by species and by 40 m cell, so whole cells drop out of view
	var buckets := {}
	var body := StaticBody3D.new()
	add_child(body)
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.4
	trunk.height = 4.0
	var step := 4.6
	var z := -HALF + 2.0
	while z < HALF:
		var x := -HALF + 2.0
		while x < HALF:
			var p := Vector2(x + rng.randf_range(-1.8, 1.8), z + rng.randf_range(-1.8, 1.8))
			x += step
			var d := p.length()
			var g := grove.get_noise_2d(p.x, p.y)
			var chance := smoothstep(36.0, 50.0, d) * 0.9 + (0.55 if g > 0.32 else 0.0)
			if rng.randf() > chance or not _tree_ok(p):
				continue
			var sp: int
			var f := grove.get_noise_2d(p.x * 0.6 + 200.0, p.y * 0.6)
			if d > 66.0 and rng.randf() < 0.75:
				sp = conifer[rng.randi() % 3]
			elif rng.randf() < 0.1:
				sp = 9 if rng.randf() < 0.5 else 2
			else:
				sp = broad[clampi(int((f * 0.5 + 0.5) * 5.0 + rng.randf_range(-0.6, 0.6)), 0, 4)]
			var s := rng.randf_range(0.8, 1.15)
			var autumn := grove.get_noise_2d(p.x * 1.4 - 400.0, p.y * 1.4 + 220.0) > 0.42 and sp in broad
			var tint := Color(rng.randf_range(0.93, 1.06), rng.randf_range(0.95, 1.04), rng.randf_range(0.92, 1.04), 1.0 if autumn else 0.0)
			var key := Vector3i(sp, int(floor(p.x / 40.0)), int(floor(p.y / 40.0)))
			if not buckets.has(key):
				buckets[key] = []
			var y := height(p.x, p.y) - 0.08
			buckets[key].append([Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, y, p.y)), tint])
			var cs := CollisionShape3D.new()
			cs.shape = trunk
			cs.position = Vector3(p.x, y + 2.0, p.y)
			body.add_child(cs)
		z += step
	for key in buckets:
		var list: Array = buckets[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = meshes[key.x]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			mm.set_instance_custom_data(i, list[i][1])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mats[key.x]
		add_child(mmi)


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


func _scatter(buckets: Dictionary, mesh: Mesh, mat: Material, cell: float) -> void:
	for key in buckets:
		var list: Array = buckets[key]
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
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# the cards are moved in the shader, so give each cell a box that surely holds them
		mmi.custom_aabb = AABB(Vector3(key.x * cell, -3, key.y * cell), Vector3(cell, 20, cell))
		add_child(mmi)


func _open_ground(p: Vector2, y: float) -> bool:
	return y > WATER_LEVEL + 0.12 and path_dist(p) > 1.5 and p.distance_to(RUIN) > 10.5 and normal_at(p.x, p.y).y > 0.86


func _build_grass() -> void:
	var buckets := {}
	var cell := 20.0
	var step := 0.52
	var r := 78.0
	var z := -r
	while z < r:
		var x := -r
		while x < r:
			var p := Vector2(x + rng.randf_range(-0.25, 0.25), z + rng.randf_range(-0.25, 0.25))
			x += step
			if p.length() > r:
				continue
			var y := height(p.x, p.y)
			if not _open_ground(p, y):
				continue
			var key := Vector2i(int(floor(p.x / cell)), int(floor(p.y / cell)))
			if not buckets.has(key):
				buckets[key] = []
			var s := rng.randf_range(0.75, 1.3)
			buckets[key].append([Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3(p.x, y - 0.02, p.y)), Color(rng.randf(), 0, 0, 0)])
		z += step
	_scatter(buckets, _card(0.42, 0.34), make_material("res://shaders/grass.gdshader"), cell)


func _build_flowers() -> void:
	var palette := [Color(0.98, 0.96, 0.9), Color(1.0, 0.82, 0.3), Color(0.95, 0.5, 0.55), Color(0.72, 0.6, 0.95), Color(0.5, 0.75, 1.0)]
	var buckets := {}
	var cell := 20.0
	for i in 5200:
		var p := Vector2(rng.randf_range(-70, 70), rng.randf_range(-70, 70))
		var f := grove.get_noise_2d(p.x * 2.2 + 900.0, p.y * 2.2 - 300.0)
		if f < 0.28:
			continue
		var y := height(p.x, p.y)
		if not _open_ground(p, y):
			continue
		var key := Vector2i(int(floor(p.x / cell)), int(floor(p.y / cell)))
		if not buckets.has(key):
			buckets[key] = []
		var kind := int(absf(grove.get_noise_2d(p.x * 0.5 - 77.0, p.y * 0.5 + 31.0)) * 14.0) % palette.size()
		var c: Color = palette[kind]
		var s := rng.randf_range(0.8, 1.25)
		buckets[key].append([Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3(p.x, y - 0.02, p.y)), c])
	_scatter(buckets, _card(0.22, 0.42), make_material("res://shaders/flower.gdshader"), cell)


# ---------------------------------------------------------------- motes in the air
var motes: CPUParticles3D

func _build_motes() -> void:
	motes = CPUParticles3D.new()
	motes.amount = 36
	motes.lifetime = 7.0
	motes.preprocess = 7.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(18, 1.6, 18)
	motes.direction = Vector3(1, 0.25, 0.3)
	motes.spread = 40.0
	motes.gravity = Vector3.ZERO
	motes.initial_velocity_min = 0.15
	motes.initial_velocity_max = 0.5
	motes.scale_amount_min = 0.6
	motes.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(1.0, 0.97, 0.72)
	q.material = m
	motes.mesh = q
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(motes)
