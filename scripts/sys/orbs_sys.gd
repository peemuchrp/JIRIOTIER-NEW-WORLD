class_name OrbsSys
extends RefCounted
## Experience orbs: they burst out of a fallen enemy, hang for a moment, then fly to the hero.

var list: Array = []


func init(scene = null) -> void:
	var scn: Node3D = scene if scene != null else G.scene
	var g := EnemySys.octa(0.1)
	var mat := EnemySys.gem(0x9be04f)
	list = []
	for i in 48:
		var m := MeshInstance3D.new()
		m.mesh = g; m.material_override = mat; m.visible = false
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scn.add_child(m)
		list.append({"m": m, "on": false, "x": 0.0, "y": 0.0, "z": 0.0, "vx": 0.0, "vy": 0.0, "vz": 0.0, "t": 0.0, "v": 0.0})


func spawn(x: float, y: float, z: float, n: int, total: float) -> void:
	for k in n:
		var o = null
		for i in list.size():
			if not list[i].on:
				o = list[i]; break
		if o == null:
			G.Player.gainXp(total / n)
			continue
		var a := randf() * 6.28; var s := 3.0 + randf() * 4.0
		o.on = true; o.x = x; o.y = y; o.z = z; o.vx = cos(a) * s; o.vz = sin(a) * s; o.vy = 5.0 + randf() * 4.0; o.t = 0.0; o.v = total / n
		o.m.visible = true


func update(dt: float) -> void:
	var p = G.Player
	for i in list.size():
		var o = list[i]
		if not o.on: continue
		o.t += dt
		if o.t < 0.45:
			o.vy -= 22.0 * dt; o.x += o.vx * dt; o.y = maxf(G.World.groundY(o.x, o.z) + 0.2, o.y + o.vy * dt); o.z += o.vz * dt; o.vx *= 0.94; o.vz *= 0.94
		else:
			var dx: float = p.x - o.x; var dy: float = p.y + 1.0 - o.y; var dz: float = p.z - o.z
			var d := sqrt(dx * dx + dy * dy + dz * dz)
			if d == 0.0: d = 1.0
			var sp := minf(26.0, 6.0 + (o.t - 0.45) * 40.0)
			o.x += dx / d * sp * dt; o.y += dy / d * sp * dt; o.z += dz / d * sp * dt
			if d < 0.6:
				o.on = false; o.m.visible = false; p.gainXp(o.v)
				G.FX.spark(p.x, p.y + 1.0, p.z, 2, {"col": 0xb6ff7a, "spd": 2, "life": 0.2}); G.Audio.sfx("orb")
				continue
		o.m.position = Vector3(o.x, o.y, o.z); o.m.rotation.y += dt * 8.0
