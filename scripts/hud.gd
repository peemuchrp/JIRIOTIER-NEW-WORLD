class_name Hud
extends Control
## Thin layer over the picture: a floating thumb stick on the left half, drag on the right half to turn the camera,
## pinch to zoom, a RUN toggle. Mouse and keys are handled in main.gd.

var main: Node
var stick := Vector2.ZERO
var run_on := false

var _stick_id := -1
var _stick_origin := Vector2.ZERO
var _touches := {}
var _pinch := 0.0
var _hint: Label
var _run: Button
var _touch_seen := false
var _title: Label
var _u := 1.0            # UI scale: 1 on a desktop monitor, larger on dense phone screens


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := Label.new()
	_title = title
	title.text = "JIRIOTIER : NEW WORLD   ·   look test 0.1"
	title.position = Vector2(14, 10)
	title.add_theme_color_override("font_color", Color(0.94, 0.91, 0.82))
	title.add_theme_color_override("font_outline_color", Color(0.03, 0.06, 0.05))
	title.add_theme_constant_override("outline_size", 6)
	add_child(title)
	_hint = Label.new()
	_hint.text = "WASD move  ·  Shift run  ·  Q / E or right-drag turn  ·  wheel zoom  ·  1-7 outfit pieces"
	_hint.add_theme_color_override("font_color", Color(0.94, 0.91, 0.82))
	_hint.add_theme_color_override("font_outline_color", Color(0.03, 0.06, 0.05))
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 12)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(_hint)
	_run = Button.new()
	_run.text = "RUN"
	_run.toggle_mode = true
	_run.custom_minimum_size = Vector2(84, 64)
	_run.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
	_run.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_run.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_run.toggled.connect(func(on): run_on = on)
	_run.visible = false
	add_child(_run)
	resized.connect(_rescale)
	_rescale()


func _rescale() -> void:
	_u = maxf(1.0, maxf(size.y / 720.0, DisplayServer.screen_get_scale()))
	for l in [_title, _hint, _run]:
		l.add_theme_font_size_override("font_size", int(16 * _u))
	_run.custom_minimum_size = Vector2(84, 64) * _u


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if not _touch_seen:
			_touch_seen = true
			_run.visible = true
			_hint.text = "left thumb: move   ·   right side: drag to turn, pinch to zoom"
		if e.pressed:
			_touches[e.index] = e.position
			if e.position.x < size.x * 0.5 and _stick_id == -1:
				_stick_id = e.index
				_stick_origin = e.position
		else:
			_touches.erase(e.index)
			if e.index == _stick_id:
				_stick_id = -1
				stick = Vector2.ZERO
			_pinch = 0.0
		queue_redraw()
	elif e is InputEventScreenDrag:
		_touches[e.index] = e.position
		if e.index == _stick_id:
			stick = ((e.position - _stick_origin) / (70.0 * _u)).limit_length(1.0)
		else:
			var others := _touches.keys().filter(func(k): return k != _stick_id)
			if others.size() >= 2:
				var d: float = _touches[others[0]].distance_to(_touches[others[1]])
				if _pinch > 0.0 and d > 0.0:
					main.zoom_by(_pinch / d)
				_pinch = d
			else:
				main.yaw -= e.relative.x * 0.008
		queue_redraw()


func _draw() -> void:
	if _stick_id != -1:
		draw_arc(_stick_origin, 70.0 * _u, 0, TAU, 40, Color(0.94, 0.91, 0.82, 0.35), 3.0)
		draw_circle(_stick_origin + stick * 70.0 * _u, 26.0 * _u, Color(0.94, 0.91, 0.82, 0.5))
