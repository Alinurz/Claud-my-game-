class_name Sfx
extends Node
## Звуки боя. Не больше восьми сразу, одинаковые звуки прореживаются.

const FILES := {"clash": 3, "arrow": 2, "hit": 2, "block": 2, "horn": 1, "fall": 2, "fire": 1, "slam": 1, "tap": 1, "win": 1, "lose": 1, "order": 1, "splash": 1}
static var me: Sfx
static var enabled := true
var _pool: Array[AudioStreamPlayer] = []
var _bank: Dictionary = {}
var _last: Dictionary = {}


func _ready() -> void:
	me = self
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for k: String in FILES:
		_bank[k] = []
		for i in FILES[k]:
			_bank[k].append(load("res://assets/audio/%s_%d.wav" % [k, i]))


static func play(kind: String, volume := 0.0, gap := 0.05) -> void:
	if me == null or not enabled:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(me._last.get(kind, -1.0)) < gap:
		return
	for p in me._pool:
		if not p.playing:
			me._last[kind] = now
			p.stream = me._bank[kind].pick_random()
			p.volume_db = volume
			p.pitch_scale = randf_range(0.92, 1.08) if not kind in ["win", "lose", "horn", "tap"] else 1.0
			p.play()
			return
