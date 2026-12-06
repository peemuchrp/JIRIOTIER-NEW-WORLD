class_name LootSys
extends RefCounted
## Dropped equipment: a gem in the colour of its rarity that hovers where it fell until the hero walks over it.
## If the pack is full it stays, and asks again a little later.

var list: Array = []


func init(scene = null) -> void:
	var scn: Node3D = scene if scene != null else G.scene
	var g := EnemySys.octa(0.22)
	list = []
	for i in 12:
		var m := MeshInstance3D.new()
		m.mesh = g; m.material_override = EnemySys.gem(0xffffff); m.visible = false; m.scale = Vector3(1.0, 1.3, 1.0)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scn.add_child(m)
		list.append({"m": m, "on": false, "x": 0.0, "y": 0.0, "z": 0.0, "it": null, "t": 0.0, "wait": 0.0, "col": 0xffffff})


func clear() -> void:
	for o in list:
		o.on = false; o.m.visible = false


## a rarity colour as 0xRRGGBB, whether the table holds '#rrggbb' text, a number or a Color
static func hexOf(c) -> int:
	if c is String: return Color.html(c).to_rgba32() >> 8
	if c is Color: return c.to_rgba32() >> 8
	return int(c)


func spawn(x: float, z: float, it) -> void:
	var o = null
	for i in list.size():
		if not list[i].on:
			o = list[i]; break
	if o == null:
		G.RPG.give(it)
		return
	o.on = true; o.x = x; o.z = z; o.y = G.World.groundY(x, z); o.it = it; o.t = 0.0; o.wait = 0.0
	o.col = hexOf(G.RPG.RAR[it.r].c)
	var c := G.col(o.col)
	o.m.material_override.set_shader_parameter("uC", Vector3(c.r, c.g, c.b))
	o.m.visible = true
	G.FX.ring(x, o.y + 0.1, z, 0.2, 1.3, 0.4, o.col, 0.9)


func update(dt: float) -> void:
	var p = G.Player
	for i in list.size():
		var o = list[i]
		if not o.on: continue
		o.t += dt
		o.m.position = Vector3(o.x, o.y + 0.75 + sin(o.t * 3.0) * 0.14 + maxf(0.0, 1.4 - o.t * 4.0), o.z); o.m.rotation.y += dt * 3.0
		if randf() < 0.04: G.FX.mote(o.x + (randf() - 0.5) * 0.4, o.y + 0.5, o.z + (randf() - 0.5) * 0.4, o.col, 0.6, 1.0, 1)   # a few sparks, not a haze
		if o.wait > 0.0: o.wait -= dt
		elif o.t > 0.45 and G.hypot(p.x - o.x, p.z - o.z) < 1.4 and not p.dead:
			if EnemySys.truthy(G.RPG.give(o.it)):
				o.on = false; o.m.visible = false
				G.FX.spark(o.x, o.y + 0.8, o.z, 10, {"col": o.col, "col2": 0xffffff, "spd": 4, "up": 4})
			else: o.wait = 2.5
