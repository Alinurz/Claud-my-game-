class_name CellMarker
extends MeshInstance3D
## Рамка выбранной клетки, повторяющая неровности земли.

const N := 8
var _mat := ShaderMaterial.new()
var _tween: Tween


func _ready() -> void:
	_mat.shader = preload("res://shaders/marker.gdshader")
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func show_at(data: IslandData, cell: Vector2i) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := data.cell_center(cell)
	var mid := data.height_at(c)
	for i in N + 1:
		for j in N + 1:
			var uv := Vector2(i, j) / N
			var p := c + (uv - Vector2(0.5, 0.5)) * data.cell * 0.96
			st.set_uv(uv)
			# у обрыва рамка остаётся на своём ярусе
			st.add_vertex(Vector3(p.x, clampf(data.height_at(p), mid - 0.3, mid + 0.3) + 0.07, p.y))
	for i in N:
		for j in N:
			var a := i * (N + 1) + j
			for k: int in [a, a + 1, a + N + 1, a + 1, a + N + 2, a + N + 1]:
				st.add_index(k)
	mesh = st.commit()
	_animate(1.0, 0.18)


func hide_marker() -> void:
	_animate(0.0, 0.15)


func _animate(to: float, sec: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	if to > 0.5:
		_mat.set_shader_parameter("appear", 0.0)
	_tween.tween_property(_mat, "shader_parameter/appear", to, sec)
