class_name IslandView
extends Node3D
## Собирает остров из моделей. Одинаковые предметы рисуются одним вызовом (MultiMesh).

const MODELS := "res://assets/models/%s.glb"
const NO_SHADOW := ["grass", "grass_tall", "flowers", "reeds", "pebbles"]
const CHIMNEYS := {
	"house_a": Vector3(-0.48, 2.0, -0.25), "house_b": Vector3(-0.51, 2.9, -0.29),
	"house_c": Vector3(-0.53, 2.0, -0.25), "house_d": Vector3(-0.39, 1.9, -0.23),
}

var data: IslandData
var surface := ShaderMaterial.new()
var cloth := ShaderMaterial.new()
var sea: MeshInstance3D
var _blades: Array[Node3D] = []


func build(d: IslandData) -> void:
	data = d
	surface.shader = preload("res://shaders/surface.gdshader")
	cloth.shader = preload("res://shaders/cloth.gdshader")
	_terrain()
	_sea()
	for model: String in d.props:
		_place(model, d.props[model])
	_smoke()


static func mesh_of(model: String, node := "") -> Mesh:
	var scene: Node = (load(MODELS % model) as PackedScene).instantiate()
	var found: Mesh = null
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if node.is_empty() or mi.name == node:
			found = mi.mesh
			break
	scene.free()
	assert(found != null, "Нет сетки %s/%s" % [model, node])
	return found


func _terrain() -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/ground.gdshader")
	m.set_shader_parameter("ground_map", preload("res://assets/maps/island_01_ground.png"))
	m.set_shader_parameter("map_origin", data.map_origin)
	m.set_shader_parameter("map_size", data.map_size)
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = mesh_of("island_01")
	mi.material_override = m
	add_child(mi)


func _sea() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(150, 150)
	plane.subdivide_width = 118
	plane.subdivide_depth = 118
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/sea.gdshader")
	m.set_shader_parameter("shore_map", preload("res://assets/maps/island_01_shore.png"))
	m.set_shader_parameter("map_origin", data.map_origin)
	m.set_shader_parameter("map_size", data.map_size)
	sea = MeshInstance3D.new()
	sea.name = "Sea"
	sea.mesh = plane
	sea.material_override = m
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)


func _place(model: String, items: Array) -> void:
	var xf: Array[Transform3D] = []
	for p: Array in items:
		var b := Basis(Vector3.UP, p[3]).scaled(Vector3.ONE * p[4])
		if model == "bridge":  # мост тянется только в длину
			b = Basis(Vector3.UP, p[3]) * Basis.from_scale(Vector3(p[4], 1, 1))
		xf.append(Transform3D(b, Vector3(p[0], p[1], p[2])))
	match model:
		"windmill":
			_multi(model, mesh_of(model, "body"), xf, surface)
			for t in xf:
				var hub := Node3D.new()
				hub.transform = t * Transform3D(Basis(), Vector3(0, 2.77, 0.98))
				var mi := MeshInstance3D.new()
				mi.mesh = mesh_of(model, "blades")
				mi.material_override = surface
				hub.add_child(mi)
				add_child(hub)
				_blades.append(mi)
		"banner":
			_multi(model, mesh_of(model, "pole"), xf, surface)
			_multi(model + "_cloth", mesh_of(model, "cloth"), xf, cloth)
		"pennant":
			_multi(model, mesh_of(model, "cloth"), xf, cloth)
		"boat", "rowboat":
			for t in xf:
				var mi := MeshInstance3D.new()
				mi.mesh = mesh_of(model)
				mi.material_override = surface
				mi.transform = t
				if t.origin.y < 0.1:
					mi.set_script(preload("res://scripts/life/bobbing.gd"))
				add_child(mi)
		_:
			_multi(model, mesh_of(model), xf, surface)


func _multi(label: String, mesh: Mesh, xf: Array[Transform3D], mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = mm
	node.material_override = mat
	if label in NO_SHADOW:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## Дым из труб: гранёные клубы, которые растут и тают.
func _smoke() -> void:
	var puff := SphereMesh.new()
	puff.radius = 0.14
	puff.height = 0.25
	puff.radial_segments = 7
	puff.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	puff.material = mat
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1.0))
	var fade := Gradient.new()
	fade.set_color(0, Color(0.96, 0.95, 0.94, 0.0))
	fade.set_color(1, Color(0.97, 0.97, 0.97, 0.0))
	fade.add_point(0.12, Color(0.96, 0.95, 0.94, 0.6))
	var k := 0
	for model: String in CHIMNEYS:
		for p: Array in data.props.get(model, []):
			k += 1
			if k % 2 == 0:
				continue  # топят не все
			var s := CPUParticles3D.new()
			s.mesh = puff
			s.amount = 9
			s.lifetime = 4.5
			s.preprocess = 5.0
			s.direction = Vector3(0.45, 1, 0.2)
			s.spread = 7.0
			s.gravity = Vector3(0.1, 0.02, 0.05)
			s.initial_velocity_min = 0.38
			s.initial_velocity_max = 0.5
			s.scale_amount_min = 1.1
			s.scale_amount_max = 1.9
			s.scale_amount_curve = grow
			s.color_ramp = fade
			s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var at: Vector3 = CHIMNEYS[model]
			s.position = Vector3(p[0], p[1], p[2]) + Basis(Vector3.UP, p[3]) * at * float(p[4])
			add_child(s)


func _process(dt: float) -> void:
	for b in _blades:
		b.rotate_z(-dt * 0.55)
