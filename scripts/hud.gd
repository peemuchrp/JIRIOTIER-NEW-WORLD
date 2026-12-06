class_name Hud
extends Control
## Everything drawn over the picture, laid out as in the prototype: health, energy and experience top left; menu, potion,
## pause and the minimap top right; combo, callouts and loot down the left; skills along the bottom; thumb controls on
## touch screens; and the title, pause, defeat and victory cards.

const INK := Color("0a1411")
const PANEL := Color("0f1c18")
const PANEL2 := Color("15261f")
const EDGE := Color("2c4339")
const EDGE2 := Color("456556")
const PIT := Color("06100d")
const BONE := Color("f0e8d2")
const DIM := Color("a3b4a8")
const EMBER := Color("ffb347")
const TEAL := Color("3fd0c0")
const BLOOD := Color("e5484d")
const MOSS := Color("8fd14f")

var main: Node
var menu: Control
var _u := 1.0            # one CSS pixel of the prototype, in screen pixels
var _disp: Font
var _body: Font
var _hits := []          # what can be pressed this frame: {id, rect, fn, hold}
var _held := {}          # finger -> action held down
var _ovl := {"title": true, "pause": false, "dead": false, "win": false}
var _combo_n := 0
var _combo_on := false
var _combo_pop := 0.0
var _call := ""
var _call_col := BONE
var _call_t := 9.0
var _toast_a := ""
var _toast_b := ""
var _toast_t := 9.0
var _loot := []          # {text, col, t}
var _boss_on := false
var _boss_a := ""
var _boss_b := ""
var _boss_lag := 1.0
var _hp_lag := 1.0
var _keys_t := 0.0
var _sk_ready := [0.0, 0.0, 0.0, 0.0]
var _sk_cd := [false, false, false, false]
var _cam := {"id": -1, "p": Vector2.ZERO}
var _cam2 := {"id": -1, "p": Vector2.ZERO}
var _pinch := 0.0
var _last := 0.0


func boot() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disp = load("res://assets/fonts/pixelify_700.woff2")
	_body = load("res://assets/fonts/barlow_700.woff2")
	if _disp == null: _disp = ThemeDB.fallback_font
	if _body == null: _body = ThemeDB.fallback_font
	menu = RpgMenu.new()
	menu.visible = false
	add_child(menu)
	menu.map_shown.connect(func(c):
		if not c.has_meta("wired"):
			c.set_meta("wired", true)
			c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			c.draw.connect(func(): G.Map.paintFull(c, Rect2(Vector2.ZERO, c.size), G.time, menu.selShrine))
		c.queue_redraw())
	G.RPG.snapCam = main.snapCam
	G.RPG.onStore = func(d): main.write_save()


# ---------------------------------------------------------------- what the game tells the HUD (game.js ui)
func combo(n: int) -> void:
	if n < 2:
		_combo_on = false
		return
	_combo_n = n; _combo_on = true; _combo_pop = 0.16


func callout(t: String, color = "") -> void:
	_call = t; _call_t = 0.0
	_call_col = EMBER if (color == null or str(color) == "") else Color(str(color))


func toast(a: String, b := "") -> void:
	_toast_a = a; _toast_b = b; _toast_t = 0.0


func loot(it) -> void:
	var R0: Dictionary = G.RPG.RAR[it.r]
	_loot.append({"text": G.RPG.itemName(it) + " · " + R0.n, "col": Color(str(R0.c)), "t": 0.0})
	while _loot.size() > 3: _loot.pop_front()
	G.Audio.sfx("chest" if it.r >= 2 else "pick")


func onLevelUp(title: String, sub: String) -> void: main.onLevelUp(title, sub)
func onPlayerDead() -> void: main.onPlayerDead()
func onBossDead() -> void: main.onBossDead()


func boss_open(a: String, b: String) -> void:
	_boss_on = true; _boss_a = a; _boss_b = b; _boss_lag = 1.0; _toast_t = 9.0


func show_ovl(id: String, on: bool) -> void:
	_ovl[id] = on


func update() -> void:
	pass


# ---------------------------------------------------------------- input: fingers and clicks on the HUD
func _press(p: Vector2, finger: int) -> bool:
	for i in range(_hits.size() - 1, -1, -1):
		var h: Dictionary = _hits[i]
		if h.rect.has_point(p):
			if h.has("hold"):
				G.input.down(h.hold)
				_held[finger] = h.hold
			elif h.has("fn"):
				h.fn.call()
			return true
	return false


func _release(finger: int) -> void:
	if _held.has(finger):
		G.input.up(_held[finger])
		_held.erase(finger)


func _blocking() -> bool:
	return _ovl.title or _ovl.pause or _ovl.dead or _ovl.win


func _input(e: InputEvent) -> void:
	if G.state == "menu":
		return
	var I = G.input
	if e is InputEventMouse and e.device == InputEvent.DEVICE_ID_EMULATION:
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouseButton and (e.button_index == MOUSE_BUTTON_LEFT or e.button_index == MOUSE_BUTTON_RIGHT):
		if e.pressed:
			if _press(e.position, -2) or _blocking():
				get_viewport().set_input_as_handled()
		else:
			_release(-2)
	elif e is InputEventScreenTouch:
		get_viewport().set_input_as_handled()
		if not I.touch: I.touch = true
		var S: Dictionary = I.stick
		if e.pressed:
			if _press(e.position, e.index) or _blocking():
				return
			var sz := size
			if e.position.x < sz.x * 0.5 and e.position.y > sz.y * 0.44 and not S.on:      # floating stick on the left half
				S.on = true; S.id = e.index; S.ox = e.position.x; S.oy = e.position.y; S.x = 0.0; S.y = 0.0
			elif _cam.id == -1:
				_cam.id = e.index; _cam.p = e.position
			elif _cam2.id == -1:
				_cam2.id = e.index; _cam2.p = e.position; _pinch = _cam.p.distance_to(_cam2.p)
		else:
			_release(e.index)
			if e.index == S.id:
				S.on = false; S.id = -1; S.x = 0.0; S.y = 0.0
			if e.index == _cam2.id: _cam2.id = -1
			elif e.index == _cam.id:
				if _cam2.id != -1:
					_cam.id = _cam2.id; _cam.p = _cam2.p; _cam2.id = -1
				else: _cam.id = -1
	elif e is InputEventScreenDrag:
		get_viewport().set_input_as_handled()
		var S: Dictionary = I.stick
		if S.on and e.index == S.id:
			var RAD := 46.0 * _u
			var dx: float = e.position.x - S.ox
			var dy: float = e.position.y - S.oy
			var d := G.hypot(dx, dy)
			if d > RAD * 1.6:
				S.ox += dx / d * (d - RAD * 1.6); S.oy += dy / d * (d - RAD * 1.6)
				dx = e.position.x - S.ox; dy = e.position.y - S.oy
			var l := G.hypot(dx, dy)
			var k := minf(1.0, l / RAD)
			if l == 0.0: l = 1.0
			S.x = dx / l * k; S.y = dy / l * k
		elif e.index == _cam.id or e.index == _cam2.id:
			var c: Dictionary = _cam if e.index == _cam.id else _cam2
			if _cam2.id != -1:
				c.p = e.position
				var d: float = _cam.p.distance_to(_cam2.p)
				if _pinch > 10.0 and d > 10.0: I.camZoom *= d / _pinch
				_pinch = d
			else:
				# the prototype counts in CSS pixels
				I.camDX += (e.position.x - c.p.x) / _u; I.camDY += (e.position.y - c.p.y) / _u
				c.p = e.position


# ---------------------------------------------------------------- drawing helpers
func _process(delta: float) -> void:
	size = get_viewport_rect().size
	_u = maxf(1.0, maxf(minf(size.x, size.y) / 720.0, DisplayServer.screen_get_scale()))
	var dt := minf(0.05, delta)
	_call_t += dt; _toast_t += dt; _combo_pop = maxf(0.0, _combo_pop - dt)
	if G.state == "play": _keys_t += dt
	for l in _loot: l.t += dt
	while _loot.size() > 0 and _loot[0].t > 3.6: _loot.pop_front()
	for i in 4: _sk_ready[i] = maxf(0.0, _sk_ready[i] - dt)
	menu.visible = G.state == "menu"
	queue_redraw()


func _t(font: Font, pos: Vector2, s: String, px: float, col := BONE, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, shadow := true) -> void:
	var fs := maxi(1, int(px * _u))
	if shadow:
		draw_string(font, pos + Vector2(0, maxf(1.0, _u)), s, align, width, fs, Color(0, 0, 0, col.a))
	draw_string(font, pos, s, align, width, fs, col)


func _tw(font: Font, s: String, px: float) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(1, int(px * _u))).x


## a square panel with stepped corners
func _panel(r: Rect2, fill: Color, edge: Color, cl := 8.0) -> void:
	var c := cl * _u * 0.5
	var pts := PackedVector2Array([r.position + Vector2(c, 0), r.position + Vector2(r.size.x - c, 0), r.position + Vector2(r.size.x, c),
		r.end - Vector2(0, c), r.end - Vector2(c, 0), r.position + Vector2(c, r.size.y), r.position + Vector2(0, r.size.y - c), r.position + Vector2(0, c)])
	draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	draw_polyline(pts, edge, 2.0 * _u)


func _bar(r: Rect2, k: float, cols: Array, lag := -1.0) -> void:
	draw_rect(r.grow(2 * _u), PIT)
	k = clampf(k, 0.0, 1.0)
	if lag > k: draw_rect(Rect2(r.position, Vector2(r.size.x * lag, r.size.y)), Color(1, 1, 1, 0.6))
	var w := r.size.x * k
	draw_rect(Rect2(r.position, Vector2(w, r.size.y)), cols[1])
	draw_rect(Rect2(r.position, Vector2(w, r.size.y * 0.21)), cols[0])
	draw_rect(Rect2(r.position + Vector2(0, r.size.y * 0.71), Vector2(w, r.size.y * 0.29)), cols[2])


func _diamond(c: Vector2, r: float, fill: Color, edge: Color) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
	draw_colored_polygon(pts, PIT)
	var q := r - 2 * _u
	var p2 := PackedVector2Array([c + Vector2(0, -q), c + Vector2(q, 0), c + Vector2(0, q), c + Vector2(-q, 0), c + Vector2(0, -q)])
	draw_colored_polygon(p2, fill)
	draw_polyline(p2, edge, 2.0 * _u)


func _hit(id: String, r: Rect2, fn = null, hold := "") -> void:
	var h := {"id": id, "rect": r}
	if hold != "": h["hold"] = hold
	elif fn != null: h["fn"] = fn
	_hits.append(h)


func _round_btn(c: Vector2, d: float, label: String, sub: String, hold: String, border := Color(0.94, 0.91, 0.82, 0.34), fs := 14.0, alpha := 1.0, text_col := BONE) -> void:
	var r := d * 0.5 * _u
	var down: bool = G.input.held.get(hold, false)
	draw_circle(c, r, Color(0.94, 0.91, 0.82, 0.3) if down else Color(0.04, 0.08, 0.07, 0.6 * alpha))
	draw_arc(c, r, 0, TAU, 40, Color(border, border.a * alpha), 2.0 * _u, true)
	var tc := Color(text_col, alpha)
	var y := c.y + fs * 0.35 * _u - (5.0 * _u if sub != "" else 0.0)
	_t(_disp, Vector2(c.x - r, y), label, fs, tc, HORIZONTAL_ALIGNMENT_CENTER, r * 2)
	if sub != "":
		_t(_body, Vector2(c.x - r, y + 11 * _u), sub, 9.5, Color(DIM, alpha), HORIZONTAL_ALIGNMENT_CENTER, r * 2)
	_hit(hold, Rect2(c - Vector2(r, r), Vector2(r, r) * 2), null, hold)


func _button(r: Rect2, label: String, fn: Callable, ghost := false) -> void:
	_panel(r, PANEL2 if ghost else EMBER, EDGE2 if ghost else Color("ffd28a"), 6.0)
	_t(_disp, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + 6 * _u), label, 18, BONE if ghost else Color("2a1804"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, false)
	_hit(label, r, fn)


# ---------------------------------------------------------------- the frame
func _draw() -> void:
	_hits.clear()
	var P = G.Player
	if P == null or size.x < 64.0 or size.y < 64.0:
		return
	var u := _u
	var W := size.x
	var H := size.y
	var I = G.input
	# floating damage numbers and words
	var FX = G.FX
	if FX != null and G.state != "title":
		for N in FX.nums:
			var v = FX.numView(N)
			if v == null: continue
			var fs: float = v.size * v.scale
			var font := _body if v.kind == "word" else _disp
			var w := _tw(font, v.text, fs)
			_t(font, Vector2(v.x - w * 0.5, v.y + fs * u * 0.85), v.text, fs, Color(v.col, v.alpha))
	# enemy health bars: shown for a few seconds after a blow
	if G.state != "title" and G.Enemies != null:
		for e in G.Enemies.list:
			if not (e.alive and e.active and e.barT > 0.0) or e.T.boss: continue
			var bp: Vector2 = main.project(e.x, e.y + e.T.h + 0.35, e.z)
			var m: float = main.px * (main.ch / main.px) / main.viewH()      # screen pixels per metre
			var bw2 := 1.1 * m
			draw_rect(Rect2(bp.x - bw2 * 0.5, bp.y - 0.08 * m, bw2, 0.16 * m), Color("140c0c"))
			draw_rect(Rect2(bp.x - 0.5 * m, bp.y - 0.05 * m, m * clampf(e.hp / e.maxHp, 0.0, 1.0), 0.1 * m), BLOOD)
	# screen flash and the red rim at low health
	if main.flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(main.flashCol, main.flash * 0.6))
	if G.state == "title":
		_draw_title()
		return
	var hp: float = maxf(0.0, P.hp / P.maxHp)
	if hp < 0.3 and hp > 0.0:
		for i in 6:
			var a := 0.35 * (1.0 - i / 6.0) * 0.5
			var g := (i + 1) * 9.0 * u
			draw_rect(Rect2(0, 0, W, g), Color(BLOOD, a)); draw_rect(Rect2(0, H - g, W, g), Color(BLOOD, a))
			draw_rect(Rect2(0, 0, g, H), Color(BLOOD, a)); draw_rect(Rect2(W - g, 0, g, H), Color(BLOOD, a))

	# ---- stats, top left
	var sw := minf(W * 0.46, 290 * u)
	var o := Vector2(12, 12) * u
	_diamond(o + Vector2(23, 23) * u, 24 * u, Color("0a1411"), EMBER)
	_t(_disp, o + Vector2(0, 30) * u, str(P.lvl), 19, BONE, HORIZONTAL_ALIGNMENT_CENTER, 46 * u)
	var bx := o.x + 56 * u
	var bw := sw - 56 * u
	_hp_lag = maxf(hp, _hp_lag - get_process_delta_time() * 0.6)
	var hr := Rect2(bx, o.y + 4 * u, bw, 14 * u)
	_bar(hr, hp, [Color("ffa193"), Color("ee5a52"), Color("bf3a41")], _hp_lag)
	var tx := 24.0 * u
	while tx < bw:
		draw_rect(Rect2(bx + tx, hr.position.y, 2 * u, hr.size.y), Color(0.02, 0.06, 0.05, 0.55))
		tx += 26.0 * u
	_t(_disp, Vector2(bx, hr.position.y + 12 * u), "%d/%d" % [ceili(P.hp), P.maxHp], 13, BONE, HORIZONTAL_ALIGNMENT_RIGHT, bw - 5 * u)
	_bar(Rect2(bx, o.y + 24 * u, bw * 0.84, 8 * u), P.en / P.maxEn, [Color("bdfff4"), Color("3fd0c0"), Color("23988e")])
	var RPG = G.RPG
	for q in [["XP", P.xp / float(RPG.needB(P.lvl)), MOSS, 38.0], ["JOB %d" % P.jlv, P.jxp / float(RPG.needJ(P.jlv)), TEAL, 50.0]]:
		_t(_body, Vector2(bx, o.y + (q[3] + 8) * u), q[0], 10, DIM)
		draw_rect(Rect2(bx + 40 * u, o.y + (q[3] + 2) * u, bw - 40 * u, 4 * u), PIT)
		draw_rect(Rect2(bx + 40 * u, o.y + (q[3] + 2) * u, (bw - 40 * u) * clampf(q[1], 0.0, 1.0), 4 * u), q[2])

	# ---- chips and the minimap, top right
	var mr := Rect2(W - (12 + 94) * u, 14 * u, 94 * u, 94 * u)
	_panel(mr, PIT, EDGE2, 10.0)
	var inner := Rect2(mr.position + Vector2(3, 3) * u, Vector2(88, 88) * u)
	G.Map.drawMini(G.time)
	G.Map.paintMini(self, inner, G.time)
	_hit("mini", mr, func(): G.RPG.open("map"))
	var cx := mr.position.x - 8 * u - 44 * u
	var dot: int = int(P.statPts) + int(P.skPts)
	for it in P.inv:
		if it.get("fresh", false): dot += 1
	for c in [["pause", "II", ""], ["potion", "", str(P.pots)], ["menu", "", str(dot) if dot > 0 else ""]]:
		var r := Rect2(cx, 14 * u, 40 * u, 40 * u)
		var faded: bool = c[0] == "potion" and P.pots <= 0
		_panel(r, Color(PANEL, 0.45 if faded else 1.0), EDGE2)
		var m := r.get_center()
		if c[0] == "pause":
			draw_rect(Rect2(m + Vector2(-5, -7) * u, Vector2(4, 14) * u), BONE); draw_rect(Rect2(m + Vector2(2, -7) * u, Vector2(4, 14) * u), BONE)
			_hit("pause", r, main.togglePause)
		elif c[0] == "potion":
			draw_colored_polygon(PackedVector2Array([m + Vector2(-2, -8) * u, m + Vector2(2, -8) * u, m + Vector2(2, -3) * u, m + Vector2(7, 6) * u, m + Vector2(5, 8) * u, m + Vector2(-5, 8) * u, m + Vector2(-7, 6) * u, m + Vector2(-2, -3) * u]), BLOOD)
			_hit("potion", r, func(): G.input.pressed["potion"] = true)
		else:
			draw_circle(m + Vector2(0, -4) * u, 3.5 * u, BONE)
			draw_colored_polygon(PackedVector2Array([m + Vector2(-7, 8) * u, m + Vector2(-5, 2) * u, m + Vector2(0, 0), m + Vector2(5, 2) * u, m + Vector2(7, 8) * u]), BONE)
			_hit("menu", r, func(): G.RPG.open())
		if c[2] != "":
			var br := Rect2(r.end + Vector2(-12, -12) * u, Vector2(17, 17) * u)
			draw_rect(br, EMBER)
			_t(_disp, Vector2(br.position.x, br.position.y + 13 * u), c[2], 12, Color("2a1804"), HORIZONTAL_ALIGNMENT_CENTER, br.size.x, false)
		cx -= 48 * u
	var ry := mr.end.y + 6 * u
	var rl := Rect2(mr.end.x - 88 * u, ry, 40 * u, 40 * u)
	var rr := Rect2(mr.end.x - 40 * u, ry, 40 * u, 40 * u)
	for q in [[rl, "rotL", 1.0], [rr, "rotR", -1.0]]:
		_panel(q[0], PANEL2 if I.held.get(q[1], false) else PANEL, EDGE2)
		var m: Vector2 = q[0].get_center()
		draw_arc(m, 6 * u, -PI * 0.5, PI if q[2] > 0 else -PI * 2.0, 14, BONE, 2 * u) if q[2] > 0 else draw_arc(m, 6 * u, -PI * 0.5, -PI * 2.0, 14, BONE, 2 * u)
		draw_colored_polygon(PackedVector2Array([m + Vector2(-9 * q[2], -1) * u, m + Vector2(-3 * q[2], -1) * u, m + Vector2(-6 * q[2], 4) * u]), BONE)
		_hit(q[1], q[0], null, q[1])
	var goal = G.Map.goal()
	if goal != null:
		var dx: float = goal.x - P.x
		var dz: float = goal.z - P.z
		# the arrow points where the goal lies on the screen
		var a: float = atan2(dx, -dz) + main.yaw
		var ac := Vector2(mr.end.x - 70 * u, ry + 56 * u)
		var up := Vector2(sin(a), -cos(a))
		var sd := Vector2(up.y, -up.x)
		draw_colored_polygon(PackedVector2Array([ac + up * 6 * u, ac - up * 4 * u + sd * 5 * u, ac - up * 4 * u - sd * 5 * u]), EMBER)
		_t(_disp, Vector2(mr.end.x - 60 * u, ry + 61 * u), "%d m" % roundi(G.hypot(dx, dz)), 13, EMBER)

	# ---- combo, callout, loot down the left
	if _combo_on:
		var k := 1.0 + 0.45 * (_combo_pop / 0.16)
		_t(_disp, Vector2(17, 136) * u, str(_combo_n), 46 * k, BLOOD, HORIZONTAL_ALIGNMENT_LEFT, -1, false)
		_t(_disp, Vector2(14, 133) * u, str(_combo_n), 46 * k, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, -1, false)
		_t(_body, Vector2(14, 150) * u, "H I T   C O M B O", 11, EMBER)
	if _call_t < 1.1:
		var f := _call_t / 1.1
		var a := f / 0.12 if f < 0.12 else (1.0 if f < 0.75 else 1.0 - (f - 0.75) / 0.25)
		var x := 14.0 * u - (14.0 * u * (1.0 - f / 0.12) if f < 0.12 else 0.0)
		var w := _tw(_disp, _call, 16) + 26 * u
		draw_rect(Rect2(x, 164 * u, w, 26 * u), Color(0.04, 0.08, 0.07, 0.85 * a))
		draw_rect(Rect2(x, 164 * u, 4 * u, 26 * u), Color(_call_col, a))
		_t(_disp, Vector2(x + 12 * u, 183 * u), _call, 16, Color(_call_col, a))
	var ly := 204.0 * u
	for l in _loot:
		var f: float = l.t / 3.6
		var a := f / 0.12 if f < 0.12 else (1.0 if f < 0.75 else 1.0 - (f - 0.75) / 0.25)
		var w := _tw(_disp, l.text, 14) + 26 * u
		draw_rect(Rect2(14 * u, ly, w, 22 * u), Color(0.04, 0.08, 0.07, 0.9 * a))
		draw_rect(Rect2(14 * u, ly, 4 * u, 22 * u), Color(l.col, a))
		_t(_disp, Vector2(26 * u, ly + 16 * u), l.text, 14, Color(l.col, a))
		ly += 26 * u

	# ---- toast, top centre
	if _toast_t < 3.4:
		var f := _toast_t / 3.4
		var a := f / 0.1 if f < 0.1 else (1.0 if f < 0.8 else 1.0 - (f - 0.8) / 0.2)
		var y := 118 * u + (8 * u * (1.0 - f / 0.1) if f < 0.1 else 0.0)
		_t(_disp, Vector2(0, y + 26 * u), _toast_a, 26, Color(BONE, a), HORIZONTAL_ALIGNMENT_CENTER, W)
		draw_rect(Rect2(W * 0.5 - 80 * u, y + 34 * u, 160 * u, 2 * u), Color(EMBER, a))
		_t(_body, Vector2(0, y + 54 * u), _toast_b, 14, Color(BONE, a), HORIZONTAL_ALIGNMENT_CENTER, W)

	# ---- the boss
	var b = G.Enemies.boss
	if _boss_on and not G.bossOn: _boss_on = false
	if _boss_on and b != null:
		var bwid := clampf(W - 600 * u, 220 * u, 520 * u)
		var f: float = maxf(0.0, b.hp / b.maxHp)
		_boss_lag = maxf(f, _boss_lag - get_process_delta_time() * 0.4)
		var by := 16.0 * u + (64 * u if W < 900 * u else 0.0)
		_t(_disp, Vector2(0, by + 16 * u), _boss_a, 17, BONE, HORIZONTAL_ALIGNMENT_CENTER, W)
		_t(_body, Vector2(0, by + 32 * u), _boss_b, 12, DIM, HORIZONTAL_ALIGNMENT_CENTER, W)
		_bar(Rect2(W * 0.5 - bwid * 0.5, by + 40 * u, bwid, 12 * u), f, [Color("ffe0a0"), Color("f09a3e"), Color("c8602a")], _boss_lag)

	# ---- prompt
	if main.promptText != null:
		var hint: bool = main.promptHint
		var txt: String = main.promptText
		var fs := 13.5 if hint else 16.0
		var kw := 0.0 if (I.touch or hint) else 30.0 * u
		var w := _tw(_disp, txt, fs) + 28 * u + kw
		var r := Rect2(W * 0.5 - w * 0.5, H * (0.62 if hint else 0.69) - 34 * u, w, 34 * u)
		_panel(r, Color(PANEL, 0.92), EDGE2 if hint else EMBER, 6.0)
		if kw > 0.0:
			draw_rect(Rect2(r.position + Vector2(10, 7) * u, Vector2(22, 20) * u), BONE)
			_t(_disp, Vector2(r.position.x + 10 * u, r.position.y + 23 * u), "E", 14, INK, HORIZONTAL_ALIGNMENT_CENTER, 22 * u, false)
		_t(_disp, Vector2(r.position.x + 14 * u + kw, r.position.y + 23 * u), txt, fs, BONE)
		if not hint: _hit("prompt", r, func(): G.input.pressed["use"] = true)

	# ---- skills
	var any := false
	for id in P.slots:
		if id != null and str(id) != "": any = true
	if any:
		var sx := W * 0.5 - (4 * 52 + 3 * 4) * u * 0.5
		var sy := H - (44 + 52) * u
		for i in 4:
			var id = P.slots[i]
			var s = RPG.sk(id) if (id != null and str(id) != "") else null
			var c := Vector2(sx + (i * 56 + 26) * u, sy + 26 * u)
			var col: Color = Color(str(RPG.col(id))) if s != null else EDGE
			var cd: float = maxf(0.0, P.cds.get(id, 0.0)) if s != null else 0.0
			var dry: bool = s != null and P.en < s.act.cost
			if s != null and cd <= 0.0 and _sk_cd[i]: _sk_ready[i] = 0.5
			_sk_cd[i] = cd > 0.0
			var al := 0.3 if s == null else 1.0
			_diamond(c, 26 * u, Color("4b4e46") if I.held.get("k%d" % (i + 1), false) else Color(0.04, 0.08, 0.07, al), Color(BLOOD if dry else col, al))
			if _sk_ready[i] > 0.0:
				draw_arc(c, (20 + 20 * (1.0 - _sk_ready[i] / 0.5)) * u, 0, TAU, 24, Color(col, _sk_ready[i] / 0.5), 2 * u)
			if s != null:
				var ic := Color(col, 0.3 if (dry or cd > 0.05) else 1.0)
				RPG.drawSkill(self, id, c - Vector2(12, 12) * u, 24 * u, ic)
				if cd > 0.0:
					var f: float = cd / (s.act.cd * P.cdMul)
					draw_arc(c, 11 * u, -PI * 0.75, -PI * 0.75 + TAU * clampf(f, 0.0, 1.0), 24, Color(0.02, 0.04, 0.035, 0.8), 14 * u)
				if cd > 0.05:
					_t(_disp, Vector2(c.x - 26 * u, c.y + 6 * u), str(ceili(cd)), 17, BONE, HORIZONTAL_ALIGNMENT_CENTER, 52 * u)
			var lr := Rect2(c.x - 8 * u, c.y + 22 * u, 16 * u, 13 * u)
			draw_rect(lr, PIT); draw_rect(lr, EDGE2, false, 1.0)
			_t(_disp, Vector2(lr.position.x, lr.position.y + 10.5 * u), str(i + 1), 11, BONE, HORIZONTAL_ALIGNMENT_CENTER, 16 * u, false)
			_hit("sk", Rect2(c - Vector2(26, 26) * u, Vector2(52, 52) * u), null, "k%d" % (i + 1))

	# ---- keys, or the thumb controls
	if not I.touch:
		if _keys_t < 26.8:
			var a := 1.0 if _keys_t < 26.0 else 1.0 - (_keys_t - 26.0) / 0.8
			var keys := [["WASD", "Move"], ["J", "Attack"], ["K", "Launch"], ["L", "Fire"], ["Space", "Dash"], ["Q", "Ultimate"], ["1-4", "Skills"], ["Tab", "Lock"], ["C", "Menu"], ["M", "Map"], ["R", "Run"], ["Z X", "Turn view"], ["+ -", "Zoom"], ["E", "Use"], ["F", "Potion"]]
			var tot := 0.0
			for kk in keys: tot += _tw(_disp, kk[0], 11) + _tw(_body, kk[1], 12.5) + 22 * u
			var x := W * 0.5 - tot * 0.5
			var y := H - 14 * u
			for kk in keys:
				var w1 := _tw(_disp, kk[0], 11) + 8 * u
				draw_rect(Rect2(x, y - 13 * u, w1, 17 * u), Color(PANEL2, a)); draw_rect(Rect2(x, y - 13 * u, w1, 17 * u), Color(EDGE2, a), false, 1.0)
				_t(_disp, Vector2(x + 4 * u, y), kk[0], 11, Color(BONE, a), HORIZONTAL_ALIGNMENT_LEFT, -1, false)
				_t(_body, Vector2(x + w1 + 4 * u, y), kk[1], 12.5, Color(DIM, a))
				x += w1 + _tw(_body, kk[1], 12.5) + 14 * u
	else:
		var S: Dictionary = I.stick
		if S.on:
			var sc := Vector2(S.ox, S.oy)
			draw_circle(sc, 56 * u, Color(0.04, 0.08, 0.07, 0.35))
			draw_arc(sc, 56 * u, 0, TAU, 40, TEAL if P.running else Color(0.94, 0.91, 0.82, 0.3), 2 * u, true)
			draw_circle(sc + Vector2(S.x, S.y) * 46 * u, 25 * u, Color(0.47, 0.9, 0.82, 0.6) if P.running else Color(0.94, 0.91, 0.82, 0.5))
		# the button cluster: a 232 x 200 box in the bottom right corner, each button by its right and bottom edge
		var bo := Vector2(W - 10 * u, H - 14 * u)
		var at := func(right: float, bottom: float, w: float, h: float) -> Vector2: return bo - Vector2(right + w * 0.5, bottom + h * 0.5) * u
		var link: int = 2 if P.counterT > 0.0 else (1 if P.linkN > 0 else 0)
		_round_btn(at.call(0, 0, 96, 96), 96, "ATK", ["", "LINK", "RIPOSTE"][link], "atk", [BONE, EMBER, Color.WHITE][link], 20, 1.0, [BONE, EMBER, Color.WHITE][link])
		_round_btn(at.call(104, 0, 66, 66), 66, "DASH", "STILL: PARRY", "dash")
		_round_btn(at.call(86, 76, 66, 66), 66, "LAUNCH", "AIR: SLAM", "heavy", Color(0.94, 0.91, 0.82, 0.34), 12)
		_round_btn(at.call(6, 106, 66, 66), 66, "FIRE", "HOLD: BEAM", "shoot", TEAL)
		var ur: bool = P.ult >= 100
		_round_btn(at.call(160, 106, 58, 58), 58, "ULT", "", "ult", EMBER if ur else Color(0.94, 0.91, 0.82, 0.34), 14, 1.0 if ur else 0.45, EMBER if ur else BONE)
		if not ur:
			var uc: Vector2 = at.call(160, 106, 58, 58)
			draw_arc(uc, 25 * u, -PI * 0.5, -PI * 0.5 + TAU * P.ult / 100.0, 32, Color(EMBER, 0.55), 5 * u)
		_round_btn(at.call(78, 150, 46, 46), 46, "LOCK", "", "lock", EMBER if P.lock != null else Color(0.94, 0.91, 0.82, 0.34), 11, 1.0, EMBER if P.lock != null else BONE)
		var rc: Vector2 = at.call(178, 0, 52, 40)
		var rrun := Rect2(rc - Vector2(26, 20) * u, Vector2(52, 40) * u)
		draw_rect(rrun, Color(0.94, 0.91, 0.82, 0.3) if I.held.get("run", false) else Color(0.04, 0.08, 0.07, 0.6))
		draw_rect(rrun, TEAL if I.held.get("run", false) else Color(0.94, 0.91, 0.82, 0.34), false, 2 * u)
		_t(_disp, Vector2(rrun.position.x, rc.y + 4 * u), "RUN", 11, BONE, HORIZONTAL_ALIGNMENT_CENTER, 52 * u)
		_hit("run", rrun, null, "run")
		var pc: Vector2 = at.call(178, 44, 52, 52)
		var pa := 0.4 if P.pots <= 0 else 1.0
		draw_circle(pc, 26 * u, Color(0.04, 0.08, 0.07, 0.6 * pa))
		draw_arc(pc, 26 * u, 0, TAU, 32, Color(BLOOD, 0.7 * pa), 2 * u, true)
		draw_colored_polygon(PackedVector2Array([pc + Vector2(-2, -14) * u, pc + Vector2(2, -14) * u, pc + Vector2(2, -9) * u, pc + Vector2(7, 0) * u, pc + Vector2(5, 2) * u, pc + Vector2(-5, 2) * u, pc + Vector2(-7, 0) * u, pc + Vector2(-2, -9) * u]), Color(BLOOD, pa))
		_t(_disp, Vector2(pc.x - 26 * u, pc.y + 17 * u), str(P.pots), 15, Color(BONE, pa), HORIZONTAL_ALIGNMENT_CENTER, 52 * u)
		_hit("pot", Rect2(pc - Vector2(26, 26) * u, Vector2(52, 52) * u), func(): G.input.pressed["potion"] = true)

	if _ovl.pause: _draw_pause()
	elif _ovl.dead: _draw_dead()
	elif _ovl.win: _draw_win()


# ---------------------------------------------------------------- the cards
func _card(w: float, h: float) -> Rect2:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.05, 0.04, 0.62))
	var cw := minf(size.x - 24 * _u, w * _u)
	var chh := minf(size.y - 24 * _u, h * _u)
	var r := Rect2((size.x - cw) * 0.5, (size.y - chh) * 0.5, cw, chh)
	_panel(r, Color(PANEL, 0.96), EDGE, 12.0)
	return r


func _wrap(font: Font, pos: Vector2, w: float, s: String, px: float, col: Color) -> float:
	var fs := maxi(1, int(px * _u))
	draw_multiline_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, w, fs, -1, col)
	return font.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y


func _diff_label() -> String:
	return "Difficulty: " + G.DIFF[G.diff].n


func _cyc_diff() -> void:
	G.diff = (G.diff + 1) % 3
	G.Audio.sfx("ui")


func _draw_title() -> void:
	var u := _u
	var touch: bool = G.input.touch
	var r := _card(620, 560)
	var x := r.position.x + 24 * u
	var w := r.size.x - 48 * u
	var y := r.position.y + 36 * u
	_t(_body, Vector2(x, y), "CHAPTER 1 · THE FOREST · GODOT BUILD", 12, EMBER)
	y += 44 * u
	_t(_disp, Vector2(x, y), "VERDANT", 44, BONE)
	_t(_disp, Vector2(x + _tw(_disp, "VERDANT ", 44), y), "VALE", 44, EMBER)
	y += 26 * u
	y += _wrap(_body, Vector2(x, y), w, "Leave Lumenford by the north gate, cross the river, cut through the deep wood and bring down the Briarwarden. Chain your slashes, launch enemies skyward, keep the combo alive in the air and finish with your ultimate.", 14.5, BONE) + 8 * u
	var rows := [["Left thumb", "Drag anywhere to move"], ["ATK", "Tap again and again for a four-hit combo"], ["LAUNCH", "Knock an enemy up, keep attacking in the air, press again to slam down"], ["FIRE", "Tap to shoot, hold to charge a beam. A shot marks its target: ATK then flies you to it"], ["DASH", "With a direction, a dodge. Standing still, a parry: time it and strike back"], ["LOCK", "Lock on to a target. Tap again to switch"], ["Minimap", "Tap it to open the map and fast travel"]]
	if not touch:
		rows = [["WASD", "Move"], ["J / Left click", "Attack. Keep pressing for a four-hit combo"], ["K / Shift", "Launch an enemy, attack in the air, press again to slam down"], ["L / Right click", "Fire. Hold to charge a beam. A shot marks its target: attack to fly to it"], ["Space", "Dash while moving. Standing still, a parry"], ["Q · E · F", "Ultimate · interact · potion"], ["1–4 · Tab", "Skills · lock on"], ["C · M", "Character menu · map"]]
	for q in rows:
		_t(_disp, Vector2(x, y + 13 * u), q[0], 13, EMBER)
		y += maxf(18 * u, _wrap(_body, Vector2(x + 112 * u, y + 13 * u), w - 112 * u, q[1], 13.5, DIM)) + 3 * u
	y += 10 * u
	var bx := x
	var has: bool = G.save.get("has", false)
	var labels := [["New game" if has else "Start", func(): main.begin(false), false]]
	if has: labels.append(["Continue", func(): main.begin(true), true])
	labels.append([_diff_label(), _cyc_diff, true])
	for q in labels:
		var bw := _tw(_disp, q[0], 18) + 44 * u
		if bx + bw > x + w:
			bx = x; y += 50 * u
		_button(Rect2(bx, y, bw, 42 * u), q[0], q[1], q[2])
		bx += bw + 8 * u
	y += 62 * u
	_t(_body, Vector2(x, y), ("Saved game found · level %d" % int(G.save.lvl)) if has else "Your progress saves on this device whenever you rest at a shrine.", 13, DIM)


func _draw_pause() -> void:
	var u := _u
	var r := _card(460, 300)
	var x := r.position.x + 24 * u
	var y := r.position.y + 44 * u
	_t(_disp, Vector2(x, y), "PAUSED", 28, BONE)
	y += 20 * u
	var bx := x
	for q in [["Resume", main.togglePause, false], ["Sound: " + ("On" if G.Audio.on else "Off"), func(): G.Audio.setOn(not G.Audio.on), true], [_diff_label(), _cyc_diff, true]]:
		var bw := _tw(_disp, q[0], 18) + 44 * u
		if bx + bw > r.end.x - 24 * u:
			bx = x; y += 50 * u
		_button(Rect2(bx, y, bw, 42 * u), q[0], q[1], q[2])
		bx += bw + 8 * u
	y += 66 * u
	y += _wrap(_body, Vector2(x, y), r.size.x - 48 * u, "A new difficulty applies to enemies that return after you rest at a shrine.", 13, DIM) + 6 * u
	_button(Rect2(x, y, _tw(_disp, "Return to the last shrine", 18) + 44 * u, 42 * u), "Return to the last shrine", func(): show_ovl("pause", false); main.respawn(), true)


func _draw_dead() -> void:
	var u := _u
	var r := _card(480, 220)
	var x := r.position.x + 24 * u
	var y := r.position.y + 46 * u
	_t(_disp, Vector2(x, y), "YOU FELL IN THE FOREST", 24, BONE)
	y += 22 * u
	y += _wrap(_body, Vector2(x, y), r.size.x - 48 * u, "Your levels, skills and gear are safe. The enemies return when you wake at the shrine.", 14, DIM) + 10 * u
	_button(Rect2(x, y, _tw(_disp, "Wake at the last shrine", 18) + 44 * u, 42 * u), "Wake at the last shrine", func(): show_ovl("dead", false); main.respawn())


func _draw_win() -> void:
	var u := _u
	var P = G.Player
	var r := _card(520, 280)
	var x := r.position.x + 24 * u
	var y := r.position.y + 36 * u
	_t(_body, Vector2(x, y), "CHAPTER 1 COMPLETE", 12, EMBER)
	y += 36 * u
	_t(_disp, Vector2(x, y), "THE BRIARWARDEN HAS FALLEN", 24, BONE)
	y += 34 * u
	_t(_body, Vector2(x, y), "Time  %d:%02d      Level  %d      Best combo  %d" % [int(G.playTime / 60.0), int(fmod(G.playTime, 60.0)), P.lvl, P.maxCombo], 15, BONE)
	y += 26 * u
	_button(Rect2(x, y, _tw(_disp, "Keep exploring", 18) + 44 * u, 42 * u), "Keep exploring", func(): show_ovl("win", false); G.state = "play")
