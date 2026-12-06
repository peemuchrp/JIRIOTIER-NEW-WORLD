class_name EnemySys
extends RefCounted
## Enemies, the forest warden, and the hit tests the hero's attacks use.
## (Their projectiles, dropped equipment and experience orbs live beside this file: proj_sys.gd, loot_sys.gd, orbs_sys.gd.)

## three foes, three problems: mosslings come as a swarm to be swept, sporecaps shell from range and run, thornboars charge
## and must be side-stepped or parried. The two dummies stand at the camp to be practised on.
const TYPES := {
	"m": {"id": "m", "hp": 24, "r": 0.5, "xp": 6, "light": true, "dummy": false, "boss": false, "h": 1.25, "spark": 0x9be04f, "rig": "mossling"},
	"s": {"id": "s", "hp": 40, "r": 0.5, "xp": 9, "light": true, "dummy": false, "boss": false, "h": 1.6, "spark": 0xd77aa0, "rig": "sporecap"},
	"b": {"id": "b", "hp": 120, "r": 0.85, "xp": 15, "light": false, "dummy": false, "boss": false, "h": 1.7, "spark": 0xc9a27a, "rig": "thornboar"},
	"d": {"id": "d", "hp": 400, "r": 0.55, "xp": 0, "light": false, "dummy": true, "boss": false, "h": 2.0, "spark": 0xe2cc8a, "rig": "dummy"},
	"D": {"id": "D", "hp": 400, "r": 0.55, "xp": 0, "light": false, "dummy": true, "boss": false, "h": 2.0, "spark": 0xe2cc8a, "rig": "dummy_arm"},
	"W": {"id": "W", "hp": 2400, "r": 1.8, "xp": 220, "light": false, "dummy": false, "boss": true, "h": 5.2, "spark": 0xb6ff7a, "rig": "warden"},
}

var list: Array = []
var boss = null
var scene: Node3D
var spk := {}            # root spikes used by the warden
var mkGeo: Mesh          # Ember Link: the mark over a shot enemy ...
var mkMat: Material
var lineGeo: Mesh        # ... and the thread of fire that ties it to the hero
var lineMat: Material
var atkN := 0
var atkGap := 0.0
var maxAtk := 2
var _uid := 0


# ---------------------------------------------------------------- small meshes shared with the projectiles, loot and orbs
static func truthy(v) -> bool:
	if v == null: return false
	if v is bool: return v
	if v is int or v is float: return v != 0
	if v is String: return v != ""
	return true

static func numstr(d) -> String:
	if (d is float or d is int) and float(d) == floor(float(d)):
		return str(int(d))
	return str(d)

static func _tri(P: PackedVector3Array, N: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, centre: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.dot((a + b + c) / 3.0 - centre) < 0.0:
		var t := b; b = c; c = t
		n = -n
	n = n.normalized()
	P.append(a); P.append(b); P.append(c)
	N.append(n); N.append(n); N.append(n)

static func _mesh(P: PackedVector3Array, N: PackedVector3Array, color = null) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = P
	arr[Mesh.ARRAY_NORMAL] = N
	if color != null:
		var C := PackedColorArray()
		C.resize(P.size())
		C.fill(color)
		arr[Mesh.ARRAY_COLOR] = C
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## an eight-sided gem of radius r
static func octa(r: float) -> ArrayMesh:
	var P := PackedVector3Array(); var N := PackedVector3Array()
	var eq := [Vector3(r, 0, 0), Vector3(0, 0, r), Vector3(-r, 0, 0), Vector3(0, 0, -r)]
	for i in 4:
		_tri(P, N, eq[i], eq[(i + 1) % 4], Vector3(0, r, 0), Vector3.ZERO)
		_tri(P, N, eq[i], eq[(i + 1) % 4], Vector3(0, -r, 0), Vector3.ZERO)
	return _mesh(P, N)

## a flat colour that ignores the light (add = true: it glows over what is behind it)
static func basic(hex: int, add := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = G.col(hex)
	if add:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m

static var _gemShader: Shader
## a cut gem: three flat tones by which way each facet looks
static func gem(hex: int) -> ShaderMaterial:
	if _gemShader == null:
		_gemShader = Shader.new()
		_gemShader.code = "shader_type spatial;\nrender_mode unshaded;\nuniform vec3 uC = vec3(1.0);\nvoid fragment() {\n\tfloat t = dot(normalize(NORMAL), normalize(vec3(-0.35, 0.8, 0.5)));\n\tvec3 c = t > 0.55 ? min(uC * 1.25 + 0.12, vec3(1.0)) : (t > -0.1 ? uC : uC * 0.5);\n\tALBEDO = pow(c, vec3(2.2));\n}\n"
	var m := ShaderMaterial.new()
	m.shader = _gemShader
	var c := G.col(hex)
	m.set_shader_parameter("uC", Vector3(c.r, c.g, c.b))
	return m


# ---------------------------------------------------------------- set-up
func init(scn = null) -> void:
	scene = scn if scn != null else G.scene
	list = []
	# root spikes used by the warden
	var P := PackedVector3Array(); var N := PackedVector3Array()
	for i in 5:
		var a0 := i / 5.0 * TAU; var a1 := (i + 1) / 5.0 * TAU
		_tri(P, N, Vector3(sin(a0) * 0.42, 0, cos(a0) * 0.42), Vector3(sin(a1) * 0.42, 0, cos(a1) * 0.42), Vector3(0, 2.4, 0), Vector3(0, 1.2, 0))
	var sc := G.col(0x4a3a44); sc.a = 0.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _mesh(P, N, sc)
	mm.instance_count = 60
	var im := MultiMeshInstance3D.new()
	im.multimesh = mm
	im.material_override = G.World.make_material("res://shaders/enemy.gdshader")
	im.custom_aabb = AABB(Vector3(-2000, -2000, -2000), Vector3(4000, 4000, 4000))
	im.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	spk = {"n": 60, "im": im, "list": [], "next": 0, "dirty": false}
	for i in 60:
		spk.list.append({"t": 1.0, "dur": 0.0, "x": 0.0, "y": 0.0, "z": 0.0, "s": 1.0, "rx": 0.0, "rz": 0.0})
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	scene.add_child(im)
	# Ember Link: the mark over a shot enemy and the thread of fire that ties it to the hero
	mkGeo = octa(0.2); mkMat = basic(0xffb347)
	var bm := BoxMesh.new(); bm.size = Vector3.ONE
	lineGeo = bm; lineMat = basic(0xffa040, true)
	atkN = 0; atkGap = 0.0; maxAtk = 2
	G.Proj.init(scene); G.Orbs.init(scene); G.Loot.init(scene)


func spawn(type: String, x: float, z: float, camp: int = -1):
	var T: Dictionary = TYPES[type]
	var rig: Dictionary = G.load_rig(T.rig)
	var hp0: float = round(T.hp * G.DIFF[G.diff].hp * (1.0 + 0.1 * maxf(0.0, camp)))
	_uid += 1
	var e := {
		"uid": _uid, "T": T, "rig": rig, "x": x, "z": z, "y": G.World.groundY(x, z), "vx": 0.0, "vz": 0.0, "vy": 0.0, "yaw": randf() * 6.28,
		"hp": hp0, "maxHp": hp0, "r": T.r, "st": "idle", "t": randf() * 2.0, "alive": true, "active": false,
		"hx": x, "hz": z, "camp": camp, "flash": 0.0, "stun": 0.0, "air": false, "aggro": false, "cd": 0.4 + randf() * 1.4, "tele": null,
		"barT": 0.0, "ph": randf() * 6.0, "hop": 0.0, "dying": 0.0, "poise": 0.0, "phase": 1, "side": (1 if randf() < 0.5 else -1),
		"fling": 0.0, "mark": 0.0, "ricT": 0.0, "tilt": 0.0, "tiltYaw": 0.0,
		# set later by the hits and the behaviours
		"bar": null, "barFg": null, "mk": null, "mkL": null, "regenT": 0.0, "spiked": false, "sq": 0.0, "poiseLock": 0.0, "hitLen": 0.0,
		"hitP": false, "tx": 0.0, "tz": 0.0, "sx": 0.0, "sz": 0.0, "sw": 0, "swT": 0.0, "trampT": 0.0,
		"last": "", "done": false, "n": 0, "lines": [], "roared": false, "ringR": 0.0, "ringFx": 0.0, "ringHit": false,
		"cGills": null, "cEyes": null, "cHeart": null, "top": null,
	}
	var root: Node3D = rig.root
	root.position = Vector3(x, e.y, z); root.visible = false; root.rotation_order = EULER_ORDER_YXZ
	# the parts whose colour changes in play carry a flat colour of their own
	if type == "s" and rig.has("gills"):
		e.cGills = basic(0x4a2040); rig.gills.material_override = e.cGills
	if type == "b":
		e.cEyes = basic(0xff5a3c); rig.eyes.material_override = e.cEyes
	if type == "W":
		e.cEyes = basic(0xb6ff7a); rig.eyes.material_override = e.cEyes
		e.cHeart = basic(0xb6ff7a); rig.heart.material_override = e.cHeart
	# (a rig comes inside the node its file was loaded as; that outer node is what goes into the scene)
	var top: Node = root
	while top.get_parent() != null: top = top.get_parent()
	e.top = top
	scene.add_child(top)
	list.append(e)
	return e


func _drop(n) -> void:
	if n != null and is_instance_valid(n):
		if n.get_parent() != null:
			n.get_parent().remove_child(n)
		n.queue_free()


func populate() -> void:
	for e in list:
		_drop(e.top)
		if e.mk != null:
			_drop(e.mk); _drop(e.mkL)
		G.FX.cancel(e.tele)
	list = []; boss = null
	var W = G.World
	if not W.train.is_empty():
		var a = spawn("d", W.train.x - 1.3, W.train.z - 1.1, -1)
		var b = spawn("D", W.train.x + 1.5, W.train.z + 1.3, -1)
		a.yaw = 0.0; b.yaw = 0.0; b.cd = 1.5
	for ci in W.camps.size():
		var c = W.camps[ci]
		for i in len(c.list):
			var x := 0.0; var z := 0.0; var tries := 0
			while true:
				var a := randf() * 6.28; var r: float = sqrt(randf()) * c.r
				x = c.x + cos(a) * r; z = c.z + sin(a) * r
				tries += 1
				if not (tries < 20 and not W.canStand(x, z, 0.5, W.groundY(x, z), true)):
					break
			spawn(c.list[i], x, z, ci)
	if not truthy(G.save.get("bossDead", false)):
		var b = spawn("W", W.arena.x, W.arena.z - 3.0)
		b.st = "sleep"; b.yaw = 0.0; boss = b


# ---------------------------------------------------------------- queries and hit tests
func live(e) -> bool:
	return e.alive and e.active and e.st != "sleep"


func nearest(x: float, z: float, rng: float, yaw: float, half: float):
	var best = null; var bs := 1e9
	for e in list:
		if not live(e): continue
		var dx: float = e.x - x; var dz: float = e.z - z
		var d: float = G.hypot(dx, dz) - e.r
		if d > rng: continue
		var da: float = absf(G.angDiff(yaw, atan2(dx, dz)))
		if da > half and d > 1.0: continue
		var sc := d + da * 2.2
		if sc < bs:
			bs = sc; best = e
	return best


## who a shot should go to: the closest enemy, leaning toward `yaw`, and loyal to the one already being shot at.
## No cone: an enemy behind the hero is still a target, so shooting while backing away works.
func pick(x: float, z: float, y: float, rng: float, yaw: float, w: float, keep = null):
	var best = null; var bs := 1e9
	for e in list:
		if not live(e): continue
		var dx: float = e.x - x; var dz: float = e.z - z
		var d: float = G.hypot(dx, dz) - e.r
		if d > rng: continue
		if not e.air and not e.T.boss and absf(e.y - y) > 2.0: continue                    # up or down a ledge: the shot would only hit rock
		var sc: float = d + absf(G.angDiff(yaw, atan2(dx, dz))) * w - (3.5 if keep != null and is_same(e, keep) else 0.0)
		if sc < bs:
			bs = sc; best = e
	return best


func inRange(x: float, z: float, r: float) -> Array:
	var out := []
	for e in list:
		if live(e) and G.hypot(e.x - x, e.z - z) - e.r < r:
			out.append(e)
	return out


func _vert(o, dflt: float) -> float:
	var v = o.get("vert", null)
	return float(v) if truthy(v) else dflt


func hitArc(x: float, z: float, yaw: float, r: float, half: float, y: float, o: Dictionary) -> int:
	var n := 0; o["cx"] = x; o["cz"] = z
	for i in list.size():
		var e = list[i]
		if not live(e): continue
		var dx: float = e.x - x; var dz: float = e.z - z
		var d: float = G.hypot(dx, dz) - e.r
		if d > r: continue
		if absf(e.y - y) > _vert(o, 2.6 if e.air else 1.7) + (3.0 if e.T.boss else 0.0): continue
		if d > 0.7 and absf(G.angDiff(yaw, atan2(dx, dz))) > half: continue
		if hit(e, o): n += 1
	return n


func hitCircle(x: float, z: float, r: float, y: float, o: Dictionary) -> int:
	var n := 0; o["cx"] = x; o["cz"] = z
	var rad = o.get("radial", null)
	o["radial"] = not (rad is bool and rad == false)
	var skip = o.get("skip", null)
	for i in list.size():
		var e = list[i]
		if not live(e) or (skip != null and is_same(e, skip)): continue
		if G.hypot(e.x - x, e.z - z) - e.r > r or absf(e.y - y) > _vert(o, 2.6) + (3.0 if e.T.boss else 0.0): continue
		if hit(e, o): n += 1
	return n


func hitLine(x: float, z: float, yaw: float, len: float, wid: float, o: Dictionary) -> int:
	var n := 0; var dx := sin(yaw); var dz := cos(yaw); o["cx"] = x; o["cz"] = z
	for i in list.size():
		var e = list[i]
		if not live(e): continue
		var ex: float = e.x - x; var ez: float = e.z - z
		var along := ex * dx + ez * dz; var side := absf(ex * dz - ez * dx)
		if along < -e.r or along > len + e.r or side > wid / 2.0 + e.r: continue
		if hit(e, o): n += 1
	return n


## a swing in progress: p runs 0..1 across the active frames and an enemy is struck when the blade reaches its bearing.
## `hitSet` remembers who this swing has already struck: a Dictionary (or an Array) that the hero empties for each swing;
## it is filled with each enemy's `uid`.
func hitSweep(x: float, z: float, yaw: float, r: float, half: float, dir, p: float, y: float, o: Dictionary, hitSet) -> int:
	var n := 0; o["cx"] = x; o["cz"] = z
	for i in list.size():
		var e = list[i]
		if not live(e) or hitSet.has(e.uid): continue
		var dx: float = e.x - x; var dz: float = e.z - z
		var d: float = G.hypot(dx, dz) - e.r
		if d > r: continue
		if absf(e.y - y) > _vert(o, 2.6 if e.air else 1.7) + (3.0 if e.T.boss else 0.0): continue   # a swing does not reach up or down a ledge
		if d > 0.7:
			var rel: float = G.angDiff(yaw, atan2(dx, dz)); var slack: float = minf(0.5, e.r / maxf(1.0, d + e.r))
			if half < 3.1:
				if absf(rel) > half + slack: continue
				var edge: float = (-half + 2.0 * half * p) if dir > 0 else (half - 2.0 * half * p)
				if (rel > edge + slack + 0.2) if dir > 0 else (rel < edge - slack - 0.2): continue
			elif ((rel if dir > 0 else -rel) + PI) / TAU > p + 0.1: continue
		elif p < 0.2: continue
		if hitSet is Dictionary: hitSet[e.uid] = true
		else: hitSet.append(e.uid)
		if hit(e, o): n += 1
	return n


## lock-on: no target -> the best one; a target -> the next best; nothing else in reach -> release
func lockNext(x: float, z: float, yaw: float, cur = null):
	var c := []
	for e in list:
		if not live(e): continue
		var dx: float = e.x - x; var dz: float = e.z - z
		var d: float = G.hypot(dx, dz)
		if d > 20.0: continue
		c.append({"e": e, "s": d + absf(G.angDiff(yaw, atan2(dx, dz))) * 3.0})
	c.sort_custom(func(a, b): return a.s < b.s)
	if c.is_empty(): return null
	if cur == null: return c[0].e
	var i := -1
	for k in c.size():
		if is_same(c[k].e, cur):
			i = k; break
	return null if (c.size() == 1 and i == 0) else c[(i + 1) % c.size()].e


func chain(x: float, z: float, count: int, dmg) -> void:
	var l := inRange(x, z, 8.0)
	l.sort_custom(func(a, b): return G.hypot(a.x - x, a.z - z) < G.hypot(b.x - x, b.z - z))
	l = l.slice(0, count)
	for e in l:
		G.FX.lightning(e.x, e.y, e.z, 1.6, 0x9fe8ff, 4)
		G.FX.spark(e.x, e.y + 1.0, e.z, 8, {"col": 0x9fe8ff, "spd": 7})
		hit(e, {"dmg": dmg, "kb": 0, "cx": x, "cz": z, "noCombo": false})
	if l.size() > 0: G.Audio.sfx("zap")


func hit(e, o: Dictionary) -> bool:
	if not e.alive or e.st == "sleep" or e.st == "intro": return false
	var T: Dictionary = e.T
	var d = o.dmg
	var heavy := truthy(o.get("heavy", null)); var launch = o.get("launch", null)
	if e.stun > 0.0 or e.st == "stagger": d = round(d * 1.3)
	# Ember Link: a marked enemy struck by anything but another shot takes half again as much, and the mark bursts over its neighbours
	var burst := false
	if e.mark > 0.0 and not truthy(o.get("mark", null)) and not truthy(o.get("ric", null)):
		e.mark = 0.0; d = round(d * 1.5); burst = true
	e.hp -= d; e.flash = 1.0; e.barT = 3.5
	if T.dummy:
		e.hp = maxf(1.0, e.hp); e.regenT = 2.5
	else: e.aggro = true
	if truthy(o.get("mark", null)): e.mark = 4.5
	var ks: float = 0.0 if (T.boss or T.dummy) else (1.0 if T.light else 0.4)
	var kx: float = float(o.get("kx", 0.0)) if truthy(o.get("kx", null)) else 0.0
	var kz: float = float(o.get("kz", 0.0)) if truthy(o.get("kz", null)) else 0.0
	if truthy(o.get("radial", null)):
		var dx: float = e.x - o.cx; var dz: float = e.z - o.cz
		var l: float = G.hypot(dx, dz)
		if l == 0.0: l = 1.0
		kx = dx / l; kz = dz / l
	var kb: float = float(o.get("kb", 0.0)) if truthy(o.get("kb", null)) else 0.0
	e.vx += kx * kb * ks; e.vz += kz * kb * ks
	if truthy(o.get("fling", null)) and ks > 0.0 and (kx != 0.0 or kz != 0.0): e.fling = maxf(e.fling, 0.5)   # sent flying: for half a second this body is a missile
	if T.light:
		if truthy(launch):
			e.vy = launch; e.air = true
		if e.air and truthy(o.get("juggle", null)): e.vy = o.juggle
		if e.air and truthy(o.get("spike", null)):
			e.vy = -17.0; e.spiked = true
		if not e.air and truthy(o.get("pop", null)):
			e.vy = o.pop; e.air = true
		if e.air and o.has("pullX"):
			e.x = G.lerp(e.x, o.pullX, 0.45); e.z = G.lerp(e.z, o.pullZ, 0.45); e.vx *= 0.3; e.vz *= 0.3
	if kx != 0.0 or kz != 0.0:
		e.tilt = 0.8 if heavy else 0.48; e.tiltYaw = atan2(kx, kz)
	e.sq = 0.36 if heavy else 0.24   # a struck body squashes and springs back
	if T.boss:
		if not (e.poiseLock > 0.0) and e.st != "stagger":
			e.poise += d * (float(o.poise) if truthy(o.get("poise", null)) else 1.0)
		if e.poise > 340.0 * G.DIFF[G.diff].hp and e.st != "stagger" and e.st != "leap" and e.st != "summon":
			e.poise = 0.0; e.poiseLock = 9.0; e.st = "stagger"; e.t = 0.0
			G.FX.cancel(e.tele); G.FX.num(e.x, e.y + 5.0, e.z, "STAGGER", "word"); G.Audio.sfx("stagger"); G.R.addShake(3)
	elif T.dummy:
		pass   # a post does not flinch
	elif not (T.id == "b" and e.st == "charge") and not (T.id == "m" and (e.st == "lunge" or (e.st == "wind" and e.t > 0.2)) and not heavy and not truthy(launch)) and (T.light or heavy or e.st != "wind"):
		if e.st != "stunned":
			e.st = "hit"; e.t = 0.0; e.hitLen = 0.42 if heavy else 0.26
		G.FX.cancel(e.tele); e.tele = null
	if truthy(o.get("stun", null)): e.stun = maxf(e.stun, o.stun * (0.0 if T.boss else 1.0))
	G.FX.num(e.x, e.y + T.h + 0.5, e.z, numstr(d), "crit" if truthy(o.get("crit", null)) else "")
	if truthy(o.get("word", null)): G.FX.num(e.x, e.y + T.h + 1.15, e.z, o.word, "word")
	G.FX.impact(e.x, e.y + minf(1.7, T.h * 0.55), e.z, heavy, T.spark)
	G.FX.spark(e.x, e.y + minf(1.6, T.h * 0.55), e.z, 12 if heavy else 7, {"col": 0xfff2c0, "col2": T.spark, "spd": 9 if heavy else 6, "dx": kx * 4.0, "dz": kz * 4.0})
	if heavy: G.R.flashLight(e.x, e.y + 1.5, e.z, 0xffe0b0, 1.4, 0.16, 7)
	G.Player.addCombo(1)
	if burst: linkBurst(e)
	if e.hp <= 0.0: kill(e)
	return true


func linkBurst(e) -> void:
	var bd = G.Player.dmg(7, false, true)
	G.FX.ring(e.x, e.y + 0.7, e.z, 0.3, 2.9, 0.3, 0xffb347, 1)
	G.FX.spark(e.x, e.y + 1.0, e.z, 18, {"col": 0xffb347, "col2": 0xfff0c0, "spd": 9, "life": 0.4})
	G.R.flashLight(e.x, e.y + 1.4, e.z, 0xffa040, 2.4, 0.25, 9)
	G.FX.num(e.x, e.y + e.T.h + 1.15, e.z, "LINK", "word"); G.Audio.sfx("linkPop")
	hitCircle(e.x, e.z, 2.7, e.y, {"dmg": bd.d, "crit": bd.crit, "kb": 5, "radial": true, "ric": true, "skip": e})


## Ricochet: a body sent flying hurts what it lands on. Into a wall, a rock or a tree it is slammed and stunned;
## into another enemy both are hurt and the second is sent on in turn.
func wallSlam(e, sp: float) -> void:
	var nx: float = e.vx / sp; var nz: float = e.vz / sp
	var hx: float = e.x + nx * e.r; var hz: float = e.z + nz * e.r
	e.fling = 0.0; e.vx *= -0.28; e.vz *= -0.28; e.ricT = 0.3
	G.FX.debris(hx, e.y + 0.5, hz, 6, 0x8a7a66, 5, 0.22); G.FX.ring(hx, e.y + 0.8, hz, 0.2, 1.7, 0.22, 0xffffff, 0.9)
	G.R.addShake(2.2); G.freeze = maxf(G.freeze, 0.05); G.Audio.sfx("thud")
	hit(e, {"dmg": maxf(2.0, round(G.Player.atk * 0.9)), "kb": 0, "heavy": true, "stun": 1.0, "ric": true, "word": "SLAM"})


func clash(e, o) -> void:
	var rd: float = maxf(2.0, round(G.Player.atk * 0.9))
	var mx: float = (e.x + o.x) / 2.0; var mz: float = (e.z + o.z) / 2.0
	if not o.T.boss and not o.T.dummy:
		var k: float = 0.7 if o.T.light else 0.3
		o.vx += e.vx * k; o.vz += e.vz * k; o.fling = maxf(o.fling, 0.32)
	e.vx *= 0.2; e.vz *= 0.2; e.fling = 0.0; e.ricT = 0.35; o.ricT = 0.35
	G.FX.ring(mx, e.y + 0.8, mz, 0.2, 1.9, 0.24, 0xfff2c0, 1); G.FX.spark(mx, e.y + 0.9, mz, 12, {"col": 0xfff2c0, "spd": 8, "life": 0.3})
	G.R.addShake(1.8); G.freeze = maxf(G.freeze, 0.045); G.Audio.sfx("clash")
	hit(o, {"dmg": rd, "kb": 0, "heavy": true, "ric": true, "word": "CLASH"})
	hit(e, {"dmg": maxf(1.0, round(rd * 0.5)), "kb": 0, "ric": true})


## the hero turned this enemy's blow aside
func parried(e) -> void:
	var p = G.Player; var T: Dictionary = e.T
	var dx: float = e.x - p.x; var dz: float = e.z - p.z
	var l: float = G.hypot(dx, dz)
	if l == 0.0: l = 1.0
	G.FX.cancel(e.tele); e.tele = null
	if T.boss:
		e.poise += 170.0 * G.DIFF[G.diff].hp
		return
	e.flash = 1.0; e.tilt = 0.8; e.tiltYaw = atan2(dx, dz); e.barT = 3.5
	if T.id == "b":
		e.st = "stunned"; e.t = 0.0; e.stun = 2.4; e.vx = dx / l * 5.0; e.vz = dz / l * 5.0
		G.FX.num(e.x, e.y + 2.5, e.z, "STUNNED", "word")
	elif T.dummy:
		e.st = "stunned"; e.t = 0.0; e.stun = 1.4
	else:
		e.st = "hit"; e.t = 0.0; e.hitLen = 0.3; e.stun = 1.3; e.vx = dx / l * 9.0; e.vz = dz / l * 9.0; e.fling = 0.4


func kill(e) -> void:
	e.alive = false; e.dying = 0.2; G.FX.cancel(e.tele); e.tele = null; e.mark = 0.0
	if e.mk != null:
		e.mk.visible = false; e.mkL.visible = false
	var T: Dictionary = e.T; var p = G.Player
	p.kills += 1
	if not T.boss: p.addUlt(5)
	if truthy(p.up.get("leech", 0)): p.heal(6 * p.up.leech)
	G.FX.spark(e.x, e.y + T.h * 0.5, e.z, 80 if T.boss else 7, {"col": T.spark, "col2": 0xffffff, "spd": 16 if T.boss else 6, "life": 0.9 if T.boss else 0.28, "grav": 22})
	if T.boss: G.FX.puff(e.x, e.y, e.z, 30, {"spd": 8, "col": 0xb9d6a0})   # a short burst that falls, no lingering specks
	G.FX.ring(e.x, e.y + 0.3, e.z, 0.3, 9.0 if T.boss else 2.2, 0.7 if T.boss else 0.3, T.spark, 0.9)
	G.Orbs.spawn(e.x, e.y + 0.8, e.z, 22 if T.boss else 3, round(T.xp * (1.0 + 0.06 * maxf(0.0, e.camp))))
	G.Audio.sfx("bossDie" if T.boss else "die")
	if T.boss:
		G.Loot.spawn(e.x - 1.2, e.z + 1.5, G.RPG.roll(2, 0.25)); G.Loot.spawn(e.x + 1.2, e.z + 1.5, G.RPG.roll(3, 0.12))
	elif e.camp >= 0 and randf() < 0.2 + p.luck * 0.5 + (0.1 if T.id == "b" else 0.0):
		G.Loot.spawn(e.x, e.z, G.RPG.roll(mini(2, int(floor(e.camp / 4.0))), 0))
	if T.boss:
		G.freeze = maxf(G.freeze, 0.3); G.slow = 1.4; G.R.addShake(7); G.R.doFlash(0xd8ffb0, 0.9)
		G.FX.debris(e.x, e.y, e.z, 24, 0x4a3628, 10, 0.4); G.FX.lightning(e.x, e.y, e.z, 8, 0xb6ff7a, 10)
		e.dying = 1.2; G.ui.onBossDead()


func spike(x: float, z: float, s = null) -> void:
	var k = spk.list[spk.next]
	k.x = x; k.z = z; k.y = G.World.groundY(x, z) - 0.1; k.s = float(s) if truthy(s) else 1.0; k.t = 0.0; k.dur = 0.75
	k.rx = (randf() - 0.5) * 0.5; k.rz = (randf() - 0.5) * 0.5
	spk.next = (spk.next + 1) % spk.n
	G.FX.puff(x, k.y, z, 2, {"spd": 2, "col": 0x8a7a66})
	if randf() < 0.4: G.FX.debris(x, k.y, z, 1, 0x5a4a44, 4, 0.2)


# ---------------------------------------------------------------- per-type behaviour
func face(e, tx: float, tz: float, rate: float, dt: float) -> void:
	e.yaw = G.angDamp(e.yaw, atan2(tx - e.x, tz - e.z), rate, dt)

func step(e, speed: float, dt: float, yaw = null) -> bool:
	var a: float = e.yaw if yaw == null else yaw
	return G.World.move(e, sin(a) * speed * dt, cos(a) * speed * dt, true)

## only so many may strike at once, and never two in the same breath: the rest keep their distance and wait their turn
func mayAttack(_e) -> bool:
	if atkN >= maxAtk or atkGap > 0.0: return false
	atkN += 1; atkGap = 0.3
	return true


func _ai(e, dt: float, p, d: float) -> void:
	match e.T.id:
		"m": _ai_m(e, dt, p, d)
		"s": _ai_s(e, dt, p, d)
		"b": _ai_b(e, dt, p, d)
		"d": _ai_d(e, dt)
		"D": _ai_D(e, dt, p, d)
		"W": _ai_W(e, dt, p, d)


func _ai_m(e, dt: float, p, d: float) -> void:
	var b: Node3D = e.rig.body
	var sq := 1.0; var hop := 0.0
	match e.st:
		"idle":
			if e.aggro or d < 10.0:
				e.aggro = true; e.st = "chase"; e.t = 0.0
			else:
				e.hop += dt
				if e.hop > 2.2:
					e.hop = 0.0; e.yaw = randf() * 6.28
				if e.hop < 0.3 and G.hypot(e.x - e.hx, e.z - e.hz) < 3.0:
					step(e, 1.5, dt); hop = sin(e.hop / 0.3 * PI) * 0.25
		"chase":
			face(e, p.x, p.z, 7, dt); e.hop += dt
			var cyc: float = fmod(e.hop, 0.62); var ready: bool = e.cd <= 0.0
			if cyc < 0.34:   # one hop: in when it is this one's turn, otherwise round the hero at arm's length
				if d > 3.6 or (ready and d > 1.9): step(e, 4.8, dt)
				elif d < 2.3 and not ready: step(e, 3.2, dt, e.yaw + PI)
				elif step(e, 3.4, dt, e.yaw + e.side * 1.45): e.side = -e.side
				hop = sin(cyc / 0.34 * PI) * 0.55; sq = 1.0 + hop * 0.35
			else: sq = 0.86
			if d < 2.4 and ready and cyc > 0.34 and mayAttack(e):
				e.st = "wind"; e.t = 0.0
			if d > 26.0:
				e.aggro = false; e.st = "idle"
		"wind":
			face(e, p.x, p.z, 10, dt); sq = 1.0 - 0.36 * minf(1.0, e.t / 0.4)
			e.flash = maxf(e.flash, (int(floor(e.t * 16.0)) % 2) * 0.6)
			if e.t >= 0.44:
				e.st = "lunge"; e.t = 0.0; e.hitP = false; G.Audio.sfx("hop")
		"lunge":
			step(e, 10.5 * (1.0 - e.t / 0.3 * 0.5), dt); hop = sin(minf(1.0, e.t / 0.3) * PI) * 0.7; sq = 1.25
			if not e.hitP and d < 1.12 and absf(p.y - e.y) < 1.3:
				e.hitP = true; p.tryHit(10, e.x, e.z, 6, e)
			if e.st == "lunge" and e.t >= 0.3:
				e.st = "rest"; e.t = 0.0; e.cd = 1.0 + randf() * 0.9
				if randf() < 0.4: e.side = -e.side
		"rest":
			sq = 0.9
			if e.t >= 0.5:
				e.st = "chase"; e.t = 0.0
		"hit":
			sq = 1.2
			if e.t >= (e.hitLen if e.hitLen else 0.28):
				e.st = "chase"; e.t = 0.0
	b.position.y = hop; b.rotation.z = 0.0; b.scale = Vector3(1.0 / sqrt(sq), sq, 1.0 / sqrt(sq))
	if e.rig.has("ears"):
		var w: float = sin(G.time * 9.0 + e.ph) * 0.08 - hop * 0.5
		e.rig.ears.rotation.x = w


func _ai_s(e, dt: float, p, d: float) -> void:
	var b: Node3D = e.rig.body; var cap: Node3D = e.rig.cap
	var infl := 1.0; var glow := 0.3
	b.rotation.z = sin(G.time * 5.0 + e.ph) * 0.07
	match e.st:
		"idle":
			if e.aggro or d < 12.0:
				e.aggro = true; e.st = "chase"; e.t = 0.0
		"chase":
			face(e, p.x, p.z, 5, dt)
			if d < 5.5:   # backs away; cornered, it sidles along the wall
				if step(e, 2.7, dt, e.yaw + PI): step(e, 2.2, dt, e.yaw + e.side * 1.57)
			elif d > 10.5: step(e, 2.2, dt)
			elif step(e, 1.2, dt, e.yaw + e.side * 1.57): e.side = -e.side
			if e.cd <= 0.0 and d < 14.0 and d > 3.0 and mayAttack(e):
				e.st = "wind"; e.t = 0.0; e.tx = p.x + G.input.mx * 1.2; e.tz = p.z + G.input.mz * 1.2
				e.tele = G.FX.tele(e.tx, e.tz, 1.6, 1.42, 0xc45cff); G.Audio.sfx("sporeUp")
			if d > 28.0:
				e.aggro = false; e.st = "idle"
		"wind":
			face(e, e.tx, e.tz, 8, dt); infl = 1.0 + 0.45 * minf(1.0, e.t / 0.6); glow = 0.3 + 0.9 * minf(1.0, e.t / 0.6)
			if e.t >= 0.62:
				var T := 0.8; var dx: float = e.tx - e.x; var dz: float = e.tz - e.z
				var ty: float = G.World.groundY(e.tx, e.tz); var y0: float = e.y + 1.5
				G.Proj.spawn({"x": e.x, "y": y0, "z": e.z, "vx": dx / T, "vz": dz / T, "vy": (ty - y0) / T + 0.5 * 20.0 * T, "grav": 20.0, "team": 1, "dmg": 10, "r": 1.6, "life": T + 0.05, "kind": "spore", "col": 0xd77aff, "tx": e.tx, "tz": e.tz})
				e.st = "flee"; e.t = 0.0; e.cd = 2.6 + randf() * 1.2; e.tele = null; G.Audio.sfx("sporeShot")
		"flee":   # it shoots, then makes distance
			infl = 0.85; face(e, p.x, p.z, 6, dt)
			if step(e, 4.6 * (1.0 - e.t / 0.9), dt, e.yaw + PI): e.side = -e.side
			if e.t >= 0.8:
				e.st = "chase"; e.t = 0.0
		"rest":
			infl = 0.85
			if e.t >= 0.5:
				e.st = "chase"; e.t = 0.0
		"hit":
			infl = 0.8
			if e.t >= (e.hitLen if e.hitLen else 0.3) + 0.06:
				e.st = "chase"; e.t = 0.0
	cap.scale = Vector3(infl, (1.0 + (infl - 1.0) * 0.5) if 2.0 - infl * 0.9 > 0.6 else 0.6, infl)
	if e.cGills != null: e.cGills.albedo_color = Color(minf(1.1, glow), 0.42 * glow, 0.8 * glow)


func _ai_b(e, dt: float, p, d: float) -> void:
	var rig: Dictionary = e.rig
	var run := 0.0; var head := 0.0
	match e.st:
		"idle":
			if e.aggro or d < 11.0:
				e.aggro = true; e.st = "chase"; e.t = 0.0
		"chase":
			face(e, p.x, p.z, 4, dt)
			if d > 6.5:
				step(e, 3.4, dt); run = 3.4
			elif d < 3.5:
				step(e, 2.2, dt, e.yaw + PI); run = 2.2
			else:
				step(e, 1.5, dt, e.yaw + e.side * 1.57); run = 1.5
			if e.cd <= 0.0 and d < 9.5 and absf(G.angDiff(e.yaw, atan2(p.x - e.x, p.z - e.z))) < 0.5 and mayAttack(e):
				e.st = "wind"; e.t = 0.0; e.tele = G.FX.teleLine(e.x, e.z, e.yaw, 12, 1.7, 0.8, 0xff5a3c); G.Audio.sfx("boarWind")
			if d > 28.0:
				e.aggro = false; e.st = "idle"
		"wind":
			if e.t < 0.5:
				face(e, p.x, p.z, 6, dt)
				if e.tele != null and e.tele.on:
					e.tele.m.rotation.y = e.yaw; e.tele.core.rotation.y = e.yaw
					var cx: float = e.x + sin(e.yaw) * 6.0; var cz: float = e.z + cos(e.yaw) * 6.0
					e.tele.m.position.x = cx; e.tele.m.position.z = cz; e.tele.core.position.x = cx; e.tele.core.position.z = cz
			run = 9.0; head = 0.3; rig.body.position.z = -0.25 * minf(1.0, e.t / 0.5)
			if randf() < 0.5: G.FX.puff(e.x - sin(e.yaw) * 0.8, e.y, e.z - cos(e.yaw) * 0.8, 1, {"spd": 1.5})
			if e.t >= 0.8:
				e.st = "charge"; e.t = 0.0; e.hitP = false; e.tele = null; rig.body.position.z = 0.0; G.Audio.sfx("boarGo")
		"charge":
			run = 14.0; head = 0.35
			var sx := sin(e.yaw as float); var sz := cos(e.yaw as float)
			var blocked := step(e, 14, dt)
			if randf() < 0.8: G.FX.puff(e.x, e.y, e.z, 1, {"spd": 1.5})
			if not e.hitP and d < 1.45 and absf(p.y - e.y) < 1.4:
				e.hitP = true; p.tryHit(16, e.x, e.z, 12, e)
			if e.st == "charge":   # (otherwise the charge was parried)
				# it does not care who is in the way: anything it runs through is trampled and thrown aside
				for j in list.size():
					var o = list[j]
					if is_same(o, e) or not o.alive or not o.active or o.T.boss or o.T.dummy or o.trampT > G.time or G.hypot(o.x - e.x, o.z - e.z) > e.r + o.r + 0.15 or absf(o.y - e.y) > 1.4: continue
					var side: float = 1.0 if (o.x - e.x) * sz - (o.z - e.z) * sx > 0.0 else -1.0
					o.trampT = G.time + 0.6
					hit(o, {"dmg": maxf(3.0, round(p.atk * 0.8)), "kb": 11, "kx": sx * 0.7 + sz * side * 0.7, "kz": sz * 0.7 - sx * side * 0.7, "heavy": true, "fling": true, "ric": true, "word": "TRAMPLED"})
				if blocked and e.t > 0.1:
					e.st = "stunned"; e.t = 0.0; e.stun = 1.9; G.R.addShake(2.5)
					G.FX.debris(e.x + sx, e.y, e.z + sz, 6, 0x7a6a55, 5); G.FX.num(e.x, e.y + 2.4, e.z, "STUNNED", "word"); G.Audio.sfx("thud")
				elif e.t >= 1.15:
					e.st = "rest"; e.t = 0.0; e.cd = 1.6 + randf()
		"stunned":
			head = -0.3; rig.body.rotation.z = sin(G.time * 26.0) * 0.05
			if e.stun <= 0.0:
				e.st = "chase"; e.t = 0.0; e.cd = 1.0; rig.body.rotation.z = 0.0
		"rest":
			if e.t >= 0.7:
				e.st = "chase"; e.t = 0.0
		"hit":
			head = -0.2
			if e.t >= 0.25:
				e.st = "chase"; e.t = 0.0
	e.ph += run * dt * 2.4
	var s: float = sin(e.ph) * minf(1.0, run / 3.0) * 0.8
	rig.legs[0].rotation.x = s; rig.legs[1].rotation.x = -s; rig.legs[2].rotation.x = -s; rig.legs[3].rotation.x = s
	rig.body.rotation.x = head; rig.body.position.y = absf(cos(e.ph)) * 0.06 * minf(1.0, run / 3.0)
	if e.cEyes != null: e.cEyes.albedo_color = G.col(0xffd040 if (e.st == "wind" or e.st == "charge") else 0xff5a3c)


## the target dummy only takes it; its health comes back when it is left alone
func _ai_d(e, dt: float) -> void:
	if e.regenT > 0.0:
		e.regenT -= dt
		if e.regenT <= 0.0: e.hp = e.maxHp
	if e.st != "stunned": e.st = "idle"
	e.rig.body.rotation.z = 0.0


## the striker swings a log on a slow, loud beat: something to practise the parry on
func _ai_D(e, dt: float, p, d: float) -> void:
	var arm: Node3D = e.rig.arm
	var a := 1.3
	_ai_d(e, dt)
	if e.sw == 1:
		a = G.lerp(1.3, 2.6, G.outCubic(minf(1.0, e.swT / 0.5)))
		e.flash = maxf(e.flash, ((int(floor(e.swT * 16.0)) % 2) * 0.7) if e.swT > 0.5 else 0.0)
		if e.swT >= 0.8:
			e.sw = 2; e.swT = 0.0; e.hitP = false; e.tele = null; G.Audio.sfx("swingBig")
	elif e.sw == 2:
		a = G.lerp(2.6, -1.5, minf(1.0, e.swT / 0.14))
		if not e.hitP and e.swT >= 0.05:
			e.hitP = true
			if d < 2.6 and absf(p.y - e.y) < 1.3: p.tryHit(3, e.x, e.z, 5, e)
		if e.swT >= 0.5:
			e.sw = 0; e.cd = 1.5
	elif e.sw == 3:
		a = 1.3 + e.swT * 14.0
		if e.stun <= 0.0:
			e.sw = 0; e.cd = 1.2; e.st = "idle"
	elif d < 4.2 and e.cd <= 0.0 and not p.dead:
		e.sw = 1; e.swT = 0.0; e.tele = G.FX.tele(e.x, e.z, 2.6, 0.8, 0xff7a3c); G.Audio.sfx("sporeUp")
	e.swT = e.swT + dt
	if e.st == "stunned" and e.sw != 3:
		e.sw = 3; e.swT = 0.0
	arm.rotation.y = a if e.sw == 3 else G.damp(arm.rotation.y, a, 45, dt)


## the warden
func _ai_W(e, dt: float, p, d: float) -> void:
	var rig: Dictionary = e.rig; var W = G.World; var ar = W.arena
	var ph2: bool = e.phase == 2
	var aL := 0.25; var aR := 0.25; var aLz := 0.22; var aRz := -0.22; var lean := 0.0; var cy := 0.0; var by := 0.0
	var sway := sin(G.time * 1.6) * 0.04
	match e.st:
		"sleep":
			lean = 0.75; aL = 0.9; aR = 0.9; by = -0.9; rig.eyes.visible = false; rig.heart.visible = false
		"intro":
			var u: float = minf(1.0, e.t / 1.6)
			lean = G.lerp(0.75, -0.25, G.outBack(u)); aL = G.lerp(0.9, -0.6, u); aR = aL; by = G.lerp(-0.9, 0.0, u)
			rig.eyes.visible = true; rig.heart.visible = true
			if not e.roared and e.t > 1.3:
				e.roared = true; G.R.addShake(5); G.Audio.sfx("roar")
				G.FX.ring(e.x, e.y + 0.3, e.z, 1, 14, 0.8, 0xb6ff7a, 0.8); G.FX.puff(e.x, e.y, e.z, 20, {"spd": 7})
			if e.t >= 2.3:
				e.st = "idle"; e.t = 0.0; e.cd = 0.9
		"idle":
			face(e, p.x, p.z, 2.6, dt); lean = sway
			if d > 6.5:
				step(e, 3.0 if ph2 else 2.3, dt); by = absf(sin(G.time * 5.0)) * 0.12
			if e.cd <= 0.0:
				if not ph2 and e.hp < e.maxHp * 0.5:
					e.st = "summon"; e.t = 0.0
				else:
					var r := randf()
					var pk: String
					if d < 5.5: pk = "sweep" if r < 0.55 else ("roots" if r < 0.8 else "leap")
					else: pk = "roots" if r < 0.5 else ("leap" if (r < 0.85 or not ph2) else "rain")
					if ph2 and r > 0.82: pk = "rain"
					if pk == e.last: pk = "leap" if pk == "roots" else "roots"
					e.last = pk; e.st = pk; e.t = 0.0; e.done = false; e.n = 0
					if pk == "sweep":
						e.tele = G.FX.tele(e.x, e.z, 5.6, 0.75, 0xff7a3c); G.Audio.sfx("bossWind")
					elif pk == "roots":
						e.lines = []
						var n := 5 if ph2 else 3; var base := atan2(p.x - e.x, p.z - e.z)
						for i in n:
							var yw: float = base + (i - (n - 1) / 2.0) * 0.42
							e.lines.append({"yaw": yw, "h": G.FX.teleLine(e.x, e.z, yw, 17, 1.7, 0.9, 0xff7a3c)})
						G.Audio.sfx("bossWind")
					elif pk == "leap":
						e.tx = p.x; e.tz = p.z; e.sx = e.x; e.sz = e.z
						e.tele = G.FX.tele(e.tx, e.tz, 4.4, 1.15, 0xff5a3c); G.Audio.sfx("bossWind")
					elif pk == "rain": G.Audio.sfx("bossWind")
		"sweep":
			face(e, p.x, p.z, 3 if e.t < 0.5 else 0, dt)
			var u: float = e.t / 0.75
			aRz = -1.5
			aR = G.lerp(0.3, -1.4, minf(1.0, u * 1.4)) if u < 1.0 else G.lerp(-1.4, 1.5, minf(1.0, (e.t - 0.75) / 0.14))
			cy = (-0.7 * minf(1.0, u * 1.3)) if u < 1.0 else G.lerp(-0.7, 0.9, minf(1.0, (e.t - 0.75) / 0.14))
			lean = 0.25
			if not e.done and e.t >= 0.78:
				e.done = true; e.tele = null; G.R.addShake(3.5); G.Audio.sfx("bossHit")
				G.FX.ring(e.x, e.y + 0.4, e.z, 1.5, 6.2, 0.3, 0xffb070, 0.9); G.FX.puff(e.x, e.y, e.z, 14, {"spd": 7})
				G.FX.slash({"x": e.x, "y": e.y + 1.2, "z": e.z, "yaw": e.yaw, "r": 5.8, "dir": -1, "roll": 0.05, "col": 0xffa060, "dur": 0.26})
				if d < 5.8 and p.y < e.y + 1.9: p.tryHit(23, e.x, e.z, 13, e)
			if e.t >= 1.35:
				e.st = "idle"; e.t = 0.0; e.cd = 0.4 if ph2 else 0.8
		"roots":
			lean = 0.5 * minf(1.0, e.t / 0.5); aL = 1.1 * minf(1.0, e.t / 0.6); aLz = 0.05; cy = 0.25
			if e.t >= 0.9:
				var k := int(floor((e.t - 0.9) / 0.045))
				while e.n <= k and e.n < 13:
					var dist: float = 2.5 + e.n * 1.2
					for L in e.lines:
						var x: float = e.x + sin(L.yaw) * dist; var z: float = e.z + cos(L.yaw) * dist
						if G.hypot(x - ar.x, z - ar.z) < 14.0:
							spike(x, z, 0.8 + randf() * 0.5)
							if G.hypot(p.x - x, p.z - z) < 1.3 and p.y < W.groundY(x, z) + 1.6: p.tryHit(20, x, z, 8, null)
					if e.n == 0:
						G.R.addShake(2.5); G.Audio.sfx("roots")
					e.n += 1
			if e.t >= 1.8:
				e.st = "idle"; e.t = 0.0; e.cd = 0.45 if ph2 else 0.9
		"leap":
			var T1 := 1.15
			if e.t < T1:
				if e.t < 0.3:
					lean = 0.5; by = -0.5 * e.t / 0.3
				else:
					var v: float = (e.t - 0.3) / (T1 - 0.3)
					e.x = G.lerp(e.sx, e.tx, G.inOut(v)); e.z = G.lerp(e.sz, e.tz, G.inOut(v)); by = sin(v * PI) * 7.5; aL = -2.4; aR = -2.4; lean = -0.2
			elif not e.done:
				e.done = true; e.tele = null; e.ringR = 0.0; G.R.addShake(6); G.freeze = maxf(G.freeze, 0.06); G.Audio.sfx("slam")
				G.FX.ring(e.x, e.y + 0.15, e.z, 1, 5.2, 0.35, 0xffffff, 1); G.FX.debris(e.x, e.y, e.z, 14, 0x6a5a48, 8, 0.3); G.FX.puff(e.x, e.y, e.z, 20, {"spd": 8})
				G.FX.lightning(e.x, e.y, e.z, 5, 0xb6ff7a, 7); G.R.flashLight(e.x, e.y + 2.0, e.z, 0xb6ff7a, 3, 0.4, 14)
				if G.hypot(e.x - p.x, e.z - p.z) < 4.6 and p.y < e.y + 1.9: p.tryHit(30, e.x, e.z, 14, null)
			else:
				lean = 0.55; aL = 0.9; aR = 0.9; by = -0.35; e.ringR += 12.0 * dt   # shockwave: hop or dash through it
				if e.ringR < 15.0:
					if not truthy(e.ringFx) or e.ringFx < e.ringR - 1.2:
						e.ringFx = e.ringR; G.FX.ring(e.x, e.y + 0.12, e.z, e.ringR, e.ringR + 1.3, 0.22, 0xffd9a0, 0.8)
					if not e.ringHit and absf(d - e.ringR) < 0.7 and p.y < e.y + 0.7:
						if truthy(p.tryHit(15, e.x, e.z, 9, null)): e.ringHit = true
			if e.t >= T1 + 1.75:
				e.st = "idle"; e.t = 0.0; e.cd = 0.5 if ph2 else 0.9; e.ringHit = false; e.ringFx = 0.0
		"rain":
			lean = -0.3; aL = -2.6 + sin(G.time * 20.0) * 0.1; aR = aL
			var k := int(floor(e.t / 0.26))
			while e.n <= k and e.n < 8:
				var a := randf() * 6.28; var rr: float = (randf() * 3.5) if e.n % 2 else 0.0
				var x: float = p.x + cos(a) * rr; var z: float = p.z + sin(a) * rr
				if G.hypot(x - ar.x, z - ar.z) < 12.5:
					G.Proj.spawn({"x": x, "y": W.groundY(x, z), "z": z, "vx": 0.0, "vz": 0.0, "team": 1, "dmg": 15, "r": 1.9, "life": 0.8, "kind": "burst", "col": 0xff7a3c})
				e.n += 1
			if e.t >= 2.9:
				e.st = "idle"; e.t = 0.0; e.cd = 0.8
		"summon":
			lean = -0.4; aL = -2.8; aR = -2.8
			if not e.done and e.t > 0.7:
				e.done = true; e.phase = 2; G.R.addShake(5); G.Audio.sfx("roar"); G.R.doFlash(0xff8a50, 0.5)
				G.FX.ring(e.x, e.y + 0.3, e.z, 1, 13, 0.7, 0xff8a50, 0.9)
				e.cEyes.albedo_color = G.col(0xff8a3c); e.cHeart.albedo_color = G.col(0xff8a3c); G.ui.callout("THE WARDEN RAGES")
				for i in 3:
					var a := i / 3.0 * 6.28 + 0.5
					var m = spawn("m", ar.x + cos(a) * 7.0, ar.z + sin(a) * 7.0, -1)
					m.aggro = true; m.active = true; m.rig.root.visible = true
					G.FX.puff(m.x, m.y, m.z, 8, {"spd": 3})
			if e.t >= 1.6:
				e.st = "idle"; e.t = 0.0; e.cd = 0.5
		"stagger":
			lean = 0.8; aL = 1.0; aR = 1.0; by = -0.8
			if e.t >= 2.2:
				e.st = "idle"; e.t = 0.0; e.cd = 0.5
	rig.body.position.y = by; rig.chest.rotation.x = lean; rig.chest.rotation.y = cy
	rig.armL.rotation.x = aL; rig.armR.rotation.x = aR; rig.armL.rotation.z = aLz; rig.armR.rotation.z = aRz
	rig.head.rotation.x = -lean * 0.5 + sin(G.time * 2.0) * 0.04
	rig.heart.rotation.y += dt * 2.0; rig.heart.scale = Vector3.ONE * (1.0 + sin(G.time * (9.0 if ph2 else 4.0)) * 0.15)


# ---------------------------------------------------------------- every frame
func update(dt: float) -> void:
	var p = G.Player; var W = G.World
	var frozen: bool = G.ultFreeze > 0.0
	var an := 0; var links := 0
	var tok = G.DIFF[G.diff].get("tok", 0)
	maxAtk = tok if truthy(tok) else 2
	if atkGap > 0.0: atkGap -= dt
	for e in list:
		if e.alive and e.active and not e.T.boss and not e.T.dummy and (e.st == "wind" or e.st == "lunge" or e.st == "charge"): an += 1
	atkN = an
	var i := list.size()
	while i > 0:
		i -= 1
		var e = list[i]
		var d: float = G.hypot(e.x - p.x, e.z - p.z)
		var root: Node3D = e.rig.root
		if not e.alive:
			if e.dying > 0.0:
				e.dying -= dt
				var s: float = maxf(0.01, e.dying / 1.2) if e.T.boss else 1.0 + (0.2 - e.dying) * 3.0
				root.scale = Vector3.ONE * s
				if e.dying <= 0.0: root.visible = false
			continue
		var act: bool = d < 36.0 or (e.T.boss and e.st != "sleep")
		if act != e.active:
			e.active = act; root.visible = act
			if not act:
				G.FX.cancel(e.tele); e.tele = null; e.mark = 0.0; e.fling = 0.0
				if e.mk != null:
					e.mk.visible = false; e.mkL.visible = false
				if not e.T.boss:
					e.hp = e.maxHp; e.x = e.hx; e.z = e.hz; e.y = W.groundY(e.x, e.z); e.st = "idle"; e.aggro = false; e.vx = 0.0; e.vz = 0.0; e.vy = 0.0
		if not act: continue
		e.t += dt
		if e.poiseLock > 0.0: e.poiseLock -= dt
		if e.cd > 0.0 and not frozen: e.cd -= dt * G.DIFF[G.diff].agg
		if e.flash > 0.0: e.flash = maxf(0.0, e.flash - dt * 6.0)
		if e.barT > 0.0: e.barT -= dt
		# physics
		var g: float = W.groundY(e.x, e.z)
		if e.y > g + 0.3 or e.vy > 0.0:
			e.vy -= 24.0 * dt; e.y += e.vy * dt; e.air = true
			if e.y <= g and e.vy <= 0.0:
				e.y = g; e.air = false
				if e.spiked:
					e.spiked = false
					hit(e, {"dmg": round(8.0 * (1.0 + p.lvl * 0.03)), "kb": 0, "cx": e.x, "cz": e.z, "heavy": true})
					G.FX.ring(e.x, e.y + 0.1, e.z, 0.3, 2, 0.25, 0xffffff, 0.8); G.FX.puff(e.x, e.y, e.z, 6, {"spd": 3}); G.R.addShake(1.5); G.Audio.sfx("thud")
				e.vy = 0.0
				if e.alive: e.stun = maxf(e.stun, 0.45)
		else:
			e.y = g; e.air = false
		if not e.alive: continue
		if e.ricT > 0.0: e.ricT -= dt
		if e.vx != 0.0 or e.vz != 0.0:
			var sp: float = G.hypot(e.vx, e.vz)
			var blocked: bool = W.move(e, e.vx * dt, e.vz * dt, true)
			if e.fling > 0.0:
				e.fling -= dt; e.tilt = maxf(e.tilt, 0.9)
				if sp > 5.0:
					if blocked and W.solidAhead(e, e.vx / sp, e.vz / sp): wallSlam(e, sp)
					elif not (e.ricT > 0.0):
						for j in list.size():
							var o = list[j]
							if is_same(o, e) or not o.alive or not o.active or o.st == "sleep" or o.ricT > 0.0: continue
							var rr: float = e.r + o.r + 0.12
							if absf(o.x - e.x) > rr or absf(o.z - e.z) > rr or absf(o.y - e.y) > 1.6 or G.hypot(o.x - e.x, o.z - e.z) > rr: continue
							clash(e, o)
							break
				if not e.alive: continue
			var k: float = exp(-(2.2 if e.fling > 0.0 else 7.0) * dt)
			e.vx *= k; e.vz *= k
			if absf(e.vx) + absf(e.vz) < 0.05:
				e.vx = 0.0; e.vz = 0.0
		elif e.fling > 0.0: e.fling = 0.0
		if e.stun > 0.0 and e.st != "stagger": e.stun -= dt
		var busy: bool = e.air or e.fling > 0.0 or (e.stun > 0.0 and e.st != "stunned" and not e.T.boss)
		if not frozen and not busy: _ai(e, dt, p, d)
		elif not e.T.boss:
			e.rig.body.rotation.z = (sin(G.time * 22.0 + e.ph) * 0.35) if e.air else (sin(G.time * 30.0) * 0.08)
			if not frozen and e.st != "stunned" and e.st != "charge":
				if e.st == "wind":
					G.FX.cancel(e.tele); e.tele = null
				e.st = "hit"; e.t = 0.0; e.hitLen = 0.2
		# soft separation
		var j2 := i
		while j2 > 0:
			j2 -= 1
			var o = list[j2]
			if not o.alive or not o.active or o.T.boss != e.T.boss: continue
			var dx: float = e.x - o.x; var dz: float = e.z - o.z; var rr2: float = e.r + o.r
			var d2 := dx * dx + dz * dz
			if d2 < rr2 * rr2 and d2 > 1e-4:
				var dd := sqrt(d2); var push := (rr2 - dd) * 0.5 / dd
				W.move(e, dx * push, dz * push, true); W.move(o, -dx * push, -dz * push, true)
		var pd: float = G.hypot(e.x - p.x, e.z - p.z); var pr: float = e.r + p.r * 0.8   # the hero cannot walk through enemies
		if pd < pr and pd > 1e-3 and not e.air and p.y < e.y + e.T.h * 0.6 and p.st != "dash" and p.st != "ult":
			var k2 := (pr - pd) / pd
			W.move(p, (p.x - e.x) * k2, (p.z - e.z) * k2)
		var tr: float = e.tiltYaw - e.yaw
		if e.tilt > 0.01: e.tilt *= exp(-9.0 * dt)
		else: e.tilt = 0.0
		root.position = Vector3(e.x, e.y, e.z); root.rotation = Vector3(e.tilt * cos(tr), e.yaw, -e.tilt * sin(tr))
		var q: float = e.sq
		root.scale = Vector3(1.0 + q * 0.6, 1.0 - q, 1.0 + q * 0.6)
		if q > 0.005: e.sq = q * exp(-13.0 * dt)
		else: e.sq = 0.0
		e.rig.mat.set_shader_parameter("flash", e.flash * 0.6)
		# (the health bar is drawn by the HUD from barT, hp, maxHp, x, y, z and T.h)
		if e.mark > 0.0:   # Ember Link: a coal over its head, and a thread of fire back to the hero while it is in reach
			e.mark -= dt
			if e.mk == null:
				var mk := MeshInstance3D.new(); mk.mesh = mkGeo; mk.material_override = mkMat
				mk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var mkL := Node3D.new()
				var box := MeshInstance3D.new(); box.mesh = lineGeo; box.material_override = lineMat; box.position = Vector3(0, 0, 0.5)
				box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; box.custom_aabb = AABB(Vector3(-200, -200, -200), Vector3(400, 400, 400))
				mkL.add_child(box)
				scene.add_child(mk); scene.add_child(mkL)
				e.mk = mk; e.mkL = mkL
			var hy: float = e.y + e.T.h * 0.55; var dd2: float = G.hypot(e.x - p.x, e.z - p.z) - e.r
			var blink: bool = e.mark < 1.0 and int(floor(e.mark * 10.0)) % 2 == 0
			var inR: bool = dd2 < 15.0 and dd2 > 3.2 and not p.dead and e.mark > 0.0
			e.mk.visible = e.mark > 0.0 and not blink
			e.mk.position = Vector3(e.x, e.y + e.T.h + 0.8 + sin(G.time * 6.0) * 0.08, e.z); e.mk.rotation.y += dt * 5.0
			e.mkL.visible = inR and not blink
			if inR:
				links += 1
				var w: float = 0.05 + 0.02 * sin(G.time * 30.0 + e.ph)
				var from := Vector3(p.x, p.y + 1.25, p.z); var to := Vector3(e.x, hy, e.z)
				e.mkL.scale = Vector3.ONE; e.mkL.position = from
				e.mkL.look_at(to, Vector3.UP, true)
				e.mkL.scale = Vector3(w, w, from.distance_to(to))
		elif e.mk != null and (e.mk.visible or e.mkL.visible):
			e.mk.visible = false; e.mkL.visible = false
	p.linkN = links
	# root spikes
	var any := false
	var mm: MultiMesh = spk.im.multimesh
	for n in spk.n:
		var k = spk.list[n]
		if k.t >= k.dur: continue
		any = true; k.t += dt
		var u: float = k.t / k.dur
		var h: float = (u / 0.12) if u < 0.12 else (maxf(0.0, 1.0 - (u - 0.7) / 0.3) if u > 0.7 else 1.0)
		if k.t >= k.dur: mm.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		else: mm.set_instance_transform(n, Transform3D(Basis.from_euler(Vector3(k.rx, 0.0, k.rz), EULER_ORDER_XYZ) * Basis.from_scale(Vector3(k.s, maxf(k.s * h, 1e-4), k.s)), Vector3(k.x, k.y, k.z)))
	spk.dirty = any


func aggroCount() -> int:
	var n := 0
	for e in list:
		if e.alive and e.active and e.aggro: n += 1
	return n


func startBoss() -> void:
	var b = boss
	if b == null or b.st != "sleep": return
	b.st = "intro"; b.t = 0.0; b.active = true; b.rig.root.visible = true; b.aggro = true
