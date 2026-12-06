class_name RpgMenu extends Control
## The character menu: four tabs (Stats, Skills, Gear, Map) that show and edit everything Rpg keeps.
## Every button carries an action name and a value, exactly as the prototype's data-a / data-v did, and
## click(a, v) does what that button does. The whole card is rebuilt after every click.
## It is laid out for a screen 720 units tall and scaled to the real one.

signal map_shown(canvas)

const BG := Color(0.07, 0.06, 0.08, 0.94)
const INK := Color(0.96, 0.92, 0.82)
const GOLD := Color(0.95, 0.72, 0.28)
const DIM := Color(0.96, 0.92, 0.82, 0.62)
const MUTE := Color(0.96, 0.92, 0.82, 0.36)
const EDGE := Color(0.96, 0.92, 0.82, 0.16)
const PANEL := Color(0.13, 0.11, 0.14, 0.96)
const PIT := Color(0.03, 0.03, 0.04, 0.9)
const GREEN := Color(0.48, 0.84, 0.44)
const RED := Color(1.0, 0.42, 0.35)
const TEAL := Color(0.35, 0.91, 0.85)
const LOCKC := Color(0.36, 0.44, 0.4)
const CLEAR := Color(0, 0, 0, 0)

const TABS := [["stat", "Stats"], ["skill", "Skills"], ["gear", "Gear"], ["map", "Map"]]
const COLX := [17, 50, 83]
const ROWY := {4: [12, 37, 62, 87], 3: [17, 50, 83]}
## a phone held sideways has width to spare and no height: there the tree runs left to right, tiers across and branches down
const WIDEX := {4: [11, 37, 63, 89], 3: [15, 50, 85]}
const WIDEY := [15, 48, 81]
const X_ICON := "M6 6l12 12M18 6L6 18"
const CHECK_ICON := "M5 12l5 5 9-10"
const UP_ICON := "M12 6l7 12H5z"
const YOU_ICON := "M12 3l6 17-6-4-6 4z"

var scrollSel := false
var tab := "skill"
var path := "blade"
var selSk = null
var selAt := 0
var selIt = null
var selEq = null
var armed = null
var popId = null
var selShrine = null

## The Map tab's empty square: G.Map.drawFull(mapCanvas) is called (and map_shown emitted) each time the tab is drawn.
## Its width is the world's SX metres and its height SZ; place labels, shrines and markers are laid over it here.
var mapCanvas: Control = null

var _btns := {}
var _focus := ""
var _scrollBox: ScrollContainer = null
var _shownTab := ""
var _dirty := false
var _wide := false
var _rows := 3


## A line icon from Rpg.ICON.
class Ico extends Control:
	var d := ""
	var col := Color.WHITE
	var w := 2.0
	func _init(p: String, px: float, c: Color, width := 2.0) -> void:
		d = p; col = c; w = width
		custom_minimum_size = Vector2(px, px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _draw() -> void:
		var s := minf(size.x, size.y)
		Rpg.drawIcon(self, d, (size - Vector2(s, s)) / 2.0, s, col, w)


## A skill node's emblem: a ring for a passive, a diamond for an active skill, with its small marks.
class Shape extends Control:
	var d := ""
	var icol := Color.WHITE
	var edge := Color.WHITE
	var fill := Color.BLACK
	var diamond := false
	var bw := 2.0
	var sel := false
	var rkText := ""
	var check := false
	var lock := false
	var plus := false
	var slot := -1
	var ipx := 24.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	func _outline(c: Vector2, r: float, colr: Color, width: float, fillc = null) -> void:
		if diamond:
			var q := r * 1.13
			var pts := PackedVector2Array([c + Vector2(0, -q), c + Vector2(q, 0), c + Vector2(0, q), c + Vector2(-q, 0)])
			if fillc != null:
				draw_colored_polygon(pts, fillc)
			pts.append(pts[0])
			draw_polyline(pts, colr, width, true)
		else:
			if fillc != null:
				draw_circle(c, r, fillc)
			draw_arc(c, r, 0.0, TAU, 40, colr, width, true)
	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0 - 8.0
		_outline(c, r, edge, bw, fill)
		if sel:
			_outline(c, r + 5.0, Color.WHITE, 2.0)
		Rpg.drawIcon(self, d, c - Vector2(ipx, ipx) / 2.0, ipx, icol)
		var f := get_theme_default_font()
		if lock:
			draw_rect(Rect2(size.x - 17, size.y - 17, 16, 16), Color(0.03, 0.03, 0.04, 0.95))
			Rpg.drawIcon(self, Rpg.ICON["lock"], Vector2(size.x - 14.5, size.y - 14.5), 11.0, Color(0.66, 0.7, 0.64), 2.6)
		elif check:
			draw_rect(Rect2(size.x - 17, size.y - 17, 16, 16), Color(0.03, 0.03, 0.04, 0.95))
			Rpg.drawIcon(self, "M5 12l5 5 9-10", Vector2(size.x - 15, size.y - 15), 12.0, Color.WHITE, 3.0)
		elif rkText != "":
			var tw := f.get_string_size(rkText, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_rect(Rect2(size.x - tw - 6, size.y - 15, tw + 6, 15), Color(0.03, 0.03, 0.04, 0.95))
			draw_string(f, Vector2(size.x - tw - 3, size.y - 3), rkText, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.96, 0.92, 0.82))
		if plus:
			draw_rect(Rect2(size.x - 15, 0, 15, 15), Color(0.95, 0.72, 0.28))
			draw_string(f, Vector2(size.x - 12, 13), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.16, 0.09, 0.02))
		if slot >= 0:
			draw_rect(Rect2(0, 0, 14, 15), Color(0.96, 0.92, 0.82))
			draw_string(f, Vector2(3, 12), str(slot + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.07, 0.06, 0.08))


## Children carrying a "pct" meta (Vector2, 0..100) are centred on that point of the layer; `lines` are
## polylines in the same units, drawn underneath.
class PctLayer extends Control:
	var lines: Array = []
	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED or what == NOTIFICATION_READY:
			lay()
	func lay() -> void:
		for c in get_children():
			if c is Control and c.has_meta("pct"):
				var p: Vector2 = c.get_meta("pct")
				var ms: Vector2 = c.get_combined_minimum_size()
				c.size = ms
				c.position = Vector2(p.x / 100.0 * size.x, p.y / 100.0 * size.y) - ms / 2.0 + c.get_meta("off", Vector2.ZERO)
				c.pivot_offset = ms / 2.0
		queue_redraw()
	func _draw() -> void:
		for l in lines:
			var pts := PackedVector2Array()
			for q in l.pts:
				pts.append(Vector2(q.x / 100.0 * size.x, q.y / 100.0 * size.y))
			draw_polyline(pts, l.col, l.w)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	get_viewport().size_changed.connect(func() -> void:
		if G.state == "menu":
			_queue())


func open(t = "") -> void:
	var P = G.Player
	if G.state != "play" or P.dead or P.st == "ult":
		return
	if t:
		tab = t
	armed = null
	G.state = "menu"
	visible = true
	_focus = "tab:" + tab
	_clearInput()
	render()

func close() -> void:
	visible = false
	if G.state == "menu":
		G.state = "play"
	_clearInput()
	for i in G.Player.inv:
		i["fresh"] = false

func _clearInput() -> void:
	if G.input != null and G.input.has_method("clear"):
		G.input.clear()

func _sfx(n: String) -> void:
	if G.Audio != null:
		G.Audio.sfx(n)

func _queue() -> void:
	if not _dirty:
		_dirty = true
		render.call_deferred()


# ---------- small builders ----------

func _lbl(text, fs := 15, c := INK, wrap := false) -> Label:
	var l := Label.new()
	l.text = str(text)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", c)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.custom_minimum_size.x = 80
	return l

## A one-line label that is cut short with an ellipsis instead of widening its button.
func _clip(text, fs := 15, c := INK) -> Label:
	var l := _lbl(text, fs, c)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

func _sb(bg: Color, border := EDGE, bw := 2, pad := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(3)
	s.set_content_margin_all(pad)
	return s

func _skin(b: Button, bg: Color, border := EDGE, bw := 2, pad := 8) -> void:
	b.add_theme_stylebox_override("normal", _sb(bg, border, bw, pad))
	b.add_theme_stylebox_override("hover", _sb(bg.lightened(0.08), border, bw, pad))
	b.add_theme_stylebox_override("pressed", _sb(bg.darkened(0.2), border, bw, pad))
	var dis := _sb(Color(bg.r, bg.g, bg.b, bg.a * 0.6), Color(border.r, border.g, border.b, border.a * 0.5), bw, pad)
	b.add_theme_stylebox_override("disabled", dis)
	var fo := _sb(CLEAR, Color.WHITE, 2, pad)
	fo.draw_center = false
	fo.expand_margin_left = 3; fo.expand_margin_right = 3; fo.expand_margin_top = 3; fo.expand_margin_bottom = 3
	b.add_theme_stylebox_override("focus", fo)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_color_override("font_focus_color", INK)
	b.add_theme_color_override("font_disabled_color", MUTE)

func _act(b: BaseButton, a: String, v = null) -> void:
	var key := a + ":" + str(v)
	b.set_meta("key", key)
	_btns[key] = b
	b.pressed.connect(click.bind(a, v))

func _btn(text: String, a: String, v = null, disabled := false, fs := 15, gold := false) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.add_theme_font_size_override("font_size", fs)
	b.custom_minimum_size = Vector2(44, 44)
	_skin(b, Color(0.3, 0.2, 0.07, 0.95) if gold else PANEL, GOLD if gold else EDGE)
	_act(b, a, v)
	return b

## A button whose face is a row or column of other things. Its content box is the "box" meta.
func _rich(a: String, v, minsz: Vector2, vertical := false, sep := 8, pad := 8) -> Button:
	var b := Button.new()
	b.custom_minimum_size = minsz
	_act(b, a, v)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, pad)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: BoxContainer = _box(vertical, sep)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	m.add_child(box)
	b.add_child(m)
	b.set_meta("box", box)
	return b

func _box(vertical: bool, sep := 8) -> BoxContainer:
	var b: BoxContainer = VBoxContainer.new() if vertical else HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

func _pane(parent: Node, minw := 0.0, expand := true, bg := PANEL) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(bg, EDGE, 2, 12))
	p.custom_minimum_size.x = minw
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if expand:
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	parent.add_child(p)
	return v

func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _rect(c: Color, sz: Vector2) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.custom_minimum_size = sz
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return r

func _chip(text: String, bg: Color, fg: Color, fs := 12) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(bg, CLEAR, 0, 4))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_child(_lbl(text, fs, fg))
	return p

func ptsBar(n, label: String, sub: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(PIT, GOLD if n else EDGE, 2, 8))
	var h := _box(false, 12)
	h.add_child(_lbl(str(int(n)), 34, GOLD if n else DIM))
	var v := _box(true, 0)
	v.add_child(_lbl(label, 14, INK))
	v.add_child(_lbl(sub, 12, DIM))
	h.add_child(v)
	p.add_child(h)
	return p


# ---------- Stats ----------

func statTab() -> Control:
	var P = G.Player
	var RPG = G.RPG
	var wrap := _box(false, 12)
	var left := _pane(wrap, 0.0)
	left.get_parent().size_flags_stretch_ratio = 1.5
	left.add_child(ptsBar(P.statPts, "STAT POINTS", "Base level " + str(int(P.lvl)) + " · 3 per level"))
	for t in RPG.STATS:
		var base: int = P.stats[t.k]
		var bonus: int = P.eff[t.k] - base
		var rowp := PanelContainer.new()
		rowp.add_theme_stylebox_override("panel", _sb(PIT, EDGE, 2, 7))
		var row := _box(false, 10)
		var ab := _lbl(t.n, 18, GOLD)
		ab.custom_minimum_size.x = 48
		row.add_child(ab)
		var tx := _box(true, 0)
		tx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tx.add_child(_lbl(t.full, 16, INK))
		tx.add_child(_lbl(t.d, 12, DIM, true))
		row.add_child(tx)
		row.add_child(_lbl(str(base), 22, INK))
		if bonus:
			row.add_child(_lbl("+" + str(bonus), 14, GREEN))
		var plus := _btn("+", "stat", t.k, not P.statPts, 22, true)
		plus.tooltip_text = "Raise " + t.full
		row.add_child(plus)
		rowp.add_child(row)
		left.add_child(rowp)
	var rows := [["Sword attack", str(int(round(P.atk * P.swordMul)))], ["Ember power", str(int(round(P.matk * P.gauntMul)))], ["Max HP", str(int(P.maxHp))], ["Defense", str(int(round(P.def)))], ["Max energy", str(int(P.maxEn))],
		["Crit chance", "%.1f%%" % (P.crit * 100.0)], ["Crit damage", str(int(round(P.critDmg * 100.0))) + "%"], ["Attack speed", str(int(round(P.aspd * 100.0))) + "%"], ["Move speed", str(int(round(P.moveMul * 100.0))) + "%"], ["Cooldowns", str(int(round(P.cdMul * 100.0))) + "%"]]
	var sheet := _pane(wrap, 320.0)
	sheet.add_child(_lbl("Combat sheet", 18, GOLD))
	for r in rows:
		var h := _box(false, 8)
		var dt := _lbl(r[0], 15, DIM)
		dt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(dt)
		h.add_child(_lbl(r[1], 16, INK))
		sheet.add_child(h)
		sheet.add_child(_rect(EDGE, Vector2(0, 1)))
	sheet.add_child(_lbl("Stats come from your points and from the bonuses on your gear (shown in green).", 12, DIM, true))
	return wrap


# ---------- Skills ----------

func wideTree() -> bool:
	var vp := get_viewport_rect().size
	return vp.y <= 480.0 and vp.x >= 720.0

func _px(q: Array) -> float:
	return WIDEX[_rows][q[1]] if _wide else COLX[q[0]]

func _py(q: Array) -> float:
	return WIDEY[q[0]] if _wide else ROWY[_rows][q[1]]

func nodeBtn(k: Dictionary, x: float, y: float) -> Button:
	var P = G.Player
	var RPG = G.RPG
	var rk: int = RPG.rank(k.id)
	var ok: bool = RPG.can(k)
	var isOpen: bool = ok and rk < k.max and P.skPts > 0
	var slot: int = P.slots.find(k.id) if k.has("act") else -1
	var pc := Color(RPG.BRC[k.br])
	var b := _rich("sk", k.id, Vector2(124, 82), true, 2, 2)
	_skin(b, CLEAR, CLEAR, 0, 2)
	b.tooltip_text = k.n + ", rank " + str(rk) + " of " + str(k.max) + ("" if ok else ", locked")
	var sh := Shape.new()
	sh.custom_minimum_size = Vector2(56, 56)
	sh.d = RPG.ICON[k.id]
	sh.icol = Color.WHITE if rk else (pc if ok else LOCKC)
	sh.diamond = k.has("act")
	sh.fill = PIT.lerp(pc, 0.42) if rk else PIT
	sh.fill.a = 1.0
	sh.edge = Color(1.0, 0.95, 0.77) if rk >= k.max else (pc if ok else MUTE)
	sh.bw = 3.0 if rk else 2.0
	if isOpen and not rk:
		sh.edge = GOLD.lerp(pc, 0.5)
	sh.sel = selSk == k.id
	if ok:
		if k.max > 1:
			sh.rkText = str(rk) + "/" + str(k.max)
		elif rk:
			sh.check = true
	else:
		sh.lock = true
	sh.plus = isOpen
	sh.slot = slot
	if popId == k.id:
		sh.ipx = 28.0
	var box: BoxContainer = b.get_meta("box")
	box.add_child(sh)
	var nm := _lbl(k.n, 13, INK if ok else MUTE)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(nm)
	b.set_meta("pct", Vector2(x, y))
	b.set_meta("off", Vector2(0, 12))
	return b

func skillTab() -> Control:
	var P = G.Player
	var RPG = G.RPG
	var skBy: Dictionary = RPG.skBy
	if selSk == null or (skBy[selSk].br != path and not (skBy[selSk].has("fuse") and skBy[selSk].fuse.has(path))):
		var L0: Dictionary = RPG.LAY[path]
		var f = null
		for s0 in RPG.SKILLS:
			if L0.has(s0.id) and RPG.can(s0) and RPG.rank(s0.id) < s0.max:
				f = s0
				break
		if f == null:
			for s0 in RPG.SKILLS:
				if L0.has(s0.id):
					f = s0
					break
		selSk = f.id
	var pc := Color(RPG.BRC[path])
	var pp: Dictionary = RPG.pathBy[path]
	var L: Dictionary = RPG.LAY[path]
	_rows = 4 if path == "blade" else 3
	var total: int = RPG.totalRanks()
	var wrap := _box(false, 12)

	# side: points, loadout, the three paths
	var side := _pane(wrap, 236.0, false)
	side.add_child(ptsBar(P.skPts, "SKILL POINTS", "Job level " + str(int(P.jlv))))
	side.add_child(_lbl("Loadout", 12, DIM))
	var loadout := _box(false, 8)
	for i in 4:
		var id = P.slots[i]
		var lb := _rich("slot", i, Vector2(46, 46), false, 0, 2)
		_skin(lb, PANEL.lerp(Color.WHITE, 0.08) if (id and id == selSk) else PIT, Color(RPG.col(id)) if id else EDGE, 2, 2)
		lb.tooltip_text = "Slot " + str(i + 1) + ((": " + skBy[id].n) if id else ", empty")
		if id:
			lb.get_meta("box").add_child(Ico.new(RPG.ICON[id], 22, Color(RPG.col(id))))
		var num := _lbl(str(i + 1), 10, INK)
		num.position = Vector2(3, 0)
		lb.add_child(num)
		loadout.add_child(lb)
	side.add_child(loadout)
	for p in RPG.PATHS:
		var sp: int = RPG.spent(p.k)
		var pcol := Color(RPG.BRC[p.k])
		var on: bool = p.k == path
		var pb := _rich("path", p.k, Vector2(0, 52), false, 10, 8)
		_skin(pb, PANEL.lerp(pcol, 0.16) if on else PIT, pcol if on else EDGE)
		var pbox: BoxContainer = pb.get_meta("box")
		pbox.alignment = BoxContainer.ALIGNMENT_BEGIN
		pbox.add_child(Ico.new(RPG.ICON[p.ico], 22, pcol))
		var pv := _box(true, 0)
		pv.add_child(_lbl(p.n, 16, pcol if on else INK))
		pv.add_child(_lbl(str(sp) + " pt" + ("" if sp == 1 else "s"), 11, DIM))
		pbox.add_child(pv)
		side.add_child(pb)

	# main: this path's tree and the fusions it takes part in
	var main := _pane(wrap, 0.0)
	var head := _box(false, 8)
	var hv := _box(true, 0)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_child(_lbl(pp.full, 18, pc))
	hv.add_child(_lbl(pp.t, 12, DIM))
	head.add_child(hv)
	if total:
		head.add_child(_btn("Refund all points?" if armed == "respec" else "Reset", "respec", null, false, 13))
	main.add_child(head)
	var tree := PctLayer.new()
	tree.custom_minimum_size = Vector2(400, _rows * 92)
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wide = wideTree()
	for k in RPG.SKILLS:
		if not L.has(k.id) or not k.has("req"):
			continue
		var a: Array = L[k.req[0]]
		var b: Array = L[k.id]
		var x1 := _px(a); var y1 := _py(a); var x2 := _px(b); var y2 := _py(b)
		var lit: bool = RPG.rank(k.req[0]) >= k.req[1]
		var pts: Array
		if _wide:
			pts = [Vector2(x1, y1), Vector2((x1 + x2) / 2.0, y1), Vector2((x1 + x2) / 2.0, y2), Vector2(x2, y2)]
		else:
			pts = [Vector2(x1, y1), Vector2(x1, (y1 + y2) / 2.0 + 3.0), Vector2(x2, (y1 + y2) / 2.0 + 3.0), Vector2(x2, y2)]
		tree.lines.append({"pts": pts, "col": pc if lit else EDGE, "w": 3.0 if lit else 2.0})
	var selNode: Control = null
	for k in RPG.SKILLS:
		if L.has(k.id):
			var nb := nodeBtn(k, _px(L[k.id]), _py(L[k.id]))
			tree.add_child(nb)
			if selSk == k.id:
				selNode = nb
	main.add_child(tree)
	main.add_child(_lbl("Fusions · " + str(RPG.FUSE_PTS) + " points in both paths", 12, DIM))
	var fz := _box(false, 8)
	for k in RPG.SKILLS:
		if not (k.has("fuse") and k.fuse.has(path)):
			continue
		var rk0: int = RPG.rank(k.id)
		var ok0: bool = RPG.can(k)
		var ca := Color(RPG.BRC[k.fuse[0]])
		var cb := Color(RPG.BRC[k.fuse[1]])
		var fb := _rich("sk", k.id, Vector2(0, 52), false, 8, 8)
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var edge := Color.WHITE if selSk == k.id else (Color(1.0, 0.95, 0.77) if rk0 else (GOLD if (ok0 and P.skPts) else EDGE))
		_skin(fb, PIT.lerp(ca.lerp(cb, 0.5), 0.3) if rk0 else PIT, edge)
		var fbox: BoxContainer = fb.get_meta("box")
		fbox.alignment = BoxContainer.ALIGNMENT_BEGIN
		fbox.add_child(Ico.new(RPG.FUSE, 22, Color.WHITE if rk0 else Color("#ffe9b0")))
		var fv := _box(true, 4)
		fv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fv.alignment = BoxContainer.ALIGNMENT_CENTER
		fv.add_child(_clip(k.n, 14, INK if ok0 else DIM))
		var mt := _box(false, 4)
		for br in k.fuse:
			var bar := ProgressBar.new()
			bar.show_percentage = false
			bar.max_value = 100.0
			bar.value = minf(100.0, float(RPG.spent(br)) / RPG.FUSE_PTS * 100.0)
			bar.custom_minimum_size = Vector2(30, 5)
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.add_theme_stylebox_override("background", _sb(EDGE, CLEAR, 0, 0))
			bar.add_theme_stylebox_override("fill", _sb(Color(RPG.BRC[br]), CLEAR, 0, 0))
			mt.add_child(bar)
		fv.add_child(mt)
		fbox.add_child(fv)
		if rk0:
			fbox.add_child(_lbl("ON", 11, Color(1.0, 0.95, 0.77)))
		fz.add_child(fb)
		if selSk == k.id:
			selNode = fb
	main.add_child(fz)

	# detail: the chosen node
	var s: Dictionary = skBy[selSk]
	var rk: int = RPG.rank(s.id)
	var ok: bool = RPG.can(s)
	var c := Color(RPG.col(s.id))
	var why := ""
	if s.has("req") and RPG.rank(s.req[0]) < s.req[1]:
		why = "Needs " + skBy[s.req[0]].n + " at rank " + str(s.req[1]) + "."
	elif s.has("fuse") and not ok:
		var parts: Array = []
		for br in s.fuse:
			parts.append(RPG.pathBy[br].n + " " + str(mini(RPG.FUSE_PTS, RPG.spent(br))) + "/" + str(RPG.FUSE_PTS))
		why = "Needs " + str(RPG.FUSE_PTS) + " points in each path: " + ", ".join(parts) + "."
	elif rk < s.max and not P.skPts:
		why = "No skill points left. You gain one every job level."
	var det := _pane(wrap, 310.0, false)
	var dh := _box(false, 10)
	var dico := Shape.new()
	dico.custom_minimum_size = Vector2(58, 58)
	dico.d = RPG.ICON[s.id]; dico.ipx = 26.0; dico.diamond = s.has("act"); dico.edge = c; dico.fill = PIT.lerp(c, 0.42); dico.fill.a = 1.0
	dh.add_child(dico)
	var dv := _box(true, 0)
	dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dv.add_child(_lbl(s.n, 19, c))
	var subt := ""
	if s.has("fuse"):
		var ns: Array = []
		for br in s.fuse:
			ns.append(RPG.pathBy[br].n)
		subt = "Fusion · " + " + ".join(ns)
	else:
		subt = ("Active skill" if s.has("act") else "Passive") + " · " + RPG.pathBy[s.br].n
	dv.add_child(_lbl(subt, 12, DIM))
	dh.add_child(dv)
	var pips := _box(false, 3)
	for i in int(s.max):
		pips.add_child(_rect(c if i < rk else EDGE, Vector2(9, 9)))
	dh.add_child(pips)
	det.add_child(dh)
	det.add_child(_lbl(s.d, 14, INK, true))
	if s.has("act"):
		var cost := _box(false, 6)
		cost.add_child(_chip(str(s.act.cost) + " energy", PIT, Color("#ffb347")))
		cost.add_child(_chip("%.1fs cooldown" % (s.act.cd * P.cdMul), PIT, INK))
		det.add_child(cost)
	if why != "":
		det.add_child(_lbl(why, 13, RED, true))
	det.add_child(_spacer())
	if rk < s.max:
		det.add_child(_btn(("Upgrade" if rk else "Learn") + "   ·   1 point", "learn", null, not (ok and P.skPts), 17, true))
	else:
		var mx := _lbl("Mastered", 17, Color(1.0, 0.95, 0.77))
		mx.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		det.add_child(mx)
	if s.has("act") and rk:
		var asg := _box(false, 6)
		var sl := _lbl("Slot", 13, DIM)
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		asg.add_child(sl)
		for i in 4:
			var on2: bool = P.slots[i] == s.id
			var nb2 := _btn(str(i + 1), "assign", i, false, 16)
			if on2:
				_skin(nb2, PANEL.lerp(c, 0.4), c)
			nb2.tooltip_text = "Assign to slot " + str(i + 1)
			asg.add_child(nb2)
		det.add_child(asg)
	if scrollSel and selNode != null:
		set_meta("scrollTo", selNode)
	return wrap


# ---------- Gear ----------

## The lines of an item's card. With `has_cmp` every main number also shows how it differs from `cmp` (what is worn).
func itemLines(parent: Node, it: Dictionary, has_cmp: bool, cmp: Dictionary) -> void:
	var RPG = G.RPG
	for m in RPG.MAIN:
		var v: int = it.get(m[0], 0)
		var o: int = cmp.get(m[0], 0) if has_cmp else 0
		if v or (has_cmp and o):
			var h := _box(false, 8)
			var n := _lbl(m[1], 15, DIM)
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(n)
			h.add_child(_lbl(("+" + str(v)) if v else "0", 16, INK))
			if has_cmp and v != o:
				h.add_child(_lbl(("+" if v > o else "") + str(v - o), 13, GREEN if v > o else RED))
			parent.add_child(h)
	for a in it.aff:
		var h2 := _box(false, 8)
		var n2 := _lbl(RPG.affBy[a.k].t, 15, GREEN)
		n2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h2.add_child(n2)
		h2.add_child(_lbl("+" + str(int(a.v)) + RPG.affBy[a.k].get("u", ""), 16, GREEN))
		parent.add_child(h2)

func gearTab() -> Control:
	var P = G.Player
	var RPG = G.RPG
	var inv: Array = P.inv
	var sel = RPG.findItem(selIt) if selIt != null else null
	var eqSel = P.eq.get(selEq) if (sel == null and selEq) else null
	var wrap := _box(false, 12)

	var eqp := _pane(wrap, 280.0, false)
	eqp.add_child(_lbl("Equipped", 18, GOLD))
	for s in RPG.SLOTS:
		var it0 = P.eq.get(s[0])
		var rc := Color(RPG.RAR[int(it0.r)].c) if it0 else EDGE
		var eb := _rich("eq", s[0], Vector2(0, 54), false, 10, 8)
		_skin(eb, PANEL.lerp(Color.WHITE, 0.08) if (selEq == s[0] and sel == null) else PIT, Color.WHITE if (selEq == s[0] and sel == null) else rc)
		var ebox: BoxContainer = eb.get_meta("box")
		ebox.alignment = BoxContainer.ALIGNMENT_BEGIN
		ebox.add_child(Ico.new(RPG.ICON[s[0]], 24, Color(RPG.RAR[int(it0.r)].c) if it0 else LOCKC))
		var ev := _box(true, 0)
		ev.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ev.add_child(_lbl(s[1], 11, DIM))
		ev.add_child(_clip(RPG.itemName(it0) if it0 else "Empty", 15, rc if it0 else MUTE))
		ebox.add_child(ev)
		eqp.add_child(eb)

	var bag := _pane(wrap, 0.0)
	var bh := _box(false, 8)
	bh.add_child(_lbl("Bag", 18, GOLD))
	var cnt := _lbl(str(inv.size()) + "/24", 13, DIM)
	cnt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(cnt)
	bh.add_child(_btn("Equip best", "best", null, inv.is_empty(), 13))
	bag.add_child(bh)
	var cells := GridContainer.new()
	cells.columns = 6
	cells.add_theme_constant_override("h_separation", 8)
	cells.add_theme_constant_override("v_separation", 8)
	cells.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for i in 24:
		if i >= inv.size():
			var none := Panel.new()
			none.custom_minimum_size = Vector2(62, 62)
			none.add_theme_stylebox_override("panel", _sb(PIT, EDGE, 1, 0))
			cells.add_child(none)
			continue
		var it: Dictionary = inv[i]
		var rc2 := Color(RPG.RAR[int(it.r)].c)
		var cb := _rich("it", it.id, Vector2(62, 62), false, 0, 2)
		var isSel: bool = sel != null and is_same(sel, it)
		_skin(cb, PANEL.lerp(Color.WHITE, 0.1) if isSel else PIT, Color.WHITE if isSel else rc2, 3 if isSel else 2, 2)
		cb.tooltip_text = RPG.itemName(it) + ", " + RPG.RAR[int(it.r)].n
		cb.get_meta("box").add_child(Ico.new(RPG.ICON[it.slot], 26, rc2))
		if RPG.better(it):
			var up := Ico.new(UP_ICON, 14, GREEN, 4.0)
			up.position = Vector2(44, 4)
			up.size = Vector2(14, 14)
			cb.add_child(up)
		if it.get("fresh", false):
			var dot := _rect(GOLD, Vector2(8, 8))
			dot.position = Vector2(5, 5)
			dot.size = Vector2(8, 8)
			cb.add_child(dot)
		cells.add_child(cb)
	bag.add_child(cells)

	var det := _pane(wrap, 310.0, false)
	var it2 = sel if sel != null else eqSel
	if it2:
		var cur = P.eq.get(it2.slot) if sel != null else null
		var rc3 := Color(RPG.RAR[int(it2.r)].c)
		var ih := _box(false, 10)
		ih.add_child(Ico.new(RPG.ICON[it2.slot], 30, rc3))
		var iv := _box(true, 0)
		iv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		iv.add_child(_lbl(RPG.itemName(it2), 18, rc3, true))
		iv.add_child(_lbl(RPG.RAR[int(it2.r)].n + " · " + RPG.slotName[it2.slot] + " · Tier " + ["I", "II", "III", "IV"][int(it2.tier)], 12, DIM))
		ih.add_child(iv)
		det.add_child(ih)
		det.add_child(_rect(rc3, Vector2(0, 2)))
		itemLines(det, it2, sel != null, cur if cur else {})
		if sel != null:
			det.add_child(_lbl(("Compared with your " + RPG.itemName(cur) + ".") if cur else "Nothing is equipped in this slot.", 12, DIM, true))
			det.add_child(_spacer())
			var row := _box(false, 8)
			var be := _btn("Equip", "equip", null, false, 16, true)
			be.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(be)
			var bd := _btn("Tap again to discard" if armed == "drop" else "Discard", "drop", null, false, 14)
			bd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(bd)
			det.add_child(row)
		else:
			det.add_child(_spacer())
			det.add_child(_btn("Unequip", "unequip", null, inv.size() >= 24, 15))
	else:
		det.add_child(_lbl("Pick an item to see what it does. A green arrow marks gear stronger than what you are wearing.", 13, DIM, true))
	return wrap


# ---------- Map ----------

func mapTab() -> Control:
	var P = G.Player
	var RPG = G.RPG
	var W = G.World
	var M = G.Map
	var g = M.goal() if (M != null and M.has_method("goal")) else null
	var z: Array = W.zoneNames.get(W.zoneAt(P.x, P.z), ["", ""])
	var busy: bool = RPG.busy()
	var fog = M.get("fog") if M != null else null
	var seenN := 0
	var fogN := 0
	if fog != null:
		fogN = fog.size()
		for i in fogN:
			seenN += 1 if fog[i] else 0
	var canSee := func(x: float, zz: float) -> bool:
		return M != null and M.has_method("seen") and M.seen(x, zz)
	var wrap := _box(false, 12)

	# the map itself: an empty square for G.Map to paint, with the names and markers laid over it
	var holder := PanelContainer.new()
	holder.add_theme_stylebox_override("panel", _sb(PIT, EDGE, 2, 6))
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var fit := AspectRatioContainer.new()
	fit.ratio = float(W.SX) / float(W.SZ)
	fit.custom_minimum_size = Vector2(360, 360)
	var sq := Control.new()
	sq.clip_contents = true
	mapCanvas = Control.new()
	mapCanvas.name = "MapCanvas"
	mapCanvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	mapCanvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sq.add_child(mapCanvas)
	var over := PctLayer.new()
	over.name = "MapMarkers"
	over.set_anchors_preset(Control.PRESET_FULL_RECT)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sq.add_child(over)
	fit.add_child(sq)
	holder.add_child(fit)
	wrap.add_child(holder)
	var labels = M.get("LABELS") if M != null else null
	if labels != null:
		for l in labels:
			if canSee.call(l[1], l[2]):
				var big: bool = l[0] == l[0].to_upper()
				var ml := _lbl(l[0], 14 if big else 12, INK if big else DIM)
				ml.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
				ml.add_theme_constant_override("outline_size", 4)
				ml.set_meta("pct", Vector2(l[1] / W.SX * 100.0, l[2] / W.SZ * 100.0))
				over.add_child(ml)
	for s in W.shrines:
		if not canSee.call(s.x, s.z):
			continue
		var on: bool = RPG.seen(s.id)
		var mb := _rich("shrine", s.id, Vector2(30, 30), false, 0, 2)
		_skin(mb, PIT, Color.WHITE if selShrine == s.id else (TEAL if on else LOCKC), 2, 2)
		mb.tooltip_text = s.name
		mb.get_meta("box").add_child(Ico.new(RPG.ICON["shrine"], 18, TEAL if on else LOCKC))
		mb.set_meta("pct", Vector2(s.x / W.SX * 100.0, s.z / W.SZ * 100.0))
		over.add_child(mb)
	if g:
		var mg := _rect(GOLD, Vector2(12, 12))
		mg.rotation = PI / 4.0
		mg.set_meta("pct", Vector2(g.x / W.SX * 100.0, g.z / W.SZ * 100.0))
		over.add_child(mg)
	var you := Ico.new(YOU_ICON, 22, Color.WHITE, 3.0)
	you.rotation = PI - P.yaw
	you.set_meta("pct", Vector2(P.x / W.SX * 100.0, P.z / W.SZ * 100.0))
	over.add_child(you)

	var side := _pane(wrap, 340.0, false)
	side.add_child(_lbl("Verdant Vale", 18, GOLD))
	var zn: String = z[0]
	side.add_child(_lbl("You are in " + zn.substr(0, 1) + zn.substr(1).to_lower() + " · " + z[1], 14, INK, true))
	var goal := _box(false, 8)
	goal.add_child(_rect(GOLD if g else GREEN, Vector2(10, 10)))
	var gv := _box(true, 0)
	gv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if g:
		gv.add_child(_lbl("Reach the " + g.n, 15, INK, true))
		gv.add_child(_lbl(str(int(round(G.hypot(g.x - P.x, g.z - P.z)))) + " m away. Follow the road north.", 12, DIM, true))
	else:
		gv.add_child(_lbl("The Briarwarden has fallen", 15, INK, true))
		gv.add_child(_lbl("The vale is yours to explore.", 12, DIM, true))
	goal.add_child(gv)
	side.add_child(goal)
	var pctSeen := (float(seenN) / fogN * 100.0) if fogN > 0 else 0.0
	var ex := _box(false, 8)
	ex.add_child(_lbl("Explored", 13, DIM))
	ex.add_child(_lbl(str(int(round(pctSeen))) + "%", 15, INK))
	var exb := ProgressBar.new()
	exb.show_percentage = false
	exb.max_value = 100.0
	exb.value = pctSeen
	exb.custom_minimum_size = Vector2(60, 6)
	exb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	exb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	exb.add_theme_stylebox_override("background", _sb(EDGE, CLEAR, 0, 0))
	exb.add_theme_stylebox_override("fill", _sb(TEAL, CLEAR, 0, 0))
	ex.add_child(exb)
	side.add_child(ex)
	side.add_child(_lbl("Fast travel", 15, GOLD))
	for s in W.shrines:
		var on2: bool = RPG.seen(s.id)
		var dist: float = G.hypot(s.x - P.x, s.z - P.z)
		var here := dist < 6.0
		var trp := PanelContainer.new()
		trp.add_theme_stylebox_override("panel", _sb(PIT, Color.WHITE if selShrine == s.id else EDGE, 2, 6))
		var tr := _box(false, 8)
		tr.add_child(Ico.new(RPG.ICON["shrine"], 20, TEAL if on2 else LOCKC))
		var tv := _box(true, 0)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_child(_lbl(s.name if on2 else "Undiscovered shrine", 14, INK if on2 else MUTE))
		tv.add_child(_lbl((("You are here" if here else str(int(round(dist))) + " m away") if on2 else "Rest at a shrine to unlock it"), 11, DIM))
		tr.add_child(tv)
		if on2 and not here:
			tr.add_child(_btn("Travel", "travel", s.id, busy, 13, true))
		trp.add_child(tr)
		side.add_child(trp)
	if busy:
		side.add_child(_lbl("You cannot travel while enemies are hunting you.", 13, RED, true))
	side.add_child(_lbl("Legend", 15, GOLD))
	var leg := GridContainer.new()
	leg.columns = 2
	leg.add_theme_constant_override("h_separation", 14)
	for e in [["You", Color.WHITE], ["Objective", GOLD], ["Shrine", TEAL], ["Chest", Color(1.0, 0.91, 0.63)], ["Enemy", RED]]:
		var lh := _box(false, 6)
		lh.add_child(_rect(e[1], Vector2(9, 9)))
		lh.add_child(_lbl(e[0], 12, DIM))
		leg.add_child(lh)
	side.add_child(leg)
	return wrap


# ---------- the card ----------

func render() -> void:
	_dirty = false
	if not visible or not is_inside_tree():
		return
	var P = G.Player
	var RPG = G.RPG
	# the menu covers the whole screen, whatever it was put under
	var vp := get_viewport_rect().size
	global_position = Vector2.ZERO
	size = vp
	var s := vp.y / 720.0
	if s <= 0.0:
		return
	if size.x / s < 940.0:
		s = size.x / 940.0   # a tall, narrow screen: fit the width instead
	var fo: Control = get_viewport().gui_get_focus_owner()
	if fo != null and is_ancestor_of(fo):
		_focus = fo.get_meta("key", "")
	var sc := 0
	if _scrollBox != null and is_instance_valid(_scrollBox) and _shownTab == tab:
		sc = _scrollBox.scroll_vertical
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_btns = {}
	mapCanvas = null
	remove_meta("scrollTo")

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var card := Control.new()
	card.name = "menuCard"
	card.scale = Vector2(s, s)
	card.size = size / s
	add_child(card)
	var mg := MarginContainer.new()
	mg.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		mg.add_theme_constant_override("margin_" + side, 28)
	for side in ["top", "bottom"]:
		mg.add_theme_constant_override("margin_" + side, 22)
	card.add_child(mg)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _sb(BG, GOLD.darkened(0.45), 2, 0))
	mg.add_child(frame)
	var col := _box(true, 0)
	frame.add_child(col)

	# header: the four tabs, each with the number of things waiting in it, and the close button
	var badge := {"stat": int(P.statPts), "skill": int(P.skPts), "gear": RPG.freshCount(), "map": 0}
	var mh := _box(false, 0)
	for t in TABS:
		var on: bool = t[0] == tab
		var tb := _rich("tab", t[0], Vector2(170, 50), false, 7, 6)
		var st := _sb(PANEL if on else CLEAR, GOLD if on else CLEAR, 0, 6)
		st.border_width_bottom = 4
		_skin(tb, PANEL if on else CLEAR, CLEAR, 0, 6)
		tb.add_theme_stylebox_override("normal", st)
		var tbox: BoxContainer = tb.get_meta("box")
		tbox.add_child(Ico.new(RPG.ICON["t_" + t[0]], 18, INK if on else DIM))
		tbox.add_child(_lbl(t[1], 16, INK if on else DIM))
		if badge[t[0]]:
			tbox.add_child(_chip(str(badge[t[0]]), GOLD, Color(0.16, 0.09, 0.02), 12))
		mh.add_child(tb)
	mh.add_child(_spacer())
	var xb := _rich("close", null, Vector2(50, 50), false, 0, 4)
	_skin(xb, CLEAR, CLEAR, 0, 4)
	xb.tooltip_text = "Close menu"
	xb.get_meta("box").add_child(Ico.new(X_ICON, 20, INK, 2.6))
	mh.add_child(xb)
	col.add_child(mh)
	col.add_child(_rect(GOLD.darkened(0.45), Vector2(0, 2)))

	_scrollBox = ScrollContainer.new()
	_scrollBox.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scrollBox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scrollBox.follow_focus = true
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 12)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var body: Control
	match tab:
		"stat": body = statTab()
		"skill": body = skillTab()
		"gear": body = gearTab()
		_: body = mapTab()
	body.name = "mb-" + tab
	pad.add_child(body)
	_scrollBox.add_child(pad)
	col.add_child(_scrollBox)

	_shownTab = tab
	popId = null
	_scrollBox.set_deferred("scroll_vertical", sc)
	if _btns.has(_focus):
		_btns[_focus].grab_focus()
	elif _btns.has("tab:" + tab):
		_btns["tab:" + tab].grab_focus()
	if tab == "map":
		if G.Map != null and G.Map.has_method("drawFull"):
			G.Map.drawFull(mapCanvas)
		map_shown.emit(mapCanvas)
	if tab == "skill" and scrollSel and has_meta("scrollTo"):
		_scrollBox.ensure_control_visible.call_deferred(get_meta("scrollTo"))
	scrollSel = false


## What each button does. `a` is the action, `v` its value (a tab, a stat, a skill id, a slot number, an item id...).
func click(a: String, v = null) -> void:
	var P = G.Player
	var RPG = G.RPG
	var now := Time.get_ticks_msec()
	var snd := "ui"
	if a != "respec" and a != "drop":
		armed = null
	match a:
		"close":
			close()
			_sfx("ui")
			return
		"tab":
			tab = v
		"stat":
			if RPG.addStat(v):
				snd = "pick"
		"path":
			path = v; selSk = null
		"sk":
			selSk = v; selAt = now; scrollSel = true
		"learn":
			if RPG.learn(selSk):
				popId = selSk
				snd = "levelup"
		"assign":
			RPG.assign(int(v), selSk)
		"slot":
			var id = P.slots[int(v)]
			if id:
				var s: Dictionary = RPG.sk(id)
				if s.br != "fuse":
					path = s.br
				selSk = id; selAt = now
		"respec":
			if armed == "respec":
				RPG.respec()
				armed = null
				snd = "shrine"
			else:
				armed = "respec"
		"eq":
			selEq = v; selIt = null
		"it":
			selIt = v; selEq = null
			var it = RPG.findItem(selIt)
			if it:
				it["fresh"] = false
		"equip":
			var slot: String = RPG.equip(selIt)
			if slot != "":
				selIt = null; selEq = slot
				snd = "pick"
		"unequip":
			RPG.unequip(selEq)
		"drop":
			if armed == "drop":
				RPG.discard(selIt)
				selIt = null; armed = null
			else:
				armed = "drop"
		"best":
			if RPG.equipBest():
				snd = "pick"
			selIt = null
		"shrine":
			selShrine = null if selShrine == v else v
		"travel":
			_sfx("shrine")
			RPG.travel(v)
			return
	_sfx(snd)
	_queue()
