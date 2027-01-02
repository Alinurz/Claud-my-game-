class_name Gulls
extends MultiMeshInstance3D
## Стая чаек: каждая летит по своей орбите, чередуя взмахи и планирование.

const COUNT := 11
var reach := 1.0       ## над большим островом стая летает шире
var _t := 0.0
var _shown := 1.0


func _ready() -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.use_colors = true   # без цвета копий простой рендер красит чаек в чёрный
	multimesh.mesh = IslandView.mesh_of("gull")
	multimesh.instance_count = COUNT
	for i in COUNT:
		multimesh.set_instance_color(i, Color.WHITE)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/gull.gdshader")
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-50, 0, -50) * reach, Vector3(100, 20, 100) * reach)


## Камера близко: стая пролетала бы перед самым лицом и закрывала бой, поэтому её не видно.
func yield_to(view_size: float) -> void:
	_shown = smoothstep(Content.look.gulls[0], Content.look.gulls[1], view_size)
	visible = _shown > 0.0


func _process(dt: float) -> void:
	_t += dt
	if not visible:
		return
	for i in COUNT:
		var group := i % 3
		var r := 11.0 + group * 6.0 + sin(_t * 0.13 + i) * 2.5
		r *= reach
		var a := _t * (0.17 - group * 0.025) / reach + i * 0.33 + group * 2.1
		var c := Vector3(-8 + group * 11, 0, 6 - group * 9) * reach
		var p := c + Vector3(cos(a) * r, 8.5 + group * 1.2 + sin(_t * 0.4 + i * 1.7) * 0.9, sin(a) * r)
		var fwd := Vector3(-sin(a), 0.1 * cos(_t * 0.4 + i * 1.7), cos(a)).normalized()
		var bank := -0.35
		var right := fwd.cross(Vector3.UP).normalized()
		var up := (right.cross(fwd) + right * bank).normalized()
		var b := Basis(fwd, up, fwd.cross(up)).orthonormalized().scaled(Vector3.ONE * 1.25 * _shown)
		multimesh.set_instance_transform(i, Transform3D(b, p))
		var flap := smoothstep(-0.2, 0.5, sin(_t * 0.5 + i * 2.3))
		multimesh.set_instance_custom_data(i, Color(i * 1.9, flap, 0, 0))
