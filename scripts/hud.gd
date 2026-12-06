class_name Hud
extends Control
## Everything drawn over the picture, in crisp screen pixels: the hero's bars, level, potions, minimap, creature health bars,
## floating numbers, and on a touch screen a thumb stick with action buttons. Mouse and keys are handled in main.gd.

const INK := Color(0.07, 0.06, 0.08)
const PAPER := Color(0.96, 0.92, 0.82)
const GOLD := Color(0.95, 0.72, 0.28)

var main: Node
var game: Game
var stick := Vector2.ZERO
var run_on := false
var touch := false

var _stick_id := -1
var _stick_origin := Vector2.ZERO
var _touches := {}
var _pinch := 0.0
var _u := 1.0            # UI scale: 1 on a desktop monitor, larger on dense phone screens
var _font: Font
var _map: ImageTexture
var _toast := ""
var _toast_t := 0.0
var _buttons := []       # [id, centre, radius, label] laid out each frame
var _held := {}          # touch index -> button id


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	get_viewport().size_changed.connect(_rescale)
	_rescale()


func bind(g: Game) -> void:
	game = g
	game.toast.connect(func(t): _toast = t; _toast_t = 2.4)
	_make_map()


func _rescale() -> void:
	_u = maxf(1.0, maxf(get_viewport_rect().size.y / 720.0, DisplayServer.screen_get_scale()))


## the vale seen from above, one pixel a metre
func _make_map() -> void:
	var w := game.world
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	for z in 256:
		for x in 256:
			var m := w.ground_at(x + 0.5, z + 0.5)
			var h := w.height(x + 0.5, z + 0.5)
			var c := Color(0.36, 0.52, 0.22).lerp(Color(0.20, 0.36, 0.20), m.r)
			if m.b > 0.45: c = Color(0.80, 0.72, 0.50)
			if m.g > 0.5 or w.cobbled(x + 0.5, z + 0.5): c = Color(0.76, 0.56, 0.34)
			if m.a > 0.5: c = Color(0.62, 0.61, 0.58)
			if h < w.water_level: c = Color(0.30, 0.55, 0.80)
			img.set_pixel(x, z, c)
	_map = ImageTexture.create_from_image(img)


func _process(delta: float) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	_toast_t -= delta
	queue_redraw()


# ---------------------------------------------------------------- touch
func _layout_buttons() -> void:
	var c := Vector2(size.x - 150 * _u, size.y - 130 * _u)
	_buttons = [["attack", c, 62 * _u, "ATK"]]
	var names := [["dash", "DASH", 180.0], ["launch", "UP", 232.0], ["fire", "FIRE", 284.0], ["ult", "ULT", 336.0]]
	for n in names:
		var a := deg_to_rad(n[2])
		_buttons.append([n[0], c + Vector2(cos(a), sin(a)) * 128 * _u, 40 * _u, n[1]])
	_buttons.append(["potion", Vector2(size.x - 190 * _u, 44 * _u), 30 * _u, "POT"])
	_buttons.append(["cam_l", Vector2(size.x - 106 * _u, 196 * _u), 24 * _u, "<"])
	_buttons.append(["cam_r", Vector2(size.x - 46 * _u, 196 * _u), 24 * _u, ">"])
	_buttons.append(["run", Vector2(size.x - 330 * _u, size.y - 60 * _u), 34 * _u, "RUN"])


func _button_at(p: Vector2) -> String:
	for b in _buttons:
		if p.distance_to(b[1]) < b[2] * 1.15:
			return b[0]
	return ""


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		touch = true
		if e.pressed:
			_layout_buttons()
			var b := _button_at(e.position)
			if b != "":
				_held[e.index] = b
				if b == "run":
					run_on = not run_on
				elif b == "potion":
					game.drink()
				elif b == "fire":
					game.player.charging = true
					game.player.press("charge")
				elif not b.begins_with("cam"):
					game.player.press(b)
				return
			_touches[e.index] = e.position
			if e.position.x < size.x * 0.5 and _stick_id == -1:
				_stick_id = e.index
				_stick_origin = e.position
		else:
			if _held.get(e.index, "") == "fire":
				game.player.charging = false
			_held.erase(e.index)
			_touches.erase(e.index)
			if e.index == _stick_id:
				_stick_id = -1
				stick = Vector2.ZERO
			_pinch = 0.0
	elif e is InputEventScreenDrag:
		if _held.has(e.index):
			return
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


## -1, 0 or 1 while a camera button is held
func cam_turn() -> float:
	var v := 0.0
	for b in _held.values():
		if b == "cam_l": v += 1.0
		if b == "cam_r": v -= 1.0
	return v


# ---------------------------------------------------------------- drawing
func _text(pos: Vector2, s: String, px: float, col := PAPER, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var fs := int(px * _u)
	draw_string_outline(_font, pos, s, align, width, fs, int(4 * _u), INK)
	draw_string(_font, pos, s, align, width, fs, col)


func _bar(r: Rect2, k: float, fill: Color, back := Color(0.16, 0.12, 0.13)) -> void:
	draw_rect(r.grow(2 * _u), INK)
	draw_rect(r, back)
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(k, 0.0, 1.0), r.size.y)), fill)
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(k, 0.0, 1.0), r.size.y * 0.35)), fill.lightened(0.25))


func _draw() -> void:
	if game == null:
		return
	var p := game.player
	var u := _u
	# creature health bars and floating numbers, at their place in the picture
	for e in game.enemies:
		if is_instance_valid(e) and e.alive and e.bar_time > 0.0 and e != game.boss:
			var s: Vector2 = main.to_screen(e.top())
			var w := (34.0 + e.radius * 30.0) * u
			_bar(Rect2(s.x - w / 2, s.y, w, 5 * u), e.hp / e.max_hp, Color(0.86, 0.25, 0.22))
	for n in game.numbers:
		var s: Vector2 = main.to_screen(n.pos) + Vector2(0, -46.0 * u * n.t)
		var c: Color = n.color
		c.a = clampf((0.9 - n.t) * 4.0, 0.0, 1.0)
		var fs := int((26.0 if n.big else 19.0) * u)
		draw_string_outline(_font, s - Vector2(60 * u, 0), n.text, HORIZONTAL_ALIGNMENT_CENTER, 120 * u, fs, int(5 * u), Color(INK, c.a))
		draw_string(_font, s - Vector2(60 * u, 0), n.text, HORIZONTAL_ALIGNMENT_CENTER, 120 * u, fs, c)

	# level diamond, health, energy, experience
	var d := Vector2(36, 36) * u
	var r := 24.0 * u
	draw_colored_polygon(PackedVector2Array([d + Vector2(0, -r - 3 * u), d + Vector2(r + 3 * u, 0), d + Vector2(0, r + 3 * u), d + Vector2(-r - 3 * u, 0)]), INK)
	draw_colored_polygon(PackedVector2Array([d + Vector2(0, -r), d + Vector2(r, 0), d + Vector2(0, r), d + Vector2(-r, 0)]), GOLD)
	var r2 := r - 4 * u
	draw_colored_polygon(PackedVector2Array([d + Vector2(0, -r2), d + Vector2(r2, 0), d + Vector2(0, r2), d + Vector2(-r2, 0)]), Color(0.13, 0.11, 0.14))
	_text(d + Vector2(-30 * u, 7 * u), str(game.level), 20, PAPER, HORIZONTAL_ALIGNMENT_CENTER, 60 * u)
	var hpw := (200.0 + (p.max_hp - 108.0) * 0.8) * u
	_bar(Rect2(68 * u, 16 * u, hpw, 15 * u), p.hp / p.max_hp, Color(0.86, 0.22, 0.22))
	for i in range(1, int(p.max_hp / 12.0)):          # a notch every 12 points
		var x := 68 * u + hpw * (i * 12.0 / p.max_hp)
		draw_line(Vector2(x, 16 * u), Vector2(x, 31 * u), Color(INK, 0.55), u)
	_text(Vector2(68 * u + hpw - 100 * u, 29 * u), "%d/%d" % [int(ceil(p.hp)), int(p.max_hp)], 13, PAPER, HORIZONTAL_ALIGNMENT_RIGHT, 96 * u)
	_bar(Rect2(68 * u, 37 * u, 200 * u, 8 * u), p.energy / p.max_energy, Color(0.25, 0.78, 0.85))
	_bar(Rect2(68 * u, 51 * u, 200 * u, 5 * u), p.ult / 100.0, Color(1.0, 0.62, 0.2) if p.ult < 100.0 else Color(1.0, 0.9, 0.45))
	_text(Vector2(14 * u, 78 * u), "XP", 11, Color(PAPER, 0.8))
	_bar(Rect2(40 * u, 70 * u, 228 * u, 4 * u), float(game.xp) / game.xp_needed(), Color(0.55, 0.8, 1.0))

	# minimap: the ground around the hero, north up
	var ms := 112.0 * u
	var mr := Rect2(size.x - ms - 14 * u, 14 * u, ms, ms)
	draw_rect(mr.grow(4 * u), INK)
	draw_rect(mr.grow(2 * u), GOLD)
	var span := 72.0            # metres across
	var pf := p.flat()
	var src := Rect2(pf.x - span / 2, pf.y - span / 2, span, span)
	draw_rect(mr, Color(0.10, 0.16, 0.14))
	var vis := src.intersection(Rect2(0, 0, 256, 256))
	if vis.size.x > 0 and vis.size.y > 0:
		var k := ms / span
		draw_texture_rect_region(_map, Rect2(mr.position + (vis.position - src.position) * k, vis.size * k), vis)
	for e in game.enemies:
		if is_instance_valid(e) and e.alive and not e.def.get("dummy", false):
			var q := (e.flat() - src.position) / span
			if q.x > 0.03 and q.x < 0.97 and q.y > 0.03 and q.y < 0.97:
				draw_rect(Rect2(mr.position + q * ms - Vector2(2, 2) * u, Vector2(4, 4) * u), Color(0.95, 0.3, 0.25) if e != game.boss else Color(1.0, 0.85, 0.3))
	for s in game.world.data.shrines:
		var q := (Vector2(s.x, s.z) - src.position) / span
		if q.x > 0.03 and q.x < 0.97 and q.y > 0.03 and q.y < 0.97:
			draw_rect(Rect2(mr.position + q * ms - Vector2(3, 3) * u, Vector2(6, 6) * u), Color(0.45, 0.95, 0.95))
	var mc := mr.get_center()
	var f: float = p._facing
	var dir := Vector2(-sin(f), -cos(f))
	var side := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([mc + dir * 8 * u, mc - dir * 5 * u + side * 5 * u, mc - dir * 5 * u - side * 5 * u]), INK)
	draw_colored_polygon(PackedVector2Array([mc + dir * 6 * u, mc - dir * 3.5 * u + side * 3.5 * u, mc - dir * 3.5 * u - side * 3.5 * u]), PAPER)
	_text(mr.position + Vector2(ms / 2 - 20 * u, 13 * u), "N", 11, PAPER, HORIZONTAL_ALIGNMENT_CENTER, 40 * u)

	_text(mr.position + Vector2(0, ms + 58 * u), "%d fps" % Engine.get_frames_per_second(), 11, Color(PAPER, 0.7), HORIZONTAL_ALIGNMENT_RIGHT, ms)
	# potions
	var pc := Vector2(size.x - 190 * u, 44 * u)
	draw_rect(Rect2(pc - Vector2(24, 24) * u, Vector2(48, 48) * u).grow(2 * u), GOLD)
	draw_rect(Rect2(pc - Vector2(24, 24) * u, Vector2(48, 48) * u), Color(0.13, 0.11, 0.14))
	draw_rect(Rect2(pc + Vector2(-5, -17) * u, Vector2(10, 9) * u), PAPER)
	draw_colored_polygon(PackedVector2Array([pc + Vector2(-5, -8) * u, pc + Vector2(5, -8) * u, pc + Vector2(14, 14) * u, pc + Vector2(-14, 14) * u]), Color(0.86, 0.25, 0.3) if game.potions > 0 else Color(0.35, 0.3, 0.32))
	_text(pc + Vector2(8, 24) * u, str(game.potions), 15, GOLD)

	# the boss
	if is_instance_valid(game.boss) and game.boss.alive and game.boss.aggro:
		var bw := minf(520 * u, size.x * 0.6)
		_text(Vector2(size.x / 2 - bw / 2, 96 * u), "BRIARWARDEN", 16, PAPER, HORIZONTAL_ALIGNMENT_CENTER, bw)
		_bar(Rect2(size.x / 2 - bw / 2, 104 * u, bw, 12 * u), game.boss.hp / game.boss.max_hp, Color(0.55, 0.85, 0.3))

	if p.charge > 0.0:
		var cs: Vector2 = main.to_screen(p.global_position + Vector3(0, 3.1, 0))
		_bar(Rect2(cs.x - 24 * u, cs.y, 48 * u, 5 * u), p.charge, Color(1.0, 0.75, 0.3) if p.charge < 1.0 else Color(1.0, 0.97, 0.8))
	if _toast_t > 0.0:
		_text(Vector2(0, size.y * 0.3), _toast, 34, Color(GOLD, clampf(_toast_t, 0.0, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if not p.alive:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.2, 0.0, 0.0, 0.35))
		_text(Vector2(0, size.y * 0.45), "YOU FELL", 44, Color(0.95, 0.3, 0.25), HORIZONTAL_ALIGNMENT_CENTER, size.x)

	if touch:
		_layout_buttons()
		for b in _buttons:
			if b[0] == "potion":
				continue
			var on: bool = _held.values().has(b[0]) or (b[0] == "run" and run_on)
			var ready := true
			if b[0] == "ult": ready = p.ult >= 100.0
			if b[0] == "fire": ready = p.energy >= 12.0
			if b[0] == "dash": ready = p.energy >= 10.0
			draw_circle(b[1], b[2] + 3 * u, Color(INK, 0.55))
			draw_circle(b[1], b[2], Color(0.95, 0.72, 0.28, 0.75) if on else Color(0.16, 0.13, 0.16, 0.6))
			draw_arc(b[1], b[2], 0, TAU, 40, Color(GOLD, 0.9 if ready else 0.3), 2.5 * u)
			_text(b[1] + Vector2(-b[2], 6 * u), b[3], 15 if b[2] < 50 * u else 20, Color(PAPER, 1.0 if ready else 0.45), HORIZONTAL_ALIGNMENT_CENTER, b[2] * 2)
		if _stick_id != -1:
			draw_arc(_stick_origin, 70.0 * u, 0, TAU, 40, Color(PAPER, 0.35), 3.0 * u)
			draw_circle(_stick_origin + stick * 70.0 * u, 26.0 * u, Color(PAPER, 0.5))
	else:
		var hint := "WASD move   J / click attack   K launch   L ember bolt (hold: Sunlance)   Space dash   Q ultimate   F potion   Shift run   Z X turn   wheel zoom"
		draw_rect(Rect2(size.x / 2 - 470 * u, size.y - 34 * u, 940 * u, 26 * u), Color(INK, 0.6))
		_text(Vector2(size.x / 2 - 470 * u, size.y - 16 * u), hint, 13, PAPER, HORIZONTAL_ALIGNMENT_CENTER, 940 * u)
