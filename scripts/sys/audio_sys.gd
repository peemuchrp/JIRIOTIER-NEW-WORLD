class_name AudioSys
extends Node
## Port of js/audio.js (G.Audio).
##
## The prototype synthesised everything with WebAudio. Instead of re-synthesising, every effect and
## the three music moods were rendered from the prototype's own code through an OfflineAudioContext
## (a Node/playwright script, audio_dump/dump.js) with its master gain (0.6), music gain (0.5) and
## DynamicsCompressor already baked in. So every file plays at 0 dB here and the relative levels
## are those of the original.
##
## API kept from the JS: on, music.mood, init(), setOn(v), sfx(name), tick().

const SFX_DIR := "res://assets/sfx/"
const MUSIC_DIR := "res://assets/music/"

## Every name in the JS table `S`.
const SFX_NAMES: Array[String] = [
	"swing", "swingBig", "hit", "hitHeavy", "dash", "bolt", "boltHit", "charged", "beam", "launch",
	"slam", "land", "hurt", "heal", "die", "orb", "parryUp", "parry", "zip", "linkPop", "clash",
	"perfect", "ultReady", "ultStart", "ultEnd", "zap", "hop", "sporeUp", "sporeShot", "sporePop",
	"boarWind", "boarGo", "thud", "stagger", "roar", "bossWind", "bossHit", "roots", "bossDie",
	"levelup", "pick", "ui", "chest", "shrine",
]
## The JS randomised these per call (filter sweep / pitch), so several takes were rendered.
const MAX_TAKES := 3

const MOODS: Array[String] = ["explore", "battle", "boss"]
const BPM := {"explore": 84.0, "battle": 108.0, "boss": 132.0}
const LOOP_STEPS := 32.0          # 4 chords x 8 steps, the sequencer's full cycle
const SFX_THROTTLE_MS := 35       # JS: same name ignored within 0.035 s
const POOL_SIZE := 16
## The JS has no fade: a mood change simply makes the next scheduled step (<= 0.18 s away) use the
## new voices and tempo while the notes already sounding ring out. Mimicked with a quick fade.
const FADE_IN := 0.06
const FADE_OUT := 0.35

var on := true
var music := {"step": 0, "next": 0.0, "mood": "explore"}

var _ready_done := false
var _sfx := {}                    # name -> Array[AudioStream]
var _last := {}                   # name -> msec of last play
var _pool: Array[AudioStreamPlayer] = []
var _pool_next := 0
var _mus := {}                    # mood -> AudioStreamPlayer
var _mus_bus := {}                # mood -> bus name
var _gain := {}                   # mood -> current linear gain
var _cur_mood := ""               # mood currently sounding ("" = music not started)
var _step_f := 0.0                # sequencer position in steps, 0..32, kept across mood changes
var _last_usec := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func init() -> void:
	if _ready_done:
		return
	_ready_done = true
	for n in SFX_NAMES:
		var takes: Array = []
		var p := SFX_DIR + n + ".wav"
		if ResourceLoader.exists(p):
			takes.append(load(p))
		else:
			for k in range(1, MAX_TAKES + 1):
				p = "%s%s_%d.wav" % [SFX_DIR, n, k]
				if ResourceLoader.exists(p):
					takes.append(load(p))
		if not takes.is_empty():
			_sfx[n] = takes
	for i in POOL_SIZE:
		var pl := AudioStreamPlayer.new()
		pl.name = "Sfx%d" % i
		pl.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(pl)
		_pool.append(pl)
	for m in MOODS:
		var stream: AudioStream = null
		for ext in [".ogg", ".wav"]:
			var p: String = MUSIC_DIR + m + ext
			if ResourceLoader.exists(p):
				stream = load(p)
				break
		if stream == null:
			continue
		if stream is AudioStreamWAV:
			var w := stream as AudioStreamWAV
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = int(round(w.get_length() * w.mix_rate))
		elif stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		# One bus per mood: bus volume is the one thing that can be faded live in every playback
		# mode of the web export.
		var bus := "Music_" + m
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var bi := AudioServer.bus_count - 1
			AudioServer.set_bus_name(bi, bus)
			AudioServer.set_bus_send(bi, "Master")
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), -80.0)
		var mp := AudioStreamPlayer.new()
		mp.name = "Music_" + m
		mp.stream = stream
		mp.bus = bus
		mp.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(mp)
		_mus[m] = mp
		_mus_bus[m] = bus
		_gain[m] = 0.0
	_last_usec = Time.get_ticks_usec()


func setOn(v) -> void:
	on = bool(v)
	if on:
		return
	# JS: master gain -> 0 and the sequencer stops scheduling (it resumes from the same step).
	for pl in _pool:
		pl.stop()
	for m in _mus:
		(_mus[m] as AudioStreamPlayer).stop()
		_set_gain(m, 0.0)
	_cur_mood = ""


func sfx(n: String, _arg = null) -> void:
	if not _ready_done or not on or not _sfx.has(n) or not is_inside_tree():
		return
	var now := Time.get_ticks_msec()
	if _last.has(n) and now - int(_last[n]) < SFX_THROTTLE_MS:
		return
	_last[n] = now
	var takes: Array = _sfx[n]
	var pl := _free_player()
	pl.stream = takes[randi() % takes.size()]
	pl.play()


func tick() -> void:
	if not _ready_done:
		return
	var now := Time.get_ticks_usec()
	var dt := (now - _last_usec) / 1000000.0
	_last_usec = now
	if not on or not is_inside_tree() or _mus.is_empty():
		return
	var mood := str(music.get("mood", "explore"))
	if not _mus.has(mood):
		return
	if _cur_mood != "":
		_step_f = fposmod(_step_f + dt / _spb(_cur_mood), LOOP_STEPS)
	if mood != _cur_mood:
		# Same step of the same chord cycle, at the new tempo.
		var mp: AudioStreamPlayer = _mus[mood]
		mp.play(_step_f * _spb(mood))
		_cur_mood = mood
	music["step"] = int(_step_f)
	var fdt := minf(dt, 0.1)
	for m in _mus:
		var g: float = _gain[m]
		if m == _cur_mood:
			g = minf(1.0, g + fdt / FADE_IN)
		elif g > 0.0:
			g = maxf(0.0, g - fdt / FADE_OUT)
			if g <= 0.0:
				(_mus[m] as AudioStreamPlayer).stop()
		_set_gain(m, g)


func _spb(mood: String) -> float:
	return 60.0 / float(BPM[mood]) / 2.0


func _set_gain(m: String, g: float) -> void:
	_gain[m] = g
	var bi := AudioServer.get_bus_index(_mus_bus[m])
	if bi >= 0:
		AudioServer.set_bus_volume_db(bi, linear_to_db(maxf(g, 0.0001)))


func _free_player() -> AudioStreamPlayer:
	for i in POOL_SIZE:
		var pl := _pool[(_pool_next + i) % POOL_SIZE]
		if not pl.playing:
			_pool_next = (_pool_next + i + 1) % POOL_SIZE
			return pl
	var steal := _pool[_pool_next]   # all busy: reuse the oldest
	_pool_next = (_pool_next + 1) % POOL_SIZE
	return steal
