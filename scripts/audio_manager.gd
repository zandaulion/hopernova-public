class_name AudioManager
extends Node

## Every sound of the game. Callers say what happened (`play_sfx("orb")`); the table below says
## which files play, how loud, and what may be cut off when a lot happens at once.
##
## Three buses: Effects, Moments (the big ones, which briefly turn the others down) and
## Atmosphere (one quiet loop per region). The player's two volumes and the mute button are
## kept in user://hud.cfg.

const DIR := "res://assets/audio/"
const CFG := "user://hud.cfg"
const BUS_FX := "Effects"
const BUS_BIG := "Moments"
const BUS_AMB := "Atmosphere"

## name: [files, volume in dB, pitch spread, rank, shortest gap in ms]. Rank 0 is the first to
## be dropped, 3 is a moment. Files are levelled alike, so the volume is the mix.
const SOUNDS := {
	"hop": [3, -7.0, 0.05, 1, 0],
	"fizzle": [1, -15.0, 0.05, 0, 120],
	"land": [3, -13.0, 0.06, 0, 200],
	"land_ice": [1, -13.0, 0.06, 0, 200],
	"land_crystal": [1, -14.0, 0.04, 0, 200],
	"land_lava": [2, -14.0, 0.06, 0, 200],
	"jet": [1, -5.0, 0.03, 2, 200],
	"flip": [2, -13.0, 0.06, 0, 150],
	"sling": [1, -6.0, 0.04, 2, 100],
	"slip": [1, -9.0, 0.03, 1, 1500],
	"well": [1, -7.0, 0.05, 1, 100],
	"fling": [2, -7.0, 0.05, 1, 80],
	"inkfade": [2, -20.0, 0.08, 0, 120],
	"empty": [1, -8.0, 0.0, 2, 900],
	"slide": [1, -11.0, 0.05, 1, 200],
	"orb": [1, -10.0, 0.0, 1, 35],
	"relic": [1, -4.0, 0.0, 2, 0],
	"claim": [1, -8.0, 0.0, 2, 80],
	"take": [1, -4.0, 0.0, 2, 80],
	"beacon": [1, -3.0, 0.0, 3, 0],
	"cluster": [1, -1.0, 0.0, 3, 0],
	"bank": [1, -5.0, 0.0, 2, 0],
	"comet": [1, -5.0, 0.0, 2, 0],
	"discover": [1, -8.0, 0.0, 2, 0],
	"achievement": [1, -4.0, 0.0, 3, 0],
	"upgrade": [1, -6.0, 0.0, 2, 0],
	"hit": [1, -5.0, 0.05, 2, 80],
	"absorb": [2, -7.0, 0.04, 2, 80],
	"breach": [1, -2.0, 0.0, 3, 0],
	"warning": [1, -8.0, 0.0, 2, 3000],
	"warp": [1, -5.0, 0.0, 2, 0],
	"teleport": [1, -6.0, 0.03, 2, 0],
	"magnet": [1, -11.0, 0.03, 1, 600],
	"bounce": [2, -7.0, 0.06, 1, 80],
	"sticky": [2, -9.0, 0.08, 1, 60],
	"repel": [1, -8.0, 0.05, 1, 80],
	"repair": [1, -10.0, 0.0, 1, 600],
	"charge": [1, -10.0, 0.0, 1, 600],
	"heat": [1, -7.0, 0.0, 2, 100],
	"supernova": [1, -2.0, 0.0, 3, 0],
	"harvest": [1, -6.0, 0.03, 2, 0],
	"bump": [1, -4.0, 0.06, 2, 120],
	"defended": [1, -9.0, 0.0, 1, 400],
	"lost": [1, -9.0, 0.0, 2, 1500],
	"cluster_lost": [1, -4.0, 0.0, 3, 0],
	"start": [1, -4.0, 0.0, 3, 0],
	"tick": [1, -9.0, 0.0, 2, 300],
	"win": [1, -2.0, 0.0, 3, 0],
	"over": [1, -4.0, 0.0, 3, 0],
	"tap": [1, -15.0, 0.03, 1, 40],
	"back": [1, -15.0, 0.03, 1, 40],
	"open": [1, -15.0, 0.03, 1, 40],
	"select": [1, -13.0, 0.0, 1, 40],
	"join": [1, -7.0, 0.0, 2, 300],
}
## Orbs picked up one after another climb this ladder (D major pentatonic).
const LADDER := [1.0, 1.122, 1.26, 1.498, 1.682, 2.0]
const LADDER_MS := 1300
const REGIONS := ["sanctuary", "amethyst", "crimson", "tempest", "clockwork"] # as the painted skies
const INK_DB := -21.0
const AMB_DB := -20.0
const LOUDER_DB := 4.0 # the whole game, for a phone's small speaker
const DUCK_DB := -8.0
const FADE_S := 2.5
const VOICES := 12
const PLACED_VOICES := 6

var effects_volume: float = 1.0
var atmosphere_volume: float = 0.7
var last_played: String = "" # for the tests

var _dice := RandomNumberGenerator.new() # its own: how many sounds play must not change the game's dice
var _streams: Dictionary = {} # name -> Array[AudioStream]
var _pool: Array[AudioStreamPlayer] = []
var _placed: Array[AudioStreamPlayer2D] = []
var _last_ms: Dictionary = {}
var _muted: bool = false
var _orb_step: int = 0
var _orb_ms: int = -100000
var _duck: float = 0.0 # 1 = fully turned down
var _duck_left: float = 0.0
var _ink: AudioStreamPlayer
var _ink_left: float = 0.0
var _amb: Array[AudioStreamPlayer] = []
var _amb_on: int = 0
var _region: int = -1
var _in_front: bool = true


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # menus and the pause card make sounds too
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_on_node_added)


func _ready() -> void:
	for b in [BUS_FX, BUS_BIG, BUS_AMB]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	AudioServer.set_bus_volume_db(0, LOUDER_DB)
	if not OS.has_feature("web") and AudioServer.get_bus_effect_count(0) == 0: # browsers play without bus effects
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	for id in SOUNDS:
		var n: int = SOUNDS[id][0]
		var list: Array[AudioStream] = []
		for i in n:
			var path: String = DIR + (id if n == 1 else "%s_%d" % [id, i + 1]) + ".ogg"
			if ResourceLoader.exists(path):
				list.append(load(path))
		_streams[id] = list
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for i in PLACED_VOICES:
		var p := AudioStreamPlayer2D.new()
		p.attenuation = 1.0
		add_child(p)
		_placed.append(p)
	_ink = _loop_player(BUS_FX)
	_ink.stream = _loop_stream("ink")
	for i in 2:
		_amb.append(_loop_player(BUS_AMB))
	var cfg := ConfigFile.new()
	if cfg.load(CFG) == OK:
		effects_volume = clampf(float(cfg.get_value("sound", "effects", effects_volume)), 0.0, 1.0)
		atmosphere_volume = clampf(float(cfg.get_value("sound", "atmosphere", atmosphere_volume)), 0.0, 1.0)
		_muted = bool(cfg.get_value("sound", "muted", false))
	AudioServer.set_bus_mute(0, _muted)
	_apply_volumes()
	for b in get_tree().root.find_children("*", "BaseButton", true, false):
		_on_node_added(b)


func _loop_player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	p.volume_db = -60.0
	add_child(p)
	return p


func _loop_stream(file: String) -> AudioStream:
	var path := DIR + file + ".ogg"
	if not ResourceLoader.exists(path):
		return null
	var s: AudioStream = load(path)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	return s


## Plays a sound from the table. `gain_db` and `pitch` are on top of the table's; `at` is where
## it happens in the world, for things that are not the pilot's own.
func play_sfx(id: String, gain_db: float = 0.0, pitch: float = 1.0, at: Vector3 = Vector3.INF) -> void:
	if not SOUNDS.has(id):
		push_warning("No sound called " + id)
		return
	var spec: Array = SOUNDS[id]
	var now := Time.get_ticks_msec()
	if now - int(_last_ms.get(id, -100000)) < int(spec[4]):
		return
	var rank: int = spec[3]
	if id == "orb":
		_orb_step = mini(_orb_step + 1, LADDER.size() - 1) if now - _orb_ms < LADDER_MS else 0
		_orb_ms = now
		pitch *= LADDER[_orb_step]
	last_played = id
	_last_ms[id] = now
	var list: Array = _streams[id]
	if _muted or list.is_empty():
		return
	var stream: AudioStream = list[_dice.randi() % list.size()]
	var spread: float = spec[2]
	var p: Node = null
	if at.is_finite():
		p = _free_voice(_placed, rank)
		var spot := _screen_spot(at)
		if p == null or not spot.is_finite():
			return
		var width := get_viewport().get_visible_rect().size.x
		(p as AudioStreamPlayer2D).max_distance = width * 1.6
		(p as AudioStreamPlayer2D).position = spot
	else:
		p = _free_voice(_pool, rank)
		if p == null:
			return
	p.set_meta("rank", rank)
	p.set_meta("since", now)
	p.set("bus", BUS_BIG if rank == 3 else BUS_FX)
	p.set("stream", stream)
	p.set("volume_db", float(spec[1]) + gain_db)
	p.set("pitch_scale", maxf(0.05, pitch * (1.0 + _dice.randf_range(-spread, spread))))
	p.call("play")
	if rank == 3:
		_duck_left = maxf(_duck_left, minf(stream.get_length() * 0.7, 1.6))


## A free voice, else the least important (then the oldest) one of no higher rank.
func _free_voice(from: Array, rank: int) -> Node:
	var best: Node = null
	var best_key := INF
	for p in from:
		if not p.playing:
			return p
		var r := int(p.get_meta("rank", 0))
		if r > rank:
			continue
		var key := r * 1.0e9 + float(p.get_meta("since", 0))
		if key < best_key:
			best_key = key
			best = p
	return best


## Where on the screen a world place is, pulled in so that it is always heard a little; INF
## when there is no camera.
func _screen_spot(at: Vector3) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(at):
		return Vector2.INF
	var size := get_viewport().get_visible_rect().size
	return size * 0.5 + (cam.unproject_position(at) - size * 0.5).limit_length(size.x * 0.95)


## The singing of the ink: call it whenever the stroke grows; it fades by itself after.
func sing_ink(pitch: float = 1.0) -> void:
	_ink_left = 0.14
	_ink.pitch_scale = lerpf(_ink.pitch_scale, pitch, 0.25)


## The region the pilot is in chooses the background; the loops cross over like the skies.
func set_region(region: int) -> void:
	if region < 0 or region == _region or region >= REGIONS.size():
		return
	_region = region
	_amb_on = 1 - _amb_on
	_amb[_amb_on].stream = _loop_stream("amb_" + REGIONS[region])
	_amb[_amb_on].volume_db = -60.0


func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	_duck_left = maxf(0.0, _duck_left - delta)
	var duck := move_toward(_duck, 1.0 if _duck_left > 0.0 else 0.0, delta * (8.0 if _duck_left > 0.0 else 1.6))
	if duck != _duck:
		_duck = duck
		_apply_volumes()
	_ink_left -= delta
	_fade(_ink, INK_DB if _ink_left > 0.0 else -60.0, delta * (400.0 if _ink_left > 0.0 else 160.0))
	for i in 2:
		var on := i == _amb_on and _in_front and atmosphere_volume > 0.0
		_fade(_amb[i], AMB_DB if on else -60.0, delta * 43.0 / FADE_S)


## Moves a loop towards a volume, starting it when it is wanted and stopping it once silent.
func _fade(p: AudioStreamPlayer, to_db: float, step: float) -> void:
	if p.stream == null:
		return
	if to_db > -60.0 and not p.playing and not _muted:
		p.play()
	if p.playing:
		p.volume_db = move_toward(p.volume_db, to_db, step)
		if p.volume_db <= -60.0 or _muted:
			p.stop()


func _apply_volumes() -> void:
	_set_bus(BUS_FX, effects_volume, DUCK_DB * _duck)
	_set_bus(BUS_BIG, effects_volume, 0.0)
	_set_bus(BUS_AMB, atmosphere_volume, DUCK_DB * _duck)


func _set_bus(bus: String, volume: float, extra_db: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(volume * volume, 0.0001)) + extra_db)
	AudioServer.set_bus_mute(i, volume <= 0.0)


## The two sliders of the pause card (0..1). `save` when the finger lets go.
func set_volumes(effects: float, atmosphere: float, save: bool) -> void:
	effects_volume = clampf(effects, 0.0, 1.0)
	atmosphere_volume = clampf(atmosphere, 0.0, 1.0)
	_apply_volumes()
	if save:
		_save()


func set_muted(muted: bool) -> void:
	_muted = muted
	AudioServer.set_bus_mute(0, muted)
	_save()


func is_muted() -> bool:
	return _muted


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	cfg.set_value("sound", "effects", effects_volume)
	cfg.set_value("sound", "atmosphere", atmosphere_volume)
	cfg.set_value("sound", "muted", _muted)
	cfg.save(CFG)


## Every button makes a small sound. A button's "sound" meta names another one, or "" for none.
func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta("_sounds"):
		n.set_meta("_sounds", true)
		var b := n as BaseButton
		b.pressed.connect(func() -> void:
			var id := str(b.get_meta("sound", "tap"))
			if id != "":
				play_sfx(id))


func _notification(what: int) -> void:
	# Out of sight (another tab, another app): the background loop rests.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_in_front = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		_in_front = true
