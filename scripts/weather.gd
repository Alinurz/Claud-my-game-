class_name Weather
extends Node3D
## Погода и свет. Переключение плавное, все параметры - в таблице PRESETS.

const ORDER := ["clear", "sunset", "fog", "rain", "night"]
const PRESETS := {
	"clear": {title = "Ясно", sun = Color(1.0, 0.94, 0.82), energy = 0.8, pitch = -46.0, yaw = -32.0, haze = Color("dfeae6"),
		range = Vector2(30, 56), mist = 0.06, cloud = 0.3, wind = 1.0, wet = 0.0, glow = 0.12, deep = Color("6aa7ac"), shallow = Color("b4dccd"),
		shade = Color("bcc0d8"), fogbank = 0.35, rain = 0.0},
	"sunset": {title = "Закат", sun = Color(1.0, 0.74, 0.5), energy = 0.82, pitch = -25.0, yaw = -44.0, haze = Color("f3d3bd"),
		range = Vector2(28, 54), mist = 0.12, cloud = 0.15, wind = 0.7, wet = 0.0, glow = 0.9, deep = Color("7a93a8"), shallow = Color("e3bfae"),
		shade = Color("b3a2c6"), fogbank = 0.45, rain = 0.0},
	"fog": {title = "Туман", sun = Color(0.95, 0.95, 0.92), energy = 0.42, pitch = -55.0, yaw = -32.0, haze = Color("dde3e2"),
		range = Vector2(10, 31), mist = 0.8, cloud = 0.0, wind = 0.35, wet = 0.15, glow = 0.7, deep = Color("8fb0b2"), shallow = Color("bcd6cf"),
		shade = Color("cdd3dc"), fogbank = 1.0, rain = 0.0},
	"rain": {title = "Дождь", sun = Color(0.8, 0.87, 0.95), energy = 0.4, pitch = -58.0, yaw = -32.0, haze = Color("b9c6cc"),
		range = Vector2(22, 48), mist = 0.28, cloud = 0.25, wind = 2.2, wet = 1.0, glow = 0.85, deep = Color("5f8693"), shallow = Color("98bcbd"),
		shade = Color("b7c0d0"), fogbank = 0.6, rain = 1.0},
	"tide": {title = "Чёрный прилив", sun = Color(1.0, 0.83, 0.62), energy = 0.95, pitch = -34.0, yaw = -48.0, haze = Color("aeb0bd"),
		range = Vector2(38, 72), mist = 0.03, cloud = 0.22, wind = 1.6, wet = 0.0, glow = 1.0, deep = Color("202b38"), shallow = Color("4f6670"),
		shade = Color("a8a9c8"), fogbank = 0.7, rain = 0.0},
	"night": {title = "Ночь", sun = Color(0.58, 0.7, 1.0), energy = 0.42, pitch = -48.0, yaw = 28.0, haze = Color("3b4a68"),
		range = Vector2(17, 40), mist = 0.2, cloud = 0.2, wind = 0.6, wet = 0.0, glow = 1.6, deep = Color("2c4562"), shallow = Color("55788c"),
		shade = Color("6d7bab"), fogbank = 0.25, rain = 0.0},
}

## Как погода меняет бой, для подсказки.
const EFFECT := {"fog": "Туман: корабли видно у самого берега, стрелки бьют ближе", "rain": "Дождь: стрелы летят хуже, дома горят медленнее",
	"night": "Ночь: корабли видно у самого берега, стрелки бьют ближе", "clear": "", "sunset": ""}

var current := "clear"
var sun := DirectionalLight3D.new()
var surfaces: Array[ShaderMaterial] = []
var _env := Environment.new()
var _mist := ShaderMaterial.new()
var _rain := ShaderMaterial.new()
var _rain_node: MultiMeshInstance3D
var _state: Dictionary = {}
var _tween: Tween


func _ready() -> void:
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_fade_start = 1.0
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.3
	add_child(sun)
	_env.background_mode = Environment.BG_COLOR
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_make_mist()
	_make_rain()


func set_now(id: String) -> void:
	current = id
	_state = PRESETS[id].duplicate()
	_push()


func add_surface(m: ShaderMaterial) -> void:
	surfaces.append(m)
	if not _state.is_empty():
		m.set_shader_parameter("shade_color", _state.shade)


func next() -> String:
	change(ORDER[(ORDER.find(current) + 1) % ORDER.size()])
	return PRESETS[current].title


func change(id: String, seconds := 3.0) -> void:
	current = id
	var a := _state.duplicate()
	var b: Dictionary = PRESETS[id]
	if _tween:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(func(t: float) -> void:
		for k: String in b:
			if not b[k] is String:
				_state[k] = lerp(a[k], b[k], t)
		_push(), 0.0, 1.0, seconds)


func _push() -> void:
	sun.light_color = _state.sun
	sun.light_energy = _state.energy
	sun.rotation_degrees = Vector3(_state.pitch, _state.yaw, 0)
	_env.background_color = _state.haze
	for p: Array in [["tide_haze", "haze"], ["tide_haze_range", "range"], ["tide_mist", "mist"], ["tide_cloud", "cloud"],
			["tide_wind", "wind"], ["tide_wet", "wet"], ["tide_glow", "glow"], ["tide_sea_deep", "deep"], ["tide_sea_shallow", "shallow"]]:
		RenderingServer.global_shader_parameter_set(p[0], _state[p[1]])
	for m in surfaces:
		m.set_shader_parameter("shade_color", _state.shade)
	_mist.set_shader_parameter("amount", _state.fogbank)
	_rain.set_shader_parameter("amount", _state.rain)
	_rain_node.visible = _state.rain > 0.01


func _make_mist() -> void:
	_mist.shader = preload("res://shaders/mist.gdshader")
	var q := PlaneMesh.new()
	q.size = Vector2(1, 1)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = 9
	for i in 9:
		var a := i * TAU / 9.0
		var p := Vector3(cos(a) * 29.0, 0.9 + 0.25 * (i % 3), sin(a) * 25.0)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -a).scaled_local(Vector3(17, 1, 24)), p))
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = _mist
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)


func _make_rain() -> void:
	_rain.shader = preload("res://shaders/rain.gdshader")
	var q := QuadMesh.new()
	q.size = Vector2(0.022, 0.75)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = 1500
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(r.randf_range(-32, 32), r.randf() * 16.0, r.randf_range(-32, 32))))
		mm.set_instance_custom_data(i, Color(r.randf(), r.randf(), 0, 0))
	_rain_node = MultiMeshInstance3D.new()
	_rain_node.multimesh = mm
	_rain_node.material_override = _rain
	_rain_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_node.custom_aabb = AABB(Vector3(-40, -2, -40), Vector3(80, 24, 80))
	add_child(_rain_node)
