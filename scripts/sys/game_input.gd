class_name GameInput
extends RefCounted
## Keyboard, mouse, touch and gamepad folded into one set of actions:
## atk, heavy, shoot, dash, ult, use, potion, pause, lock, menu, map, k1..k4  +  an analog move vector (mx, mz).

var mx := 0.0
var mz := 0.0
var rotAx := 0.0
var camDX := 0.0
var camDY := 0.0
var camZoom := 1.0
var held := {}
var pressed := {}
var released := {}
var touch := false
var mouse := {"x": 0.0, "y": 0.0, "t": -9.0}
var stick := {"on": false, "id": -1, "x": 0.0, "y": 0.0, "ox": 0.0, "oy": 0.0}
var pad := {}

const KEY := {
	KEY_W: "up", KEY_UP: "up", KEY_S: "down", KEY_DOWN: "down", KEY_A: "left", KEY_LEFT: "left", KEY_D: "right", KEY_RIGHT: "right",
	KEY_J: "atk", KEY_K: "heavy", KEY_SHIFT: "heavy", KEY_L: "shoot", KEY_SPACE: "dash", KEY_Q: "ult", KEY_E: "use", KEY_ENTER: "use", KEY_F: "potion",
	KEY_ESCAPE: "pause", KEY_P: "pause", KEY_Z: "rotL", KEY_X: "rotR", KEY_R: "run", KEY_CAPSLOCK: "run", KEY_EQUAL: "zin", KEY_KP_ADD: "zin",
	KEY_MINUS: "zout", KEY_KP_SUBTRACT: "zout", KEY_COMMA: "rotL", KEY_PERIOD: "rotR", KEY_1: "k1", KEY_2: "k2", KEY_3: "k3", KEY_4: "k4",
	KEY_TAB: "lock", KEY_T: "lock", KEY_C: "menu", KEY_I: "menu", KEY_M: "map",
}
const PADMAP := [["dash", 0], ["shoot", 1], ["atk", 2], ["heavy", 3], ["potion", 9], ["ult", 10], ["menu", 4], ["pause", 6], ["lock", 8], ["use", 11], ["k1", 13], ["k2", 12], ["k3", 14], ["k4", -1]]

var _cam_mouse := false


func down(a: String) -> void:
	if not held.get(a, false):
		pressed[a] = true
	held[a] = true


func up(a: String) -> void:
	if held.get(a, false):
		released[a] = true
	held[a] = false


func endFrame() -> void:
	pressed = {}
	released = {}


func clear() -> void:
	for k in held:
		held[k] = false
	pressed = {}
	released = {}
	stick.on = false


## keys and the mouse; fingers are read by the HUD, which owns the buttons and the stick
func handle(e: InputEvent) -> void:
	if e is InputEventKey:
		var a = KEY.get(e.physical_keycode)
		if a == null:
			return
		if e.pressed:
			if not e.echo:
				down(a)
			if touch:
				touch = false
		else:
			up(a)
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			camZoom *= exp(100.0 * 0.0015)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			camZoom *= exp(-100.0 * 0.0015)
		elif e.button_index == MOUSE_BUTTON_MIDDLE:
			_cam_mouse = e.pressed
		elif e.button_index == MOUSE_BUTTON_LEFT or e.button_index == MOUSE_BUTTON_RIGHT:
			var a := "shoot" if e.button_index == MOUSE_BUTTON_RIGHT else "atk"
			if e.pressed:
				mouse.x = e.position.x
				mouse.y = e.position.y
				mouse.t = Time.get_ticks_msec() / 1000.0
				down(a)
			else:
				up(a)
	elif e is InputEventMouseMotion:
		mouse.x = e.position.x
		mouse.y = e.position.y
		if _cam_mouse:
			camDX += e.relative.x
			camDY += e.relative.y


func update() -> void:
	var x := (1.0 if held.get("right", false) else 0.0) - (1.0 if held.get("left", false) else 0.0)
	var z := (1.0 if held.get("down", false) else 0.0) - (1.0 if held.get("up", false) else 0.0)
	if stick.on:
		x = stick.x
		z = stick.y
	var gp := -1
	var pads := Input.get_connected_joypads()
	if pads.size() > 0:
		gp = pads[0]
	if gp >= 0:
		var ax := Input.get_joy_axis(gp, JOY_AXIS_LEFT_X)
		var ay := Input.get_joy_axis(gp, JOY_AXIS_LEFT_Y)
		if G.hypot(ax, ay) > 0.25:
			x = ax
			z = ay
		for m in PADMAP:
			var k: String = m[0]
			var on := false
			if m[1] >= 0:
				on = Input.is_joy_button_pressed(gp, m[1])
			elif k == "k4":
				on = Input.get_joy_axis(gp, JOY_AXIS_TRIGGER_LEFT) > 0.5
			if on and not pad.get(k, false):
				down(k)
			elif not on and pad.get(k, false):
				up(k)
			pad[k] = on
	var l := G.hypot(x, z)
	if l > 1.0:
		x /= l
		z /= l
	# the stick and keys are read on the screen; turn them into the world by the camera's heading
	var yaw: float = G.R.yaw
	var cy := cos(yaw)
	var sy := sin(yaw)
	var wx := x * cy + z * sy
	var wz := -x * sy + z * cy
	mx = 0.0 if l < 0.12 else wx
	mz = 0.0 if l < 0.12 else wz
	rotAx = 0.0
	if gp >= 0:
		var rx := Input.get_joy_axis(gp, JOY_AXIS_RIGHT_X)
		if absf(rx) > 0.3:
			rotAx = rx


## world point under the mouse, if the mouse was used in the last 1.5 s
func aimPoint(h: float):
	if Time.get_ticks_msec() / 1000.0 - mouse.t > 1.5:
		return null
	return G.R.unproject(mouse.x, mouse.y, h)
