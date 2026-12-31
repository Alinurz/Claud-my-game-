class_name Draw
extends RefCounted
## Общие помощники картинки боя: много одинаковых предметов и метки на земле.


static func multi(at: Node, mesh: Mesh, mat: Material, n: int, colors := false, custom := false, shadow := true) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.instance_count = n
	mm.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	node.custom_aabb = AABB(Vector3(-50, -3, -50), Vector3(100, 20, 100))
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	at.add_child(node)
	return mm


## Метки на земле: круги и пятна.
static func marks(at: Node, ring: float, radius: float, n: int, bias: float) -> MultiMesh:
	var p := PlaneMesh.new()
	p.size = Vector2.ONE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/tile.gdshader")
	m.set_shader_parameter("ring", ring)
	m.set_shader_parameter("round_", radius)
	m.set_shader_parameter("bias", bias)
	return multi(at, p, m, n, true, false, false)


static func mark(mm: MultiMesh, i: int, p: Vector3, size: float, c: Color) -> void:
	mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size, 1, size)), p))
	mm.set_instance_color(i, Color(c.srgb_to_linear(), c.a))
