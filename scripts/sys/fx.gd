class_name Fx
extends Node3D
## Effects: point sparks, slash crescents, shock rings, ground telegraphs, lightning cracks, beams,
## flying debris and damage numbers. Everything is pooled; nothing allocates during play.
## Nothing here moves on its own: update(dt, time) advances every effect once a frame.

const OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## How a damage number looks, by kind ("" is a plain hit). Sizes are screen pixels of the 1280x720 layout.
const NUM_STYLE := {
	"": {"size": 19, "col": 0xffffff, "spacing": 0.0},
	"crit": {"size": 27, "col": 0xffb347, "spacing": 0.0},
	"hurt": {"size": 19, "col": 0xff7a6e, "spacing": 0.0},
	"heal": {"size": 19, "col": 0x8fd14f, "spacing": 0.0},
	"word": {"size": 15, "col": 0x3fd0c0, "spacing": 0.12},
}
const NUM_LIFE := 0.8          # a number is alive this long ...
const NUM_ANIM := 0.75         # ... and its rise and fade take this long

const ARC_SHADER := """
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;
uniform float uP = 0.0;
uniform float uDir = 1.0;
uniform float uFade = 1.0;
uniform vec3 uCol = vec3(1.0);
vec3 to_lin(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c)); }
void fragment() {
	float u = uDir > 0.0 ? UV.x : 1.0 - UV.x;
	float head = uP * 1.55;
	float body = smoothstep(head - 0.8, head, u) * step(u, head);
	float taper = pow(sin(clamp(u, 0.0, 1.0) * 3.14159), 0.7);
	float thick = 0.92 * taper * (0.3 + 0.7 * body);
	float a = step(1.0 - thick, UV.y) * body;
	float rs = fract(sin(floor(UV.y * 11.0) * 12.9898 + 4.1) * 43758.5453); a *= step(rs * 0.8, body);
	float core = smoothstep(1.0 - thick * 0.5, 1.0, UV.y);
	float al = a * (0.7 + 0.3 * core) * uFade;
	ALBEDO = to_lin(mix(uCol, vec3(1.0), core * core * 0.7) * al);
	ALPHA = al * 0.95;
}
"""


## A pool of square point particles. A particle's size is in picture pixels (the low-resolution picture),
## so a size 2 spark is a 2x2 block whatever the zoom. Emitting overwrites the oldest slot.
class PSys:
	var cap: int
	var next := 0
	var pos: PackedFloat32Array
	var col: PackedFloat32Array
	var size: PackedFloat32Array
	var vel: PackedFloat32Array
	var life: PackedFloat32Array
	var max: PackedFloat32Array
	var grav: PackedFloat32Array
	var drag: PackedFloat32Array
	var s0: PackedFloat32Array
	var floor: PackedFloat32Array
	var buf: PackedFloat32Array
	var mm: MultiMesh
	var mesh: MultiMeshInstance3D
	var right := Vector3.RIGHT          # the camera's axes and the world size of one picture pixel,
	var up := Vector3.UP                # set by Fx.update before update(dt)
	var fwd := Vector3.BACK
	var px := 1.0 / 16.0
	var dirty := false

	func _init(cap_: int, additive: bool) -> void:
		cap = cap_
		pos.resize(cap * 3); col.resize(cap * 3); size.resize(cap); vel.resize(cap * 3)
		life.resize(cap); max.resize(cap); grav.resize(cap); drag.resize(cap); s0.resize(cap); floor.resize(cap)
		buf.resize(cap * 16)
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.render_priority = 8 if additive else 6
		q.material = m
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = q
		mm.instance_count = cap
		mm.buffer = buf
		mesh = MultiMeshInstance3D.new()
		mesh.multimesh = mm
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.custom_aabb = AABB(Vector3(-4096, -4096, -4096), Vector3(8192, 8192, 8192))

	func emit(x: float, y: float, z: float, vx: float, vy: float, vz: float, life_: float, size_: float, r: float, g: float, b: float, grav_: float, drag_: float, floor_ = null) -> void:
		var i := next
		next = (i + 1) % cap
		pos[i * 3] = x; pos[i * 3 + 1] = y; pos[i * 3 + 2] = z
		vel[i * 3] = vx; vel[i * 3 + 1] = vy; vel[i * 3 + 2] = vz
		col[i * 3] = r; col[i * 3 + 1] = g; col[i * 3 + 2] = b
		life[i] = life_; max[i] = life_
		s0[i] = size_; size[i] = size_
		grav[i] = grav_; drag[i] = drag_
		floor[i] = -99.0 if floor_ == null else float(floor_)
		var k := i * 16
		buf[k + 12] = r; buf[k + 13] = g; buf[k + 14] = b; buf[k + 15] = 1.0
		_put(i)
		dirty = true

	func _put(i: int) -> void:
		var k := i * 16
		var s := size[i] * px
		buf[k] = right.x * s; buf[k + 1] = up.x * s; buf[k + 2] = fwd.x * s; buf[k + 3] = pos[i * 3]
		buf[k + 4] = right.y * s; buf[k + 5] = up.y * s; buf[k + 6] = fwd.y * s; buf[k + 7] = pos[i * 3 + 1]
		buf[k + 8] = right.z * s; buf[k + 9] = up.z * s; buf[k + 10] = fwd.z * s; buf[k + 11] = pos[i * 3 + 2]

	func update(dt: float) -> void:
		for i in cap:
			if life[i] <= 0.0:
				continue
			dirty = true
			life[i] -= dt
			if life[i] <= 0.0:
				size[i] = 0.0
				_put(i)          # a dead particle shrinks to nothing
				continue
			var d := exp(-drag[i] * dt)
			var j := i * 3
			vel[j] *= d; vel[j + 2] *= d; vel[j + 1] = vel[j + 1] * d - grav[i] * dt
			pos[j] += vel[j] * dt; pos[j + 1] += vel[j + 1] * dt; pos[j + 2] += vel[j + 2] * dt
			if pos[j + 1] < floor[i]:
				pos[j + 1] = floor[i]; vel[j + 1] *= -0.4; vel[j] *= 0.6; vel[j + 2] *= 0.6
			var u := life[i] / max[i]
			size[i] = maxf(1.0, roundf(s0[i] * (u * 2.0 if u < 0.5 else 1.0)))
			_put(i)
		if dirty:
			mm.buffer = buf
			dirty = false


var scene
var add: PSys
var sol: PSys
var arcs: Array = []
var rings: Array = []
var teles: Array = []
var lines: Array = []
var bolts: Array = []
var beams: Array = []
var seq: Array = []
var imp: Array = []
var impNext := 0
var lockRing: MeshInstance3D
var lockMark: MeshInstance3D
var deb := {}
var nums: Array = []
var numNext := 0

var _lv := PackedVector3Array()      # the lightning crack being drawn
var _ln := 0


static func _rgb(hex: int) -> Vector3:
	return Vector3(((hex >> 16) & 255) / 255.0, ((hex >> 8) & 255) / 255.0, (hex & 255) / 255.0)

# JS `o.key || def`: missing, null and 0 all give the default
static func _or(o: Dictionary, key: String, def: float) -> float:
	var v = o.get(key)
	if v == null or float(v) == 0.0:
		return def
	return float(v)

# JS `o.key === undefined ? def : o.key`
static func _und(o: Dictionary, key: String, def):
	var v = o.get(key)
	return def if v == null else v

static func _setCol(mi: MeshInstance3D, hex: int) -> void:
	var m: StandardMaterial3D = mi.material_override
	var a := m.albedo_color.a
	m.albedo_color = G.col(hex, a)

static func _setOp(mi: MeshInstance3D, a: float) -> void:
	var m: StandardMaterial3D = mi.material_override
	var c := m.albedo_color
	c.a = clampf(a, 0.0, 1.0)
	m.albedo_color = c

# a flat ring in the ground plane (inner radius 0 gives a disc)
static func _ringMesh(r0: float, r1: float, n: int) -> ArrayMesh:
	var v := PackedVector3Array()
	for i in n:
		var a0 := float(i) / n * TAU
		var a1 := float(i + 1) / n * TAU
		var i0 := Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var o0 := Vector3(cos(a0) * r1, 0, sin(a0) * r1)
		var i1 := Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var o1 := Vector3(cos(a1) * r1, 0, sin(a1) * r1)
		if r0 > 0.0:
			v.append(i0); v.append(o0); v.append(o1)
			v.append(i0); v.append(o1); v.append(i1)
		else:
			v.append(i0); v.append(o0); v.append(o1)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

static func _basic(hex: int, transparent: bool, opacity: float, prio: int, both: bool, additive := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = G.col(hex, opacity)
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if both:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = prio
	return m

func _node(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = OFF
	m.visible = false
	m.extra_cull_margin = 16384.0
	add_child(m)
	return m

func _mk(mesh: Mesh, additive: bool) -> MeshInstance3D:
	return _node(mesh, _basic(0xffffff, true, 1.0, 7, true, additive))


func init(scene_ = null) -> void:
	scene = scene_ if scene_ != null else self
	add = PSys.new(900, true)
	sol = PSys.new(360, false)
	add_child(add.mesh)
	add_child(sol.mesh)
	# slash arcs
	var N := 30
	var ap := PackedVector3Array()
	var au := PackedVector2Array()
	var ai := PackedInt32Array()
	for i in N + 1:
		var a := (float(i) / N - 0.5) * 2.9
		ap.append(Vector3(sin(a) * 0.42, 0, cos(a) * 0.42)); ap.append(Vector3(sin(a), 0, cos(a)))
		au.append(Vector2(float(i) / N, 0)); au.append(Vector2(float(i) / N, 1))
		if i < N:
			var k := i * 2
			ai.append(k); ai.append(k + 1); ai.append(k + 2); ai.append(k + 1); ai.append(k + 3); ai.append(k + 2)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = ap
	arr[Mesh.ARRAY_TEX_UV] = au
	arr[Mesh.ARRAY_INDEX] = ai
	var ag := ArrayMesh.new()
	ag.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var ash := Shader.new()
	ash.code = ARC_SHADER
	arcs = []
	for i in 12:
		var sm := ShaderMaterial.new()
		sm.shader = ash
		sm.render_priority = 9
		sm.set_shader_parameter("uP", 0.0)
		sm.set_shader_parameter("uDir", 1.0)
		sm.set_shader_parameter("uFade", 1.0)
		sm.set_shader_parameter("uCol", Vector3.ZERO)
		var m := _node(ag, sm)
		m.rotation_order = EULER_ORDER_YXZ
		arcs.append({"m": m, "t": 0.0, "dur": 0.0, "follow": null, "oy": 0.0})
	# rings and telegraph discs
	var ringG := _ringMesh(0.84, 1.0, 48)
	var thinG := _ringMesh(0.94, 1.0, 48)
	var discG := _ringMesh(0.0, 1.0, 40)
	var quadG := PlaneMesh.new()
	quadG.size = Vector2(1, 1)
	rings = []
	for i in 18:
		rings.append({"m": _mk(ringG, false), "t": 0.0, "dur": 0.0, "r0": 0.0, "r1": 0.0, "a": 1.0})
	teles = []
	for i in 14:
		teles.append({"rim": _mk(thinG, false), "fill": _mk(discG, false), "t": 0.0, "dur": 0.0, "on": false, "r": 0.0})
	seq = []
	imp = []
	impNext = 0
	for i in 16:
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		var mat := _basic(0xffffff, true, 1.0, 12, true)
		mat.no_depth_test = true
		var m := _node(q, mat)
		m.rotation_order = EULER_ORDER_XYZ
		imp.append({"m": m, "t": 1.0, "dur": 0.0, "len": 1.0})
	lockRing = _mk(thinG, false)
	_setCol(lockRing, 0xffb347)
	# the lock marker: a small stretched octahedron
	var ov := PackedVector3Array()
	var r := 0.2
	var px := [Vector3(r, 0, 0), Vector3(0, 0, -r), Vector3(-r, 0, 0), Vector3(0, 0, r)]
	for i in 4:
		var p0: Vector3 = px[i]
		var p1: Vector3 = px[(i + 1) % 4]
		ov.append(Vector3(0, r, 0)); ov.append(p0); ov.append(p1)
		ov.append(Vector3(0, -r, 0)); ov.append(p1); ov.append(p0)
	var oarr := []
	oarr.resize(Mesh.ARRAY_MAX)
	oarr[Mesh.ARRAY_VERTEX] = ov
	var og := ArrayMesh.new()
	og.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, oarr)
	lockMark = _node(og, _basic(0xffb347, false, 1.0, 0, true))
	lockMark.scale.y = 1.6
	lines = []
	for i in 10:
		lines.append({"m": _mk(quadG, false), "core": _mk(quadG, false), "t": 0.0, "dur": 0.0, "on": false, "wid": 0.0, "len": 0.0, "x": 0.0, "z": 0.0, "yaw": 0.0})
	# lightning cracks
	bolts = []
	for i in 5:
		var m := _node(ArrayMesh.new(), _basic(0xffffff, true, 1.0, 8, true))
		bolts.append({"m": m, "t": 0.0, "dur": 0.0})
	# beams
	beams = []
	for i in 3:
		var box := BoxMesh.new()
		box.size = Vector3(1, 1, 1)
		var o := _node(box, _basic(0xffffff, true, 0.8, 9, false))
		var c := _node(box, _basic(0xffffff, true, 1.0, 9, false))
		beams.append({"o": o, "c": c, "t": 0.0, "dur": 0.0, "len": 0.0, "wid": 0.0, "vert": false})
	# debris
	var dbox := BoxMesh.new()
	dbox.size = Vector3(1, 1, 1)
	var dmat: Material = null
	if G.World != null and G.World.has_method("make_material") and ResourceLoader.exists("res://shaders/toon.gdshader"):
		var tm: ShaderMaterial = G.World.make_material("res://shaders/toon.gdshader")
		tm.set_shader_parameter("use_vertex_color", true)
		dmat = tm
	else:
		var um := StandardMaterial3D.new()
		um.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		um.vertex_color_use_as_albedo = true
		um.vertex_color_is_srgb = true
		dmat = um
	dbox.material = dmat
	var dmm := MultiMesh.new()
	dmm.transform_format = MultiMesh.TRANSFORM_3D
	dmm.use_colors = true
	dmm.mesh = dbox
	dmm.instance_count = 70
	var dim := MultiMeshInstance3D.new()
	dim.multimesh = dmm
	dim.cast_shadow = OFF
	dim.custom_aabb = AABB(Vector3(-4096, -4096, -4096), Vector3(8192, 8192, 8192))
	deb = {"n": 70, "im": dmm, "node": dim, "list": [], "next": 0, "dirty": false}
	for i in deb.n:
		deb.list.append({"life": 0.0, "x": 0.0, "y": 0.0, "z": 0.0, "vx": 0.0, "vy": 0.0, "vz": 0.0, "rx": 0.0, "ry": 0.0, "s": 0.0, "fl": 0.0, "max": 1.0})
		dmm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		dmm.set_instance_color(i, Color(1, 1, 1))
	add_child(dim)
	# damage numbers: the HUD draws these (see numView)
	nums = []
	for i in 26:
		nums.append({"t": 0.0, "x": 0.0, "y": 0.0, "z": 0.0, "sx": 0.0, "sy": 0.0, "text": "", "kind": "", "cls": ""})
	numNext = 0


## sparks. o: col, col2, spd, life, size, grav, up, dx, dz (direction bias), spread, drag
func spark(x: float, y: float, z: float, n: int, o = null) -> void:
	if o == null: o = {}
	var hc = o.get("col")
	var hc2 = o.get("col2")
	var c := _rgb(0xffe9a8 if hc == null else int(hc))
	var c2 := _rgb((0xffffff if hc == null else int(hc)) if hc2 == null else int(hc2))
	var spd := _or(o, "spd", 7.0)
	var life := _or(o, "life", 0.35)
	var size := _or(o, "size", 2.0)
	var grav := float(_und(o, "grav", 14.0))
	var dx := _or(o, "dx", 0.0)
	var dz := _or(o, "dz", 0.0)
	var upv := _or(o, "up", 2.0)
	var drag := float(_und(o, "drag", 2.5))
	for i in n:
		var a := randf() * TAU
		var e := (randf() - 0.3) * 1.4
		var s := spd * (0.35 + randf() * 0.75)
		var k := randf()
		var sp := float(_und(o, "spread", 1.0))
		var vx := cos(a) * cos(e) * s * sp + dx
		var vz := sin(a) * cos(e) * s * sp + dz
		var vy := sin(e) * s * 0.8 + upv
		var lf := life * (0.5 + randf() * 0.8)
		var sz := size + (1.0 if randf() < 0.3 else 0.0)
		add.emit(x, y, z, vx, vy, vz, lf, sz, G.lerp(c.x, c2.x, k), G.lerp(c.y, c2.y, k), G.lerp(c.z, c2.z, k), grav, drag)

## dust. o: col, spd, life, size, grav, up, dx, dz. Puffs settle quickly instead of hanging in the air.
func puff(x: float, y: float, z: float, n: int, o = null) -> void:
	if o == null: o = {}
	var c := _rgb(int(_und(o, "col", 0xd8cfb8)))
	for i in n:
		var a := randf() * TAU
		var s := _or(o, "spd", 2.2) * (0.4 + randf() * 0.8)
		var k := 0.8 + randf() * 0.3
		var vy := 0.6 + randf() * _or(o, "up", 1.6)
		var lf := _or(o, "life", 0.45) * (0.45 + randf() * 0.5)
		sol.emit(x, y + 0.1, z, cos(a) * s + _or(o, "dx", 0.0), vy, sin(a) * s + _or(o, "dz", 0.0), lf, _or(o, "size", 3.0), c.x * k, c.y * k, c.z * k, float(_und(o, "grav", 5.0)), 3.5)

## persistent motes (embers, fireflies)
func mote(x: float, y: float, z: float, col: int, life: float, up = null, size = null) -> void:
	var c := _rgb(col)
	var vx := (randf() - 0.5) * 0.6
	var vz := (randf() - 0.5) * 0.6
	add.emit(x, y, z, vx, 0.8 if (up == null or float(up) == 0.0) else float(up), vz, life, 1.0 if (size == null or float(size) == 0.0) else float(size), c.x, c.y, c.z, 0.0, 0.4)


## crescent slash. o: x,y,z,yaw,r,dir,pitch,roll,col,dur,follow
func slash(o: Dictionary) -> void:
	var A = arcs[0]
	for i in arcs.size():
		if arcs[i].t >= arcs[i].dur:
			A = arcs[i]
			break
		if arcs[i].t / arcs[i].dur > A.t / A.dur:
			A = arcs[i]
	var m: MeshInstance3D = A.m
	var r := _or(o, "r", 2.0)
	m.visible = true
	m.position = Vector3(o.x, o.y, o.z)
	m.rotation = Vector3(_or(o, "pitch", 0.0), _or(o, "yaw", 0.0), _or(o, "roll", 0.0))
	m.scale = Vector3(r, r, r)
	var sm: ShaderMaterial = m.material_override
	sm.set_shader_parameter("uCol", _rgb(int(_und(o, "col", 0x7ff0ff))))
	sm.set_shader_parameter("uDir", _or(o, "dir", 1.0))
	sm.set_shader_parameter("uP", 0.0)
	sm.set_shader_parameter("uFade", 1.0)
	A.t = 0.0
	A.dur = _or(o, "dur", 0.2)
	var f = o.get("follow")
	A.follow = f
	A.oy = float(o.y) - (float(f.y) if f != null else 0.0)

func ring(x: float, y: float, z: float, r0: float, r1: float, dur: float, col = null, alpha = null) -> void:
	var Rg = rings[0]
	for i in rings.size():
		if rings[i].t >= rings[i].dur:
			Rg = rings[i]
			break
	Rg.m.visible = true
	Rg.m.position = Vector3(x, y, z)
	_setCol(Rg.m, 0xffffff if col == null else int(col))
	Rg.r0 = r0; Rg.r1 = r1; Rg.t = 0.0; Rg.dur = dur
	Rg.a = 1.0 if (alpha == null or float(alpha) == 0.0) else float(alpha)

## ground warning circle that fills over `dur`; returns a handle so it can be cancelled
func tele(x: float, z: float, r: float, dur: float, col = null):
	var T = null
	for i in teles.size():
		if not teles[i].on:
			T = teles[i]
			break
	if T == null: T = teles[0]
	var y: float = G.World.groundY(x, z) + 0.08
	T.on = true; T.t = 0.0; T.dur = dur; T.r = r
	T.rim.visible = true; T.fill.visible = true
	T.rim.position = Vector3(x, y, z)
	T.fill.position = Vector3(x, y - 0.01, z)
	T.rim.scale = Vector3(r, 1, r)
	_setCol(T.rim, 0xff5a3c if col == null else int(col))
	_setCol(T.fill, 0xff5a3c if col == null else int(col))
	return T

func teleLine(x: float, z: float, yaw: float, len: float, wid: float, dur: float, col = null):
	var L = null
	for i in lines.size():
		if not lines[i].on:
			L = lines[i]
			break
	if L == null: L = lines[0]
	var cx := x + sin(yaw) * len / 2.0
	var cz := z + cos(yaw) * len / 2.0
	var y: float = G.World.groundY(cx, cz) + 0.08
	L.on = true; L.t = 0.0; L.dur = dur; L.wid = wid; L.len = len; L.x = x; L.z = z; L.yaw = yaw
	L.m.visible = true; L.core.visible = true
	L.m.position = Vector3(cx, y, cz)
	L.m.rotation.y = yaw
	L.m.scale = Vector3(wid, 1, len)
	_setCol(L.m, 0xff5a3c if col == null else int(col))
	_setCol(L.core, 0xff5a3c if col == null else int(col))
	L.core.rotation.y = yaw
	L.core.position = Vector3(cx, y + 0.01, cz)
	return L

func cancel(h) -> void:
	if h == null or not (h is Dictionary):
		return
	h.on = false
	if h.has("rim"):
		h.rim.visible = false; h.fill.visible = false
	else:
		h.m.visible = false; h.core.visible = false


## branching ground lightning
func _seg(x0: float, z0: float, x1: float, z1: float, w: float) -> void:
	if _ln >= 258: return
	var dx := x1 - x0
	var dz := z1 - z0
	var l := G.hypot(dx, dz)
	if l == 0.0: l = 1.0
	var px := -dz / l * w
	var pz := dx / l * w
	_lv.append(Vector3(x0 - px, 0, z0 - pz)); _lv.append(Vector3(x0 + px, 0, z0 + pz)); _lv.append(Vector3(x1 + px, 0, z1 + pz))
	_lv.append(Vector3(x0 - px, 0, z0 - pz)); _lv.append(Vector3(x1 + px, 0, z1 + pz)); _lv.append(Vector3(x1 - px, 0, z1 - pz))
	_ln += 1

func _walk(ang: float, len: float, w: float, depth: int) -> void:
	var cx := 0.0
	var cz := 0.0
	var steps := 3 + int(len * 1.6)
	for i in steps:
		ang += (randf() - 0.5) * 1.1
		var sl := len / steps * (0.7 + randf() * 0.6)
		var nx := cx + cos(ang) * sl
		var nz := cz + sin(ang) * sl
		_seg(cx, cz, nx, nz, w * (1.0 - float(i) / steps * 0.6))
		cx = nx; cz = nz
		if depth > 0 and randf() < 0.4:
			var sa := ang + (1.0 if randf() < 0.5 else -1.0) * (0.5 + randf() * 0.6)
			var bl := len * 0.4
			var st := 2
			var bx := cx
			var bz := cz
			var ba := sa
			for j in st:
				ba += (randf() - 0.5) * 0.8
				var ex := bx + cos(ba) * bl / st
				var ez := bz + sin(ba) * bl / st
				_seg(bx, bz, ex, ez, w * 0.5)
				bx = ex; bz = ez

func lightning(x: float, y: float, z: float, r: float, col = null, branches = null) -> void:
	var B = bolts[0]
	for i in bolts.size():
		if bolts[i].t >= bolts[i].dur:
			B = bolts[i]
			break
	_lv = PackedVector3Array()
	_ln = 0
	var nb: int = 7 if (branches == null or int(branches) == 0) else int(branches)
	var a0 := randf() * 6.28
	for i in nb:
		var ang := a0 + float(i) / nb * TAU + (randf() - 0.5) * 0.5
		_walk(ang, r * (0.6 + randf() * 0.5), 0.07, 1)
	var am: ArrayMesh = B.m.mesh
	am.clear_surfaces()
	if _ln > 0:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _lv
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	B.m.position = Vector3(x, y + 0.09, z)
	_setCol(B.m, 0x9fe8ff if col == null else int(col))
	B.m.visible = true
	B.t = 0.0
	B.dur = 0.5

func beam(x: float, y: float, z: float, yaw: float, len: float, wid: float, dur: float, col: int) -> void:
	var B = beams[0]
	for i in beams.size():
		if beams[i].t >= beams[i].dur:
			B = beams[i]
			break
	var cx := x + sin(yaw) * len / 2.0
	var cz := z + cos(yaw) * len / 2.0
	B.o.position = Vector3(cx, y, cz); B.c.position = Vector3(cx, y, cz)
	B.o.rotation.y = yaw; B.c.rotation.y = yaw
	_setCol(B.o, col); _setCol(B.c, 0xffffff)
	B.len = len; B.wid = wid; B.t = 0.0; B.dur = dur; B.vert = false
	B.o.visible = true; B.c.visible = true

## a vertical pillar of light
func column(x: float, y: float, z: float, h: float, wid: float, dur: float, col: int) -> void:
	var B = beams[0]
	for i in beams.size():
		if beams[i].t >= beams[i].dur:
			B = beams[i]
			break
	B.o.position = Vector3(x, y + h / 2.0, z); B.c.position = Vector3(x, y + h / 2.0, z)
	B.o.rotation.y = 0.0; B.c.rotation.y = 0.0
	_setCol(B.o, col); _setCol(B.c, 0xffffff)
	B.len = h; B.wid = wid; B.t = 0.0; B.dur = dur; B.vert = true
	B.o.visible = true; B.c.visible = true

## run something a moment later (ripples that travel along the ground)
func after(delay: float, fn: Callable) -> void:
	seq.append({"t": delay, "fn": fn})

## crossed streaks at the point of impact
func impact(x: float, y: float, z: float, heavy = false, _col = null) -> void:
	for k in 2:
		var s = imp[impNext]
		impNext = (impNext + 1) % imp.size()
		s.t = 0.0
		s.dur = 0.16 if heavy else 0.11
		s.len = 2.5 if heavy else 1.6
		s.m.position = Vector3(x, y, z)
		s.m.rotation = Vector3(-float(G.R.pitch), 0.0, randf() * 3.14 + k * 1.3)
		_setCol(s.m, 0xfff2c0 if k == 1 else 0xffffff)
		s.m.visible = true

## the ring under (and marker over) the enemy the hero is locked on; soft is the paler ring of an aim-assist target
func setLock(e, time: float, soft = false) -> void:
	if e == null or not e.alive:
		lockRing.visible = false; lockMark.visible = false
		return
	if soft:
		var rs: float = e.r + 0.42
		lockMark.visible = false
		lockRing.visible = true
		_setCol(lockRing, 0xf0e8d2)
		lockRing.position = Vector3(e.x, G.World.groundY(e.x, e.z) + 0.1, e.z)
		lockRing.scale = Vector3(rs, 1, rs)
		_setOp(lockRing, 0.6)
		return
	_setCol(lockRing, 0xffb347)
	var r: float = e.r + 0.55 + sin(time * 6.0) * 0.06
	lockRing.visible = true; lockMark.visible = true
	lockRing.position = Vector3(e.x, G.World.groundY(e.x, e.z) + 0.1, e.z)
	lockRing.scale = Vector3(r, 1, r)
	_setOp(lockRing, 0.95)
	lockMark.position = Vector3(e.x, e.y + e.T.h + 0.95 + sin(time * 5.0) * 0.1, e.z)
	lockMark.rotation.y = time * 4.0

func debris(x: float, y: float, z: float, n: int, col: int, spd = null, size = null) -> void:
	var D = deb
	var sp: float = 5.0 if (spd == null or float(spd) == 0.0) else float(spd)
	var sz: float = 0.22 if (size == null or float(size) == 0.0) else float(size)
	var c := _rgb(col)
	for i in n:
		var d = D.list[D.next]
		var a := randf() * TAU
		var s := sp * (0.3 + randf() * 0.8)
		d.x = x + cos(a) * 0.3; d.y = y + 0.2; d.z = z + sin(a) * 0.3
		d.vx = cos(a) * s; d.vz = sin(a) * s
		d.vy = 4.0 + randf() * sp * 0.9
		d.rx = randf() * 6.0; d.ry = randf() * 6.0
		d.s = sz * (0.5 + randf())
		d.life = 0.7 + randf() * 0.5
		d.max = d.life
		d.fl = G.World.groundY(d.x, d.z)
		var k := 0.8 + randf() * 0.4
		D.im.set_instance_color(D.next, Color(c.x * k, c.y * k, c.z * k))
		D.next = (D.next + 1) % D.n

## a floating number or word over a point in the world. cls: "" | "crit" | "hurt" | "heal" | "word".
## Like the original it is pinned to the screen where it appeared (sx, sy) and does not follow the world.
func num(x: float, y: float, z: float, text, cls = null) -> void:
	var N = nums[numNext]
	numNext = (numNext + 1) % nums.size()
	var v := Vector2.ZERO
	if G.R != null:
		v = G.R.project(x, y, z)
	N.x = x; N.y = y; N.z = z
	N.text = str(text)
	N.kind = "" if cls == null else str(cls)
	N.cls = N.kind
	N.sx = v.x + (randf() - 0.5) * 22.0
	N.sy = v.y - 8.0
	N.t = NUM_LIFE

# CSS `ease-out` = cubic-bezier(0, 0, 0.58, 1)
static func _easeOut(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	var lo := 0.0
	var hi := 1.0
	var s := t
	for i in 16:
		s = (lo + hi) * 0.5
		var x := 3.0 * 0.58 * s * s * (1.0 - s) + s * s * s
		if x < t: lo = s
		else: hi = s
	return 3.0 * s * s * (1.0 - s) + s * s * s

## Where and how to draw one entry of `nums` right now (null when it is not showing):
## {"x", "y": screen px - x is the text's centre, y its top edge; "scale": about the text's centre; "alpha";
##  "size": font px; "col": 0xRRGGBB; "spacing": letter spacing in em; "text"; "kind"}.
## It pops in at 1.5x, settles to 1x while rising 14 px in the first quarter, then drifts up to 44 px and fades out.
func numView(N: Dictionary):
	if N.t <= 0.0:
		return null
	var p := minf(1.0, (NUM_LIFE - N.t) / NUM_ANIM)
	var dy := 0.0
	var sc := 1.0
	if p < 0.25:
		var k := _easeOut(p / 0.25)
		dy = -14.0 * k
		sc = 1.5 - 0.5 * k
	else:
		dy = G.lerp(-14.0, -44.0, _easeOut((p - 0.25) / 0.75))
	var st: Dictionary = NUM_STYLE.get(N.kind, NUM_STYLE[""])
	return {"x": N.sx, "y": N.sy + dy, "scale": sc, "alpha": 1.0 - _easeOut(p), "size": st.size, "col": st.col, "spacing": st.spacing, "text": N.text, "kind": N.kind}


func update(dt: float, time: float) -> void:
	# the particle squares face the camera and are whole picture pixels wide
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		var b := cam.global_transform.basis.orthonormalized()
		var px := 1.0 / 16.0
		var vh := float(get_viewport().get_visible_rect().size.y)
		if cam.projection == Camera3D.PROJECTION_ORTHOGONAL and vh > 0.0:
			px = cam.size / vh
		for ps in [add, sol]:
			ps.right = b.x; ps.up = b.y; ps.fwd = b.z; ps.px = px
	add.update(dt)
	sol.update(dt)
	for i in arcs.size():
		var A = arcs[i]
		if not A.m.visible: continue
		A.t += dt
		var u: float = A.t / A.dur
		if u >= 1.0:
			A.m.visible = false
			continue
		if A.follow != null:
			A.m.position = Vector3(A.follow.x, A.follow.y + A.oy, A.follow.z)
		var sm: ShaderMaterial = A.m.material_override
		sm.set_shader_parameter("uP", G.outQuad(minf(1.0, u * 1.5)))
		sm.set_shader_parameter("uFade", 1.0 if u < 0.55 else 1.0 - (u - 0.55) / 0.45)
	for i in rings.size():
		var Rg = rings[i]
		if not Rg.m.visible: continue
		Rg.t += dt
		var u: float = Rg.t / Rg.dur
		if u >= 1.0:
			Rg.m.visible = false
			continue
		var r: float = G.lerp(Rg.r0, Rg.r1, G.outCubic(u))
		Rg.m.scale = Vector3(r, 1, r)
		_setOp(Rg.m, (1.0 - u) * Rg.a)
	for i in teles.size():
		var T = teles[i]
		if not T.on: continue
		T.t += dt
		var u: float = minf(1.0, T.t / T.dur)
		if T.t > T.dur + 0.05:
			cancel(T)
			continue
		var k: float = T.r * u
		T.fill.scale = Vector3(k, 1, k)
		_setOp(T.fill, 0.22 + 0.2 * u)
		_setOp(T.rim, 0.6 + 0.4 * sin(time * 30.0) * u)
	for i in lines.size():
		var L = lines[i]
		if not L.on: continue
		L.t += dt
		var u: float = minf(1.0, L.t / L.dur)
		if L.t > L.dur + 0.05:
			cancel(L)
			continue
		_setOp(L.m, 0.2 + 0.2 * u)
		L.core.scale = Vector3(L.wid * 0.18 * (0.5 + u), 1, L.len)
		_setOp(L.core, 0.5 + 0.5 * sin(time * 30.0) * u)
	for i in bolts.size():
		var B = bolts[i]
		if B.t >= B.dur: continue
		B.t += dt
		if B.t >= B.dur:
			B.m.visible = false
			continue
		var u: float = B.t / B.dur
		_setOp(B.m, (1.0 - u) * (0.45 if int(floor(time * 40.0)) % 3 == 0 else 1.0))
		B.m.visible = true
	for i in beams.size():
		var B = beams[i]
		if B.t >= B.dur: continue
		B.t += dt
		if B.t >= B.dur:
			B.o.visible = false; B.c.visible = false
			continue
		var u: float = B.t / B.dur
		var w: float = B.wid * (u / 0.15 if u < 0.15 else 1.0 - (u - 0.15) / 0.85) * (0.9 + 0.2 * sin(time * 60.0))
		if B.vert:
			B.o.scale = Vector3(w, B.len, w)
			B.c.scale = Vector3(w * 0.45, B.len * 1.002, w * 0.45)
		else:
			B.o.scale = Vector3(w, w * 0.6, B.len)
			B.c.scale = Vector3(w * 0.4, w * 0.62, B.len * 1.002)
		_setOp(B.o, 0.55 + 0.3 * (1.0 - u))
	var D = deb
	for i in D.n:
		var d = D.list[i]
		if d.life <= 0.0: continue
		d.life -= dt
		if d.life <= 0.0:
			D.im.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(d.x, d.y, d.z)))
			continue
		d.vy -= 26.0 * dt
		d.x += d.vx * dt; d.y += d.vy * dt; d.z += d.vz * dt
		d.rx += dt * 9.0; d.ry += dt * 7.0
		if d.y < d.fl + d.s * 0.5:
			d.y = d.fl + d.s * 0.5
			d.vy = absf(d.vy) * 0.35
			d.vx *= 0.5; d.vz *= 0.5
		var s: float = d.s * minf(1.0, d.life / d.max * 3.0)
		var bs := Basis.from_euler(Vector3(d.rx, d.ry, 0.0), EULER_ORDER_XYZ).scaled(Vector3(s, s, s))
		D.im.set_instance_transform(i, Transform3D(bs, Vector3(d.x, d.y, d.z)))
	var qi := seq.size() - 1
	while qi >= 0:
		var q = seq[qi]
		q.t -= dt
		if q.t <= 0.0:
			seq.remove_at(qi)
			q.fn.call()
		qi -= 1
	for i in imp.size():
		var s = imp[i]
		if not s.m.visible: continue
		s.t += dt
		var u: float = s.t / s.dur
		if u >= 1.0:
			s.m.visible = false
			continue
		s.m.scale = Vector3(s.len * (0.3 + 0.7 * G.outCubic(u)), 0.2 * (1.0 - u), 1)
	for i in nums.size():
		var N = nums[i]
		if N.t > 0.0:
			N.t -= dt
