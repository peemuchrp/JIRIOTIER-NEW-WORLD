class_name ProjSys
extends RefCounted
## Projectiles: the hero's bolts and waves, the sporecap's lobbed spores, and the timed bursts and pillars that
## strike a marked patch of ground when their time runs out.

var list: Array = []
var pool: Array = []


func init(scene = null) -> void:
	var scn: Node3D = scene if scene != null else G.scene
	var g := EnemySys.octa(0.3)
	var w := BoxMesh.new(); w.size = Vector3(2.6, 0.5, 0.35)
	pool = []
	for i in 28:
		var m := MeshInstance3D.new()
		m.mesh = g; m.material_override = EnemySys.basic(0xffffff); m.visible = false; m.rotation_order = EULER_ORDER_XYZ
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scn.add_child(m)
		pool.append({"m": m, "on": false, "g": g, "w": w,
			"x": 0.0, "y": 0.0, "z": 0.0, "vx": 0.0, "vz": 0.0, "vy": 0.0, "grav": 0.0, "pierce": false, "target": null, "crit": false, "hitSet": null, "t": 0.0,
			"team": 0, "dmg": 0, "r": 0.0, "life": 0.0, "kind": "", "col": 0xffffff, "tele": null, "yaw": 0.0})


func spawn(o: Dictionary) -> void:
	var s = null
	for i in pool.size():
		if not pool[i].on:
			s = pool[i]; break
	if s == null: return
	s.on = true
	s.merge({"vy": 0.0, "grav": 0.0, "pierce": false, "target": null, "crit": false, "hitSet": null, "t": 0.0}, true)
	s.merge(o, true)
	if EnemySys.truthy(o.get("pierce", null)): s.hitSet = {}
	var kind = o.get("kind", "")
	var m: MeshInstance3D = s.m
	m.mesh = s.w if kind == "wave" else s.g
	m.material_override.albedo_color = G.col(o.col)
	m.visible = kind != "burst" and kind != "pillar"
	m.position = Vector3(o.x, o.y, o.z)
	var yw = o.get("yaw", null)
	m.rotation = Vector3(0.0, float(yw) if EnemySys.truthy(yw) else 0.0, 0.0)
	m.scale = Vector3.ONE * (1.5 if kind == "spore" else 1.0)
	if kind == "burst" or kind == "pillar": s.tele = G.FX.tele(o.x, o.z, o.r, o.life, o.col)


func clear() -> void:
	for s in pool:
		s.on = false; s.m.visible = false


func update(dt: float) -> void:
	var p = G.Player; var E = G.Enemies; var W = G.World; var FX = G.FX
	for i in pool.size():
		var s = pool[i]
		if not s.on: continue
		s.t += dt; s.life -= dt
		if s.kind == "burst":
			if s.life <= 0.0:
				s.on = false
				for k in 5:
					var a := k / 5.0 * 6.28
					E.spike(s.x + cos(a) * s.r * 0.5, s.z + sin(a) * s.r * 0.5, 0.9)
				E.spike(s.x, s.z, 1.3); G.R.addShake(1.5); G.Audio.sfx("roots")
				if G.hypot(p.x - s.x, p.z - s.z) < s.r and p.y < s.y + 1.6: p.tryHit(s.dmg, s.x, s.z, 7, null)
			continue
		if s.kind == "pillar":
			if s.life <= 0.0:
				s.on = false
				var n: int = E.hitCircle(s.x, s.z, s.r, s.y, {"dmg": s.dmg, "crit": s.crit, "kb": 6, "heavy": true, "pop": 6, "vert": 5})
				if n:
					G.freeze = maxf(G.freeze, 0.06); p.addUlt(2 * n)
				G.R.addShake(3); G.Audio.sfx("slam"); FX.column(s.x, s.y, s.z, 7, 2.2, 0.42, s.col); FX.ring(s.x, s.y + 0.12, s.z, 0.5, s.r + 0.6, 0.35, 0xfff0c0, 1)
				FX.spark(s.x, s.y + 0.5, s.z, 30, {"col": s.col, "col2": 0xffffff, "spd": 9, "up": 8, "life": 0.6}); FX.debris(s.x, s.y, s.z, 8, 0x7a6a55, 6, 0.24)
				G.R.flashLight(s.x, s.y + 2.0, s.z, s.col, 3.5, 0.4, 13)
			continue
		if s.target != null and s.target.alive and s.t < 0.4:
			var yaw := atan2(s.vx, s.vz); var want := atan2(s.target.x - s.x, s.target.z - s.z)
			var ny: float = G.angDamp(yaw, want, 9, dt); var sp: float = G.hypot(s.vx, s.vz)
			s.vx = sin(ny) * sp; s.vz = cos(ny) * sp
			if s.target.air: s.y = G.damp(s.y, s.target.y + 0.8, 8, dt)
		s.vy -= s.grav * dt; s.x += s.vx * dt; s.y += s.vy * dt; s.z += s.vz * dt
		var m: MeshInstance3D = s.m
		m.position = Vector3(s.x, s.y, s.z); m.rotation.x += dt * 12.0
		if s.kind != "wave": m.rotation.y += dt * 9.0
		var c: Color = G.col(s.col)
		if randf() < 0.8: FX.add.emit(s.x, s.y, s.z, (randf() - 0.5) * 1.5, (randf() - 0.5) * 1.5, (randf() - 0.5) * 1.5, 0.22, 3 if s.kind == "wave" else 2, c.r, c.g, c.b, 0, 2)
		var dead: bool = s.life <= 0.0
		var gy: float = W.groundY(s.x, s.z)
		if s.team == 0:
			if gy > s.y + 0.3: dead = true
			var j := 0
			while j < E.list.size() and not dead:
				var e = E.list[j]
				j += 1
				if not e.alive or not e.active or e.st == "sleep": continue
				if G.hypot(e.x - s.x, e.z - s.z) > s.r + e.r or s.y < e.y - 0.6 or s.y > e.y + e.T.h + 1.0: continue
				if s.hitSet != null:
					if s.hitSet.has(e.uid): continue
					s.hitSet[e.uid] = true
				var l: float = G.hypot(s.vx, s.vz)
				if l == 0.0: l = 1.0
				if E.hit(e, {"dmg": s.dmg, "crit": s.crit, "kb": 7 if s.kind == "wave" else 2.5, "kx": s.vx / l, "kz": s.vz / l, "heavy": s.kind == "wave", "mark": s.kind == "bolt"}):
					p.addUlt(1); p.hitCount += 1
					if not EnemySys.truthy(s.pierce): dead = true
			if dead:
				FX.spark(s.x, s.y, s.z, 8, {"col": s.col, "spd": 5}); G.Audio.sfx("boltHit")
		elif s.kind == "spore":
			if s.life <= 0.0 or s.y <= gy + 0.1:
				dead = true
				FX.ring(s.x, gy + 0.12, s.z, 0.3, s.r + 0.3, 0.3, s.col, 0.9); FX.puff(s.x, gy, s.z, 4, {"col": 0xb97ad8, "spd": 3, "life": 0.3, "grav": 8, "up": 0.6})
				FX.spark(s.x, gy + 0.4, s.z, 10, {"col": s.col, "spd": 5}); G.Audio.sfx("sporePop")
				if G.hypot(p.x - s.x, p.z - s.z) < s.r and p.y < gy + 1.6: p.tryHit(s.dmg, s.x, s.z, 6, null)
		if dead:
			s.on = false; m.visible = false
