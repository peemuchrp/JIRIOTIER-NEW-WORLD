class_name Player
extends CharacterBody3D
## The hero: Neil's mannequin (outfit in separate slot_* meshes) with the greatsword in his right hand.
## For now he only walks and runs; main.gd feeds him a direction in world space.

const HEIGHT := 1.8
const WALK := 2.6
const RUN := 5.6
const SLOTS := ["hair", "scarf", "chest", "arms", "waist", "legs", "boots"]

var move_dir := Vector3.ZERO      # world space, length 0..1
var running := false
var model: Node3D
var anim: AnimationPlayer
var slots := {}
var _facing := 0.0
var _clip := ""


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

	model = (load("res://assets/hero/neil.glb") as PackedScene).instantiate()
	add_child(model)
	var mat := world.make_material("res://shaders/toon.gdshader")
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


func set_slot(slot: String, worn: bool) -> void:
	if slots.has(slot):
		slots[slot].visible = worn


func _play(clip: String, speed := 1.0) -> void:
	if clip != _clip:
		_clip = clip
		anim.play(clip, 0.18)
	anim.speed_scale = speed


func _physics_process(delta: float) -> void:
	var speed := RUN if running else WALK
	var want := move_dir * speed
	velocity.x = move_toward(velocity.x, want.x, 30.0 * delta)
	velocity.z = move_toward(velocity.z, want.z, 30.0 * delta)
	velocity.y = velocity.y - 22.0 * delta if not is_on_floor() else -1.0
	move_and_slide()
	# stay inside the vale
	var flat := Vector2(global_position.x, global_position.z)
	if flat.length() > World.PLAY_RADIUS:
		flat = flat.normalized() * World.PLAY_RADIUS
		global_position.x = flat.x
		global_position.z = flat.y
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
