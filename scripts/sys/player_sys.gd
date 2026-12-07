class_name PlayerSys extends RefCounted
## The hero: movement, lock-on, the four-hit ground combo whose hits land as the blade sweeps past,
## launcher into air combo into slam, dash with i-frames, a parry on a standing dash with its riposte,
## gauntlet bolts and beam, the Ember Link that flies the hero to a marked enemy, six active skills, the ultimate,
## and a jointed procedural animation with wind-up, strike and follow-through.

const SPEED := 6.4
const GRAV := 30.0
const W0 := 0.03
const W1 := 0.07
const ATK := [
	{"dur": 0.33, "hit": 0.13, "pow": 10.0, "r": 2.7, "half": 1.4, "lunge": 7.0, "dir": 1, "roll": 0.14, "kb": 3.5, "stop": 0.05, "shake": 1.2},
	{"dur": 0.33, "hit": 0.13, "pow": 10.0, "r": 2.7, "half": 1.4, "lunge": 7.0, "dir": -1, "roll": -0.14, "kb": 3.5, "stop": 0.05, "shake": 1.2},
	{"dur": 0.40, "hit": 0.16, "pow": 14.0, "r": 3.0, "half": 0.85, "lunge": 9.0, "dir": 1, "roll": 1.05, "pitch": -0.5, "kb": 5.0, "stop": 0.065, "shake": 1.8, "chop": true},
	{"dur": 0.62, "hit": 0.22, "pow": 24.0, "r": 3.3, "half": 3.2, "lunge": 4.0, "dir": 1, "roll": 0.0, "kb": 13.0, "stop": 0.1, "shake": 3.2, "name": "EMBER ARC", "spin": true},
]
const AIR := [
	{"pow": 9.0, "dir": 1, "roll": 0.3}, {"pow": 9.0, "dir": -1, "roll": -0.3}, {"pow": 13.0, "dir": 1, "roll": 1.05, "spike": true},
	{"pow": 9.0, "dir": -1, "roll": 0.5}, {"pow": 9.0, "dir": 1, "roll": -0.5},
]
const SKN := {"whirl": "BLADE STORM", "rush": "PIERCING LINE", "quake": "EARTHSPLITTER", "volley": "EMBER VOLLEY", "pillar": "FLARE PILLAR", "blink": "FLASH STEP"}
const SLASH_COL := 0x7ff0ff
const EMBER := 0xffb347
const CH := ["bodyY", "bodyRx", "bodyRz", "spin", "hipsRy", "chestRy", "chestRx", "headRx", "headRy", "shRy", "aRz", "aRx", "elR", "swX", "shLy", "aLz", "aLx", "elL", "legL", "legR", "knL", "knR"]
# channels that settle on a spring instead of a plain ease
const SPR := {"bodyY": 1, "bodyRx": 1, "bodyRz": 1, "chestRx": 1, "headRx": 1, "headRy": 1}
const FIGHT := {"atk": 1, "airatk": 1, "launch": 1, "slam": 1, "skill": 1, "beam": 1, "ult": 1, "hurt": 1, "parry": 1, "zip": 1}
const KICK := {"land": -5.0, "launch": -2.6, "dash": 3.2, "hurt": -3.2, "atk": 1.3, "airatk": 1.2, "slam": 3.4, "skill": 2.2, "beam": -1.6, "ult": 3.0, "air": 1.6, "zip": 3.4, "parry": -1.8}

# ---- the rig and the pose
var rig := {}
var pose := {}
var cur := {}
var cv := {}
var hitSet := []          # enemies already struck by the swing in progress
var up := {}              # passive upgrades, set by the RPG

# ---- body
var x := 0.0
var y := 0.0
var z := 0.0
var visY := 0.0
var vx := 0.0
var vy := 0.0
var vz := 0.0
var yaw := PI
var r := 0.42
var st := "move"
var pst := "move"
var t := 0.0
var spd := 0.0
var running := false
var runT := 0.0
var turn := 0.0
var ph := 0.0
var stepT := 0.0
var stepDust := 0.0
var stepSide := false
var slideT := 0.0
var mvx := 0.0
var mvz := 0.0
var pmx := 0.0
var pmz := 0.0
var sq := 0.0
var sqV := 0.0
var lf := 0.0
var ls := 0.0
var combatT := 0.0
var flash := 0.0
var mv := {"x": 0.0, "z": 0.0}

# ---- vitals and counters
var hp = 100.0
var en = 100.0
var pots = 3
var potMax = 3
var kills = 0
var combo = 0
var maxCombo = 0
var comboT := 0.0
var ult = 0.0
var dead := false
var iframes := 0.0
var hurtT := 0.0
var hitCount = 0
var heatT := 0.0

# ---- fighting
var atkN := 0
var hitDone := false
var vfx := false
var buf := ""             # the remembered press: "", "atk", "heavy", "dash", "s0".."s3"
var bufT := 0.0
var swing := {"d": 1.0, "crit": false}
var comboResetT := 0.0
var rip := false
var linkStrike := false
var magT = null
var magD := 0.0
var airN := 0
var airStep := 0
var hang := 0.0
var airDash := false
var dashCd := 0.0
var dashN := 1
var dashDir := 0.0
var dashEdge := 0.0
var perfect := false
var parryCd := 0.0
var parried := false
var counterT := 0.0
var lock = null
var soft = null
var softT := 0.0
var linkN = 0             # how many enemies carry the ember mark (the enemies keep this count)
var zipT = null
var zipN := 0
var zx0 := 0.0
var zy0 := 0.0
var zz0 := 0.0
var zx1 := 0.0
var zy1 := 0.0
var zz1 := 0.0
var zipLen := 0.0
var zipDur := 0.11

# ---- gauntlet
var aimT := 0.0
var aimYaw := 0.0
var chSlow := 1.0
var shootCd := 0.0
var shootAnim := 0.0
var chargeT := -1.0
var chargeFull := false

# ---- skills and ultimate
var cds = {}
var skId = ""
var skK := 1.0
var skN := 0
var skT = null
var sx := 0.0
var sz := 0.0
var ultN := 0
var ultX := 0.0
var ultY := 0.0
var ultZ := 0.0

# ---- owned by the RPG (level, stats, gear); it computes them, the hero only reads them
var lvl = 1
var xp = 0
var statPts = 0
var stats = {}
var sk = {}
var skPts = 0
var slots = [null, null, null, null]
var jlv = 1
var jxp = 0
var inv = []
var eq = {}
var eqSum = {}
var eff = {}
var luck = 0.0
var maxHp = 100.0
var maxEn = 100.0
var atk = 10.0
var matk = 10.0
var def = 0.0
var crit = 0.05
var critDmg = 1.5
var swordMul = 1.0
var gauntMul = 1.0
var chargeMul = 1.0
var poiseMul = 1.0
var aspd = 1.0
var cdMul = 1.0
var dashCdMul = 1.0
var dodgeWin = 0.12
var enRegen = 6.0
var moveMul = 1.0


var lookUp := 0.0                # how far the head is lifted towards the camera
const HERO_RIG := "hero3"      # "hero": the first, jointed-blocks hero; "hero2": the smooth skinned one from the sculpt; "hero3": the same figure cast into cubes

func init(scene = null) -> void:
	rig = G.load_rig(HERO_RIG)
	rig.root.scale = Vector3.ONE * 1.2
	# the skinned hero carries its colours in a picture; it gets the character shader that reads one
	if rig.has("skel"):
		for mi in rig.root.find_children("*", "MeshInstance3D", true, false):
			if mi.skin != null:
				var hm: ShaderMaterial = G.World.make_material("res://shaders/hero.gdshader")
				var src: Material = mi.mesh.surface_get_material(0)
				if src is BaseMaterial3D:
					# smaller copies of the picture for when the hero is small on screen: a calm colour instead of a random speck of it
					var tex: Texture2D = src.albedo_texture
					var im: Image = tex.get_image() if tex != null else null
					if im != null:
						if im.is_compressed(): im.decompress()
						im.generate_mipmaps()
						tex = ImageTexture.create_from_image(im)
					hm.set_shader_parameter("albedo_tex", tex)
				mi.material_override = hm
				rig["mat2"] = hm
				# the figure throws no shadow on itself; a flat copy on the ground throws its shadow there (hero_shadow.gdshader)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var sh := MeshInstance3D.new()
				sh.mesh = mi.mesh; sh.skin = mi.skin
				mi.get_parent().add_child(sh)
				sh.transform = mi.transform; sh.skeleton = mi.skeleton
				sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				sh.extra_cull_margin = 8.0
				var sm := ShaderMaterial.new()
				sm.shader = load("res://shaders/hero_shadow.gdshader")
				sh.material_override = sm
				rig["shadow_mat"] = sm
	# the two torn scarf tails hang from the chest, four links each
	if not rig.has("scarf") and rig.has("chest"):
		var heads := []
		for c in rig.chest.get_children():
			if c is Node3D and not (c is MeshInstance3D) and c != rig.get("head") and c != rig.get("shR") and c != rig.get("shL"):
				heads.append(c)
		heads.sort_custom(func(a, b): return a.position.x < b.position.x)
		var scarf := []
		for h in heads:
			var tl := []
			var g = h
			while g != null and tl.size() < 4:
				tl.append(g)
				var nxt = null
				for c in g.get_children():
					if c is Node3D and not (c is MeshInstance3D):
						nxt = c
						break
				g = nxt
			if tl.size() == 4:
				scarf.append(tl)
		rig["scarf"] = scarf
	# the cracks in the blade and the coal in the gauntlet share one light of their own
	if not rig.has("glow") or not (rig.glow is StandardMaterial3D):
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = G.col(0xff8a2a)
		rig["glow"] = glow
		for k in ["edge", "core"]:
			if rig.has(k) and rig[k] is MeshInstance3D:
				rig[k].material_override = glow
	if not rig.has("glowBase"):
		rig["glowBase"] = G.col(0xff8a2a)
	(scene if scene != null else G.scene).add_child(rig.root)
	pose = {}
	cur = {}
	for k in CH:
		pose[k] = 0.0
		cur[k] = 0.0
	hitSet = []
	up = {}
	newGame()


func newGame() -> void:
	potMax = 3; kills = 0; maxCombo = 0; ult = 0.0
	G.RPG.newGame()
	spawn(G.World.start.x, G.World.start.z, PI)


func spawn(px: float, pz: float, pyaw = null) -> void:
	x = px; z = pz
	y = G.World.groundY(px, pz); visY = y
	vx = 0.0; vz = 0.0; vy = 0.0
	yaw = PI if pyaw == null else float(pyaw)
	r = 0.42
	hp = maxHp; en = maxEn; pots = potMax
	if ult == null: ult = 0.0
	st = "move"; t = 0.0; atkN = 0; hitDone = false; buf = ""; bufT = 0.0
	iframes = 0.0; aimT = 0.0; aimYaw = 0.0; chSlow = 1.0; hurtT = 0.0; runT = 0.0; running = false; dashCd = 0.0; dashN = dashMax(); airDash = false
	shootCd = 0.0; chargeT = -1.0; shootAnim = 0.0; hang = 0.0; comboResetT = 0.0
	combo = 0; comboT = 0.0; ph = 0.0; spd = 0.0; airN = 0; airStep = 0; chargeFull = false; dead = false; hitCount = 0; flash = 0.0; perfect = false
	lock = null; stepT = 0.0; turn = 0.0; cds = {}
	rig.root.visible = true
	magT = null; magD = 0.0; soft = null; softT = 0.0; parryCd = 0.0; parried = false; counterT = 0.0; rip = false; linkStrike = false; linkN = 0; zipT = null
	dashEdge = 0.0; heatT = 0.0; mvx = 0.0; mvz = 0.0; pmx = 0.0; pmz = 0.0; sq = 0.0; sqV = 0.0; lf = 0.0; ls = 0.0; combatT = 0.0; pst = "move"; stepSide = false; cv = {}


func _up(k: String) -> bool:
	return true if up.get(k, 0) else false


func dashMax() -> int:
	return 1 + int(up.get("dash2", 0))


func need(l):
	return G.RPG.needB(l)


func gainXp(v):
	return G.RPG.gainXp(v)


## damage of a move: pow 10 = one plain sword hit. Returns {"d": whole number, "crit": bool}.
func dmg(pw: float, air := false, gaunt := false) -> Dictionary:
	var d: float = (matk * gauntMul if gaunt else atk * swordMul) * pw / 10.0
	if air and _up("air"):
		d *= 1.3
	var isCrit: bool = randf() < crit
	if gaunt:
		if _up("fBE") and heatT > 0.0:
			d *= 1.3
	elif _up("fBG") and dashEdge > 0.0:
		dashEdge = 0.0; isCrit = true; d *= 1.25; flash = 1.0
	if isCrit:
		d *= critDmg
	return {"d": maxf(1.0, floorf(d + 0.5)), "crit": isCrit}


func beamCost() -> float:
	return 30.0 if _up("quick") else 45.0


func chargeTime() -> float:
	return 0.8 * chargeMul


func dirOf(a: float) -> Dictionary:
	return {"x": sin(a), "z": cos(a)}


func _steer() -> bool:
	return G.input.mx != 0 or G.input.mz != 0


## pick what to face: the locked enemy, the mouse point, else the best enemy near the stick direction
func aim(rng: float, half: float):
	if lock != null:
		yaw = atan2(lock.x - x, lock.z - z)
		return lock
	var mp = G.input.aimPoint(y)
	if mp != null:
		yaw = atan2(mp.x - x, mp.z - z)
		return null
	# with the stick at rest the swing goes to whoever is closest, whichever way the hero happens to face
	var steer := _steer()
	var want: float = atan2(G.input.mx, G.input.mz) if steer else yaw
	var tg = G.Enemies.nearest(x, z, rng if steer else minf(rng, 4.2), want, half if steer else 3.2)
	if tg != null:
		yaw = atan2(tg.x - x, tg.z - z); soft = tg; softT = 1.2
	elif steer:
		yaw = want
	return tg


## shots and skills: a hard lock first, the mouse on a desktop, otherwise the automatic target. That target is marked
## with a pale ring for as long as it is being shot at, so it is always clear where the next shot goes.
func aimShot(rng: float):
	var tg = null
	var a := yaw
	if lock != null:
		a = atan2(lock.x - x, lock.z - z); tg = lock
	else:
		var mp = G.input.aimPoint(y)
		if mp != null:
			a = atan2(mp.x - x, mp.z - z)
		else:
			var steer := _steer()
			tg = G.Enemies.pick(x, z, y, rng, atan2(G.input.mx, G.input.mz) if steer else yaw, 0.9 if steer else 1.6, soft if softT > 0.0 else null)
			if tg != null:
				a = atan2(tg.x - x, tg.z - z); soft = tg; softT = 2.4
			elif steer:
				a = atan2(G.input.mx, G.input.mz)
	# shots fly along the aim at once; on foot the body turns to it smoothly
	aimYaw = a; aimT = 0.9      # keep facing the aim through a burst of shots, so the body does not swing back between taps
	if st != "move":
		yaw = a
	return tg


func setState(s: String) -> void:
	st = s; t = 0.0; hitDone = false; vfx = false
	hitSet.clear()
	if s != "atk":
		rip = false; linkStrike = false


func onHits(n, a: Dictionary, heavy = false) -> void:
	if n == null or not n:
		return
	var stop = a.get("stop", 0.04)
	var shake = a.get("shake", 1.0)
	G.freeze = maxf(G.freeze, stop if stop else 0.04)
	G.R.addShake(shake if shake else 1.0)
	en = minf(maxEn, en + (7 if _up("fBE") else 4) * n)
	if _up("fBE"):
		heatT = 2.5
	addUlt(2.2 * n)
	hitCount += n
	sqV += 1.6 if heavy else 0.8
	G.Audio.sfx("hitHeavy" if heavy else "hit")
	if _up("chain") and hitCount >= 4:
		hitCount = 0
		G.Enemies.chain(x, z, 3, dmg(8.0, false, true).d)


func addUlt(v: float) -> void:
	var was: float = ult
	ult = minf(100.0, ult + v * (1.0 + 0.4 * float(up.get("ult", 0))))
	if was < 100.0 and ult >= 100.0:
		G.Audio.sfx("ultReady")
		G.ui.callout("ULTIMATE READY")


func addCombo(n: int) -> void:
	combo += n; comboT = 2.6
	if combo > maxCombo:
		maxCombo = combo
	G.ui.combo(combo)


func heal(v: float) -> void:
	var b: float = hp
	hp = minf(maxHp, hp + v)
	if hp > b:
		G.FX.num(x, y + 2.2, z, "+" + str(int(floorf(hp - b + 0.5))), "heal")


## every swing travels. With a target it closes the gap during the wind-up so the blade lands at its best range (and backs off
## a touch when too close); with none it carries the hero the way the stick points.
func stepIn(tg, reach: float, free: float) -> void:
	if tg != null and (tg.air or absf(tg.y - y) < 1.9):
		magT = tg; magD = G.clamp(G.hypot(tg.x - x, tg.z - z) - tg.r - reach, -0.35, 3.3)
	else:
		magT = null; magD = free if _steer() else free * 0.4
	if magD > 1.2:
		G.FX.puff(x, y, z, 4, {"spd": 2.2}); sqV += 1.4


## Ember Link: the marked enemy a press of ATK would fly to. Under a lock it is the locked one; with the stick or the mouse it
## must lie that way; with neither, any mark in reach will do unless something else is already within arm's length.
func linkTarget():
	if not (linkN > 0):
		return null
	if lock != null:
		var dl: float = G.hypot(lock.x - x, lock.z - z) - lock.r
		return lock if (lock.mark > 0 and dl > 3.2 and dl < 15.0) else null
	var mp = G.input.aimPoint(y)
	var steer: bool = mp != null or _steer()
	var want: float = atan2(mp.x - x, mp.z - z) if mp != null else (atan2(G.input.mx, G.input.mz) if steer else yaw)
	var L = G.Enemies.list
	var best = null
	var bs := 1e9
	for e in L:
		if not e.alive or not e.active or not (e.mark > 0):
			continue
		var dx: float = e.x - x
		var dz: float = e.z - z
		var d: float = G.hypot(dx, dz) - e.r
		if d > 15.0 or d < 3.2 or absf(e.y - y) > 7.0:
			continue
		var da: float = absf(G.angDiff(want, atan2(dx, dz)))
		if steer and da > 1.0:
			continue
		var sc := d * 0.3 + da * 3.0
		if sc < bs:
			bs = sc; best = e
	if best != null and not steer and G.Enemies.nearest(x, z, 2.4, yaw, 3.2) != null:
		return null
	return best


## where to arrive: a blade's length short of the target on the hero's side, or round it if that ground is no good
func zipSpot(tg):
	var back: float = atan2(x - tg.x, z - tg.z)
	var gap: float = tg.r + 1.2
	var ty: float = G.World.groundY(tg.x, tg.z) if tg.air else tg.y
	for off in [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9, PI]:
		var a: float = back + off
		var px: float = tg.x + sin(a) * gap
		var pz: float = tg.z + cos(a) * gap
		var gy: float = G.World.groundY(px, pz)
		if G.World.steep(px, pz) or absf(gy - ty) > 1.2 or not G.World.canStand(px, pz, 0.3, gy + 0.05, false):
			continue
		return {"x": px, "z": pz, "y": gy}
	return null


func startZip(tg, n: int) -> bool:
	var sp = zipSpot(tg)
	if sp == null:
		return false
	setState("zip")
	zipT = tg; zipN = n; zx0 = x; zy0 = y; zz0 = z; zx1 = sp.x; zy1 = maxf(sp.y, tg.y - 0.3) if tg.air else sp.y; zz1 = sp.z
	zipLen = G.hypot(sp.x - x, sp.z - z); zipDur = G.clamp(zipLen / 40.0, 0.11, 0.34); iframes = maxf(iframes, zipDur + 0.2); buf = ""; chargeT = -1.0
	vx = 0.0; vz = 0.0; vy = 0.0; flash = 1.0
	yaw = atan2(tg.x - x, tg.z - z)
	G.FX.ring(x, y + 1.0, z, 0.3, 1.7, 0.2, EMBER, 0.9)
	G.FX.spark(x, y + 1.0, z, 8, {"col": EMBER, "spd": 5})
	G.Audio.sfx("zip")
	G.ui.callout("EMBER LINK", "#ffb347")
	return true


## n: which hit of the combo. link: this swing is the strike at the end of an Ember Link, and lands almost at once.
func startAtk(n: int, link := false) -> void:
	if not link:
		var lt = linkTarget()
		if lt != null and startZip(lt, n):
			return
	var pw: float = ATK[n].pow
	var isRip := false
	if counterT > 0.0 and not link:      # the answer to a parry: straight to the overhead, harder
		counterT = 0.0; n = 2; pw = ATK[2].pow * 1.9; isRip = true
	setState("atk")
	atkN = n; rip = isRip; linkStrike = link; comboResetT = 0.0
	if link:
		var tg = zipT
		magT = tg if (tg != null and tg.alive) else null
		magD = 0.0
		if magT != null:
			yaw = atan2(tg.x - x, tg.z - z)
		pw *= 1.4
		t = maxf(0.0, ATK[n].hit - 0.08)
	else:
		stepIn(aim(5.5, 1.5), 1.25, 0.7 if n == 3 else 1.15)
	buf = ""
	swing = dmg(pw)
	if isRip and not swing.crit:
		swing.crit = true; swing.d = floorf(swing.d * critDmg + 0.5)
	if isRip:
		G.ui.callout("RIPOSTE", "#ffffff")
	G.Audio.sfx("swingBig" if (n == 3 or isRip or link) else "swing")


## a dash with no direction is a parry: a short guard that turns a blow aside, stuns whoever threw it and opens the riposte
func startParry() -> void:
	setState("parry")
	buf = ""; chargeT = -1.0; parried = false; parryCd = 0.62
	if lock == null:
		var tg = G.Enemies.nearest(x, z, 6, yaw, 3.2)
		if tg != null:
			yaw = atan2(tg.x - x, tg.z - z)
	else:
		yaw = atan2(lock.x - x, lock.z - z)
	G.FX.ring(x, y + 1.0, z, 0.3, 1.3, 0.16, 0xfff0c0, 0.9)
	G.Audio.sfx("parryUp")


func startLaunch() -> void:
	setState("launch")
	stepIn(aim(5.0, 1.5), 1.1, 0.8)
	buf = ""; swing = dmg(12.0)
	G.Audio.sfx("swingBig")


func startAir(n: int) -> void:
	setState("airatk")
	airN = n
	aim(5.0, 2.2)
	buf = ""; swing = dmg(AIR[n].pow, true); vy = maxf(vy, 3.4); hang = 0.3
	G.Audio.sfx("swing")


func airIdx(step: int) -> int:
	var seq: Array = [0, 1, 3, 4, 2] if _up("air") else [0, 1, 2]
	return seq[step] if step < seq.size() else -1


func startDash() -> void:
	var d: float = atan2(G.input.mx, G.input.mz) if _steer() else yaw
	yaw = d
	setState("dash")
	dashDir = d; dashN -= 1; dashCd = 0.6 * dashCdMul; iframes = maxf(iframes, 0.32); perfect = false; dashEdge = 1.5
	if _up("fGE"):
		en = minf(maxEn, en + 10.0)
	if y > G.World.groundY(x, z) + 0.1:
		airDash = true
	chargeT = -1.0
	G.FX.puff(x, y, z, 7, {"dx": -sin(d) * 2.0, "dz": -cos(d) * 2.0})
	G.FX.ring(x, y + 0.1, z, 0.4, 1.8, 0.25, 0x86e6d4, 0.7)
	G.Audio.sfx("dash")


func bolt(pw: float, spread: float, tgt) -> void:
	var a: float = (aimYaw if aimT > 0.0 else yaw) + spread
	var d := dirOf(a)
	var dm := dmg(pw, false, true)
	G.Proj.spawn({"x": x + d.x * 0.7, "y": y + 1.15, "z": z + d.z * 0.7, "vx": d.x * 27.0, "vz": d.z * 27.0, "team": 0, "dmg": dm.d, "crit": dm.crit, "r": 0.4, "life": 0.62, "kind": "bolt", "col": EMBER, "target": tgt})


func fireBolt(strong: bool) -> void:
	var tg = aimShot(16.0)
	var n := 3 if _up("split") else 1
	for i in n:
		bolt(20.0 if strong else 9.0, (i - (n - 1) / 2.0) * 0.2, tg if float(i) == (n - 1) / 2.0 else null)
	shootAnim = 0.32; shootCd = 0.26; en -= 6.0
	G.Audio.sfx("bolt")
	var d := dirOf(aimYaw)
	G.FX.spark(x + d.x * 0.8, y + 1.15, z + d.z * 0.8, 5, {"col": EMBER, "spd": 4, "dx": d.x * 5.0, "dz": d.z * 5.0, "life": 0.2})
	G.R.flashLight(x + d.x, y + 1.2, z + d.z, EMBER, 1.2, 0.15, 6)


func fireBeam() -> void:
	setState("beam")
	aimShot(16.0)
	en -= beamCost(); chargeT = -1.0


# ---------- active skills ----------
func useSkill(id) -> bool:
	if id == null or (id is String and id == ""):
		return false
	var s = G.RPG.sk(id)
	var rk = G.RPG.rank(id)
	if s == null or not rk or cds.get(id, 0.0) > 0.0:
		return false
	if en < s.act.cost:
		G.FX.num(x, y + 2.2, z, "NO ENERGY", "word")
		return false
	en -= s.act.cost; cds[id] = s.act.cd * cdMul
	setState("skill")
	skId = id; skK = 1.0 + (0.15 if (id == "whirl" or id == "volley") else 0.2) * (rk - 1); skN = 0; buf = ""; chargeT = -1.0
	skT = aimShot(14.0); sx = x; sz = z
	G.ui.callout(SKN[id])
	G.Audio.sfx("charged" if (id == "volley" or id == "pillar") else "swingBig")
	if id == "rush" or id == "blink":
		iframes = maxf(iframes, 0.4)
	if id == "blink":
		var tg = skT
		var d0 := dirOf(yaw)
		G.FX.spark(x, y + 1.0, z, 14, {"col": 0x86e6d4, "spd": 6})
		G.FX.ring(x, y + 0.2, z, 1.6, 0.2, 0.2, 0x86e6d4, 0.9)
		var nx: float = x + d0.x * 5.0
		var nz: float = z + d0.z * 5.0
		if tg != null:
			var dx: float = tg.x - x
			var dz: float = tg.z - z
			var l: float = G.hypot(dx, dz)
			if l == 0.0: l = 1.0
			nx = tg.x + dx / l * (tg.r + 1.3); nz = tg.z + dz / l * (tg.r + 1.3)
			if not G.World.canStand(nx, nz, 0.3, maxf(y, G.World.groundY(nx, nz)), false):
				nx = tg.x - dx / l * (tg.r + 1.3); nz = tg.z - dz / l * (tg.r + 1.3)
		if G.World.canStand(nx, nz, 0.3, maxf(y, G.World.groundY(nx, nz)) + 0.4, false):
			x = nx; z = nz; y = maxf(G.World.groundY(nx, nz), tg.y if (tg != null and tg.air) else 0.0); vy = 0.0
		if tg != null:
			yaw = atan2(tg.x - x, tg.z - z)
		G.FX.ring(x, y + 0.2, z, 0.3, 2, 0.22, 0x86e6d4, 0.9)
	return true


func updSkill(_dt: float, m: Dictionary) -> void:
	var id = skId
	var tt := t
	var d := dirOf(yaw)
	var k := skK
	if id == "whirl":
		m.x = G.input.mx * SPEED * 0.55; m.z = G.input.mz * SPEED * 0.55
		if skN < 3 and tt >= 0.1 + skN * 0.18:
			var dm := dmg(9.0 * k)
			var n = G.Enemies.hitCircle(x, z, 3.4, y, {"dmg": dm.d, "crit": dm.crit, "kb": 8.0 if skN == 2 else 1.5, "radial": true, "heavy": skN == 2, "poise": poiseMul})
			onHits(n, {"stop": 0.04, "shake": 1.6}, skN == 2)
			G.FX.slash({"x": x, "y": y + 0.85, "z": z, "yaw": yaw + skN * 2.1, "r": 3.5, "dir": 1, "roll": (skN - 1) * 0.25, "col": EMBER if skN == 2 else SLASH_COL, "dur": 0.24, "follow": self})
			G.FX.slash({"x": x, "y": y + 1.0, "z": z, "yaw": yaw + skN * 2.1 + PI, "r": 3.3, "dir": 1, "roll": 0.0, "col": 0xffffff, "dur": 0.22, "follow": self})
			G.Audio.sfx("swing")
			skN += 1
		if tt >= 0.74:
			setState("move")
	elif id == "rush":
		if tt < 0.24:
			m.x = d.x * 24.0; m.z = d.z * 24.0
			G.FX.add.emit(x, y + 0.5 + randf() * 1.2, z, 0, 0, 0, 0.25, 2, 0.5, 0.94, 1, 0, 0)
		elif not hitDone:
			hitDone = true
			var len: float = G.hypot(x - sx, z - sz) + 1.8
			var dm := dmg(26.0 * k)
			var n = G.Enemies.hitLine(sx, sz, yaw, len, 2.6, {"dmg": dm.d, "crit": dm.crit, "kb": 6, "kx": d.x, "kz": d.z, "heavy": true, "poise": poiseMul})
			onHits(n, {"stop": 0.09, "shake": 3.0}, true)
			G.FX.beam(sx, y + 1.1, sz, yaw, len, 0.5, 0.25, SLASH_COL)
			G.FX.slash({"x": x, "y": y + 0.85, "z": z, "yaw": yaw, "r": 3.2, "dir": 1, "roll": 0.2, "col": SLASH_COL, "dur": 0.22})
			G.FX.puff(x, y, z, 8, {"spd": 4})
		if tt >= 0.38:
			setState("move")
	elif id == "quake":
		if not hitDone and tt >= 0.3:
			hitDone = true
			var dm := dmg(34.0 * k)
			var ox: float = x + d.x
			var oz: float = z + d.z
			var len := 11.5
			var n = G.Enemies.hitLine(ox, oz, yaw, len, 3, {"dmg": dm.d, "crit": dm.crit, "kb": 9, "kx": d.x, "kz": d.z, "heavy": true, "stun": 0.7, "pop": 6, "poise": poiseMul * 1.5})
			onHits(n, {"stop": 0.11, "shake": 4.5}, true)
			G.R.addShake(4.5)
			G.Audio.sfx("slam")
			G.FX.slash({"x": x, "y": y + 0.85, "z": z, "yaw": yaw, "r": 3.4, "dir": 1, "roll": 1.05, "pitch": -0.5, "col": EMBER, "dur": 0.24})
			G.FX.ring(ox, y + 0.12, oz, 0.4, 3, 0.3, 0xffffff, 1)
			G.R.flashLight(ox, y + 1.5, oz, EMBER, 3, 0.4, 13)
			for i in 9:
				var bx: float = ox + d.x * i * 1.3
				var bz: float = oz + d.z * i * 1.3
				G.FX.after(i * 0.028, func():
					var by: float = G.World.groundY(bx, bz)
					G.FX.debris(bx, by, bz, 3, 0x7a6a55, 6, 0.26)
					G.FX.spark(bx, by + 0.3, bz, 6, {"col": EMBER, "col2": 0xffffff, "spd": 7, "up": 6})
					G.FX.puff(bx, by, bz, 2, {"spd": 2.5})
					G.FX.lightning(bx, by, bz, 1.5, 0xffd27a, 3))
		if tt >= 0.78:
			setState("move")
	elif id == "volley":
		m.x = G.input.mx * SPEED * 0.5; m.z = G.input.mz * SPEED * 0.5
		if skN < 7 and tt >= 0.08 + skN * 0.07:
			var tg = aimShot(16.0)
			bolt(7.0 * k, (randf() - 0.5) * 0.24, tg)
			G.Audio.sfx("bolt")
			shootAnim = 0.12
			G.FX.spark(x + d.x * 0.8, y + 1.15, z + d.z * 0.8, 3, {"col": EMBER, "spd": 4, "life": 0.18})
			skN += 1
		if tt >= 0.64:
			setState("move")
	elif id == "pillar":
		if not hitDone and tt >= 0.1:
			hitDone = true
			var tg = skT
			var px: float = tg.x if tg != null else x + d.x * 5.0
			var pz: float = tg.z if tg != null else z + d.z * 5.0
			var dm := dmg(32.0 * k, false, true)
			G.Proj.spawn({"x": px, "y": G.World.groundY(px, pz), "z": pz, "vx": 0.0, "vz": 0.0, "team": 0, "dmg": dm.d, "crit": dm.crit, "r": 3.2, "life": 0.5, "kind": "pillar", "col": EMBER})
		if tt >= 0.36:
			setState("move")
	elif id == "blink":
		if not hitDone and tt >= 0.07:
			hitDone = true
			var dm := dmg(20.0 * k)
			var n = G.Enemies.hitArc(x, z, yaw, 3.3, 1.7, y, {"dmg": dm.d, "crit": dm.crit, "kb": 6, "kx": d.x, "kz": d.z, "heavy": true, "vert": 3.5, "poise": poiseMul})
			onHits(n, {"stop": 0.08, "shake": 2.5}, true)
			G.FX.slash({"x": x, "y": y + 0.85, "z": z, "yaw": yaw, "r": 3.4, "dir": -1, "roll": -0.3, "col": 0x86e6d4, "dur": 0.22, "follow": self})
		if tt >= 0.3:
			setState("air" if y > G.World.groundY(x, z) + 0.45 else "move")


## something tries to hurt the hero; returns true if it connected
func tryHit(dm, hx0: float, hz0: float, kb = 0, src = null) -> bool:
	if dead or st == "ult" or (G.state != "play" and G.state != "test"):
		return false
	if st == "parry" and t < G.DIFF[G.diff].parry:
		var dx: float = hx0 - x
		var dz: float = hz0 - z
		var l: float = G.hypot(dx, dz)
		if l == 0.0: l = 1.0
		var hx: float = x + dx / l * 0.9
		var hz: float = z + dz / l * 0.9
		parried = true; t = 0.0; parryCd = 0.0; counterT = 1.1; iframes = maxf(iframes, 0.5); flash = 1.0; yaw = atan2(dx, dz); en = minf(maxEn, en + 12.0)
		addUlt(8.0)
		sqV -= 2.0
		G.freeze = maxf(G.freeze, 0.11); G.slow = maxf(G.slow, 0.22)
		G.R.addShake(2.6)
		G.R.flashLight(hx, y + 1.3, hz, 0xfff0c0, 2.6, 0.2, 9)
		G.FX.ring(hx, y + 1.1, hz, 0.2, 2.4, 0.26, 0xffffff, 1)
		G.FX.spark(hx, y + 1.2, hz, 22, {"col": 0xfff0c0, "col2": EMBER, "spd": 11, "life": 0.35})
		G.FX.num(x, y + 2.5, z, "PARRY", "word")
		G.Audio.sfx("parry")
		if src != null and src.alive:
			G.Enemies.parried(src)
		return false
	if iframes > 0.0:
		if st == "dash" and t < dodgeWin and not perfect:
			perfect = true; G.slow = 0.45
			addUlt(12.0)
			flash = 1.0
			if _up("fGE"):
				en = minf(maxEn, en + 30.0); cds["volley"] = 0.0; cds["pillar"] = 0.0
			G.FX.num(x, y + 2.4, z, "PERFECT", "word")
			G.FX.ring(x, y + 0.8, z, 0.5, 3.5, 0.4, 0x86e6d4, 1)
			G.Audio.sfx("perfect")
		return false
	var hurtBy: float = maxf(1.0, floorf(dm * G.DIFF[G.diff].dmg * 100.0 / (100.0 + def) + 0.5))
	hp -= hurtBy; iframes = 0.75; hurtT = 0.75; flash = -1.0; combo = 0
	G.ui.combo(0)
	chargeT = -1.0
	var bx: float = x - hx0
	var bz: float = z - hz0
	var bl: float = G.hypot(bx, bz)
	if bl == 0.0: bl = 1.0
	var push: float = kb if kb else 7.0
	vx = bx / bl * push; vz = bz / bl * push
	G.FX.num(x, y + 2.2, z, "-" + str(int(hurtBy)), "hurt")
	G.FX.spark(x, y + 1.0, z, 10, {"col": 0xff6a5a, "spd": 6})
	G.R.addShake(3)
	G.R.doFlash(0xff3030, 0.35)
	G.freeze = maxf(G.freeze, 0.07)
	G.Audio.sfx("hurt")
	if hp <= 0:
		hp = 0.0; dead = true; lock = null
		setState("dead")
		G.ui.onPlayerDead()
	elif st != "air" and st != "airatk" and st != "slam":
		setState("hurt")
	return true


## the same thing under the name other code may ask for
func hurt(dm, hx0: float, hz0: float, kb = 0, src = null) -> bool:
	return tryHit(dm, hx0, hz0, kb, src)


func update(dt: float) -> void:
	var I = G.input
	var pr = I.pressed
	var ground: float = G.World.groundY(x, z)
	var swinging: bool = st == "atk" or st == "airatk" or st == "launch"
	var air: bool = y > ground + 0.45 or vy > 0.0
	t += dt * (aspd if swinging else 1.0)
	if iframes > 0.0: iframes -= dt
	if hurtT > 0.0: hurtT -= dt
	if aimT > 0.0: aimT -= dt
	if shootCd > 0.0: shootCd -= dt
	if shootAnim > 0.0: shootAnim -= dt
	if hang > 0.0: hang -= dt
	for id in cds:
		if cds[id] > 0:
			cds[id] -= dt
	if dashEdge > 0.0: dashEdge -= dt
	if heatT > 0.0: heatT -= dt
	if counterT > 0.0: counterT -= dt
	if parryCd > 0.0: parryCd -= dt
	if dashN < dashMax():
		dashCd -= dt
		if dashCd <= 0.0:
			dashN += 1; dashCd = 0.6 * dashCdMul
	if comboT > 0.0:
		comboT -= dt
		if comboT <= 0.0:
			combo = 0
			G.ui.combo(0)
	if comboResetT > 0.0 and st != "atk" and st != "zip":      # the pause allowed between two hits of the combo; it does not run during a swing
		comboResetT -= dt
		if comboResetT <= 0.0:
			atkN = 0
	if st != "beam" and not (chargeT >= 0.22):
		en = minf(maxEn, en + enRegen * dt)
	mv.x = 0.0; mv.z = 0.0
	if dead:
		vx *= exp(-6.0 * dt); vz *= exp(-6.0 * dt)
		G.World.move(self, vx * dt, vz * dt)
		vy -= GRAV * dt
		y = maxf(ground, y + vy * dt)
		anim(dt, air)
		return
	# lock-on: press to lock the best target, press again to cycle, loses itself when the target is gone
	if softT > 0.0: softT -= dt
	if soft != null and (not soft.alive or not soft.active):
		soft = null
	if pr.get("lock", false):      # LOCK takes the target already being shot at
		lock = soft if (lock == null and soft != null and softT > 0.0) else G.Enemies.lockNext(x, z, atan2(I.mx, I.mz) if _steer() else yaw, lock)
		G.Audio.sfx("ui")
	if lock != null and (not lock.alive or not lock.active or G.hypot(lock.x - x, lock.z - z) > 24.0):
		lock = null if lock.alive else G.Enemies.nearest(x, z, 12, yaw, 9)
	# input buffer: remember a press briefly so chained moves feel responsive
	if pr.get("atk", false):
		buf = "atk"; bufT = 0.3
	elif pr.get("heavy", false):
		buf = "heavy"; bufT = 0.3
	elif pr.get("dash", false):
		buf = "dash"; bufT = 0.2
	for i in 4:
		if pr.get("k" + str(i + 1), false):
			buf = "s" + str(i); bufT = 0.3
	if bufT > 0.0:
		bufT -= dt
		if bufT <= 0.0:
			buf = ""
	if pr.get("potion", false) and pots > 0 and hp < maxHp:
		pots -= 1
		heal(45.0 + maxHp * 0.15)
		G.FX.spark(x, y + 1.0, z, 14, {"col": 0x8fd14f, "spd": 3, "grav": -4, "up": 3, "life": 0.6})
		G.Audio.sfx("heal")
	if pr.get("ult", false) and ult >= 100.0 and st != "ult":
		startUlt()
	var free: bool = st != "ult" and st != "beam" and st != "dead"
	if buf == "dash" and free and st != "dash" and st != "zip":
		if not _steer() and not air:      # standing still: parry
			if st != "parry" and parryCd <= 0.0:
				buf = ""
				startParry()
		elif dashN > 0 and not (air and airDash):
			buf = ""
			startDash()
	if buf.length() == 2 and buf[0] == "s" and free and st != "skill" and st != "hurt" and st != "dash" and st != "zip" and not (swinging and t < 0.14):
		var sid = slots[int(buf[1])]
		buf = ""
		useSkill(sid)

	match st:
		"move": _stMove(dt, air)
		"atk": _stAtk()
		"launch": _stLaunch()
		"air", "airatk": _stAir(air)
		"slam": _stSlam(air)
		"land":
			if t > 0.22: setState("move")
		"parry": _stParry()
		"zip": _stZip()
		"dash": _stDash(air)
		"beam": _stBeam()
		"skill": updSkill(dt, mv)
		"ult": updUlt(dt)
		"hurt":
			if t >= 0.26: setState("move")

	# integrate
	vx *= exp(-9.0 * dt); vz *= exp(-9.0 * dt)
	if st != "ult" and st != "zip":
		G.World.move(self, (mv.x + vx) * dt, (mv.z + vz) * dt)
	spd = G.hypot(mv.x, mv.z)
	if st != "move":
		mvx = mv.x; mvz = mv.z
	var g2: float = G.World.groundY(x, z)
	if st == "zip":
		pass      # the link sets the height
	elif y > g2 + 0.45 or vy > 0.0:
		if st == "dash" or (st == "skill" and skId != "whirl"):
			vy = 0.0
		else:
			vy -= GRAV * dt * (0.15 if hang > 0.0 else 1.0)
			if hang > 0.0 and vy < -1.0:
				vy = -1.0
		y += vy * dt
		if y <= g2:
			y = g2; vy = 0.0
	else:
		y = g2; vy = 0.0
	if st != "air" and st != "airatk" and st != "launch" and st != "slam" and st != "dash" and st != "skill":
		airStep = 0
	air = y > g2 + 0.05
	# on a ledge face: no footing, slide down the fall line and land at the bottom
	if not air and st != "zip" and G.World.steep(x, z):
		var g = G.World.grad(x, z)
		var l: float = G.hypot(g.x, g.z)
		if l == 0.0: l = 1.0
		vx = -g.x / l * 4.2; vz = -g.z / l * 4.2; slideT += dt
		if slideT > 1.1:      # wedged against something: step out to the nearest open ground
			var found := false
			var rr := 0.5
			while rr < 5.0 and not found:
				var a := 0.0
				while a < 6.28:
					var px: float = x + cos(a) * rr
					var pz: float = z + sin(a) * rr
					if not G.World.steep(px, pz) and G.World.canStand(px, pz, 0.3, G.World.groundY(px, pz) + 0.1, false):
						x = px; z = pz; y = G.World.groundY(px, pz)
						found = true
						break
					a += 0.4
				rr += 0.5
			slideT = 0.0
	elif slideT > 0.0:
		slideT = 0.0
		if not air:
			sqV -= 3.0
			G.FX.puff(x, y, z, 5, {"spd": 2.5})
			G.Audio.sfx("land")
	visY = y
	anim(dt, air or slideT > 0.0)


func _stMove(dt: float, air: bool) -> void:
	var I = G.input
	var pr = I.pressed
	if air:
		setState("air")
		return
	airDash = false
	# run - hold the stick (or keys) fully over for 0.4 s, or hold RUN; walking slower or letting go ends it
	var tilt: float = G.hypot(I.mx, I.mz)
	if tilt > 0.9 and chargeT < 0.0:
		runT += dt
	else:
		runT = 0.0
	running = (I.held.get("run", false) and tilt > 0.2) or runT > 0.4
	chSlow = G.damp(chSlow, 0.5 if chargeT >= 0.22 else 1.0, 10, dt)
	var wet: bool = G.World.isWater(x, z)
	var slowK: float = chSlow * (0.74 if wet else 1.0) * (0.12 if slideT > 0.0 else 1.0)
	var sp: float = SPEED * moveMul * slowK * (1.5 if running else 1.0)
	if running:
		stepDust -= dt
		if stepDust < 0.0:
			stepDust = 0.16
			G.FX.puff(x, y, z, 2, {"spd": 1, "up": 0.4, "life": 0.25, "dx": -I.mx * 1.5, "dz": -I.mz * 1.5})
	var go := 18.0 if _steer() else 21.0
	mvx = G.damp(mvx, I.mx * sp, go, dt); mvz = G.damp(mvz, I.mz * sp, go, dt)
	if not _steer() and G.hypot(mvx, mvz) < 0.25:
		mvx = 0.0; mvz = 0.0
	mv.x = mvx; mv.z = mvz
	# on the move the body keeps facing where it runs and only the gauntlet arm aims (see the pose); standing, it turns to the aim
	if not _steer() and (aimT > 0.0 or chargeT >= 0.0):
		var before := yaw
		yaw = G.angDamp(yaw, aimYaw, 26, dt); turn = G.angDiff(before, yaw) / maxf(dt, 1e-4)
	elif _steer():
		var want: float = atan2(I.mx, I.mz)
		var before := yaw
		yaw = G.angDamp(yaw, want, 18, dt); turn = G.angDiff(before, yaw) / maxf(dt, 1e-4)
	else:
		turn = 0.0
		if lock != null:
			yaw = G.angDamp(yaw, atan2(lock.x - x, lock.z - z), 10, dt)
	if buf == "atk":
		startAtk(atkN if comboResetT > 0.0 else 0)
		return
	if buf == "heavy":
		startLaunch()
		return
	# gauntlet: tap fires, hold charges
	if pr.get("shoot", false):
		if shootCd <= 0.0 and en >= 6:
			fireBolt(false)
		chargeT = 0.0
	if chargeT >= 0.0:
		if I.held.get("shoot", false):
			chargeT += dt
			if chargeT >= 0.22:
				if en < beamCost():
					chargeT = -1.0
					G.FX.num(x, y + 2.2, z, "NO ENERGY", "word")
				else:
					aimShot(16.0)
					var u: float = minf(1.0, (chargeT - 0.22) / chargeTime())
					var a: float = randf() * TAU
					var rr: float = 1.6 - u
					G.FX.add.emit(x + cos(a) * rr, y + 1.0 + randf() * 0.8, z + sin(a) * rr, -cos(a) * rr * 4.0, 0, -sin(a) * rr * 4.0, 0.22, 2, 1, 0.75, 0.3, 0, 0)
					if u >= 1.0 and not chargeFull:
						chargeFull = true
						G.FX.ring(x, y + 1.0, z, 1.6, 0.3, 0.2, EMBER, 1)
						G.Audio.sfx("charged")
		else:
			if chargeT >= 0.22 + chargeTime():
				fireBeam()
			elif chargeT >= 0.5 and en >= 12:
				en -= 6.0
				fireBolt(true)
			chargeT = -1.0; chargeFull = false
	if spd > 1.0:
		stepT -= dt
		if stepT <= 0.0:
			stepT = 0.26
			if wet:
				G.FX.ring(x, G.World.WATER + 0.04, z, 0.25, 1.15, 0.55, 0xeaffff, 0.75)
				G.FX.spark(x, G.World.WATER + 0.1, z, 3, {"col": 0xdffcff, "spd": 2, "up": 2.5, "life": 0.3})
			elif spd > 3.0:
				G.FX.puff(x, y, z, 1, {"spd": 0.8, "size": 2, "life": 0.3, "up": 0.6})


func _stAtk() -> void:
	var a: Dictionary = ATK[atkN]
	var u: float = t / a.dur
	if t < a.hit:      # the step
		if magT != null and magT.alive:
			yaw = atan2(magT.x - x, magT.z - z)
		var k: float = magD / a.hit * aspd
		var q := dirOf(yaw)
		mv.x = q.x * k; mv.z = q.z * k
	else:      # never rooted: drift through the follow-through
		mv.x = G.input.mx * SPEED * 0.32; mv.z = G.input.mz * SPEED * 0.32
	var d := dirOf(yaw)
	var spin: bool = a.get("spin", false)
	if not vfx and t >= a.hit - W0 - 0.02:
		vfx = true
		G.FX.slash({"x": x, "y": y + 0.85, "z": z, "yaw": yaw, "r": a.r, "dir": a.dir, "roll": a.roll, "pitch": a.get("pitch", 0.0), "col": EMBER if (atkN == 3 or rip or linkStrike) else SLASH_COL, "dur": 0.3 if spin else 0.2, "follow": self})
		if spin:
			G.FX.slash({"x": x, "y": y + 0.9, "z": z, "yaw": yaw + PI, "r": a.r * 0.96, "dir": a.dir, "roll": 0.1, "col": 0xfff0c0, "dur": 0.32, "follow": self})
			G.ui.callout(a.name)
			G.FX.ring(x, y + 0.15, z, 0.8, a.r + 0.6, 0.3, EMBER, 0.9)
			G.FX.puff(x, y, z, 10, {"spd": 4})
			G.R.flashLight(x, y + 1.4, z, EMBER, 2.2, 0.3, 10)
			if _up("wave"):
				G.Proj.spawn({"x": x + d.x, "y": y + 0.9, "z": z + d.z, "vx": d.x * 17.0, "vz": d.z * 17.0, "team": 0, "dmg": dmg(16.0).d, "r": 1.3, "life": 0.65, "kind": "wave", "col": EMBER, "pierce": true, "yaw": yaw})
	if not hitDone and t >= a.hit - W0:
		var p: float = minf(1.0, (t - (a.hit - W0)) / (W0 + W1))
		var big: bool = rip or linkStrike      # the riposte and the link strike send their target flying
		var n = G.Enemies.hitSweep(x, z, yaw, a.r, a.half, a.dir, (1.0 if p > 0.4 else 0.0) if a.get("chop", false) else p, y,
			{"dmg": swing.d, "crit": swing.crit, "kb": maxf(a.kb, 12.0) if big else a.kb, "kx": d.x, "kz": d.z, "radial": spin, "heavy": atkN >= 2 or big, "fling": atkN == 3 or big, "stun": 0.5 if rip else 0.0, "poise": poiseMul * (1.6 if big else 1.0)}, hitSet)
		onHits(n, {"stop": 0.1, "shake": 3.0} if big else a, atkN >= 2 or big)
		if p >= 1.0:
			hitDone = true
	if buf == "atk" and u > 0.62 and atkN < 3:
		startAtk(atkN + 1)
		return
	if buf == "heavy" and u > 0.55:
		startLaunch()
		return
	if u >= 1.0:
		atkN = (atkN + 1) % 4; comboResetT = 0.0 if atkN == 0 else 0.55
		setState("move")


func _stLaunch() -> void:
	if t < 0.09:
		if magT != null and magT.alive:
			yaw = atan2(magT.x - x, magT.z - z)
		var k: float = magD / 0.09 * aspd
		var q := dirOf(yaw)
		mv.x = q.x * k; mv.z = q.z * k
	var d := dirOf(yaw)
	if not vfx and t >= 0.06:
		vfx = true
		G.FX.slash({"x": x, "y": y + 0.85, "z": z, "yaw": yaw, "r": 2.9, "dir": -1, "roll": -1.05, "pitch": -0.35, "col": SLASH_COL, "dur": 0.24, "follow": self})
	if not hitDone and t >= 0.09:
		var p: float = minf(1.0, (t - 0.09) / 0.07)
		var n = G.Enemies.hitSweep(x, z, yaw, 2.9, 1.15, 1, 1.0 if p > 0.3 else 0.0, y, {"dmg": swing.d, "crit": swing.crit, "kb": 1.5, "kx": d.x, "kz": d.z, "launch": 11.5, "heavy": true, "poise": poiseMul}, hitSet)
		onHits(n, {"stop": 0.07, "shake": 2.0}, true)
		if p >= 1.0:
			hitDone = true; vy = 10.6; hang = 0.0
			G.ui.callout("UPDRAFT")
			G.FX.puff(x, y, z, 8, {"spd": 3})
			G.FX.ring(x, y + 0.1, z, 0.5, 2.4, 0.3, 0xffffff, 0.6)
			G.Audio.sfx("launch")
	if t < 0.11:
		mv.x = d.x * 3.0; mv.z = d.z * 3.0
	if t >= 0.32:
		setState("air")


func _stAir(air: bool) -> void:
	mv.x = G.input.mx * SPEED * 0.75; mv.z = G.input.mz * SPEED * 0.75
	if st == "airatk":
		var a: Dictionary = AIR[airN]
		var d := dirOf(yaw)
		var spike: bool = a.get("spike", false)
		mv.x *= 0.3; mv.z *= 0.3
		if not vfx and t >= 0.02:
			vfx = true
			G.FX.slash({"x": x, "y": y + 0.85, "z": z, "yaw": yaw, "r": 2.7, "dir": a.dir, "roll": a.roll, "pitch": -0.4 if spike else 0.0, "col": SLASH_COL, "dur": 0.17, "follow": self})
		if not hitDone and t >= 0.05:
			var p: float = minf(1.0, (t - 0.05) / 0.06)
			var n = G.Enemies.hitSweep(x, z, yaw, 2.9, 1.7, a.dir, (1.0 if p > 0.4 else 0.0) if spike else p, y,
				{"dmg": swing.d, "crit": swing.crit, "kb": 5.0 if spike else 0.5, "kx": d.x, "kz": d.z, "juggle": 0.0 if spike else 5.2, "spike": spike, "vert": 3.2, "pullX": x + d.x * 1.5, "pullZ": z + d.z * 1.5, "heavy": spike, "poise": poiseMul}, hitSet)
			onHits(n, {"stop": 0.07 if spike else 0.035, "shake": 2.4 if spike else 1.0}, spike)
			if spike and n:
				G.ui.callout("GALE FLURRY")
			if p >= 1.0:
				hitDone = true
		if t >= 0.2:
			var nx := airIdx(airStep)
			if buf == "atk" and nx >= 0:
				airStep += 1
				startAir(nx)
				return
			if t >= 0.26:
				setState("air")
	else:
		var nx := airIdx(airStep)
		if buf == "atk" and nx >= 0:
			airStep += 1
			startAir(nx)
			return
	if buf == "heavy":
		buf = ""
		setState("slam")
		vy = -34.0; hang = 0.0
		G.Audio.sfx("swingBig")
		return
	if not air:
		landed()


func _stSlam(air: bool) -> void:
	vy = minf(vy, -34.0)
	if not air:
		var dm := dmg(22.0, true)
		var n = G.Enemies.hitCircle(x, z, 3.6, y, {"dmg": dm.d, "crit": dm.crit, "kb": 7, "radial": true, "stun": 0.8, "heavy": true, "pop": 5, "poise": poiseMul * 1.3})
		onHits(n, {"stop": 0.1, "shake": 5.0}, true)
		G.R.addShake(4.5)
		G.ui.callout("METEOR DROP")
		G.FX.ring(x, y + 0.12, z, 0.6, 4.2, 0.36, 0xffffff, 1)
		G.FX.ring(x, y + 0.12, z, 0.3, 3.0, 0.5, SLASH_COL, 0.8)
		G.FX.lightning(x, y, z, 4.2, 0x9fe8ff, 8)
		G.FX.debris(x, y, z, 10, 0x7a6a55, 6, 0.24)
		G.FX.puff(x, y, z, 16, {"spd": 6})
		G.FX.spark(x, y + 0.3, z, 24, {"col": 0x9fe8ff, "spd": 10})
		G.R.flashLight(x, y + 1.5, z, 0x9fe8ff, 3, 0.35, 12)
		G.Audio.sfx("slam")
		setState("land")
		vy = 0.0


func _stParry() -> void:
	if parried:
		if buf == "atk":
			startAtk(0)
			return
		if buf == "heavy":
			startLaunch()
			return
		if t >= 0.3:
			setState("move")
	elif t >= 0.42:
		setState("move")


## carried along the thread of fire: nothing stops it, nothing can hit it
func _stZip() -> void:
	var u: float = minf(1.0, t / zipDur)
	var q: float = u * u * (3.0 - 2.0 * u)
	x = G.lerp(zx0, zx1, q); z = G.lerp(zz0, zz1, q); y = G.lerp(zy0, zy1, q) + sin(u * PI) * minf(1.0, zipLen * 0.05); vy = 0.0
	for i in 3:
		G.FX.add.emit(x + (randf() - 0.5) * 0.5, y + 0.5 + randf() * 1.3, z + (randf() - 0.5) * 0.5, 0, 0, 0, 0.3, 3, 1, 0.62, 0.2, 0, 0)
	if u >= 1.0:
		G.FX.beam(zx0, zy0 + 1.1, zz0, atan2(zx1 - zx0, zz1 - zz0), zipLen, 0.36, 0.22, EMBER)
		G.FX.ring(x, y + 0.15, z, 0.4, 2.2, 0.24, EMBER, 0.9)
		G.R.addShake(1.2)
		vx = 0.0; vz = 0.0
		if y > G.World.groundY(x, z) + 0.45:
			airStep = 1
			startAir(0)
			swing = dmg(AIR[0].pow * 1.5, true)
		else:
			startAtk(zipN, true)


func _stDash(air: bool) -> void:
	var d := dirOf(dashDir)
	var k: float = 23.0 * (1.0 - t / 0.2 * 0.35)
	mv.x = d.x * k; mv.z = d.z * k; vy = maxf(vy, 0.0)
	if randf() < 0.9:
		G.FX.add.emit(x, y + 0.4 + randf() * 1.2, z, 0, 0, 0, 0.22, 2, 0.3, 0.8, 0.75, 0, 0)
	if t >= 0.2:
		if _up("burst"):
			var keep := dashEdge
			dashEdge = 0.0
			var dm := dmg(10.0)
			dashEdge = keep
			var n = G.Enemies.hitCircle(x, z, 2.6, y, {"dmg": dm.d, "crit": dm.crit, "kb": 6, "radial": true})
			onHits(n, {"stop": 0.03, "shake": 1.5})
			G.FX.ring(x, y + 0.3, z, 0.4, 2.8, 0.26, EMBER, 0.9)
			G.FX.spark(x, y + 0.5, z, 12, {"col": EMBER, "spd": 8})
		setState("air" if air else "move")


func _stBeam() -> void:
	if not hitDone and t >= 0.07:
		hitDone = true
		var d := dirOf(yaw)
		var len := 13.5
		var dm := dmg(58.0, false, true)
		var ox: float = x + d.x * 0.8
		var oz: float = z + d.z * 0.8
		var n = G.Enemies.hitLine(ox, oz, yaw, len, 1.7, {"dmg": dm.d, "crit": dm.crit, "kb": 8, "kx": d.x, "kz": d.z, "heavy": true, "stun": 0.5, "mark": true})
		onHits(n, {"stop": 0.09, "shake": 4.0}, true)
		G.R.addShake(4)
		G.ui.callout("SUNLANCE")
		G.Audio.sfx("beam")
		G.FX.beam(ox, y + 1.15, oz, yaw, len, 1.5, 0.42, EMBER)
		G.R.flashLight(x + d.x * 3.0, y + 1.5, z + d.z * 3.0, EMBER, 3.4, 0.45, 14)
		G.R.doFlash(0xffd9a0, 0.25)
		G.FX.ring(ox, y + 0.15, oz, 0.4, 2.6, 0.3, 0xfff0c0, 1)
		for i in range(1, 9):
			var bx: float = ox + d.x * i * 1.5
			var bz: float = oz + d.z * i * 1.5
			G.FX.after(i * 0.02, func():
				var by: float = G.World.groundY(bx, bz)
				if by > y + 1.0:
					return
				G.FX.debris(bx, by, bz, 2, 0x7a6a55, 4.0 + i * 0.3, 0.22)
				G.FX.spark(bx, by + 0.6, bz, 7, {"col": EMBER, "col2": 0xffffff, "spd": 6, "up": 4})
				G.FX.puff(bx, by, bz, 2, {"spd": 2}))
		G.FX.lightning(ox + d.x * len, G.World.groundY(ox + d.x * len, oz + d.z * len), oz + d.z * len, 2.6, 0xffd27a, 6)
	if t < 0.3:
		var d2 := dirOf(yaw)
		mv.x = -d2.x * 2.5; mv.z = -d2.z * 2.5
	if t >= 0.5:
		setState("move")


func landed() -> void:
	setState("move")
	sqV -= 3.4
	G.FX.puff(x, y, z, 5, {"spd": 2.5})
	G.Audio.sfx("land")


## ultimate: a flurry of warp-slashes, then one burst
func startUlt() -> void:
	setState("ult")
	ult = 0.0; ultN = 0; ultX = x; ultZ = z; ultY = y; iframes = 2.6; chargeT = -1.0; vy = 0.0; G.ultFreeze = 2.2
	G.ui.callout("THOUSAND EMBERS")
	G.R.doFlash(0xffffff, 0.6)
	G.FX.ring(x, y + 0.2, z, 6, 0.4, 0.35, EMBER, 1)
	G.Audio.sfx("ultStart")
	G.freeze = maxf(G.freeze, 0.12)


func updUlt(_dt := 0.0) -> void:
	var tt := t
	if tt >= 0.35 and ultN < 9 and tt >= 0.35 + ultN * 0.12:
		var list = G.Enemies.inRange(ultX, ultZ, 10)
		var tgt = list[ultN % list.size()] if list.size() > 0 else null
		var a: float = randf() * TAU
		var tx: float = tgt.x if tgt != null else ultX + cos(a) * 3.5
		var tz: float = tgt.z if tgt != null else ultZ + sin(a) * 3.5
		var ty: float = tgt.y if tgt != null else ultY
		var px: float = tx + cos(a) * 1.5
		var pz: float = tz + sin(a) * 1.5
		G.FX.spark(x, y + 1.0, z, 6, {"col": EMBER, "spd": 3})
		if G.World.canStand(px, pz, 0.3, maxf(y, G.World.groundY(px, pz)), false):
			x = px; z = pz
		y = maxf(G.World.groundY(x, z), ty); yaw = atan2(tx - x, tz - z)
		G.FX.slash({"x": tx, "y": ty + 1.0, "z": tz, "yaw": randf() * TAU, "r": 3.4, "dir": 1 if ultN % 2 else -1, "roll": (randf() - 0.5) * 2.4, "col": EMBER if ultN % 3 else 0xfff0c0, "dur": 0.22})
		var dm := dmg(14.0)
		G.Enemies.hitCircle(tx, tz, 3, ty, {"dmg": dm.d, "crit": dm.crit, "kb": 0, "vert": 4, "juggle": 3})
		G.FX.spark(tx, ty + 1.0, tz, 12, {"col": EMBER, "spd": 9})
		G.R.addShake(1.8)
		G.R.flashLight(tx, ty + 1.5, tz, EMBER, 2.4, 0.2, 9)
		G.Audio.sfx("swing")
		ultN += 1; atkN = ultN % 2
	if tt >= 1.5 and ultN == 9:
		ultN = 10; x = ultX; z = ultZ; y = ultY
		G.FX.ring(x, y + 0.2, z, 7, 0.5, 0.26, 0xfff0c0, 1)
		G.Audio.sfx("charged")
	if tt >= 1.8 and ultN == 10:
		ultN = 11
		var dm := dmg(70.0)
		G.Enemies.hitCircle(x, z, 7.5, y, {"dmg": dm.d, "crit": dm.crit, "kb": 12, "radial": true, "vert": 6, "heavy": true, "stun": 1, "pop": 7, "poise": poiseMul * 2.0})
		G.freeze = maxf(G.freeze, 0.14)
		G.R.addShake(6.5)
		G.R.doFlash(0xffe2b0, 0.9)
		G.Audio.sfx("ultEnd")
		G.FX.ring(x, y + 0.15, z, 0.6, 8.5, 0.5, 0xffffff, 1)
		G.FX.ring(x, y + 0.15, z, 0.3, 6.5, 0.7, EMBER, 1)
		G.FX.ring(x, y + 1.2, z, 0.3, 5, 0.45, 0xfff0c0, 0.8)
		G.FX.lightning(x, y, z, 7.5, 0xffd27a, 11)
		G.FX.debris(x, y, z, 18, 0x7a6a55, 9, 0.28)
		G.FX.spark(x, y + 0.6, z, 60, {"col": EMBER, "col2": 0xffffff, "spd": 15, "life": 0.6})
		G.FX.puff(x, y, z, 22, {"spd": 8})
		G.R.flashLight(x, y + 2.0, z, EMBER, 5, 0.6, 20)
	if tt >= 2.15:
		setState("move")
		iframes = 0.4


# ---------- procedural animation ----------
static func seg(v: float, a: float, b: float) -> float:
	return G.clamp((v - a) / (b - a), 0.0, 1.0)


static func mix(a: float, b: float, k: float) -> float:
	return a + (b - a) * k


static func sweep(u: float, a: float, b: float) -> float:
	return mix(a, b, G.outCubic(G.clamp(u, 0.0, 1.0)))


## a horizontal swing in three beats: cocked back, whipped through, carried past
func swingPose(T: Dictionary, tt: float, hit: float, dur: float, dir: int) -> void:
	var wind: float = G.outCubic(seg(tt, 0.0, hit - 0.05))
	var strike: float = G.outBack(seg(tt, hit - 0.05, hit + 0.05))
	var rec: float = seg(tt, hit + 0.08, dur)
	var s := 1.0 if dir > 0 else -1.0
	var a0 := -1.0 if s > 0.0 else 2.7
	var a1 := 2.75 if s > 0.0 else -1.0
	T.swX = -PI; T.aRz = mix(-1.25, -1.52, strike); T.shRy = mix(mix(1.0, a0, wind), a1, strike) - s * rec * 0.5
	T.elR = mix(mix(-0.5, -1.5, wind), -0.05, strike) - rec * 0.5
	T.chestRy = mix(-s * 0.75 * wind, s * 0.9, strike) - s * rec * 0.5; T.hipsRy = mix(s * 0.25 * wind, -s * 0.3, strike)
	T.bodyRx = 0.1 + 0.14 * strike; T.bodyRz = -s * 0.1 * strike * (1.0 - rec); T.bodyY = -0.05 * strike
	T.legL = mix(0.25, -0.7, strike); T.knL = 0.25 + 0.3 * strike; T.legR = mix(-0.1, 0.55, strike); T.knR = 0.5 - 0.2 * strike; T.elL = -0.9; T.aLx = mix(0.3, -0.5, strike)
	T.headRy = -T.chestRy * 0.7


func chopPose(T: Dictionary, tt: float, hit: float, dur: float) -> void:
	var wind: float = G.outCubic(seg(tt, 0.0, hit - 0.05))
	var strike: float = G.outBack(seg(tt, hit - 0.05, hit + 0.04))
	var rec: float = seg(tt, hit + 0.1, dur)
	T.swX = -PI; T.shRy = 1.57; T.aRz = mix(mix(-1.4, -3.05, wind), -0.4, strike); T.elR = mix(-0.2 - 0.9 * wind, 0.0, strike)
	T.chestRx = mix(-0.3 * wind, 0.45, strike) - rec * 0.2; T.bodyY = mix(0.14 * wind, -0.14, strike); T.bodyRx = 0.1 * strike
	T.legL = mix(0.1, -0.75, strike); T.knL = 0.2 + 0.4 * strike; T.legR = mix(0.0, 0.5, strike); T.knR = 0.3; T.elL = -1.1; T.aLx = mix(-0.6 * wind, 0.6, strike)


func anim(dt: float, _air = false) -> void:
	var T: Dictionary = pose
	var C: Dictionary = cur
	var time: float = G.time
	var rate := 20.0
	for k in CH:
		T[k] = 0.0
	T.aRz = -0.22; T.aLz = 0.22; T.swX = -1.75; T.elR = -0.25; T.elL = -0.2; T.knL = 0.06; T.knR = 0.06
	match st:
		"move", "hurt", "land":
			if st == "hurt":
				T.bodyRx = -0.5; T.aRx = -1.1; T.aLx = -1.1; T.elL = -1.2; T.headRx = -0.35; T.knL = 0.5; T.knR = 0.5; T.bodyY = -0.1; rate = 40.0
			elif st == "land":
				T.bodyY = -0.3; T.bodyRx = 0.4; T.legL = -0.7; T.knL = 1.3; T.legR = 0.3; T.knR = 1.2; T.shRy = 1.57; T.aRz = -0.5; T.swX = -PI; rate = 30.0
			elif spd > 0.5:
				ph += spd * dt * 1.85
				var s := sin(ph)
				var c := cos(ph)
				T.legL = s * 0.95; T.legR = -s * 0.95; T.knL = 0.15 + maxf(0.0, -c) * 1.2; T.knR = 0.15 + maxf(0.0, c) * 1.2
				T.bodyRx = 0.1 + minf(0.2, spd * 0.03); T.bodyY = absf(c) * 0.11 - 0.055; T.bodyRz = G.clamp(-turn * 0.04, -0.3, 0.3)
				if (s > 0.0) != stepSide:
					stepSide = s > 0.0; sqV -= 0.5
				T.aLx = -s * 0.95; T.elL = -1.0; T.aRx = 0.5 + s * 0.3; T.aRz = -0.32; T.elR = -0.5; T.swX = -1.95; T.chestRy = s * 0.2; T.hipsRy = -s * 0.14; T.headRx = -0.12
			elif combatT > 0.0:
				var b := sin(time * 5.2)
				var k := minf(1.0, combatT * 2.0)
				T.bodyY = (-0.1 + b * 0.022) * k; T.bodyRx = 0.17 * k; T.chestRy = -0.42 * k; T.hipsRy = -0.2 * k; T.headRy = 0.4 * k; T.chestRx = b * 0.03
				T.legL = -0.5 * k; T.knL = 0.72 * k; T.legR = 0.42 * k; T.knR = 0.5 * k
				T.shRy = 0.55 * k; T.aRz = -0.22 - 0.32 * k; T.elR = -0.25 - 0.75 * k + b * 0.04; T.swX = -1.75 - 0.55 * k; T.aLx = -0.45 * k; T.elL = -0.2 - 0.95 * k; T.aLz = 0.22 + 0.16 * k
			else:
				var b := sin(time * 2.2)
				var w := sin(time * 0.9)
				T.bodyY = b * 0.024; T.chestRx = b * 0.04 - 0.02; T.bodyRz = w * 0.035; T.hipsRy = w * 0.07; T.chestRy = -w * 0.05
				T.elR = -0.32 + b * 0.05; T.aRz = -0.24 - b * 0.035; T.aLz = 0.24 + b * 0.035; T.elL = -0.26 + b * 0.05; T.legL = -0.06; T.legR = 0.08
				T.headRy = sin(time * 0.6) * 0.24; T.headRx = sin(time * 0.43) * 0.06
		"atk":
			var a: Dictionary = ATK[atkN]
			rate = 70.0
			if atkN == 0:
				swingPose(T, t, a.hit, a.dur, 1)
			elif atkN == 1:
				swingPose(T, t, a.hit, a.dur, -1)
			elif atkN == 2:
				chopPose(T, t, a.hit, a.dur)
			else:
				var wind: float = G.outCubic(seg(t, 0.0, a.hit - 0.06))
				T.spin = wind * -0.9 + sweep((t - (a.hit - 0.06)) / 0.3, 0.0, TAU + 0.9)
				if t / a.dur > 0.8:
					T.spin = TAU
				T.swX = -PI; T.aRz = -1.5; T.shRy = 0.6; T.elR = -0.1; T.bodyRx = 0.14; T.bodyY = -0.12 * wind; T.legL = -0.5; T.knL = 0.5; T.legR = 0.5; T.knR = 0.4; T.elL = -1.0; T.aLz = 0.9
		"launch":
			var wind: float = G.outCubic(seg(t, 0.0, 0.07))
			var w: float = G.outBack(seg(t, 0.07, 0.17))
			rate = 70.0
			T.swX = -PI; T.shRy = 1.57; T.aRz = mix(mix(-0.4, 0.2, wind), -3.0, w); T.elR = mix(-0.8 * wind, 0.0, w); T.bodyRx = mix(0.35 * wind, -0.35, w); T.bodyY = mix(-0.25 * wind, 0.1, w)
			T.legL = -0.7; T.knL = mix(1.1, 0.2, w); T.legR = 0.3; T.knR = mix(1.0, 0.3, w); T.elL = -0.9
		"air":
			T.legL = -0.8; T.knL = 1.2; T.legR = 0.4; T.knR = 0.7; T.aRz = -0.9; T.aLz = 0.9; T.elL = -0.6; T.swX = -2.4; T.bodyRx = 0.1
		"airatk":
			var a: Dictionary = AIR[airN]
			rate = 75.0
			T.legL = -0.9; T.knL = 1.3; T.legR = 0.6; T.knR = 0.8
			if a.get("spike", false):
				chopPose(T, t, 0.08, 0.26)
			else:
				swingPose(T, t, 0.08, 0.26, a.dir)
			T.legL = -0.9; T.knL = 1.3; T.legR = 0.6; T.knR = 0.9
		"slam":
			rate = 50.0; T.shRy = 1.57; T.aRz = -0.35; T.swX = -PI; T.bodyRx = 0.6; T.legL = 0.9; T.knL = 0.9; T.legR = 0.7; T.knR = 1.2; T.aLx = 1.2; T.elL = -0.5
		"parry":
			rate = 60.0; T.swX = 1.15 if parried else 1.57; T.shRy = 1.3; T.aRz = -0.9; T.elR = -1.5; T.chestRy = 0.3; T.bodyRx = -0.16 if parried else 0.12; T.bodyY = -0.13
			T.legL = -0.5; T.knL = 0.65; T.legR = 0.42; T.knR = 0.5; T.aLx = -0.7; T.elL = -1.35; T.aLz = 0.5; T.headRy = -0.15
		"zip":
			rate = 80.0; T.swX = -PI; T.shRy = 1.57; T.aRz = -1.45; T.elR = -0.2; T.bodyRx = 0.78; T.bodyY = -0.12; T.legL = 1.0; T.knL = 0.3; T.legR = -0.6; T.knR = 1.2; T.aLx = 1.2; T.elL = -0.4
		"dash":
			rate = 50.0; T.bodyRx = 0.68; T.legL = 1.0; T.knL = 0.3; T.legR = -0.5; T.knR = 1.3; T.aRx = 1.1; T.aLx = 1.2; T.elL = -0.4; T.swX = -2.2; T.bodyY = -0.14
		"beam":
			rate = 50.0; T.shLy = -1.57; T.aLz = 1.57; T.elL = 0.0; T.chestRy = -0.4; T.bodyRx = -0.2; T.legL = -0.5; T.knL = 0.5; T.legR = 0.6; T.knR = 0.3
		"skill":
			var id = skId
			rate = 65.0; T.swX = -PI; T.aRz = -1.5
			if id == "whirl":
				T.spin = t * 17.0; T.shRy = 0.5; T.elR = 0.0; T.bodyRx = 0.16; T.bodyY = -0.1; T.legL = -0.4; T.knL = 0.5; T.legR = 0.4; T.knR = 0.5; T.aLz = 1.1
			elif id == "rush":
				T.shRy = 1.57; T.aRz = -1.45; T.elR = -1.4 if t < 0.24 else 0.0; T.bodyRx = 0.7; T.bodyY = -0.15; T.legL = 1.0; T.knL = 0.3; T.legR = -0.6; T.knR = 1.2; T.aLx = 1.2
			elif id == "quake":
				chopPose(T, t, 0.3, 0.78)
			elif id == "volley" or id == "pillar":
				T.swX = -1.9; T.aRz = -0.3; T.shLy = -1.57; T.aLz = 2.2 if id == "pillar" else 1.57 + sin(time * 60.0) * 0.06; T.elL = 0.0; T.chestRy = -0.4
				T.bodyRx = -0.15 if id == "pillar" else 0.05; T.legL = -0.4; T.knL = 0.4; T.legR = 0.5; T.knR = 0.3
			else:
				swingPose(T, t, 0.08, 0.3, -1)
		"ult":
			rate = 60.0; T.swX = -PI; T.aRz = -1.5
			if ultN >= 10 or t < 0.35:
				T.shRy = 1.57; T.aRz = -3.0; T.elR = 0.0; T.bodyRx = -0.15; T.bodyY = 0.1; T.knL = 0.2; T.knR = 0.2
			else:
				swingPose(T, t - 0.35 - (ultN - 1) * 0.12, 0.05, 0.12, 1 if ultN % 2 else -1)
		"dead":
			rate = 9.0; T.bodyRx = -1.5; T.bodyY = -0.55; T.aRz = -1.2; T.aLz = 1.2; T.legL = -0.3; T.legR = 0.2; T.knL = 0.3
	if (st == "move" or st == "air") and (chargeT >= 0.22 or shootAnim > 0.0):
		# the arm points at the aim: the chest twists up to 0.6 rad toward it and the shoulder takes the rest, whatever way the legs run
		var rel: float = G.angDiff(yaw, aimYaw if aimT > 0.0 else yaw)
		var chv: float = G.clamp(rel * 0.45, -0.6, 0.6)
		T.chestRy = chv; T.shLy = -1.57 + (rel - chv); T.aLz = 1.57; T.elL = 0.0; T.aLx = 0.0; T.headRy = G.clamp(rel * 0.4, -0.7, 0.7); rate = 22.0
	# weight: lean into acceleration, tip back on a stop
	var idt: float = 1.0 / maxf(dt, 1e-3)
	var ax: float = (mv.x - pmx) * idt
	var az: float = (mv.z - pmz) * idt
	var sy := sin(yaw)
	var cy := cos(yaw)
	pmx = mv.x; pmz = mv.z
	lf = G.damp(lf, G.clamp((ax * sy + az * cy) * 0.0055, -0.3, 0.3), 12, dt); ls = G.damp(ls, G.clamp((ax * cy - az * sy) * 0.0055, -0.25, 0.25), 12, dt)
	if st == "move":
		T.bodyRx += lf; T.bodyRz -= ls; T.headRx -= lf * 0.5
	# squash and stretch: every change of state kicks a spring on the whole figure
	if st != pst:
		sqV += KICK.get(st, 0.0)
		pst = st
	if FIGHT.has(st):
		combatT = 2.6
	elif st == "move" and spd <= 0.5 and G.Enemies.aggroCount() > 0:
		combatT = maxf(combatT, 0.6)
	if combatT > 0.0 and st == "move":
		combatT -= dt
	sqV = (sqV - sq * 460.0 * dt) * exp(-13.0 * dt); sq = G.clamp(sq + sqV * dt, -0.26, 0.26)
	for k in CH:
		if k == "spin":
			C[k] = T[k]
		elif SPR.has(k):
			var w: float = minf(30.0, minf(rate * 0.95, 0.9 / maxf(dt, 1e-3)))
			var v: float = (cv.get(k, 0.0) + (T[k] - C[k]) * w * w * dt) * exp(-w * 1.05 * dt)
			cv[k] = v; C[k] += v * dt
		else:
			C[k] = G.damp(C[k], T[k], rate, dt)
	rig.root.position = Vector3(x, visY, z); rig.root.rotation.y = yaw
	if rig.has("shadow_mat"):
		rig.shadow_mat.set_shader_parameter("ground_y", G.World.groundY(x, z))
		rig.shadow_mat.set_shader_parameter("sun_dir", G.World.sun_dir)
	var syq := 1.0 + sq
	var sxq := 1.0 / sqrt(syq)
	rig.root.scale = Vector3(1.2 * sxq, 1.2 * syq, 1.2 * sxq)
	# seen from above, a face hides under its fringe: when the hero faces the camera the head lifts a little towards it
	if rig.has("skel") and G.R != null and G.R.camera != null:
		var cz: Vector3 = G.R.camera.global_transform.basis.z
		var toward: float = (sin(yaw) * cz.x + cos(yaw) * cz.z) / maxf(G.hypot(cz.x, cz.z), 0.001)
		lookUp = G.damp(lookUp, clampf(toward * 1.6, 0.0, 1.0) * clampf((float(G.R.pitch) - 0.35) * 0.9, 0.0, 0.32), 8.0, dt)
	rig.body.position.y = C.bodyY; rig.body.rotation.x = C.bodyRx; rig.body.rotation.z = C.bodyRz; rig.body.rotation.y = C.spin; rig.hips.rotation.y = C.hipsRy
	rig.chest.rotation.y = C.chestRy - C.hipsRy; rig.chest.rotation.x = C.chestRx; rig.head.rotation.x = C.headRx - lookUp; rig.head.rotation.y = C.headRy
	rig.shR.rotation.y = C.shRy; rig.armR.rotation.z = C.aRz; rig.armR.rotation.x = C.aRx; rig.elR.rotation.x = C.elR; rig.sword.rotation.x = C.swX
	rig.shL.rotation.y = C.shLy; rig.armL.rotation.z = C.aLz; rig.armL.rotation.x = C.aLx; rig.elL.rotation.x = C.elL
	rig.legL.rotation.x = C.legL; rig.legR.rotation.x = C.legR; rig.knL.rotation.x = C.knL; rig.knR.rotation.x = C.knR
	# the ponytail swings out behind a run and whips when the head turns
	if rig.has("tail"):
		var hv: float = cv.get("headRy", 0.0) * 0.06
		for i in mini(3, rig.tail.size()):
			var g: Node3D = rig.tail[i]
			var lag: float = minf(1.1, (spd + absf(vy) * 0.6 + (12.0 if st == "dash" else 0.0)) * 0.09)
			g.rotation.x = G.damp(g.rotation.x, (0.25 if i == 0 else 0.12) + lag * (0.75 if i == 0 else 0.3) + sin(time * (5.0 + lag * 6.0) + i * 1.3) * (0.05 + lag * 0.12) - C.headRx * 0.4, 10 - i * 2, dt)
			g.rotation.z = G.damp(g.rotation.z, -C.bodyRz * 0.6 - hv - C.headRy * 0.25 + sin(time * 3.1 + i) * 0.05, 8 - i * 2, dt)
	# scarf tails trail behind
	var sp: float = minf(1.5, (spd + absf(vy) * 0.5 + (14.0 if st == "dash" else 0.0)) * 0.13)
	var scarf: Array = rig.get("scarf", [])
	for s in mini(2, scarf.size()):
		for i in 4:
			var g: Node3D = scarf[s][i]
			var tgt: float = (0.35 + sp * 0.9 if i == 0 else 0.1 + sp * 0.28) + sin(time * (7.0 + sp * 5.0) + i * 0.9 + s * 1.7) * (0.06 + sp * 0.16)
			if rig.has("skel"):      # the sculpted tails already hang back at rest: they only lift with speed, and less
				tgt = (sp * 0.42 if i == 0 else sp * 0.12) + sin(time * (7.0 + sp * 5.0) + i * 0.9 + s * 1.7) * (0.03 + sp * 0.07)
			g.rotation.x = G.damp(g.rotation.x, tgt - C.bodyRx * (1.0 if i == 0 else 0.0), 12, dt)
			g.rotation.z = sin(time * 5.0 + i + s * 2) * 0.08 * (1.0 + sp) + (0.06 if s else -0.06) - C.bodyRz * 0.5
	# a flash over the whole figure: after a perfect dodge, a parry, an edge hit (flash > 0) or a wound (flash < 0)
	if flash != 0.0:
		rig.mat.set_shader_parameter("flash", absf(flash))
		if rig.has("mat2"): rig.mat2.set_shader_parameter("flash", absf(flash))
		flash = 0.0 if absf(flash) < 0.05 else flash * exp(-8.0 * dt)
	else:
		rig.mat.set_shader_parameter("flash", 0.0)
		if rig.has("mat2"): rig.mat2.set_shader_parameter("flash", 0.0)
	rig.root.visible = not (hurtT > 0.0 and st != "dash" and st != "ult" and st != "skill" and st != "zip" and st != "parry" and not (counterT > 0.0) and not linkStrike and not dead
		and int(floor(time * 20.0)) % 2 == 0 and flash == 0.0 and hp > 0 and hurtT < 0.7 and st != "beam")
	var chg: float = minf(1.0, (chargeT - 0.22) / chargeTime()) if chargeT >= 0.22 else 0.0
	var pulse: float = (0.86 + 0.16 * sin(time * 9.0) if ult >= 100.0 else 0.74 + 0.05 * sin(time * 5.3)) + chg * 0.4
	var gb = rig.glowBase
	# the cracks in the blade burn hotter for every enemy tied to it, and white while a riposte is waiting
	var lk: float = minf(3.0, float(linkN) if linkN else 0.0)
	var hot := 1.0 if counterT > 0.0 else 0.0
	var pk: float = pulse + lk * 0.13 + hot * 0.4
	rig.glow.albedo_color = Color(minf(1.25, gb.r * pk * 1.2), minf(1.25, (gb.g + hot * 0.45) * pk * 1.2), minf(1.25, (gb.b + hot * 0.7) * pk * 1.2))
	rig.core.scale = Vector3.ONE * (1.0 + chg * 1.4)
	# the ember blade lights the ground around the hero, and the grass parts round the feet
	if G.R != null:
		if "heroGlow" in G.R:
			G.R.heroGlow = chg * 0.9 + lk * 0.22 + hot * 0.7
		if G.R.has_method("setHeroPos"):
			G.R.setHeroPos(x, visY, z)
