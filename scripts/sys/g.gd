class_name G
## The prototype's shared namespace, kept name for name so its gameplay code ports line by line.
## The systems hang here untyped (they call each other freely, as the JS modules did); main.gd fills them in.

static var Player            # PlayerSys   (player.js)
static var Enemies           # EnemySys    (enemies.js)
static var FX                # Fx          (fx.js)
static var RPG               # Rpg         (rpg.js)
static var World             # World       (world.js: groundY, move, canStand, ...)
static var R                 # Render      (render.js: addShake, doFlash, flashLight, yaw, pitch)
static var input             # GameInput   (input.js: mx, mz, held, pressed, released, aimPoint)
static var Audio             # AudioSys    (audio.js: sfx(name), music)
static var ui                # Hud         (game.js ui: callout, combo, toast, loot)
static var Proj              # projectiles (defined in enemies.js)
static var Loot
static var Orbs
static var Map
static var Village
static var scene: Node3D     # where systems add their nodes (three.js scene)

static var freeze := 0.0
static var slow := 0.0
static var time := 0.0
static var ultFreeze := 0.0
static var playTime := 0.0
static var state := "play"
static var diff := 1
static var bossOn := false
static var zone := ""
static var day := 0
static var save := {}
static var reduceMotion := false
static var deadT := 0.0
static var bossDeadT := 0.0
const DIFF := [
	{"n": "Relaxed", "hp": 1.0, "dmg": 1.0, "agg": 1.0, "tok": 2, "parry": 0.3},
	{"n": "Normal", "hp": 1.4, "dmg": 1.75, "agg": 1.4, "tok": 2, "parry": 0.24},
	{"n": "Brutal", "hp": 2.0, "dmg": 2.6, "agg": 1.9, "tok": 3, "parry": 0.17},
]
const DAY := 900.0


static func clamp(v: float, a: float, b: float) -> float:
	return a if v < a else (b if v > b else v)

static func lerp(a: float, b: float, t: float) -> float:
	return a + (b - a) * t

static func damp(a: float, b: float, l: float, dt: float) -> float:
	return a + (b - a) * (1.0 - exp(-l * dt))

static func smooth(a: float, b: float, x: float) -> float:
	x = G.clamp((x - a) / (b - a), 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

static func angDiff(a: float, b: float) -> float:
	var d := fmod(b - a, TAU)
	if d > PI: d -= TAU
	if d < -PI: d += TAU
	return d

static func angDamp(a: float, b: float, l: float, dt: float) -> float:
	return a + angDiff(a, b) * (1.0 - exp(-l * dt))

static func hypot(x: float, y: float) -> float:
	return sqrt(x * x + y * y)

static func rnd() -> float:
	return randf()

# G.ease.*
static func outQuad(t: float) -> float: return 1.0 - (1.0 - t) * (1.0 - t)
static func outCubic(t: float) -> float: return 1.0 - pow(1.0 - t, 3.0)
static func inCubic(t: float) -> float: return t * t * t
static func inOut(t: float) -> float: return 2.0 * t * t if t < 0.5 else 1.0 - pow(-2.0 * t + 2.0, 2.0) / 2.0
static func outBack(t: float) -> float:
	var c := 1.70158
	return 1.0 + (c + 1.0) * pow(t - 1.0, 3.0) + c * pow(t - 1.0, 2.0)

## 0xRRGGBB -> Color
static func col(hex: int, a := 1.0) -> Color:
	return Color(((hex >> 16) & 255) / 255.0, ((hex >> 8) & 255) / 255.0, (hex & 255) / 255.0, a)


## A rig from assets/rigs/<name>.glb: {"root": Node3D, "<part>": Node3D, ...} with the prototype's part names
## (lists as legs0, legs1, ...; "legs" also holds the Array). Parts turn in three.js order (XYZ) and face +z.
## Every mesh gets `material` (a fresh creature material if null).
static func load_rig(name: String, material: Material = null) -> Dictionary:
	var wrap: Node3D = (load("res://assets/rigs/%s.glb" % name) as PackedScene).instantiate()
	var root: Node3D = wrap
	# the file wraps the rig in a scene node: lift the rig's own root out, so rig.root is what goes into the world
	if wrap.get_child_count() == 1 and String(wrap.get_child(0).name) == "root":
		root = wrap.get_child(0)
		wrap.remove_child(root)
		root.owner = null
		wrap.queue_free()
	var mat := material
	if mat == null:
		mat = G.World.make_material("res://shaders/enemy.gdshader")
	var rig := {"root": root, "mat": mat}
	var stack: Array = [root]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is Node3D:
			n.rotation_order = EULER_ORDER_XYZ
			var nm := String(n.name)
			if n != root:
				rig[nm] = n
			var i := nm.length()
			while i > 0 and nm[i - 1].is_valid_int():
				i -= 1
			if i < nm.length() and i > 0 and not (nm[0] == "n" and i == 1):
				var base := nm.substr(0, i)
				if not rig.has(base) or not (rig[base] is Array):
					rig[base] = []
				var idx := int(nm.substr(i))
				while rig[base].size() <= idx:
					rig[base].append(null)
				rig[base][idx] = n
		if n is MeshInstance3D:
			n.material_override = mat
	# a rig with one skin: its bones are named b_<joint>; every frame each bone copies the joint the game turns
	for sk in root.find_children("*", "Skeleton3D", true, false):
		var pairs := []
		for i in sk.get_bone_count():
			var bn: String = sk.get_bone_name(i)
			if bn.begins_with("b_") and rig.has(bn.substr(2)) and rig[bn.substr(2)] is Node3D:
				pairs.append([i, rig[bn.substr(2)]])
		rig["skel"] = sk
		rig["bones"] = pairs
		var follow := RigFollow.new()
		follow.skel = sk
		follow.pairs = pairs
		follow.process_priority = 1000
		root.add_child(follow)
		break
	return rig


## Copies the joints of a rig onto the bones of its skin, after everything else has moved them this frame.
class RigFollow extends Node:
	var skel: Skeleton3D
	var pairs := []
	func _process(_dt: float) -> void:
		for p in pairs:
			skel.set_bone_pose(p[0], p[1].transform)
