class_name Weather
extends Node3D
## Погода и свет. Переключение плавное, все параметры в assets/content/weather.json.

static var ORDER: Array = Content.weather.order          ## по кругу в прогулке
static var PRESETS: Dictionary = _presets()
var current := "clear"
var reach := 1.0              ## дымка, туман и дождь раздвигаются под размер острова
var sun := DirectionalLight3D.new()
var surfaces: Array[ShaderMaterial] = []
var _env := Environment.new()
var _mist := ShaderMaterial.new()
var _rain := ShaderMaterial.new()
var _rain_node: MultiMeshInstance3D
var _state: Dictionary = {}
var _tween: Tween


static func _presets() -> Dictionary:
	var out: Dictionary = Content.weather.presets.duplicate(true)
	for id: String in out:
		for k: String in ["sun", "haze", "deep", "shallow", "shade"]:
			out[id][k] = Look.paint(out[id][k])
		out[id].range = Content.v2(out[id].range)
	return out


func _ready() -> void:
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_fade_start = 1.0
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


## Доля капель дождя.
func thin(k: float) -> void:
	_rain_node.multimesh.visible_instance_count = int(_rain_node.multimesh.instance_count * k)


## Тени от солнца. Шейдерам надо знать о них заранее, см. tide_light.gdshaderinc.
func shade(on: bool, bias: float) -> void:
	sun.shadow_enabled = on
	sun.shadow_bias = bias
	RenderingServer.global_shader_parameter_set("tide_split", 1.0 if on else 0.0)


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
		RenderingServer.global_shader_parameter_set(p[0], _state[p[1]] * reach if p[1] == "range" else _state[p[1]])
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
		var p := Vector3(cos(a) * 29.0 * reach, 0.9 + 0.25 * (i % 3), sin(a) * 25.0 * reach)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -a).scaled_local(Vector3(17, 1, 24) * reach), p))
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
	mm.instance_count = int(1500 * reach * reach)
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(r.randf_range(-32, 32) * reach, r.randf() * 16.0, r.randf_range(-32, 32) * reach)))
		mm.set_instance_custom_data(i, Color(r.randf(), r.randf(), 0, 0))
	_rain_node = MultiMeshInstance3D.new()
	_rain_node.multimesh = mm
	_rain_node.material_override = _rain
	_rain_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_node.custom_aabb = AABB(Vector3(-40, -2, -40) * reach, Vector3(80, 24, 80) * reach)
	add_child(_rain_node)
