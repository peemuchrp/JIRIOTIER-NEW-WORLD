class_name Game
extends Node3D
## The rules around the hero: the creatures of the vale, who hits whom, sparks and floating numbers, experience and levels,
## potions, dying and waking at the shrine. Lives inside the world so everything it draws is part of the picture.

signal levelled(level: int)
signal toast(text: String)

var world: World
var player: Player
var enemies: Array[Enemy] = []
var boss: Enemy

var level := 1
var xp := 0
var potions := 3
var kills := 0
var freeze := 0.0            # seconds of hit-stop left (real time)
var shake := 0.0
var numbers := []            # floating numbers for the HUD: {pos, text, color, t, big}
var _spores := []
var _waves := []
var _spark_mesh: QuadMesh
var _ring_mesh: Mesh
var _ball: SphereMesh


func setup(w: World, p: Player) -> void:
	world = w
	player = p
	_spark_mesh = QuadMesh.new()
	_spark_mesh.size = Vector2(0.11, 0.11)
	_ball = SphereMesh.new()
	_ball.radius = 0.24
	_ball.height = 0.48
	_ball.radial_segments = 8
	_ball.rings = 4
	spawn_all()


func spawn_all() -> void:
	for e in enemies:
		if is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	for d in world.data.enemies:       # [type, x, z, hp, camp]
		var e := Enemy.new()
		add_child(e)
		e.setup(self, d[0], d[1], d[2], d[3])
		enemies.append(e)
	var a: Dictionary = world.data.arena
	boss = Enemy.new()
	add_child(boss)
	boss.setup(self, "W", a.x, a.z, Enemy.DEFS["W"].hp)
	enemies.append(boss)


func xp_needed() -> int:
	return int(40.0 * pow(level, 1.5))


func attack_power() -> float:
	return 1.0 + 0.09 * (level - 1)


# ---------------------------------------------------------------- hits
## everything alive in a slice of circle in front of the hero. Returns how many were struck.
func hit_arc(origin: Vector3, yaw: float, reach: float, half_angle: float, power: float, kb: float, launch := false) -> int:
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var o := Vector2(origin.x, origin.z)
	var n := 0
	for e in enemies:
		if not is_instance_valid(e) or not e.alive:
			continue
		var d := e.flat() - o
		var dist := d.length()
		if dist > reach + e.radius or absf(e.position.y - origin.y) > 3.2:
			continue
		if dist > e.radius + 0.4 and half_angle < PI and absf(fwd.angle_to(d)) > half_angle:
			continue
		var crit := randf() < 0.12
		var dmg := power * attack_power() * randf_range(0.9, 1.1) * (1.6 if crit else 1.0)
		var dir := d.normalized() if half_angle >= PI else (fwd * 0.7 + d.normalized() * 0.3).normalized()
		e.take_hit(dmg, dir, kb, launch, crit)
		n += 1
	if n > 0:
		freeze = maxf(freeze, 0.055 if power < 16 else 0.09)
		shake = maxf(shake, 0.12 if power < 16 else 0.24)
		player.gain(4.0 * n, 2.5 * n)
	return n


## everything alive in a straight lane from origin. Returns how many were struck.
func hit_line(origin: Vector3, yaw: float, length: float, width: float, power: float, kb: float) -> int:
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var o := Vector2(origin.x, origin.z)
	var n := 0
	for e in enemies:
		if not is_instance_valid(e) or not e.alive:
			continue
		var d := e.flat() - o
		var along := d.dot(fwd)
		if along < -e.radius or along > length + e.radius or absf(d.dot(Vector2(-fwd.y, fwd.x))) > width / 2 + e.radius:
			continue
		var crit := randf() < 0.12
		e.take_hit(power * attack_power() * randf_range(0.9, 1.1) * (1.6 if crit else 1.0), fwd, kb, false, crit)
		n += 1
	if n > 0:
		freeze = maxf(freeze, 0.09)
		player.gain(5.0 * n, 0.0)
	return n


## the Sunlance: a lane of ember light as long as a house, white at its heart, that thins away in a blink
func beam(origin: Vector3, yaw: float, length: float, width: float, power: float) -> void:
	hit_line(origin, yaw, length, width, power, 8.0)
	shake = maxf(shake, 0.4)
	toast.emit("SUNLANCE")
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	for layer in [[1.5, Color(1.0, 0.54, 0.16, 0.95), 0.42], [0.6, Color(1.0, 0.97, 0.88, 1.0), 0.34]]:
		var box := BoxMesh.new()
		box.size = Vector3(layer[0], layer[0] * 0.55, length)
		var mi := MeshInstance3D.new()
		mi.mesh = box
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = layer[1]
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.position = origin + fwd * length / 2 + Vector3(0, 1.15, 0)
		mi.rotation.y = yaw
		var tw := create_tween().set_parallel(true)
		tw.tween_property(mi, "scale", Vector3(0.02, 0.02, 1.0), layer[2]).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(m, "albedo_color:a", 0.0, layer[2])
		tw.chain().tween_callback(mi.queue_free)
	shock(origin, 2.6, Color(1.0, 0.94, 0.75, 0.9))
	for i in range(1, 9):
		var p := origin + fwd * i * 1.5
		p.y = world.height(p.x, p.z) + 0.5
		get_tree().create_timer(i * 0.02).timeout.connect(sparks.bind(p, Color(1.0, 0.6, 0.2), 6))
	var end := origin + fwd * length
	shock(Vector3(end.x, world.height(end.x, end.z), end.z), 2.2, Color(1.0, 0.82, 0.48, 0.9))


func enemy_died(e: Enemy) -> void:
	kills += 1
	sparks(e.global_position + Vector3(0, e.def.h * 0.5, 0), e.def.spark, 22)
	shake = maxf(shake, 0.2)
	add_xp(e.def.xp)
	if e == boss:
		toast.emit("BRIARWARDEN FELLED")
		freeze = 0.3


func add_xp(v: int) -> void:
	if v <= 0:
		return
	xp += v
	number(player.global_position + Vector3(0, 2.9, 0), "+%d xp" % v, Color(0.62, 0.9, 1.0), false)
	while xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		player.max_hp += 12.0
		player.hp = player.max_hp
		player.energy = player.max_energy
		levelled.emit(level)
		toast.emit("LEVEL %d" % level)
		sparks(player.global_position + Vector3(0, 1.2, 0), Color(1.0, 0.9, 0.5), 30)


func drink() -> void:
	if potions > 0 and player.alive and player.hp < player.max_hp:
		potions -= 1
		var v := 45.0 + player.max_hp * 0.15
		player.hp = minf(player.max_hp, player.hp + v)
		number(player.global_position + Vector3(0, 2.6, 0), "+%d" % int(v), Color(0.56, 0.95, 0.45), false)
		sparks(player.global_position + Vector3(0, 1.0, 0), Color(0.56, 0.82, 0.31), 14)


## the hero wakes at the nearest shrine; the vale's creatures are back
func respawn() -> void:
	var best := world.spawn
	var bd := 1e9
	for s in world.data.shrines:
		var d := player.flat().distance_to(Vector2(s.x, s.z))
		if d < bd:
			bd = d
			best = Vector2(s.x, s.z + 2.0)
	player.revive(Vector3(best.x, world.height(best.x, best.y) + 0.2, best.y))
	potions = 3
	spawn_all()


# ---------------------------------------------------------------- effects
func number(pos: Vector3, text: String, color: Color, big: bool) -> void:
	numbers.append({pos = pos, text = text, color = color, t = 0.0, big = big})


func sparks(pos: Vector3, color: Color, count: int) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = count
	p.lifetime = 0.42
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 6.5
	p.gravity = Vector3(0, -14, 0)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.5
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = color
	p.mesh = _spark_mesh
	p.material_override = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.position = pos
	p.emitting = true
	get_tree().create_timer(0.8).timeout.connect(p.queue_free)


func _flat_ring(inner: float, outer: float, a0: float, a1: float) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := 20
	for i in n:
		var t0 := lerpf(a0, a1, float(i) / n)
		var t1 := lerpf(a0, a1, float(i + 1) / n)
		var p0 := Vector3(-sin(t0), 0, -cos(t0))
		var p1 := Vector3(-sin(t1), 0, -cos(t1))
		v.append_array([p0 * inner, p0 * outer, p1 * outer, p0 * inner, p1 * outer, p1 * inner])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _fx_mesh(mesh: Mesh, color: Color, life: float, grow := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = color
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(m, "albedo_color:a", 0.0, life)
	if grow != 1.0:
		tw.tween_property(mi, "scale", Vector3(grow, 1, grow), life)
	tw.chain().tween_callback(mi.queue_free)
	return mi


## the white sweep a sword stroke leaves in the air
func slash(origin: Vector3, yaw: float, reach: float, half_angle: float, color := Color(1.0, 0.96, 0.82, 0.85)) -> void:
	var mi := _fx_mesh(_flat_ring(reach * 0.45, reach, -half_angle, half_angle), color, 0.16)
	mi.position = origin + Vector3(0, 1.1, 0)
	mi.rotation.y = yaw


## a ring racing outward over the ground (boss slam, the hero's ultimate)
func shock(pos: Vector3, reach: float, color := Color(0.75, 1.0, 0.5, 0.8)) -> void:
	var mi := _fx_mesh(_flat_ring(0.82, 1.0, 0.0, TAU), color, 0.3, reach)
	mi.position = pos + Vector3(0, 0.15, 0)
	mi.scale = Vector3(0.4, 1, 0.4)


## a creature about to strike glints white
func telegraph(e: Enemy, k: float) -> void:
	e._flash = maxf(e._flash, 0.25 + 0.3 * k)


func spore(from: Vector3, to: Vector3, dmg: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _ball
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.93, 0.5, 0.72)
	mi.material_override = m
	add_child(mi)
	_spores.append({node = mi, a = from, b = Vector3(to.x, world.height(to.x, to.z), to.z), t = 0.0, dmg = dmg})


## the hero's ember wave: a crescent that flies forward and cuts everything it passes once
func wave(origin: Vector3, yaw: float, power: float) -> void:
	var mi := _fx_mesh(_flat_ring(0.7, 1.05, -0.8, 0.8), Color(1.0, 0.62, 0.25, 0.95), 0.7)
	mi.position = origin + Vector3(0, 1.0, 0)
	mi.rotation.y = yaw
	_waves.append({node = mi, dir = Vector3(-sin(yaw), 0, -cos(yaw)), t = 0.0, power = power, hit = []})


func _process(delta: float) -> void:
	shake = maxf(0.0, shake - delta * 1.6)
	for n in numbers:
		n.t += delta
	numbers = numbers.filter(func(n): return n.t < 0.9)
	enemies = enemies.filter(func(e): return is_instance_valid(e))
	for s in _spores:
		s.t += delta / 0.85
		var k: float = minf(s.t, 1.0)
		var pos: Vector3 = s.a.lerp(s.b, k)
		pos.y += sin(k * PI) * 3.0
		s.node.position = pos
		if s.t >= 1.0:
			shock(s.b, 1.5, Color(0.93, 0.5, 0.72, 0.8))
			sparks(s.b + Vector3(0, 0.3, 0), Color(0.93, 0.5, 0.72), 10)
			if player.flat().distance_to(Vector2(s.b.x, s.b.z)) < 1.5 and player.air_height() < 1.0:
				player.take_hit(s.dmg, (player.flat() - Vector2(s.b.x, s.b.z)).normalized())
			s.node.queue_free()
	_spores = _spores.filter(func(s): return s.t < 1.0)
	for wv in _waves:
		wv.t += delta
		if not is_instance_valid(wv.node):
			continue
		wv.node.position += wv.dir * 20.0 * delta
		var o := Vector2(wv.node.position.x, wv.node.position.z)
		for e in enemies:
			if e.alive and not wv.hit.has(e) and e.flat().distance_to(o) < 1.1 + e.radius:
				wv.hit.append(e)
				e.take_hit(wv.power * attack_power() * randf_range(0.9, 1.1), Vector2(wv.dir.x, wv.dir.z), 5.0)
				freeze = maxf(freeze, 0.04)
	_waves = _waves.filter(func(wv): return wv.t < 0.7)
