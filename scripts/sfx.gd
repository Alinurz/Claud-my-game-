class_name Sfx
extends Node
## Звуки боя. Не больше двенадцати сразу, одинаковые звуки прореживаются, дальние тише.
## Частые удары не звенят поодиночке: общий гул схватки играет одной петлёй, отдельные удары редки.

static var FILES: Dictionary = Content.sounds.files     ## звук -> сколько у него вариантов
static var CUES: Dictionary = Content.sounds.cues      ## случай в игре -> [звук, громкость, пауза между повторами]
static var PLAIN: Array = Content.sounds.plain          ## звуки без разброса высоты
static var me: Sfx
static var enabled := true
static var ear := Vector3.ZERO      ## куда смотрит камера
static var zoom := 30.0             ## высота обзора: чем дальше, тем тише бой
var _pool: Array[AudioStreamPlayer] = []
var _bank: Dictionary = {}
var _last: Dictionary = {}
var _bed := AudioStreamPlayer.new()
var _bed_to := 0.0
var _bed_now := 0.0


func _ready() -> void:
	me = self
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for k: String in FILES:
		_bank[k] = []
		for i in int(FILES[k]):
			_bank[k].append(load("res://assets/audio/%s_%d.wav" % [k, i]))
	var w: AudioStreamWAV = load("res://assets/audio/melee.wav").duplicate()
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = int(w.get_length() * w.mix_rate)
	_bed.stream = w
	add_child(_bed)


## Громкость гула схватки по числу дерущихся рядом с камерой, 0..1.
static func melee(level: float) -> void:
	if me:
		me._bed_to = level


func _process(dt: float) -> void:
	_bed_now = lerpf(_bed_now, _bed_to if enabled else 0.0, 1.0 - exp(-dt * 2.5))
	if _bed_now > 0.02:
		_bed.volume_db = linear_to_db(_bed_now) - 9.0
		if not _bed.playing:
			_bed.play(randf() * 5.0)
	elif _bed.playing:
		_bed.stop()


## Звук в точке острова: вдали от места, куда смотрит камера, он тише. cue: случай из таблицы sounds.json.
static func at(cue: String, pos: Vector3) -> void:
	var far := Vector2(pos.x - ear.x, pos.z - ear.z).length() / maxf(zoom * 0.6, 6.0)
	var quiet := clampf(far - 0.4, 0.0, 2.0) * 9.0 + clampf((zoom - 14.0) / 20.0, 0.0, 1.0) * 5.0
	if float(CUES[cue][1]) - quiet > -34.0:
		play(cue, quiet)


static func play(cue: String, quiet := 0.0) -> void:
	if me == null or not enabled:
		return
	var kind: String = CUES[cue][0]
	var gap: float = CUES[cue][2]
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(me._last.get(kind, -1.0)) < gap:
		return
	for p in me._pool:
		if not p.playing:
			# разброс, чтобы удары не шли как метроном
			me._last[kind] = now + randf() * gap * 0.7
			p.stream = me._bank[kind].pick_random()
			p.volume_db = float(CUES[cue][1]) - quiet
			p.pitch_scale = 1.0 if kind in PLAIN else randf_range(0.88, 1.12)
			p.play()
			return
