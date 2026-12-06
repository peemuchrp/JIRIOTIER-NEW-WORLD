extends Control
## The frame around the game: renders the 3D world small and shows it enlarged with hard pixels, moves the camera in whole
## texels (the leftover fraction slides the picture instead, so scrolling stays smooth), and reads keys, mouse and touch.

const TARGET_HEIGHT := 248.0      # the picture is about this many texels tall, whatever the window
const PITCH := deg_to_rad(35.0)
const ZOOM_MIN := 9.0
const ZOOM_MAX := 40.0

var container: SubViewportContainer
var viewport: SubViewport
var world: World
var player: Player
var camera: Camera3D
var hud: Hud
var game: Game

var px := 4                        # screen pixels per texel
var yaw := 0.0
var zoom := 21.7                   # metres of world from the top of the picture to the bottom
var _zoom_now := 21.7
var _focus := Vector3.ZERO
var _shot := ""
var _shot_frames := 0
var _demo := false
var _demo_beam := false
var _lamp_t := 0.0
var _fps_t := 2.0


func _ready() -> void:
	if OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile"):
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
	RenderingServer.set_default_clear_color(Color(0.07, 0.1, 0.1))
	container = SubViewportContainer.new()
	container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(container)
	viewport = SubViewport.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.handle_input_locally = false
	container.add_child(viewport)

	world = World.new()
	viewport.add_child(world)
	world.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF      # only the hero moves on physics ticks
	player = Player.new()
	player.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	world.add_child(player)
	player.setup(world)
	player.position = Vector3(world.spawn.x, world.height(world.spawn.x, world.spawn.y) + 0.1, world.spawn.y)
	_focus = player.position
	game = Game.new()
	world.add_child(game)
	player.game = game
	game.setup(world, player)
	for a in [["cam_left", KEY_Z], ["cam_right", KEY_X]]:      # Q is the ultimate, so the view turns on Z / X
		InputMap.action_erase_events(a[0])
		var ev := InputEventKey.new()
		ev.physical_keycode = a[1]
		InputMap.action_add_event(a[0], ev)

	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.5
	camera.far = 260.0
	world.add_child(camera)
	camera.make_current()
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	quad.mesh = qm
	var om := ShaderMaterial.new()
	om.shader = load("res://shaders/outline.gdshader")
	om.render_priority = 100
	quad.material_override = om
	quad.extra_cull_margin = 16384.0
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(quad)

	hud = Hud.new()
	hud.main = self
	add_child(hud)
	hud.bind(game)
	get_viewport().size_changed.connect(_layout)
	_layout()

	for a in OS.get_cmdline_user_args():       # godot -- --shot=/path.png [--yaw=deg] [--zoom=m] [--at=x,z]
		if a.begins_with("--shot="): _shot = a.substr(7)
		if a.begins_with("--yaw="): yaw = deg_to_rad(float(a.substr(6)))
		if a.begins_with("--zoom="): zoom = float(a.substr(7)); _zoom_now = zoom
		if a == "--demo": _demo = true
		if a == "--beam": _demo_beam = true
		if a.begins_with("--touch"): hud.touch = true
		if a.begins_with("--at="):
			var v := a.substr(5).split(",")
			player.position = Vector3(float(v[0]), world.height(float(v[0]), float(v[1])) + 0.1, float(v[1]))
			_focus = player.position


func _layout() -> void:
	var win := get_viewport_rect().size
	px = maxi(1, roundi(win.y / TARGET_HEIGHT))
	# one texel of margin on every side, hidden off screen: room for the sub-texel slide
	viewport.size = Vector2i(ceili(win.x / px) + 2, ceili(win.y / px) + 2)
	container.size = Vector2(viewport.size)
	container.scale = Vector2(px, px)


func _process(delta: float) -> void:
	# hit-stop: the world holds its breath for a few hundredths of a second when a blow lands
	var real := delta / maxf(Engine.time_scale, 0.001)
	if game.freeze > 0.0:
		game.freeze -= real
		Engine.time_scale = 0.04
	else:
		Engine.time_scale = 1.0
	# input -> hero
	var stick := Input.get_vector("move_left", "move_right", "move_up", "move_down") + hud.stick
	if stick.length() > 1.0:
		stick = stick.normalized()
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	player.move_dir = right * stick.x - fwd * stick.y
	player.running = Input.is_action_pressed("run") or hud.run_on or hud.stick.length() > 0.92
	yaw += (float(Input.is_action_pressed("cam_left")) - float(Input.is_action_pressed("cam_right")) + hud.cam_turn()) * 1.6 * real

	# camera: follow, then snap to the texel grid
	_zoom_now = lerpf(_zoom_now, zoom, 1.0 - exp(-10.0 * delta))
	_focus = _focus.lerp(player.get_global_transform_interpolated().origin + Vector3(0, 0.9, 0), 1.0 - exp(-7.0 * delta))
	_lamp_t -= real
	if _lamp_t <= 0.0:
		_lamp_t = 0.3
		world.update_lamps(_focus)
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PITCH)
	camera.size = _zoom_now * float(viewport.size.y) / (get_viewport_rect().size.y / px)
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	var texel := camera.size / float(viewport.size.y)
	var pos := _focus + b.z * 90.0
	if game.shake > 0.0:
		pos += (b.x * randf_range(-1, 1) + b.y * randf_range(-1, 1)) * game.shake * 0.6
	var lx := pos.dot(b.x) / texel
	var ly := pos.dot(b.y) / texel
	var sx := roundf(lx)
	var sy := roundf(ly)
	pos += b.x * (sx - lx) * texel + b.y * (sy - ly) * texel
	camera.global_transform = Transform3D(b, pos)
	container.position = Vector2(-px, -px) + Vector2(sx - lx, -(sy - ly)) * px
	world.motes.global_position = Vector3(_focus.x, _focus.y + 1.2, _focus.z)

	_fps_t -= real
	if _fps_t <= 0.0:
		_fps_t = 3.0
		print("fps %d  draws %d  prims %d" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	if _demo and _shot_frames % 24 == 5:
		player.press("attack")
	if _demo_beam:
		if _shot_frames == 30:
			player.charging = true
			player.press("charge")
		if _shot_frames == 87:
			player.charging = false
	if _shot != "":
		_shot_frames += 1
		if _shot_frames == 90:
			get_viewport().get_texture().get_image().save_png(_shot)
			get_tree().quit()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: zoom_by(0.9)
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom_by(1.1)
	if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		yaw -= e.relative.x * 0.006
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		player.press("attack")
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_J: player.press("attack")
			KEY_K: player.press("launch")
			KEY_L:
				player.charging = true
				player.press("charge")
			KEY_SPACE: player.press("dash")
			KEY_Q: player.press("ult")
			KEY_F: game.drink()
	if e is InputEventKey and not e.pressed and e.physical_keycode == KEY_L:
		player.charging = false


## where a point of the world lands on the screen
func to_screen(p: Vector3) -> Vector2:
	return camera.unproject_position(p) * px + container.position


func zoom_by(f: float) -> void:
	zoom = clampf(zoom * f, ZOOM_MIN, ZOOM_MAX)
