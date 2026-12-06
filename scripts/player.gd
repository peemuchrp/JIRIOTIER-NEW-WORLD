class_name Player
extends CharacterBody3D
## Neil, the hero: armoured, greatsword in his right hand. main.gd feeds him a direction and button presses;
## he turns them into walking, a four-stroke combo, a dash that slips through blows, an upward launching cut,
## an ember wave, and the spinning ultimate. Game decides what his strokes hit.

const HEIGHT := 2.4
const WALK := 2.6
const RUN := 5.6
## the combo: [clip, first frame, last frame, frame the blade lands, power, reach, half angle, knockback]
const COMBO := [
	["ss_attack3", 18, 88, 49, 10.0, 3.1, 1.25, 3.0],
	["ss_slash5", 12, 72, 38, 10.0, 3.1, 1.35, 3.0],
	["ss_attack2", 14, 74, 41, 13.0, 3.3, 1.25, 4.5],
	["ss_slash2", 25, 120, 46, 21.0, 3.6, 1.6, 9.0],
]
const SWING_SPEED := 1.75

var game: Game
var move_dir := Vector3.ZERO      # world space, length 0..1
var running := false
var model: Node3D
var anim: AnimationPlayer
var slots := {}
var alive := true
var hp := 108.0
var max_hp := 108.0
var energy := 100.0
var max_energy := 100.0
var ult := 0.0                    # 0..100
var state := "move"               # move, attack, dash, launch, fire, ult, hurt, dead
var combo := 0

var _facing := 0.0
var _clip := ""
var _t := 0.0
var _hit_done := false
var _hits := 0
var _buffer := ""
var _buffer_t := 0.0
var _iframes := 0.0
var _dash_dir := Vector3.ZERO
var _dash_cool := 0.0
var _flash := 0.0
var _mat: ShaderMaterial


func setup(world: World) -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = HEIGHT
	cs.shape = cap
	cs.position.y = HEIGHT / 2
	add_child(cs)
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(50)

	model = (load("res://assets/hero/neil_armoured.glb") as PackedScene).instantiate()
	add_child(model)
	var mat := world.make_material("res://shaders/hero.gdshader")
	_mat = mat
	var box := AABB()
	var first := true
	var skeleton: Skeleton3D
	for n in _all(model):
		if n is Skeleton3D:
			skeleton = n
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n
			if first:
				var src := mi.mesh.surface_get_material(0) as BaseMaterial3D
				if src and src.albedo_texture:
					mat.set_shader_parameter("albedo_tex", src.albedo_texture)
			mi.material_override = mat
			box = mi.get_aabb() if first else box.merge(mi.get_aabb())
			first = false
			if String(mi.name).begins_with("slot_"):
				slots[String(mi.name).substr(5)] = mi
	var k := HEIGHT / box.size.y
	model.scale = Vector3(k, k, k)
	model.position.y = -box.position.y * k
	anim = _all(model).filter(func(n): return n is AnimationPlayer)[0]
	for c in ["gs_idle2b", "walk", "run", "sprint"]:
		anim.get_animation(c).loop_mode = Animation.LOOP_LINEAR
	_attach_sword(world, skeleton)
	_play("gs_idle2b")


func _attach_sword(world: World, skeleton: Skeleton3D) -> void:
	var hand := BoneAttachment3D.new()
	hand.bone_name = "hdR"
	skeleton.add_child(hand)
	var sword: Node3D = (load("res://assets/weapons/emberfall.glb") as PackedScene).instantiate()
	var steel := world.make_material("res://shaders/toon.gdshader")
	steel.set_shader_parameter("albedo_tex", load("res://assets/weapons/emberfall_albedo.png"))
	var crack := StandardMaterial3D.new()
	crack.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crack.albedo_texture = load("res://assets/weapons/emberfall_crack.png")
	crack.albedo_color = Color(1.0, 0.63, 0.38)
	crack.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	crack.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	for n in _all(sword):
		if n is MeshInstance3D:
			n.material_override = crack if String(n.name).ends_with("crack") else steel
	# grip from the first build: the blade's axis and edge, given in the hand bone's space
	var ax := Vector3(0.0972, -0.4103, -0.9067).normalized()
	var ed := Vector3(0.0232, -0.9099, 0.4142)
	ed = (ed - ax * ed.dot(ax)).normalized()
	var b := Basis(ed, ax, ed.cross(ax))
	sword.transform = Transform3D(b, Vector3(0, -0.08, 0) - b * Vector3(0, -0.45, 0))
	hand.add_child(sword)


static func _all(n: Node) -> Array:
	var out := [n]
	for c in n.get_children():
		out.append_array(_all(c))
	return out



func flat() -> Vector2:
	return Vector2(global_position.x, global_position.z)


func air_height() -> float:
	return 0.0 if is_on_floor() else maxf(0.0, global_position.y - game.world.height(global_position.x, global_position.z))


func gain(ult_points: float, energy_points: float) -> void:
	ult = minf(100.0, ult + ult_points)
	energy = minf(max_energy, energy + energy_points)


## a button was pressed: remembered for a moment, so a press just before a stroke ends still counts
func press(action: String) -> void:
	_buffer = action
	_buffer_t = 0.28


func take_hit(dmg: float, dir: Vector2) -> void:
	if not alive or _iframes > 0.0:
		return
	hp -= dmg
	_iframes = 0.75
	_flash = 1.0
	combo = 0
	game.number(global_position + Vector3(0, 2.7, 0), "-%d" % int(round(dmg)), Color(1.0, 0.42, 0.35), false)
	game.sparks(global_position + Vector3(0, 1.2, 0), Color(1.0, 0.42, 0.35), 10)
	game.shake = maxf(game.shake, 0.3)
	game.freeze = maxf(game.freeze, 0.07)
	velocity = Vector3(dir.x, 0, dir.y) * 6.0
	if hp <= 0.0:
		hp = 0.0
		alive = false
		_enter("dead")
		_start_clip("death", 0, 1.0)
	else:
		_enter("hurt")
		_start_clip("hit_chest", 0, 1.0)


func revive(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	hp = max_hp
	energy = max_energy
	alive = true
	_iframes = 1.5
	_enter("move")


func _enter(s: String) -> void:
	state = s
	_t = 0.0
	_hit_done = false
	_hits = 0


func _play(clip: String, speed := 1.0) -> void:
	if clip != _clip:
		_clip = clip
		anim.play(clip, 0.18)
	anim.speed_scale = speed


func _start_clip(clip: String, frame: int, speed: float) -> void:
	_clip = clip
	anim.play(clip, 0.08)
	anim.seek(frame / 60.0, true)
	anim.speed_scale = speed


## turn toward the stick, or toward the nearest creature in front when the stick is at rest
func _aim() -> void:
	if move_dir.length() > 0.3:
		_facing = atan2(-move_dir.x, -move_dir.z)
	var best: Enemy
	var bd := 5.5
	var fwd := Vector2(-sin(_facing), -cos(_facing))
	for e in game.enemies:
		if not is_instance_valid(e) or not e.alive:
			continue
		var d := e.flat() - flat()
		if d.length() < bd and absf(fwd.angle_to(d)) < (1.0 if move_dir.length() > 0.3 else PI):
			bd = d.length()
			best = e
	if best:
		var d := best.flat() - flat()
		_facing = atan2(-d.x, -d.y)
	model.rotation.y = _facing


func _forward() -> Vector3:
	return Vector3(-sin(_facing), 0, -cos(_facing))


func _begin(action: String) -> bool:
	match action:
		"attack":
			if state == "attack":
				combo = (combo + 1) % COMBO.size()
			else:
				combo = 0
			_aim()
			_enter("attack")
			var c: Array = COMBO[combo]
			_start_clip(c[0], c[1], SWING_SPEED)
			return true
		"dash":
			if _dash_cool > 0.0 or energy < 10.0:
				return false
			energy -= 10.0
			_dash_dir = move_dir.normalized() if move_dir.length() > 0.3 else _forward()
			_facing = atan2(-_dash_dir.x, -_dash_dir.z)
			model.rotation.y = _facing
			_iframes = maxf(_iframes, 0.34)
			_dash_cool = 0.55
			_enter("dash")
			_start_clip("slide", 30, 1.6)
			return true
		"launch":
			_aim()
			_enter("launch")
			_start_clip("ss_kick", 8, 1.5)
			return true
		"fire":
			if energy < 25.0:
				return false
			energy -= 25.0
			_aim()
			_enter("fire")
			_start_clip("ss_slash5", 12, 1.9)
			return true
		"ult":
			if ult < 100.0:
				return false
			ult = 0.0
			_iframes = maxf(_iframes, 1.3)
			_enter("ult")
			_start_clip("spin", 10, 1.3)
			return true
	return false


func _physics_process(delta: float) -> void:
	_t += delta
	_iframes = maxf(0.0, _iframes - delta)
	_dash_cool = maxf(0.0, _dash_cool - delta)
	_buffer_t -= delta
	if _buffer_t <= 0.0:
		_buffer = ""
	_flash = maxf(0.0, _flash - delta * 5.0)
	_mat.set_shader_parameter("flash", _flash * 0.8)
	model.visible = alive and (_iframes <= 0.0 or state == "dash" or state == "ult" or int(_iframes * 20.0) % 2 == 0) or not alive
	if alive:
		energy = minf(max_energy, energy + 7.0 * delta)
	var want := Vector3.ZERO
	var accel := 30.0
	match state:
		"move":
			want = move_dir * (RUN if running else WALK)
			if _buffer != "" and _begin(_buffer):
				_buffer = ""
		"attack":
			var c: Array = COMBO[combo]
			var ft: float = c[1] + _t * 60.0 * SWING_SPEED            # frame of the clip now showing
			if ft < c[3]:
				want = _forward() * (2.2 if combo < 3 else 3.2)   # step into the stroke
			if not _hit_done and ft >= c[3]:
				_hit_done = true
				game.slash(global_position, _facing, c[5], c[6])
				game.hit_arc(global_position, _facing, c[5], c[6], c[4], c[7])
			if _hit_done and ft >= c[3] + 9.0 and _buffer != "":
				var b := _buffer
				_buffer = ""
				if not _begin(b):
					_enter("move")
			elif ft >= c[2] or (_hit_done and ft >= c[3] + 26.0 and move_dir.length() > 0.5):
				combo = 0
				_enter("move")
		"dash":
			want = _dash_dir * 13.5
			accel = 200.0
			if _t > 0.3:
				velocity *= 0.45
				_enter("move")
		"launch":
			if not _hit_done and _t > 0.2:
				_hit_done = true
				game.slash(global_position, _facing, 2.9, 1.0, Color(0.8, 0.95, 1.0, 0.85))
				game.hit_arc(global_position, _facing, 2.9, 1.0, 8.0, 1.0, true)
			if _t > 0.5:
				_enter("move")
		"fire":
			if not _hit_done and _t > 0.2:
				_hit_done = true
				game.wave(global_position + _forward() * 0.8, _facing, 24.0)
			if _t > 0.48:
				_enter("move")
		"ult":
			want = move_dir * 2.4
			if _hits < 4 and _t > 0.22 + _hits * 0.24:
				_hits += 1
				var last := _hits == 4
				game.shock(global_position, 4.8, Color(1.0, 0.7, 0.3, 0.85))
				game.hit_arc(global_position, _facing, 4.8, PI, 34.0 if last else 14.0, 10.0 if last else 1.5, last)
			if _t > 1.3:
				_enter("move")
		"hurt":
			accel = 14.0
			if _t > 0.32:
				_enter("move")
		"dead":
			accel = 14.0
			if _t > 2.6:
				game.respawn()
	velocity.x = move_toward(velocity.x, want.x, accel * delta)
	velocity.z = move_toward(velocity.z, want.z, accel * delta)
	velocity.y = velocity.y - 22.0 * delta if not is_on_floor() else -1.0
	move_and_slide()
	global_position.x = clampf(global_position.x, 2.0, World.SIZE - 2.0)
	global_position.z = clampf(global_position.z, 2.0, World.SIZE - 2.0)
	if state == "move":
		var v := Vector2(velocity.x, velocity.z).length()
		if v > 0.3:
			_facing = lerp_angle(_facing, atan2(-velocity.x, -velocity.z), 1.0 - exp(-14.0 * delta))
			model.rotation.y = _facing
		if v < 0.3:
			_play("gs_idle2b", 0.75)
		elif v < 3.6:
			_play("walk", clampf(v / 1.9, 0.6, 1.5))
		else:
			_play("run", clampf(v / 5.2, 0.7, 1.3))
