class_name Rpg extends RefCounted
## Character growth: six stats, base and job levels, the Three Paths skill tree with four active slots,
## equipment with rarity and random bonuses. The menu that edits all of it (Stats, Skills, Gear, Map) is RpgMenu;
## open() / close() here forward to it. The save record and the shrine rules that touch it live here too.

const STATS := [
	{"k": "str", "n": "STR", "full": "Strength", "d": "+4% sword damage. Breaks enemy poise faster."},
	{"k": "agi", "n": "AGI", "full": "Agility", "d": "+1.2% attack speed. Faster on foot, quicker dash recovery."},
	{"k": "vit", "n": "VIT", "full": "Vitality", "d": "+8 max HP and +1.2 defense."},
	{"k": "int", "n": "INT", "full": "Intellect", "d": "+5% gauntlet damage and +3 max energy."},
	{"k": "dex", "n": "DEX", "full": "Dexterity", "d": "+0.6% crit chance. Faster beam charge and cooldowns."},
	{"k": "luk", "n": "LUK", "full": "Luck", "d": "+2% crit damage. Better drops, wider perfect dodge."},
]

## The Three Paths. Each path burns with its own colour in a fight and in the menu.
## A path grows from one root trait into techniques; hold enough points in two paths and they fuse.
const SKILLS := [
	{"id": "edge", "br": "blade", "n": "Keen Edge", "d": "+6% sword damage per rank.", "max": 5},
	{"id": "whirl", "br": "blade", "n": "Whirlwind", "d": "Spin and slash three times around you. +15% damage per rank.", "max": 3, "req": ["edge", 1], "act": {"cd": 7, "cost": 20}},
	{"id": "crit", "br": "blade", "n": "Vital Points", "d": "+5% critical chance per rank.", "max": 3, "req": ["edge", 3]},
	{"id": "wave", "br": "blade", "n": "Blade Wave", "d": "Your combo finisher throws a wave that cuts through every enemy in its way.", "max": 1, "req": ["edge", 2]},
	{"id": "rush", "br": "blade", "n": "Piercing Rush", "d": "Lunge through enemies in a straight line, untouchable on the way. +20% damage per rank.", "max": 3, "req": ["whirl", 1], "act": {"cd": 8, "cost": 25}},
	{"id": "chain", "br": "blade", "n": "Chain Spark", "d": "Every fourth hit arcs lightning into three nearby enemies.", "max": 1, "req": ["wave", 1]},
	{"id": "quake", "br": "blade", "n": "Earthsplitter", "d": "Bring the blade down and send a shockwave tearing forward. +20% damage per rank.", "max": 3, "req": ["rush", 1], "act": {"cd": 12, "cost": 35}},
	{"id": "vital", "br": "motion", "n": "Toughness", "d": "+25 max HP per rank.", "max": 5},
	{"id": "leech", "br": "motion", "n": "Lifedrain", "d": "Every enemy you defeat restores 6 HP per rank.", "max": 2, "req": ["vital", 3]},
	{"id": "dash2", "br": "motion", "n": "Double Dash", "d": "Dash twice in a row before the dash needs to recover.", "max": 1, "req": ["vital", 1]},
	{"id": "air", "br": "motion", "n": "Sky Dancer", "d": "Two more hits in your air combo, and +30% damage while airborne.", "max": 1, "req": ["vital", 1]},
	{"id": "blink", "br": "motion", "n": "Blink Strike", "d": "Warp to your target and strike. +20% damage per rank.", "max": 3, "req": ["dash2", 1], "act": {"cd": 6, "cost": 18}},
	{"id": "burst", "br": "motion", "n": "Dash Burst", "d": "Every dash ends in a shockwave around you.", "max": 1, "req": ["dash2", 1]},
	{"id": "ultc", "br": "motion", "n": "Kindled Spirit", "d": "Your ultimate gauge fills 40% faster per rank.", "max": 2, "req": ["air", 1]},
	{"id": "focus", "br": "gaunt", "n": "Ember Core", "d": "+6% gauntlet damage per rank.", "max": 5},
	{"id": "volley", "br": "gaunt", "n": "Volley", "d": "Fire a rapid burst of seven shots at your target. +15% damage per rank.", "max": 3, "req": ["focus", 1], "act": {"cd": 6, "cost": 22}},
	{"id": "split", "br": "gaunt", "n": "Split Shot", "d": "Every shot fans out into three.", "max": 1, "req": ["focus", 2]},
	{"id": "quick", "br": "gaunt", "n": "Quick Charge", "d": "The beam charges 30% faster and costs less energy.", "max": 1, "req": ["focus", 2]},
	{"id": "pillar", "br": "gaunt", "n": "Flame Pillar", "d": "Erupt a pillar of fire under your target. +20% damage per rank.", "max": 3, "req": ["volley", 1], "act": {"cd": 9, "cost": 30}},
	{"id": "battery", "br": "gaunt", "n": "Reserve Cell", "d": "+15 max energy and +10% energy regeneration per rank.", "max": 3, "req": ["quick", 1]},
	# fusions have no parent node: they open when both of their paths hold enough points
	{"id": "fBG", "br": "fuse", "fuse": ["blade", "motion"], "n": "Gale Edge", "d": "Your first sword hit within 1.5s of a dash always crits and deals +25% damage.", "max": 1},
	{"id": "fGE", "br": "fuse", "fuse": ["motion", "gaunt"], "n": "Spark Step", "d": "Every dash restores 10 energy. A perfect dodge restores 30 more and resets your Ember skills.", "max": 1},
	{"id": "fBE", "br": "fuse", "fuse": ["blade", "gaunt"], "n": "Emberforged", "d": "Sword hits restore 3 extra energy, and shots fired within 2.5s of a sword hit deal +30% damage.", "max": 1},
]
const BRC := {"blade": "#7ff0ff", "motion": "#b6ff7a", "gaunt": "#ffb347"}
const PATHS := [
	{"k": "blade", "n": "Blade", "full": "Path of the Blade", "t": "Close combat, combos and crowd control", "ico": "edge"},
	{"k": "motion", "n": "Gale", "full": "Path of the Gale", "t": "Mobility, air combat and survival", "ico": "air"},
	{"k": "gaunt", "n": "Ember", "full": "Path of the Ember", "t": "Ranged fire, bursts and energy", "ico": "pillar"},
]
const FUSE_PTS := 4
## where each node sits in its path's tree: [column 0..2, row 0..3]
const LAY := {
	"blade": {"edge": [1, 0], "whirl": [0, 1], "crit": [1, 1], "wave": [2, 1], "rush": [0, 2], "chain": [2, 2], "quake": [0, 3]},
	"motion": {"vital": [1, 0], "leech": [0, 1], "dash2": [1, 1], "air": [2, 1], "blink": [0, 2], "burst": [1, 2], "ultc": [2, 2]},
	"gaunt": {"focus": [1, 0], "volley": [0, 1], "split": [1, 1], "quick": [2, 1], "pillar": [0, 2], "battery": [2, 2]},
}
const FUSE := "M8 5l5 7-5 7-5-7zM16 5l5 7-5 7-5-7z"
## Icons are line drawings on a 24 x 24 grid (SVG path data, stroked, never filled). drawIcon() paints one.
const ICON := {
	"edge": "M5 19 18 6M18 6h-5M18 6v5M7 13l4 4", "whirl": "M19 12a7 7 0 1 1-2.6-5.4M17 3v4h-4", "wave": "M9 4c8 1.5 8 14.5 0 16 4.5-4 4.5-12 0-16z",
	"rush": "M3 12h15M13 6l6 6-6 6M3 7h5M3 17h5", "crit": "M12 3v5M12 16v5M3 12h5M16 12h5M12 9.5a2.5 2.5 0 1 0 .01 0z", "chain": "M13 3 6 13h5l-1 8 8-11h-5z",
	"quake": "M3 8h18M12 8l-2 5 4 2-3 6M6 8l-1 4M18 8l1 4", "focus": "M12 3l7 9-7 9-7-9zM12 8.5l2.6 3.5-2.6 3.5L9.4 12z", "volley": "M3 7h9M3 12h13M3 17h9M15.5 7h.01M19.5 12h.01M15.5 17h.01",
	"split": "M4 12h7M11 12l8-6M11 12h9M11 12l8 6", "quick": "M6 6l6 6-6 6M13 6l6 6-6 6", "pillar": "M12 3c4 5 6 7 6 11a6 6 0 0 1-12 0c0-3 2-4 3-7 1 2 2 3 3 3 0-3-1-5 0-7z",
	"battery": "M4 8h13v8H4zM17 10.5h3v3h-3M11 9.5l-2 2.7h3l-2 2.8", "vital": "M12 20s-7-4.5-7-9.5a3.5 3.5 0 0 1 7-1 3.5 3.5 0 0 1 7 1c0 5-7 9.5-7 9.5z", "dash2": "M4 18l4-11 4 11M12 18l4-11 4 11",
	"air": "M12 20V6M7 11l5-5 5 5M5 20h14", "blink": "M12 3l2.2 6.8L21 12l-6.8 2.2L12 21l-2.2-6.8L3 12l6.8-2.2z",
	"burst": "M12 9a3 3 0 1 0 .01 0zM12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.2 2.2M16.2 16.2l2.2 2.2M18.4 5.6l-2.2 2.2M7.8 16.2l-2.2 2.2",
	"leech": "M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11zM12 11v6M9 14h6", "ultc": "M6 13l6-6 6 6M6 19l6-6 6 6", "fBG": FUSE, "fGE": FUSE, "fBE": FUSE,
	# menu tabs and equipment slots
	"t_stat": "M5 20V11M12 20V4M19 20v-6", "t_skill": "M12 3l9 9-9 9-9-9zM12 8.5l3.5 3.5-3.5 3.5L8.5 12z", "t_gear": "M12 3l7 3v6c0 4-3 7-7 9-4-2-7-5-7-9V6z", "t_map": "M3 6l6-2 6 2 6-2v14l-6 2-6-2-6 2zM9 4v14M15 6v14",
	"weapon": "M5 19 18 6M18 6h-5M18 6v5M7 13l4 4", "gaunt": "M7 4h10v9a5 5 0 0 1-10 0zM7 9h10M9 18v3h6v-3", "head": "M5 15a7 7 0 0 1 14 0v4h-5v-4h-4v4H5z",
	"body": "M8 4l4 2 4-2 4 3-2 3-1-1v11H7V9l-1 1-2-3z", "legs": "M8 3h5v10l6 3v4H8z", "ring": "M12 9a6 6 0 1 0 .01 0zM9 5l3-2 3 2-3 4z",
	"lock": "M7 11V8a5 5 0 0 1 10 0v3M5 11h14v9H5z", "shrine": "M12 2l5 8-5 12-5-12z",
}

# ---------- equipment ----------
const SLOTS := [["weapon", "Weapon"], ["gaunt", "Gauntlet"], ["head", "Head"], ["body", "Body"], ["legs", "Legs"], ["ring", "Trinket"]]
const BASES := {
	"weapon": [{"n": "Trainee Blade", "atk": 2}, {"n": "Steel Sword", "atk": 6}, {"n": "Guardian Blade", "atk": 11}, {"n": "Sunforged Blade", "atk": 17}],
	"gaunt": [{"n": "Copper Gauntlet", "matk": 2}, {"n": "Spark Gauntlet", "matk": 5}, {"n": "Amber-core Gauntlet", "matk": 9}, {"n": "Solar Gauntlet", "matk": 14}],
	"head": [{"n": "Headband", "def": 1}, {"n": "Leather Cap", "def": 3}, {"n": "Iron Helm", "def": 6}, {"n": "Warden's Crown", "def": 9}],
	"body": [{"n": "Traveler's Tunic", "def": 2, "hp": 5}, {"n": "Leather Armor", "def": 5, "hp": 12}, {"n": "Chainmail", "def": 9, "hp": 22}, {"n": "Knight's Plate", "def": 14, "hp": 35}],
	"legs": [{"n": "Cloth Shoes", "def": 1}, {"n": "Leather Boots", "def": 3}, {"n": "Iron Greaves", "def": 5}, {"n": "Knight's Greaves", "def": 8}],
	"ring": [{"n": "Brass Ring"}, {"n": "Silver Ring"}, {"n": "Forest Charm"}, {"n": "Hero's Crest"}],
}
## "c" is the prototype's CSS colour; "hex" is the same colour as 0xRRGGBB for the systems that pass ints.
const RAR := [
	{"n": "Common", "c": "#cfd3c8", "hex": 0xcfd3c8, "aff": 0, "mul": 1.0},
	{"n": "Fine", "c": "#7ad66f", "hex": 0x7ad66f, "aff": 1, "mul": 1.15},
	{"n": "Rare", "c": "#5fb0ff", "hex": 0x5fb0ff, "aff": 2, "mul": 1.3},
	{"n": "Epic", "c": "#c98bff", "hex": 0xc98bff, "aff": 3, "mul": 1.5},
	{"n": "Legendary", "c": "#ffb347", "hex": 0xffb347, "aff": 4, "mul": 1.75},
]
const AFF := [
	{"k": "str", "lo": 1, "hi": 2, "t": "STR"}, {"k": "agi", "lo": 1, "hi": 2, "t": "AGI"}, {"k": "vit", "lo": 1, "hi": 2, "t": "VIT"},
	{"k": "int", "lo": 1, "hi": 2, "t": "INT"}, {"k": "dex", "lo": 1, "hi": 2, "t": "DEX"}, {"k": "luk", "lo": 1, "hi": 2, "t": "LUK"},
	{"k": "crit", "lo": 2, "hi": 4, "t": "Crit chance", "u": "%"}, {"k": "cdmg", "lo": 6, "hi": 12, "t": "Crit damage", "u": "%"},
	{"k": "hp", "lo": 8, "hi": 16, "t": "Max HP"}, {"k": "en", "lo": 6, "hi": 12, "t": "Max energy"},
	{"k": "aspd", "lo": 2, "hi": 4, "t": "Attack speed", "u": "%"}, {"k": "luck", "lo": 4, "hi": 8, "t": "Drop luck", "u": "%"},
]
const MAIN := [["atk", "Attack"], ["matk", "Ember power"], ["def", "Defense"], ["hp", "Max HP"]]
const BAG := 24

var skBy := {}
var pathBy := {}
var slotName := {}
var affBy := {}
var uid := 1

## Set by main: called with G.save after every store() so it can be written to disk.
var onStore: Callable
## Set by main: snaps the camera onto the player after a fast travel (game.js snapCam).
var snapCam: Callable


func _init() -> void:
	for s in SKILLS:
		skBy[s.id] = s
	for p in PATHS:
		pathBy[p.k] = p
	for s in SLOTS:
		slotName[s[0]] = s[1]
	for a in AFF:
		affBy[a.k] = a


func sk(id):
	return skBy.get(id)

## The colour a skill burns with (CSS string, as BRC).
func col(id) -> String:
	var s: Dictionary = skBy[id]
	return "#ffe9b0" if s.has("fuse") else BRC[s.br]

func spent(br: String) -> int:
	var n := 0
	for s in SKILLS:
		if s.br == br:
			n += rank(s.id)
	return n

## A node can take points when its parent holds the rank it asks for, and a fusion when both its paths hold FUSE_PTS.
func can(s: Dictionary) -> bool:
	if s.has("req") and rank(s.req[0]) < s.req[1]:
		return false
	if s.has("fuse"):
		for b in s.fuse:
			if spent(b) < FUSE_PTS:
				return false
	return true


## names come from the item's kind, so old saves read correctly too
func itemName(it: Dictionary) -> String:
	return BASES[it.slot][int(it.tier)].n

func mk(slot: String, tier: int, r: int) -> Dictionary:
	var b: Dictionary = BASES[slot][tier]
	var R: Dictionary = RAR[r]
	var it := {"id": uid, "slot": slot, "tier": tier, "r": r, "n": b.n, "aff": []}
	uid += 1
	for k in ["atk", "matk", "def", "hp"]:
		if b.get(k, 0):
			it[k] = maxi(1, int(round(b[k] * R.mul)))
	var pool: Array = AFF.duplicate()
	var n: int = R.aff + (1 if slot == "ring" else 0)
	var i := 0
	while i < n and pool.size() > 0:
		var a: Dictionary = pool.pop_at(mini(pool.size() - 1, int(randf() * pool.size())))
		it.aff.append({"k": a.k, "v": int(round((a.lo + randf() * (a.hi - a.lo)) * (1.0 + tier * 0.5)))})
		i += 1
	return it

## roll a drop. tier 0..3 follows how deep into the map the enemy lives
func roll(tier, bonus = 0.0) -> Dictionary:
	var P = G.Player
	var luck = P.luck if P.luck else 0.0
	var x: float = randf() - luck * 0.25 - bonus
	var r := 4 if x < 0.006 else (3 if x < 0.045 else (2 if x < 0.16 else (1 if x < 0.44 else 0)))
	var w := randf() * 6.0
	var slot := "weapon" if w < 1.2 else ("gaunt" if w < 2.2 else ("head" if w < 3.2 else ("body" if w < 4.2 else ("legs" if w < 5.2 else "ring"))))
	var up := 1 if randf() < 0.25 else 0
	var down := 1 if randf() < 0.25 else 0
	return mk(slot, clampi(int(tier) + up - down, 0, 3), r)

func give(it: Dictionary) -> bool:
	var P = G.Player
	if P.inv.size() >= BAG:
		G.ui.toast("BAG FULL", "Discard something in the Gear tab first")
		return false
	it["fresh"] = true
	P.inv.append(it)
	G.ui.loot(it)
	return true

func power(it: Dictionary) -> float:
	var s: float = it.get("atk", 0) * 3 + it.get("matk", 0) * 3 + it.get("def", 0) * 2 + it.get("hp", 0) * 0.3
	for a in it.aff:
		s += a.v * (0.6 if affBy[a.k].has("u") else (0.25 if (a.k == "hp" or a.k == "en") else 2.5))
	return s


func newGame() -> void:
	var P = G.Player
	P.stats = {"str": 1, "agi": 1, "vit": 1, "int": 1, "dex": 1, "luk": 1}
	P.statPts = 0; P.sk = {}; P.skPts = 0; P.slots = [null, null, null, null]; P.cds = {}; P.jlv = 1; P.jxp = 0; P.lvl = 1; P.xp = 0
	P.inv = []
	P.eq = {"weapon": mk("weapon", 0, 0), "gaunt": mk("gaunt", 0, 0), "head": null, "body": mk("body", 0, 0), "legs": null, "ring": null}
	calc()
	P.hp = P.maxHp; P.en = P.maxEn

func snapshot() -> Dictionary:
	var P = G.Player
	return {"stats": P.stats, "statPts": P.statPts, "sk": P.sk, "skPts": P.skPts, "slots": P.slots, "jlv": P.jlv, "jxp": P.jxp, "inv": P.inv, "eq": P.eq, "uid": uid}

func restore(s) -> void:
	if not (s is Dictionary) or not s.get("stats"):
		newGame()
		return
	var P = G.Player
	# a save read back from JSON carries every number as a float: whole numbers become ints again
	var st := {}
	for t in STATS:
		st[t.k] = int(s.stats.get(t.k, 1))
	P.stats = st
	P.statPts = int(s.get("statPts", 0))
	var ranks := {}
	if s.get("sk") is Dictionary:
		for k in s.sk:
			ranks[k] = int(s.sk[k])
	P.sk = ranks
	P.skPts = int(s.get("skPts", 0))
	var sl := [null, null, null, null]
	if s.get("slots") is Array:
		for i in mini(4, s.slots.size()):
			sl[i] = s.slots[i] if s.slots[i] is String else null
	P.slots = sl
	P.cds = {}
	P.jlv = int(s.get("jlv", 1)) if s.get("jlv") else 1
	P.jxp = s.get("jxp", 0) if s.get("jxp") else 0
	var inv := []
	if s.get("inv") is Array:
		for it in s.inv:
			if it is Dictionary:
				inv.append(_item(it))
	P.inv = inv
	var eq := {}
	for q in SLOTS:
		var it = s.eq.get(q[0]) if s.get("eq") is Dictionary else null
		eq[q[0]] = _item(it) if it is Dictionary else null
	P.eq = eq
	uid = int(s.uid) if s.get("uid") else 1000
	calc()

func _item(it: Dictionary) -> Dictionary:
	for k in ["id", "tier", "r", "atk", "matk", "def", "hp"]:
		if it.has(k):
			it[k] = int(it[k])
	if not (it.get("aff") is Array):
		it["aff"] = []
	for a in it.aff:
		a.v = int(a.v)
	return it

func needB(l) -> int:
	return 20 + 16 * (int(l) - 1)

func needJ(l) -> int:
	return 16 + 12 * (int(l) - 1)

func rank(id) -> int:
	return int(G.Player.sk.get(id, 0))


## everything the combat code reads is derived here
func calc() -> void:
	var P = G.Player
	var e := {"atk": 0, "matk": 0, "def": 0, "hp": 0, "en": 0, "crit": 0, "cdmg": 0, "aspd": 0, "luck": 0, "str": 0, "agi": 0, "vit": 0, "int": 0, "dex": 0, "luk": 0}
	for k in P.eq:
		var it = P.eq[k]
		if not it:
			continue
		for q in ["atk", "matk", "def", "hp"]:
			if it.get(q, 0):
				e[q] += it[q]
		for a in it.aff:
			e[a.k] += a.v
	var s := {}
	for t in STATS:
		s[t.k] = P.stats[t.k] + e[t.k]
	P.eff = s; P.eqSum = e
	P.atk = 8 + e["atk"]; P.matk = 6 + e["matk"]
	P.swordMul = 1.0 + 0.04 * (s["str"] - 1) + 0.06 * rank("edge"); P.gauntMul = 1.0 + 0.05 * (s["int"] - 1) + 0.06 * rank("focus")
	P.aspd = 1.0 + minf(0.6, 0.012 * (s["agi"] - 1)) + e["aspd"] / 100.0; P.moveMul = 1.0 + minf(0.25, 0.004 * (s["agi"] - 1)); P.dashCdMul = maxf(0.6, 1.0 - 0.01 * (s["agi"] - 1))
	var hpWas = P.maxHp
	P.maxHp = round(100 + 8 * (s["vit"] - 1) + e["hp"] + 25 * rank("vital"))
	if hpWas and P.maxHp > hpWas and P.hp != null:
		P.hp += P.maxHp - hpWas
	if P.hp != null and P.hp > P.maxHp:
		P.hp = P.maxHp
	P.def = e["def"] + 1.2 * (s["vit"] - 1)
	P.maxEn = round(100 + 3 * (s["int"] - 1) + e["en"] + 15 * rank("battery")); P.enRegen = 7.0 * (1.0 + 0.02 * (s["int"] - 1) + 0.1 * rank("battery"))
	if P.en != null and P.en > P.maxEn:
		P.en = P.maxEn
	P.crit = 0.03 + 0.006 * (s["dex"] - 1) + e["crit"] / 100.0 + 0.05 * rank("crit"); P.critDmg = 1.5 + 0.02 * (s["luk"] - 1) + e["cdmg"] / 100.0
	P.chargeMul = maxf(0.5, 1.0 - 0.012 * (s["dex"] - 1)) * (0.7 if rank("quick") else 1.0); P.cdMul = maxf(0.6, 1.0 - 0.006 * (s["dex"] - 1))
	P.luck = 0.015 * (s["luk"] - 1) + e["luck"] / 100.0; P.poiseMul = 1.0 + 0.03 * (s["str"] - 1); P.dodgeWin = 0.2 + minf(0.12, 0.004 * (s["luk"] - 1))
	P.up = {"wave": rank("wave"), "chain": rank("chain"), "air": rank("air"), "split": rank("split"), "quick": rank("quick"), "dash2": rank("dash2"), "burst": rank("burst"), "leech": rank("leech"), "ult": rank("ultc"), "fBG": rank("fBG"), "fGE": rank("fGE"), "fBE": rank("fBE")}
	# the sword glows in the colour of its rarity
	if P.rig:
		var w = P.eq.get("weapon")
		P.rig["glowBase"] = Color(RAR[w.r].c if (w and w.r > 0) else "#ffb347")

func gainXp(v) -> void:
	var P = G.Player
	P.xp += v; P.jxp += v
	var up := false
	while P.xp >= needB(P.lvl):
		P.xp -= needB(P.lvl); P.lvl += 1; P.statPts += 3; up = true
		_levelUp("LEVEL " + str(int(P.lvl)), "+3 stat points")
	while P.jxp >= needJ(P.jlv):
		P.jxp -= needJ(P.jlv); P.jlv += 1; P.skPts += 1; up = true
		_levelUp("JOB LEVEL " + str(int(P.jlv)), "+1 skill point")
	if up:
		calc()

func _levelUp(title: String, sub: String) -> void:
	if G.ui != null and G.ui.has_method("onLevelUp"):
		G.ui.onLevelUp(title, sub)
	else:
		onLevelUp(title, sub)

## game.js G.onLevelUp: a level heals 20 HP and says so.
func onLevelUp(title: String, sub: String) -> void:
	var P = G.Player
	P.hp = min(P.maxHp, P.hp + 20)
	G.ui.toast(title, sub + " · open the menu to spend")
	G.FX.ring(P.x, P.y + 0.2, P.z, 0.4, 4, 0.5, 0xb6ff7a, 1)
	G.FX.spark(P.x, P.y + 1, P.z, 30, {"col": 0xb6ff7a, "col2": 0xffffff, "spd": 8, "grav": -3, "up": 4, "life": 0.7})
	G.R.flashLight(P.x, P.y + 2, P.z, 0xb6ff7a, 2.5, 0.5, 12)
	G.Audio.sfx("levelup")


# ================= what the menu's buttons do =================

func addStat(k: String) -> bool:
	var P = G.Player
	if P.statPts > 0:
		P.stats[k] += 1; P.statPts -= 1
		calc()
		return true
	return false

## Spend one skill point on a node. A newly learned active skill takes the first free slot.
func learn(id) -> bool:
	var P = G.Player
	var s = skBy.get(id)
	if s == null or P.skPts <= 0 or rank(id) >= s.max or not can(s):
		return false
	P.sk[id] = rank(id) + 1; P.skPts -= 1
	if s.has("act") and P.slots.find(id) < 0:
		var f: int = P.slots.find(null)
		if f >= 0:
			P.slots[f] = id
	calc()
	return true

## Put a skill in slot i; the same slot again empties it; a skill already slotted swaps places.
func assign(i: int, s) -> void:
	var P = G.Player
	if P.slots[i] == s:
		P.slots[i] = null
	else:
		var was: int = P.slots.find(s)
		if was >= 0:
			P.slots[was] = P.slots[i]
		P.slots[i] = s

func totalRanks() -> int:
	var n := 0
	for s in SKILLS:
		n += rank(s.id)
	return n

## Refund every skill point.
func respec() -> void:
	var P = G.Player
	P.skPts += totalRanks(); P.sk = {}; P.slots = [null, null, null, null]
	calc()

func findItem(id):
	if id == null:
		return null
	for it in G.Player.inv:
		if it.id == id:
			return it
	return null

func _invIndex(it) -> int:
	var inv: Array = G.Player.inv
	for i in inv.size():
		if is_same(inv[i], it):
			return i
	return -1

## Wear a bag item; what was worn goes back to the bag. Returns the slot, or "" when the item is not in the bag.
func equip(id) -> String:
	var P = G.Player
	var it = findItem(id)
	if it == null:
		return ""
	var old = P.eq.get(it.slot)
	P.eq[it.slot] = it
	P.inv.remove_at(_invIndex(it))
	if old:
		P.inv.append(old)
	calc()
	return it.slot

func unequip(slot) -> bool:
	var P = G.Player
	if slot and P.eq.get(slot) and P.inv.size() < BAG:
		P.inv.append(P.eq[slot]); P.eq[slot] = null
		calc()
		return true
	return false

func discard(id) -> void:
	var it = findItem(id)
	if it != null:
		G.Player.inv.remove_at(_invIndex(it))

## Wear the strongest item of every slot. Returns true when anything changed.
func equipBest() -> bool:
	var P = G.Player
	var any := false
	for s in SLOTS:
		var best = P.eq.get(s[0])
		for it in P.inv:
			if it.slot == s[0] and (not best or power(it) > power(best) + 0.01):
				best = it
		if best and not is_same(best, P.eq.get(s[0])):
			var old = P.eq.get(s[0])
			P.eq[s[0]] = best
			P.inv.remove_at(_invIndex(best))
			if old:
				P.inv.append(old)
			any = true
	calc()
	return any

## True when a bag item beats what is worn in its slot (the green arrow).
func better(it: Dictionary) -> bool:
	var cur = G.Player.eq.get(it.slot)
	return not cur or power(it) > power(cur) + 0.01


# ================= the menu (RpgMenu, made by main as G.ui.menu) =================

func _menu():
	if G.ui == null:
		return null
	return G.ui.get("menu")

func open(t = "") -> void:
	var m = _menu()
	if m != null:
		m.open(t if t else "")

func close() -> void:
	var m = _menu()
	if m != null:
		m.close()
	else:
		for i in G.Player.inv:
			i["fresh"] = false

func render() -> void:
	var m = _menu()
	if m != null and G.state == "menu":
		m.render()


# ================= HUD numbers (game.js hud) =================

## 0..1 fill of the base level bar, in the prototype's 1/60 steps.
func xpFrac() -> float:
	var P = G.Player
	return round(float(P.xp) / needB(P.lvl) * 60.0) / 60.0

func jxpFrac() -> float:
	var P = G.Player
	return round(float(P.jxp) / needJ(P.jlv) * 60.0) / 60.0

func freshCount() -> int:
	var n := 0
	for i in G.Player.inv:
		if i.get("fresh", false):
			n += 1
	return n

## The number on the menu button: unspent stat points + unspent skill points + new items.
func menuDot() -> int:
	var P = G.Player
	return int(P.statPts) + int(P.skPts) + freshCount()

## The line the HUD shows when an item is picked up; its colour is RAR[it.r].c. The pickup sound is
## "chest" for Rare and better, "pick" otherwise.
func lootText(it: Dictionary) -> String:
	return itemName(it) + " · " + RAR[int(it.r)].n

func lootSfx(it: Dictionary) -> String:
	return "chest" if int(it.r) >= 2 else "pick"


# ================= the save record (game.js fresh / store / begin) =================

func fresh() -> Dictionary:
	return {"v": 2, "has": false, "bossDead": false, "shrine": "camp", "chests": {}, "seen": {}, "fog": "", "rpg": null, "lvl": 1, "xp": 0, "potMax": 3, "ult": 0, "time": 0, "maxCombo": 0, "diff": 1, "day": 0, "tod": 0.1}

## Write the player's progress into G.save (game.js store, without the disk). Returns G.save.
func toSave() -> Dictionary:
	var P = G.Player
	var s: Dictionary = G.save
	s["lvl"] = P.lvl; s["xp"] = P.xp; s["rpg"] = snapshot(); s["potMax"] = P.potMax; s["ult"] = P.ult; s["time"] = G.playTime
	s["maxCombo"] = P.maxCombo; s["diff"] = G.diff; s["day"] = G.day
	if G.R != null and G.R.get("tod") != null:
		s["tod"] = G.R.tod
	if G.Map != null and G.Map.has_method("pack"):
		s["fog"] = G.Map.pack()
	s["has"] = true
	return s

## toSave, then hand the record to main to keep.
func store() -> void:
	var s := toSave()
	if onStore.is_valid():
		onStore.call(s)

## Take the player's progress out of a save record (game.js begin, the Continue branch, before respawn).
func fromSave(d: Dictionary) -> void:
	var P = G.Player
	P.lvl = int(d.get("lvl", 1)); P.xp = d.get("xp", 0); P.potMax = int(d.get("potMax", 3))
	P.ult = d.get("ult", 0) if d.get("ult") else 0
	G.playTime = d.get("time", 0.0) if d.get("time") else 0.0
	P.maxCombo = int(d.get("maxCombo", 0)) if d.get("maxCombo") else 0
	restore(d.get("rpg"))
	if not (d.get("seen") is Dictionary):
		d["seen"] = {}
	d.seen[d.get("shrine", "camp")] = 1


# ================= shrines (game.js rest / travel) =================

## Rest at a shrine: it becomes the respawn point, health, potions and energy refill, the game is saved, enemies return.
func rest(s: Dictionary) -> void:
	var P = G.Player
	s["restT"] = 20.0   # for 20 s after resting the shrine offers sleep
	if not (G.save.get("seen") is Dictionary):
		G.save["seen"] = {}
	G.save["shrine"] = s.id; G.save.seen[s.id] = 1; P.hp = P.maxHp; P.pots = P.potMax; P.en = P.maxEn
	store()
	G.Enemies.populate()
	G.FX.ring(s.x, P.y + 0.2, s.z, 0.5, 6, 0.7, 0x58e8d8, 1)
	G.FX.spark(s.x, P.y + 2.6, s.z, 30, {"col": 0x8ff6e6, "col2": 0xffffff, "spd": 6, "grav": -2, "up": 3, "life": 0.9})
	G.R.flashLight(s.x, P.y + 2.5, s.z, 0x58e8d8, 3, 0.7, 14)
	G.Audio.sfx("shrine")
	G.ui.toast("GAME SAVED", s.name + " · health and potions restored, enemies return")

func shrine(id):
	for x in G.World.shrines:
		if x.id == id:
			return x
	return null

func seen(id) -> bool:
	return G.save.get("seen") is Dictionary and bool(G.save.seen.get(id, 0))

## True while fast travel is refused: something is hunting you, or the boss fight is on.
func busy() -> bool:
	return (G.Enemies != null and G.Enemies.aggroCount() > 0) or G.bossOn

## step through a shrine you have rested at to any other
func travel(id) -> void:
	var P = G.Player
	var s = shrine(id)
	if s == null or not seen(id) or G.Enemies.aggroCount() > 0 or G.bossOn:
		return
	close()
	P.spawn(s.x - 1.6, s.z + 1.8, PI * 0.75)
	G.zone = ""
	if snapCam.is_valid():
		snapCam.call()
	G.R.doFlash(0x58e8d8, 0.5)
	G.FX.ring(P.x, P.y + 0.2, P.z, 0.4, 5, 0.6, 0x58e8d8, 1)
	G.FX.spark(P.x, P.y + 1.2, P.z, 26, {"col": 0x8ff6e6, "col2": 0xffffff, "spd": 6, "grav": -2, "up": 3, "life": 0.8})
	G.ui.toast("ARRIVED", s.name)


# ================= icons =================

static var _polys := {}

## The strokes of an icon as polylines on the 24 x 24 grid. `d` is SVG path data (any value of ICON).
static func iconPolys(d: String) -> Array:
	if _polys.has(d):
		return _polys[d]
	var re := RegEx.new()
	re.compile("[A-Za-z]|-?(?:\\d+\\.?\\d*|\\.\\d+)")
	var tok: Array = []
	for m in re.search_all(d):
		tok.append(m.get_string())
	var out: Array = []
	var cur := PackedVector2Array()
	var p := Vector2.ZERO
	var st := Vector2.ZERO
	var c2 := Vector2.ZERO   # the last curve's second handle, for "s"
	var cmd := ""
	var i := 0
	while i < tok.size():
		var t: String = tok[i]
		if t.length() == 1 and ((t >= "A" and t <= "Z") or (t >= "a" and t <= "z")):
			cmd = t
			i += 1
			if cmd == "z" or cmd == "Z":
				if cur.size() > 0:
					cur.append(st)
					out.append(cur)
					cur = PackedVector2Array()
				p = st
				cur.append(p)
				continue
		var rel := cmd == cmd.to_lower()
		var o := p if rel else Vector2.ZERO
		match cmd.to_lower():
			"m":
				if cur.size() > 1:
					out.append(cur)
				p = o + Vector2(float(tok[i]), float(tok[i + 1])); i += 2
				st = p
				cur = PackedVector2Array([p])
				cmd = "l" if rel else "L"
			"l":
				p = o + Vector2(float(tok[i]), float(tok[i + 1])); i += 2
				cur.append(p)
			"h":
				p = Vector2((p.x if rel else 0.0) + float(tok[i]), p.y); i += 1
				cur.append(p)
			"v":
				p = Vector2(p.x, (p.y if rel else 0.0) + float(tok[i])); i += 1
				cur.append(p)
			"c", "s":
				var a: Vector2
				if cmd.to_lower() == "c":
					a = o + Vector2(float(tok[i]), float(tok[i + 1])); i += 2
				else:
					a = p * 2.0 - c2
				var b := o + Vector2(float(tok[i]), float(tok[i + 1]))
				var q := o + Vector2(float(tok[i + 2]), float(tok[i + 3])); i += 4
				for k in range(1, 11):
					var u := k / 10.0
					cur.append(p.bezier_interpolate(a, b, q, u))
				c2 = b
				p = q
			"a":
				var q2 := o + Vector2(float(tok[i + 5]), float(tok[i + 6]))
				_arc(cur, p, float(tok[i]), float(tok[i + 1]), float(tok[i + 2]), float(tok[i + 3]) != 0.0, float(tok[i + 4]) != 0.0, q2)
				i += 7
				p = q2
			_:
				i += 1
		if cmd.to_lower() != "c" and cmd.to_lower() != "s":
			c2 = p
	if cur.size() > 1:
		out.append(cur)
	_polys[d] = out
	return out

static func _arc(out: PackedVector2Array, p0: Vector2, rx: float, ry: float, deg: float, fa: bool, fs: bool, p1: Vector2) -> void:
	if rx == 0.0 or ry == 0.0:
		out.append(p1)
		return
	var phi := deg_to_rad(deg); var cp := cos(phi); var sp := sin(phi)
	var dx := (p0.x - p1.x) / 2.0; var dy := (p0.y - p1.y) / 2.0
	var x1 := cp * dx + sp * dy; var y1 := -sp * dx + cp * dy
	rx = absf(rx); ry = absf(ry)
	var lam := x1 * x1 / (rx * rx) + y1 * y1 / (ry * ry)
	if lam > 1.0:
		rx *= sqrt(lam); ry *= sqrt(lam)
	var den := rx * rx * y1 * y1 + ry * ry * x1 * x1
	var co := 0.0 if den == 0.0 else sqrt(maxf(0.0, (rx * rx * ry * ry - den) / den))
	if fa == fs:
		co = -co
	var cxp := co * rx * y1 / ry; var cyp := -co * ry * x1 / rx
	var cx := cp * cxp - sp * cyp + (p0.x + p1.x) / 2.0; var cy := sp * cxp + cp * cyp + (p0.y + p1.y) / 2.0
	var t1 := atan2((y1 - cyp) / ry, (x1 - cxp) / rx)
	var t2 := atan2((-y1 - cyp) / ry, (-x1 - cxp) / rx)
	var dt := t2 - t1
	if fs and dt < 0.0:
		dt += TAU
	elif not fs and dt > 0.0:
		dt -= TAU
	if fa and absf(dt) < PI:
		dt += TAU if fs else -TAU
	var n := maxi(4, int(ceil(absf(dt) / (PI / 12.0))))
	for k in range(1, n + 1):
		var t := t1 + dt * k / n
		var x := cos(t) * rx; var y := sin(t) * ry
		out.append(Vector2(cp * x - sp * y + cx, sp * x + cp * y + cy))

## Paint an icon from a CanvasItem's _draw: `d` is SVG path data (ICON[id]), `size` its side in pixels,
## `w` the stroke width on the 24-unit grid (2 unless the prototype says otherwise).
static func drawIcon(ci: CanvasItem, d: String, pos: Vector2, size: float, color: Color, w := 2.0) -> void:
	var k := size / 24.0
	var lw := maxf(1.0, w * k)
	for poly in iconPolys(d):
		var pts := PackedVector2Array()
		var lo := Vector2(1e9, 1e9); var hi := Vector2(-1e9, -1e9)
		for q in poly:
			pts.append(pos + q * k)
			lo = lo.min(q); hi = hi.max(q)
		if (hi - lo).length() < 0.1:
			ci.draw_circle(pts[0], lw * 0.5, color)
		else:
			ci.draw_polyline(pts, color, lw, true)

## Paint a skill's icon in its own colour (RPG.iconSvg).
func drawSkill(ci: CanvasItem, id: String, pos: Vector2, size: float, color = null) -> void:
	drawIcon(ci, ICON[id], pos, size, Color(col(id)) if color == null else color)
