class_name Enemy
extends Node3D
## One creature of the vale. It keeps to its home spot until the hero comes near, then hunts in its own way:
## mosslings hop and bite, sporecaps keep their distance and lob spores, thornboars charge, the Briarwarden slams and sweeps.
## Motion is drawn by squashing, hopping and leaning the one mesh. Game owns the list and tells them when they are struck.

const DEFS := {
	"m": {name = "Mossling", model = "mossling", hp = 24, r = 0.5, xp = 6, speed = 3.3, dmg = 6, light = true, h = 1.25, spark = Color(0.61, 0.88, 0.31)},
	"s": {name = "Sporecap", model = "sporecap", hp = 40, r = 0.5, xp = 9, speed = 2.3, dmg = 8, light = true, h = 1.6, spark = Color(0.84, 0.48, 0.63)},
	"b": {name = "Thornboar", model = "thornboar", hp = 120, r = 0.85, xp = 15, speed = 2.7, dmg = 14, light = false, h = 1.7, spark = Color(0.79, 0.64, 0.48)},
	"d": {name = "Training dummy", model = "dummy", hp = 400, r = 0.55, xp = 0, speed = 0.0, dmg = 0, light = false, h = 2.0, spark = Color(0.89, 0.8, 0.54), dummy = true},
	"D": {name = "Training dummy", model = "dummy_arm", hp = 400, r = 0.55, xp = 0, speed = 0.0, dmg = 0, light = false, h = 2.0, spark = Color(0.89, 0.8, 0.54), dummy = true},
	"W": {name = "Briarwarden", model = "warden", hp = 2400, r = 1.8, xp = 220, speed = 2.1, dmg = 20, light = false, h = 5.2, spark = Color(0.71, 1.0, 0.48), boss = true},
}

var game: Game
var kind := "m"
var def := {}
var hp := 1.0
var max_hp := 1.0
var home := Vector2.ZERO
var radius := 0.5
var alive := true
var aggro := false
var state := "idle"          # idle, chase, windup, strike, tired, hurt, dead
var bar_time := 0.0          # seconds its health bar stays on screen

var _t := 0.0
var _vel := Vector3.ZERO     # knockback and leaps, on top of walking
var _air := 0.0              # height above the ground
var _vy := 0.0
var _yaw := 0.0
var _cool := 0.0
var _flash := 0.0
var _phase := 0.0
var _aim := Vector2.ZERO
var _hit_done := false
var _move := 0               # which attack the boss chose
var _wander := Vector2.ZERO
var _body: MeshInstance3D
var _mat: ShaderMaterial
var _flash_set := false


func setup(g: Game, k: String, x: float, z: float, health: float) -> void:
	game = g
	kind = k
	def = DEFS[k]
	hp = health
	max_hp = health
	radius = def.r
	home = Vector2(x, z)
	_wander = home
	_phase = randf() * TAU
	_yaw = randf() * TAU
	var scene: Node = (load("res://assets/enemies/%s.glb" % def.model) as PackedScene).instantiate()
	_body = World._find_mesh(scene)
	_body.get_parent().remove_child(_body)
	scene.free()
	add_child(_body)
	_mat = game.world.make_material("res://shaders/enemy.gdshader")
	_body.material_override = _mat
	position = Vector3(x, game.world.height(x, z), z)
	_cool = randf_range(0.5, 2.0)


func flat() -> Vector2:
	return Vector2(position.x, position.z)


func top() -> Vector3:
	return global_position + Vector3(0, def.h + 0.35, 0)


func _set_state(s: String) -> void:
	state = s
	_t = 0.0
	_hit_done = false


## struck by the hero. dir is the push direction on the ground.
func take_hit(dmg: float, dir: Vector2, kb: float, launch := false, crit := false) -> void:
	if not alive:
		return
	hp -= dmg
	_flash = 1.0
	bar_time = 4.0
	aggro = true
	game.number(top(), str(int(round(dmg))), Color(1.0, 0.86, 0.35) if crit else Color(1, 1, 1), crit)
	game.sparks(global_position + Vector3(0, def.h * 0.55, 0), def.spark, 8)
	if def.get("dummy", false):
		_vel = Vector3(dir.x, 0, dir.y) * 2.5          # it only rocks on its post
		if hp <= 0:
			hp = max_hp
		return
	if hp <= 0:
		_die()
		return
	var heavy: bool = not def.light
	_vel = Vector3(dir.x, 0, dir.y) * kb * (0.35 if heavy else 1.0)
	if launch and def.light:
		_vy = 9.5
		_air = maxf(_air, 0.05)
	if not def.get("boss", false) and (not heavy or state != "strike"):
		_set_state("hurt")


func _die() -> void:
	alive = false
	_set_state("dead")
	game.enemy_died(self)


func _process(delta: float) -> void:
	if _flash > 0.0 or _flash_set:
		_flash = maxf(0.0, _flash - delta * 7.0)
		_flash_set = _flash > 0.0
		_mat.set_shader_parameter("flash", clampf(_flash, 0.0, 1.0) * 0.85)
	bar_time = maxf(0.0, bar_time - delta)
	_t += delta
	_cool -= delta
	var w := game.world
	var p := game.player
	var me := flat()
	var to := p.flat() - me
	var dist := to.length()
	var squash := 1.0
	var lean := 0.0
	if dist > 55.0 and not aggro and state == "idle":       # far from the hero the vale sleeps
		return

	if state == "dead":
		var k := clampf(1.0 - _t / 0.4, 0.0, 1.0)
		scale = Vector3(k, k * k, k)
		if _t > 0.4:
			queue_free()
		return

	if def.get("dummy", false):
		_vel = _vel.lerp(Vector3.ZERO, 1.0 - exp(-6.0 * delta))
		_body.rotation = Vector3(_vel.z * 0.12, _yaw, -_vel.x * 0.12)
		return

	# notice and forget
	var see: float = 14.0 if def.get("boss", false) else 9.5
	if not aggro and dist < see and p.alive:
		aggro = true
		bar_time = 3.0
		if state == "idle":
			_set_state("chase")
	if aggro and (dist > 24.0 or not p.alive or me.distance_to(home) > 34.0):
		aggro = false
		hp = max_hp
		_set_state("idle")

	var walk := Vector2.ZERO
	match state:
		"idle":
			if _t > 2.5:
				_t = 0.0
				_wander = home + Vector2(randf_range(-3, 3), randf_range(-3, 3))
			var d := _wander - me
			if d.length() > 0.4:
				walk = d.normalized() * def.speed * 0.4
		"chase":
			var want: float = radius + 1.5
			if kind == "s":
				want = 6.5
			if kind == "b":
				want = 6.0
			if kind == "W":
				want = 3.6
			if dist > want + 0.4:
				walk = to.normalized() * def.speed
			elif kind == "s" and dist < 4.0:
				walk = -to.normalized() * def.speed * 0.8
			if dist < want + 1.2 and _cool <= 0.0:
				_aim = to.normalized() if dist > 0.01 else Vector2(0, 1)
				_move = randi() % 2
				_set_state("windup")
		"windup":
			var wt: float = {"m": 0.38, "s": 0.55, "b": 0.7, "W": 0.85}[kind]
			squash = 1.0 - 0.28 * sin(minf(_t / wt, 1.0) * PI * 0.5)
			if kind == "b" or kind == "W":
				lean = sin(_t * 40.0) * 0.04
			if kind != "b":
				_aim = _aim.lerp(to.normalized(), 1.0 - exp(-4.0 * delta)).normalized()
			game.telegraph(self, _t / wt)
			if _t >= wt:
				_set_state("strike")
				if kind == "m":
					_vel = Vector3(_aim.x, 0, _aim.y) * 7.5
					_vy = 4.5
					_air = 0.05
				elif kind == "s":
					game.spore(global_position + Vector3(0, def.h, 0), p.global_position, def.dmg)
				elif kind == "b":
					_vel = Vector3(_aim.x, 0, _aim.y) * 10.5
		"strike":
			squash = 1.18
			if kind == "m":
				if not _hit_done and dist < radius + 0.75 and absf(_air - p.air_height()) < 1.4:
					_hit_done = true
					p.take_hit(def.dmg, to.normalized())
				if _t > 0.42:
					_end_strike(1.1)
			elif kind == "s":
				if _t > 0.3:
					_end_strike(2.4)
			elif kind == "b":
				_vel = Vector3(_aim.x, 0, _aim.y) * 10.5
				if not _hit_done and dist < radius + 0.7:
					_hit_done = true
					p.take_hit(def.dmg, _aim)
				if _t > 0.85:
					_vel *= 0.2
					_end_strike(1.6)
			elif kind == "W":
				if not _hit_done and _t > 0.12:
					_hit_done = true
					var reach := 5.2 if _move == 0 else 6.4
					var centre := me + _aim * (2.4 if _move == 0 else 0.0)
					game.shock(Vector3(centre.x, position.y + 0.1, centre.y), reach if _move == 1 else 3.4)
					if p.flat().distance_to(centre) < (3.4 if _move == 0 else reach) and p.air_height() < 1.2:
						p.take_hit(def.dmg * (1.0 if _move == 1 else 1.3), (p.flat() - centre).normalized())
				if _t > 0.6:
					_end_strike(1.5)
		"tired":
			squash = 0.94
			if _t > 0.5:
				_set_state("chase" if aggro else "idle")
		"hurt":
			squash = 1.0 + 0.2 * sin(_t * 30.0) * maxf(0.0, 1.0 - _t * 4.0)
			if _t > 0.32 and _air <= 0.0:
				_set_state("chase")

	# move: walking plus pushes, kept on dry ground
	var step := (Vector3(walk.x, 0, walk.y) + _vel) * delta
	var nx := position.x + step.x
	var nz := position.z + step.z
	if w.height(nx, nz) > w.water_level + 0.05 and absf(w.height(nx, nz) - w.height(position.x, position.z)) < 0.9:
		position.x = clampf(nx, 2.0, World.SIZE - 2.0)
		position.z = clampf(nz, 2.0, World.SIZE - 2.0)
	if state != "strike" or kind == "m":
		_vel = _vel.lerp(Vector3.ZERO, 1.0 - exp(-5.0 * delta))
	if _air > 0.0 or _vy > 0.0:
		_vy -= 24.0 * delta
		_air += _vy * delta
		if _air <= 0.0:
			_air = 0.0
			_vy = 0.0
	# keep out of the hero and of each other
	var push := me - p.flat()
	if push.length() < radius + 0.35 and push.length() > 0.001 and _air < 0.5:
		var o := push.normalized() * (radius + 0.35 - push.length())
		position.x += o.x
		position.z += o.y
	var face := walk if walk.length() > 0.2 else (_aim if state in ["windup", "strike"] else Vector2.ZERO)
	if face.length() > 0.01:
		_yaw = lerp_angle(_yaw, atan2(face.x, face.y), 1.0 - exp(-9.0 * delta))
	# draw: hop while walking, squash and stretch
	var hop := 0.0
	if walk.length() > 0.2 and _air <= 0.0:
		_phase += delta * (9.0 if def.light else 6.0)
		hop = absf(sin(_phase)) * (0.22 if def.light else 0.08)
		squash *= 1.0 + 0.1 * sin(_phase * 2.0)
	position.y = w.height(position.x, position.z) + _air + hop
	_body.rotation = Vector3(lean, _yaw, lean)
	_body.scale = Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash))


func _end_strike(rest: float) -> void:
	_cool = rest
	_set_state("tired")
