extends Control
## Game flow and the camera (the prototype's game.js and the camera half of render.js): boot, the main loop in the
## prototype's own order, shrines, chests, the boss encounter, difficulty, saving. The 3D world is rendered small and
## shown enlarged with hard pixels; the camera moves in whole texels and the leftover fraction slides the picture.

const TARGET_HEIGHT := 248.0      # the picture is about this many texels tall, whatever the window
const SAVE_PATH := "user://verdant-vale-proto-2.json"
const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]

var container: SubViewportContainer
var viewport: SubViewport
var world: World
var camera: Camera3D
var hud: Hud
var px := 4                        # screen pixels per texel

# ---- what the prototype kept on R (render.js)
var yaw := 0.0
var yawT := 0.0
var pitch := deg_to_rad(35.0)
var pitchT := deg_to_rad(35.0)
var zoom := 1.0
var zoomT := 1.0
var target := Vector3.ZERO
var shake := 0.0
var flash := 0.0
var flashCol := Color.WHITE
var tod := 0.1
var mood := 0.0
var cw := 1280.0
var ch := 720.0
var _flashes := []                 # short bursts of coloured light: {pos, col, peak, life, max, rng}

# ---- game.js state
var promptText = null
var promptFn = null
var promptHint := false
var rotHold := 0.0
var moteT := 0.0
var camHint := false
var camHintT := -1.0
var VCAM := {"in": false, "inP": deg_to_rad(50.0), "outP": deg_to_rad(35.0), "goal": null}
var CAM := {"locked": false, "pMin": deg_to_rad(20.0), "pMax": deg_to_rad(85.0), "vMin": 6.0, "vMax": 32.0}
var _lamp_t := 0.0
var _fps_t := 2.0
var _shot := ""
var _shot_frames := 0
var _shot_at := 90
var _script: Array = []            # test only: [[frame, "down"/"up", action], ...]
var _autostart := false
var _trace: FileAccess


func fresh() -> Dictionary:
	return {"v": 2, "has": false, "bossDead": false, "shrine": "camp", "chests": {}, "seen": {}, "fog": "", "rpg": null, "lvl": 1, "xp": 0, "potMax": 3, "ult": 0, "time": 0, "maxCombo": 0, "diff": 1, "day": 0, "tod": 0.1}


func load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var s = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if s is Dictionary and int(s.get("v", 0)) == 2:
		for k in s:
			G.save[k] = s[k]
		G.save.has = true
		G.diff = int(s.get("diff", 1))


func store() -> void:
	var s: Dictionary = G.save
	var P = G.Player
	s.lvl = P.lvl; s.xp = P.xp; s.rpg = G.RPG.snapshot(); s.potMax = P.potMax; s.ult = P.ult; s.time = G.playTime
	s.maxCombo = P.maxCombo; s.diff = G.diff; s.day = G.day; s.tod = tod; s.fog = G.Map.pack(); s.has = true
	write_save()


func write_save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(G.save))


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

	G.R = self
	G.state = "title"
	G.save = fresh()
	G.input = GameInput.new()
	G.input.touch = DisplayServer.is_touchscreen_available()
	world = World.new()
	world.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	viewport.add_child(world)
	G.scene = world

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

	# boot, in the prototype's order
	load_save()
	G.Audio = AudioSys.new()
	add_child(G.Audio)
	G.Map = MapSys.new()
	G.Map.build()
	G.Map.font = load("res://assets/fonts/pixelify_700.woff2")
	G.FX = Fx.new()
	world.add_child(G.FX)
	G.FX.init()
	G.RPG = Rpg.new()
	G.Proj = ProjSys.new()
	G.Orbs = OrbsSys.new()
	G.Loot = LootSys.new()
	G.Enemies = EnemySys.new()
	G.Player = PlayerSys.new()
	G.Enemies.init()
	G.Player.init()
	hud = Hud.new()
	hud.main = self
	add_child(hud)
	G.ui = hud
	hud.boot()
	G.Player.spawn(world.start.x, world.start.z, PI * 0.86)
	get_viewport().size_changed.connect(_layout)
	_layout()
	snapCam()
	tod = 0.1

	for a in OS.get_cmdline_user_args():       # godot -- --shot=/path.png [--frames=n] [--play] [--at=x,z] [--keys=f:d:atk,f:u:atk]
		if a.begins_with("--shot="): _shot = a.substr(7)
		if a.begins_with("--frames="): _shot_at = int(a.substr(9))
		if a.begins_with("--yaw="): yaw = deg_to_rad(float(a.substr(6))); yawT = yaw
		if a.begins_with("--zoom="): zoomT = baseView() / float(a.substr(7)); zoom = zoomT
		if a == "--play": _autostart = true
		if a == "--calm": set_meta("calm", true)
		if a.begins_with("--trace="): _trace = FileAccess.open(a.substr(8), FileAccess.WRITE)
		if a.begins_with("--touch"): G.input.touch = true
		if a.begins_with("--tab="): set_meta("tab", a.substr(6))
		if a.begins_with("--keys="):
			for k in a.substr(7).split(","):
				var q := k.split(":")
				_script.append([int(q[0]), q[1], q[2]])
		if a.begins_with("--at="):
			var v := a.substr(5).split(",")
			_autostart = true
			set_meta("at", Vector2(float(v[0]), float(v[1])))
	if _autostart:
		begin(false)
		if has_meta("at"):
			var at: Vector2 = get_meta("at")
			G.Player.spawn(at.x, at.y, PI * 0.86)
			snapCam()


func _layout() -> void:
	var win := get_viewport_rect().size
	cw = win.x
	ch = win.y
	px = maxi(1, roundi(win.y / TARGET_HEIGHT))
	# a few texels of margin on every side, hidden off screen: room for the sub-texel slide and the shake
	viewport.size = Vector2i(ceili(win.x / px) + 8, ceili(win.y / px) + 8)
	container.size = Vector2(viewport.size)
	container.scale = Vector2(px, px)


# ---------------------------------------------------------------- R: what the gameplay asks of the renderer
func baseView() -> float:
	return 21.0 if cw >= ch else 24.0


## metres of world from the top of the picture to the bottom
func viewH() -> float:
	return (baseView() if cw >= ch else baseView() * ch / cw) / zoom


func addShake(a: float) -> void:
	if G.reduceMotion: a *= 0.3
	shake = minf(7.0, maxf(shake, a))


func doFlash(color: int, a: float) -> void:
	flashCol = G.col(color)
	flash = maxf(flash, a)


## a short burst of coloured light at a point (hits, explosions)
func flashLight(x: float, y: float, z: float, color: int, power: float, dur: float, radius := 9.0) -> void:
	if _flashes.size() >= 4:
		var w := 0
		for i in _flashes.size():
			if _flashes[i].life < _flashes[w].life: w = i
		_flashes.remove_at(w)
	var c := G.col(color)
	_flashes.append({"pos": Vector3(x, y, z), "col": Vector3(c.r, c.g, c.b), "peak": power, "life": dur, "max": dur, "rng": radius})


func project(x: float, y: float, z: float) -> Vector2:
	return camera.unproject_position(Vector3(x, y, z)) * px + container.position


## ground point (y = h) under a screen position
func unproject(sx: float, sy: float, h: float) -> Dictionary:
	var p := (Vector2(sx, sy) - container.position) / px
	var o := camera.project_ray_origin(p)
	var d := camera.project_ray_normal(p)
	var t := (h - o.y) / d.y
	return {"x": o.x + d.x * t, "y": h, "z": o.z + d.z * t}


# ---------------------------------------------------------------- flow
func begin(cont: bool) -> void:
	var P = G.Player
	G.Audio.init()
	hud.show_ovl("title", false)
	G.state = "play"
	if cont and G.save.has:
		P.lvl = int(G.save.lvl); P.xp = G.save.xp; P.potMax = int(G.save.potMax); P.ult = G.save.get("ult", 0)
		G.playTime = G.save.get("time", 0); P.maxCombo = int(G.save.get("maxCombo", 0))
		G.RPG.restore(G.save.rpg)
		G.save.seen[G.save.shrine] = 1
		G.Map.unpack(G.save.fog)
		respawn()
	else:
		var d: int = G.diff
		G.save = fresh(); G.save.diff = d; G.playTime = 0.0
		G.Map.reset(); G.Map.reveal(world.start.x, world.start.z, 22)
		P.newGame()
		for c in world.chests: c.open = false
		G.Loot.clear()
		G.Enemies.populate()
		tod = 0.1
	G.day = int(G.save.get("day", 0))
	tod = G.save.get("tod", 0.1)
	G.state = "play"; G.zone = ""
	snapCam()
	if not camHint:
		camHint = true
		camHintT = 4.2


func respawn() -> void:
	var s = world.shrines[0]
	for x in world.shrines:
		if x.id == G.save.shrine: s = x
	world.setGate(false); G.bossOn = false
	G.Proj.clear(); G.Enemies.populate()
	for c in world.chests:
		c.open = G.save.chests.has(c.id)
	G.Player.spawn(s.x - 1.6, s.z + 1.8, PI * 0.75); G.state = "play"
	snapCam()


func camLead() -> float:     # held a little toward the camera in portrait, so more lies ahead
	return viewH() / sin(pitch) * 0.07 if ch > cw else 0.0


func snapCam() -> void:
	var P = G.Player
	var L := camLead()
	target = Vector3(P.x + sin(yaw) * L, P.visY + 0.9, P.z + cos(yaw) * L)


## the village keeps its own tilt: about 50 degrees once the hero stands on its paving, so roofs hide less of him
func villageCam(dt: float) -> void:
	if CAM.locked: return
	var P = G.Player
	var now: bool = world.inVillage(P.x, P.z, VCAM["in"])
	if now != VCAM["in"]:
		if now:
			if VCAM.goal == null: VCAM.outP = pitchT
			VCAM.goal = maxf(pitchT, VCAM.inP)
		else:
			if VCAM.goal == null: VCAM.inP = maxf(pitchT, deg_to_rad(44.0))
			VCAM.goal = VCAM.outP
		VCAM["in"] = now
	if VCAM.goal != null:
		pitchT += (VCAM.goal - pitchT) * (1.0 - exp(-2.6 * dt))
		if absf(VCAM.goal - pitchT) < 0.004:
			pitchT = VCAM.goal
			VCAM.goal = null


## turning the camera: a tap swings it to the next eighth of a turn, holding keeps it turning, the right stick turns it freely
func camTurn(dt: float) -> void:
	var I = G.input
	if CAM.locked:
		I.camDX = 0.0; I.camDY = 0.0; I.camZoom = 1.0
		return
	var q := PI / 4.0
	var d := (1.0 if I.held.get("rotL", false) else 0.0) - (1.0 if I.held.get("rotR", false) else 0.0)
	if I.pressed.get("rotL", false):
		rotHold = 0.0; yawT = (floorf(yawT / q + 1e-3) + 1.0) * q
	elif I.pressed.get("rotR", false):
		rotHold = 0.0; yawT = (ceilf(yawT / q - 1e-3) - 1.0) * q
	if d != 0.0:
		rotHold += dt
		if rotHold > 0.32: yawT += d * 1.8 * dt
	if I.rotAx != 0.0: yawT -= I.rotAx * 2.4 * dt
	# a finger (or the middle mouse button) dragged over open ground: sideways turns the view, up and down tilts it
	if I.camDY != 0.0: VCAM.goal = null
	if I.camDX != 0.0 or I.camDY != 0.0:
		yawT += I.camDX * 0.0065
		pitchT = G.clamp(pitchT + I.camDY * 0.0045, CAM.pMin, CAM.pMax)
		I.camDX = 0.0; I.camDY = 0.0
	if I.pressed.get("zin", false): I.camZoom *= 1.15
	if I.pressed.get("zout", false): I.camZoom /= 1.15
	if I.camZoom != 1.0:
		zoomT = G.clamp(zoomT * I.camZoom, baseView() / CAM.vMax, baseView() / CAM.vMin)
		I.camZoom = 1.0


func onPlayerDead() -> void:
	G.deadT = 1.3; G.slow = 0.8; G.Audio.music.mood = "explore"; setPrompt(null)


func onBossDead() -> void:
	G.bossDeadT = 2.4; G.save.bossDead = true; G.Audio.music.mood = "explore"


func onLevelUp(title: String, sub: String) -> void:
	var P = G.Player
	P.hp = minf(P.maxHp, P.hp + 20)
	hud.toast(title, sub + " · open the menu to spend")
	G.FX.ring(P.x, P.y + 0.2, P.z, 0.4, 4, 0.5, 0xb6ff7a, 1)
	G.FX.spark(P.x, P.y + 1, P.z, 30, {"col": 0xb6ff7a, "col2": 0xffffff, "spd": 8, "grav": -3, "up": 4, "life": 0.7})
	flashLight(P.x, P.y + 2, P.z, 0xb6ff7a, 2.5, 0.5, 12)
	G.Audio.sfx("levelup")


func season() -> int:
	return int(floorf(G.day / 20.0)) % 4


## sleep at a shrine you have just rested at: to the next morning
func sleep(s) -> void:
	if tod > 0.9 or tod < 0.04: return
	var P = G.Player
	G.day += 1; tod = 0.02; s.restT = 0.0
	P.hp = P.maxHp; P.en = P.maxEn
	G.Enemies.populate(); store()
	flash = 1.0; flashCol = G.col(0xfff1d6); G.Audio.sfx("shrine")
	hud.toast("MORNING", "Day %d · %s" % [G.day + 1, SEASONS[season()]])


func rest(s) -> void:
	var P = G.Player
	s.restT = 20.0      # for 20 s after resting the shrine offers sleep
	G.save.shrine = s.id; G.save.seen[s.id] = 1
	P.hp = P.maxHp; P.pots = P.potMax; P.en = P.maxEn
	store(); G.Enemies.populate()
	G.FX.ring(s.x, P.y + 0.2, s.z, 0.5, 6, 0.7, 0x58e8d8, 1)
	G.FX.spark(s.x, P.y + 2.6, s.z, 30, {"col": 0x8ff6e6, "col2": 0xffffff, "spd": 6, "grav": -2, "up": 3, "life": 0.9})
	flashLight(s.x, P.y + 2.5, s.z, 0x58e8d8, 3, 0.7, 14); G.Audio.sfx("shrine")
	hud.toast("GAME SAVED", s.name + " · health and potions restored, enemies return")


## step through a shrine you have rested at to any other
func travel(id: String) -> void:
	var s = null
	for x in world.shrines:
		if x.id == id: s = x
	if s == null or not G.save.seen.has(id) or G.Enemies.aggroCount() > 0 or G.bossOn: return
	var P = G.Player
	G.RPG.close()
	P.spawn(s.x - 1.6, s.z + 1.8, PI * 0.75); G.zone = ""; snapCam(); doFlash(0x58e8d8, 0.5)
	G.FX.ring(P.x, P.y + 0.2, P.z, 0.4, 5, 0.6, 0x58e8d8, 1)
	G.FX.spark(P.x, P.y + 1.2, P.z, 26, {"col": 0x8ff6e6, "col2": 0xffffff, "spd": 6, "grav": -2, "up": 3, "life": 0.8})
	hud.toast("ARRIVED", s.name)


func openChest(c, i: int) -> void:
	var P = G.Player
	c.open = true; G.save.chests[c.id] = 1; c.openT = 0.0; G.Audio.sfx("chest")
	G.Loot.spawn(c.x - 0.9, c.z + 1.2, G.RPG.roll(mini(2, i), 0.2))
	G.Loot.spawn(c.x + 0.9, c.z + 1.2, G.RPG.roll(mini(3, i + 1), 0.1))
	G.FX.spark(c.x, P.y + 0.8, c.z, 26, {"col": 0xffe9a0, "col2": 0xffffff, "spd": 7, "up": 5, "life": 0.7})
	flashLight(c.x, P.y + 1.5, c.z, 0xffe9a0, 2.4, 0.5, 10); store()


## the line over the action buttons: something to do here (fn runs on E or a tap), or with hint set, just advice
func setPrompt(text, fn = null, hint := false) -> void:
	if text == promptText: return
	promptText = text
	promptHint = hint
	promptFn = fn if text != null else null


func interact() -> void:
	var P = G.Player
	var E = G.Enemies
	var I = G.input
	if G.state != "play" or P.dead or P.st == "ult":
		setPrompt(null)
		return
	var found := false
	for s in world.shrines:
		if not G.save.seen.has(s.id) and G.hypot(P.x - s.x, P.z - s.z) < 7.0:
			G.save.seen[s.id] = 1
			hud.toast("SHRINE FOUND", s.name + " · rest here to save and to travel"); G.Audio.sfx("shrine")
	for s in world.shrines:
		if found: break
		if G.hypot(P.x - s.x, P.z - s.z) < 3.0 and E.aggroCount() == 0:
			if s.restT > 0.0 and tod > 0.04 and tod < 0.9: setPrompt("Sleep until morning", sleep.bind(s))
			else: setPrompt("Rest at shrine", rest.bind(s))
			found = true
	for i in world.chests.size():
		if found: break
		var c = world.chests[i]
		if not c.open and G.hypot(P.x - c.x, P.z - c.z) < 2.3:
			setPrompt("Open chest", openChest.bind(c, i)); found = true
	if not found and G.hypot(P.x - world.train.x, P.z - world.train.z) < 6.5:      # the training ground explains its two dummies
		var byD := false
		for e in E.list:
			if e.T.id == "D" and e.alive:
				byD = G.hypot(P.x - e.x, P.z - e.z) < 4.4
				break
		if byD: setPrompt("Parry: stand still, DASH as the log swings" if I.touch else "Parry: stand still, Space as the log swings", null, true)
		else: setPrompt("Link: FIRE at a dummy, step back, then ATK" if I.touch else "Link: shoot a dummy (L), step back, attack (J)", null, true)
		found = true
	if not found: setPrompt(null)
	if I.pressed.get("use", false) and promptFn != null:
		var f: Callable = promptFn
		setPrompt(null)
		f.call()


func bossFlow(dt: float) -> void:
	var P = G.Player
	var b = G.Enemies.boss
	var ar: Dictionary = world.arena
	var d := G.hypot(P.x - ar.x, P.z - ar.z)
	if b != null and b.alive and b.st == "sleep" and d < 10.5 and not P.dead:
		G.bossOn = true; world.setGate(true); G.Enemies.startBoss(); G.Audio.music.mood = "boss"
		hud.boss_open("BRIARWARDEN", "Warden of the Deep Wood")
		G.FX.puff(96, P.y, 36.2, 20, {"spd": 4, "col": 0x6a4a6a})
	mood = G.damp(mood, 1.0 if G.bossOn else 0.0, 1.5, dt)
	if G.bossDeadT > 0.0:
		G.bossDeadT -= dt
		if G.bossDeadT <= 0.0:
			G.bossOn = false; world.setGate(false); store()
			G.state = "win"; hud.show_ovl("win", true); G.input.clear()


func togglePause() -> void:
	if G.state == "play":
		G.state = "pause"; hud.show_ovl("pause", true); G.input.clear()
	elif G.state == "pause":
		G.state = "play"; hud.show_ovl("pause", false); G.input.clear()


var heroGlow := 0.0


func setHeroPos(_x: float, _y: float, _z: float) -> void:
	pass


func _input(e: InputEvent) -> void:
	if e is InputEventMouse and e.device == InputEvent.DEVICE_ID_EMULATION: return
	if G.state == "menu" and not (e is InputEventKey): return
	G.input.handle(e)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if G.input != null: G.input.clear()
	if what == NOTIFICATION_APPLICATION_PAUSED and G.state == "play":
		togglePause()


func _process(delta: float) -> void:
	var P = G.Player
	var E = G.Enemies
	var I = G.input
	var FX = G.FX
	var dt := minf(0.05, delta)
	if not (dt > 0.0): dt = 0.016
	if _trace != null: dt = 1.0 / 57.0
	_shot_frames += 1
	if has_meta("calm"):      # test shots: send the enemies away so they do not disturb the picture
		for e in G.Enemies.list:
			if not e.T.dummy:
				e.x = 5.0; e.z = 5.0; e.hx = 5.0; e.hz = 5.0
	if has_meta("tab") and _shot_frames == 10: G.RPG.open(get_meta("tab"))
	for k in _script:
		if k[0] == _shot_frames:
			if k[1] == "d": I.down(k[2])
			else: I.up(k[2])
	I.update()
	if I.pressed.get("pause", false):
		if G.state == "menu": G.RPG.close()
		elif G.state == "play" or G.state == "pause": togglePause()
	if I.pressed.get("menu", false):
		if G.state == "menu": G.RPG.close()
		elif G.state == "play": G.RPG.open()
	if I.pressed.get("map", false):
		if G.state == "menu": G.RPG.close()
		elif G.state == "play": G.RPG.open("map")
	var playing: bool = G.state == "play"
	var frozen: bool = G.freeze > 0.0
	var gdt := 0.0
	if playing:
		if frozen: G.freeze -= dt
		else:
			gdt = dt * (0.3 if G.slow > 0.0 else 1.0)
			if G.slow > 0.0: G.slow -= dt
		G.time += gdt if gdt > 0.0 else dt * 0.15
		G.playTime += dt
		if G.ultFreeze > 0.0: G.ultFreeze -= gdt
		if gdt > 0.0:
			P.update(gdt); E.update(gdt)
			G.Proj.update(gdt); G.Orbs.update(gdt); G.Loot.update(gdt)
			interact(); bossFlow(gdt)
		FX.update(gdt if gdt > 0.0 else dt * 0.15, G.time)
		FX.setLock(P.lock if P.lock != null else (P.soft if P.softT > 0.0 else null), G.time, P.lock == null)
		if G.deadT > 0.0:
			G.deadT -= dt
			if G.deadT <= 0.0:
				G.state = "dead"; hud.show_ovl("dead", true); I.clear()
		var z: String = world.zoneAt(P.x, P.z)
		if z != G.zone:
			G.zone = z
			var n: Array = world.zoneNames[z]
			if z != "arena" or not G.bossOn: hud.toast(n[0], n[1])
		var ag: int = E.aggroCount()
		if not G.bossOn: G.Audio.music.mood = "battle" if ag > 0 else "explore"
		var t1 := tod + dt / G.DAY
		if t1 >= 1.0:
			G.day += 1
			if G.day % 20 == 0: hud.toast(SEASONS[season()].to_upper(), "Day %d" % (G.day + 1))
		tod = fmod(t1, 1.0)
		for s in world.shrines:
			if s.restT > 0.0: s.restT -= dt
		moteT -= dt
		if moteT <= 0.0:
			moteT = 0.12
			var c: Dictionary = world.camp
			if G.hypot(P.x - c.x, P.z - c.z) < 30.0:
				FX.mote(c.x + (randf() - 0.5) * 0.5, world.groundY(c.x, c.z) + 0.6, c.z + (randf() - 0.5) * 0.5, 0xff9a3c, 1.4, 1.6, 1)
		if camHintT > 0.0:
			camHintT -= dt
			if camHintT <= 0.0:
				hud.toast("CAMERA", "Drag an empty part of the screen to turn and tilt the view, pinch to zoom" if I.touch else "Z / X or drag with the middle mouse button to turn and tilt, wheel or + / - to zoom")
		hud.update()
	else:
		G.time += dt * 0.5
		if G.state == "title": P.anim(dt, false)
		FX.update(0.0, G.time)
	if playing:
		camTurn(dt); villageCam(dt)
	var lead := camLead()
	var tx: float = P.x + sin(yaw) * lead
	var tz: float = P.z + cos(yaw) * lead
	var ty: float = P.visY + 0.9
	if playing and not P.dead:
		tx += sin(P.yaw) * minf(1.0, P.spd / 6.0) * 1.1
		tz += cos(P.yaw) * minf(1.0, P.spd / 6.0) * 0.8
	if P.lock != null and P.lock.alive:
		tx = G.lerp(tx, P.lock.x, 0.28); tz = G.lerp(tz, P.lock.z, 0.28)
	elif G.bossOn and E.boss != null and E.boss.alive:
		tx = G.lerp(tx, E.boss.x, 0.22); tz = G.lerp(tz, E.boss.z, 0.22)
	var k := 1.0 - exp(-(14.0 if (P.st == "ult" or P.st == "skill" or P.st == "zip") else 6.5) * dt)
	target.x += (tx - target.x) * k
	target.z += (tz - target.z) * k
	target.y += (ty - target.y) * (1.0 - exp(-4.0 * dt))
	G.Audio.tick()
	render(dt)
	I.endFrame()

	_fps_t -= delta
	if _fps_t <= 0.0:
		_fps_t = 3.0
		print("fps %d  draws %d  prims %d" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	if _trace != null:
		var near = null
		var nd := 1e9
		for e in E.list:
			if not e.alive: continue
			var d := G.hypot(e.x - P.x, e.z - P.z)
			if d < nd:
				nd = d; near = e
		var ns := "-" if near == null else "%s:%s:%d:%.1f:%.1f:%.1f" % [near.T.id, near.st, roundi(near.hp), near.x, near.z, near.y]
		_trace.store_line("%d %s %.2f %.2f %.2f %.2f %d %d %d %s" % [_shot_frames, P.st, P.x, P.z, P.y, P.yaw, roundi(P.hp), roundi(P.en), P.combo, ns])
		if _shot == "" and _shot_frames == _shot_at:
			_trace.close()
			get_tree().quit()
	if _shot != "" and _shot_frames == _shot_at:
		get_viewport().get_texture().get_image().save_png(_shot)
		print("STATE st=%s hp=%s en=%s x=%.2f z=%.2f combo=%s" % [P.st, P.hp, P.en, P.x, P.z, P.combo])
		get_tree().quit()


## place the camera: ease the turn, tilt and zoom, then snap to the texel grid
func render(dt: float) -> void:
	zoom += (zoomT - zoom) * (1.0 - exp(-12.0 * dt))
	if absf(zoomT - zoom) < 1e-4 * zoomT: zoom = zoomT
	yaw += (yawT - yaw) * (1.0 - exp(-12.0 * dt))
	if absf(yawT - yaw) < 1e-4: yaw = yawT
	pitch += (pitchT - pitch) * (1.0 - exp(-12.0 * dt))
	if absf(pitchT - pitch) < 1e-4: pitch = pitchT

	_lamp_t -= dt
	var lit := false
	for i in range(_flashes.size() - 1, -1, -1):
		_flashes[i].life -= dt
		lit = true
		if _flashes[i].life <= 0.0: _flashes.remove_at(i)
	if _lamp_t <= 0.0 or lit:
		_lamp_t = 0.3
		world.update_lamps(target, _flashes)

	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch)
	camera.size = viewH() * float(viewport.size.y) / (ch / px)
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	var texel := camera.size / float(viewport.size.y)
	var pos := target + b.z * 90.0
	var lx := pos.dot(b.x) / texel
	var ly := pos.dot(b.y) / texel
	var sx := roundf(lx)
	var sy := roundf(ly)
	pos += b.x * (sx - lx) * texel + b.y * (sy - ly) * texel
	camera.global_transform = Transform3D(b, pos)
	# shake (whole texels) and flash
	var shx := 0.0
	var shy := 0.0
	if shake > 0.05:
		shx = roundf((randf() * 2.0 - 1.0) * minf(shake, 3.0))
		shy = roundf((randf() * 2.0 - 1.0) * minf(shake, 3.0))
		shake *= exp(-dt * 13.0)
	else:
		shake = 0.0
	if flash > 0.0: flash = maxf(0.0, flash - dt * 4.5)
	container.position = Vector2(-4 * px, -4 * px) + Vector2(sx - lx + shx, -(sy - ly) + shy) * px
	if world.crowns != null: world.crowns.update(dt, G.time)
	if world.flora != null: world.flora.update(dt, G.time)
	world.motes.global_position = Vector3(target.x, target.y + 1.2, target.z)
