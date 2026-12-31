class_name IslandView
extends Node3D
## Собирает остров из моделей. Одинаковые предметы рисуются одним вызовом (MultiMesh).

const MODELS := "res://assets/models/%s.glb"
const NO_SHADOW := ["grass", "grass_tall", "flowers", "reeds", "pebbles", "grass_dry", "tall_dry", "grass_snow", "grass_heath"]
const GROUND := {
	"meadow": {}, "autumn": {"path_color": "cdb48e", "path_edge": "a8905c", "sand_color": "e6d2ac"},
	"snow": {"path_color": "b9aea6", "path_edge": "d3d5d8", "sand_color": "cfc9bf", "wet_sand": "9fa09f"},
	"shore": {"path_color": "b8ab96", "path_edge": "8f8a72", "sand_color": "d9cdb4", "wet_sand": "9a9488"},
	"heath": {"path_color": "cbb9a4", "path_edge": "97887f", "sand_color": "e3d4bd"},
}
const CHIMNEYS := {
	"house_a": Vector3(-0.48, 2.0, -0.25), "house_b": Vector3(-0.51, 2.9, -0.29),
	"house_c": Vector3(-0.53, 2.0, -0.25), "house_d": Vector3(-0.39, 1.9, -0.23),
}

const ABYSS_Y := -20.0          ## то же число в shaders/tide_common.gdshaderinc
const HIDDEN := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0, -50, 0))
var _trees: Array[Dictionary] = []      ## лесные деревья: модель, номер, клетка, просвечивает ли
var _ghosts: Dictionary = {}
var _leaf: ShaderMaterial
var data: IslandData
var surface := ShaderMaterial.new()
var cloth := ShaderMaterial.new()
var sea: MeshInstance3D
var _blades: Array[Node3D] = []
var _houses: Dictionary = {}   ## модель -> MultiMesh, чтобы гасить сгоревшие дома
var _smokes: Dictionary = {}


func build(d: IslandData) -> void:
	data = d
	surface.shader = preload("res://shaders/surface.gdshader")
	cloth.shader = preload("res://shaders/cloth.gdshader")
	_terrain()
	if data.abyss:
		_abyss()
	else:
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
	m.set_shader_parameter("ground_map", _map("ground", data.ground_image))
	m.set_shader_parameter("map_origin", data.map_origin)
	m.set_shader_parameter("map_size", data.map_size)
	for k: String in GROUND[data.biome]:
		m.set_shader_parameter(k, Color(GROUND[data.biome][k]))
	m.set_shader_parameter("abyss", 1.0 if data.abyss else 0.0)
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = mesh_of(data.id) if data.terrain.is_empty() else _mesh(data.terrain)
	mi.material_override = m
	add_child(mi)


func _map(kind: String, made: Image) -> Texture2D:
	return ImageTexture.create_from_image(made) if made else load("res://assets/maps/%s_%s.png" % [data.id, kind])


static func _mesh(t: Array) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = t[0]
	a[Mesh.ARRAY_NORMAL] = t[1]
	a[Mesh.ARRAY_COLOR] = t[2]
	a[Mesh.ARRAY_TEX_UV] = t[3]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


func _sea() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(150, 150)
	plane.subdivide_width = 118
	plane.subdivide_depth = 118
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/sea.gdshader")
	m.set_shader_parameter("shore_map", _map("shore", data.shore_image))
	m.set_shader_parameter("map_origin", data.map_origin)
	m.set_shader_parameter("map_size", data.map_size)
	sea = MeshInstance3D.new()
	sea.name = "Sea"
	sea.mesh = plane
	sea.material_override = m
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)
	# рамка открытой воды: при низкой камере море уходит в дымку, а не обрывается краем
	var rim := PlaneMesh.new()
	rim.size = Vector2(800, 325)
	for i in 4:
		var far := MeshInstance3D.new()
		far.mesh = rim
		far.material_override = m
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		far.rotation.y = i * PI / 2.0
		far.position = Vector3(0, -0.25, 237).rotated(Vector3.UP, i * PI / 2.0)
		add_child(far)


## Вместо моря: туманное дно глубоко под островом. Низ осколка растворяется в нём шейдером земли.
func _abyss() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(900, 900)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/abyss.gdshader")
	sea = MeshInstance3D.new()
	sea.name = "Abyss"
	sea.mesh = plane
	sea.material_override = m
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea.position.y = ABYSS_Y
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


## Деревья в лесных клетках, где сейчас бойцы, просвечивают. Вызывается из картинки боя.
func thin(cells: Dictionary) -> void:
	for t: Dictionary in _trees:
		var want: bool = cells.has(t.cell)
		if want == t.thin:
			continue
		t.thin = want
		var ghost: MultiMesh = _ghosts[t.model]
		(t.mesh as MultiMesh).set_instance_transform(t.i, HIDDEN if want else t.xf)
		ghost.set_instance_transform(t.g, t.xf if want else HIDDEN)


## Лесные деревья получают прозрачного двойника: пока он не нужен, его размер нулевой.
func _grove(model: String, mm: MultiMesh, xf: Array[Transform3D]) -> void:
	var list: Array[int] = []
	for i in xf.size():
		if data.woods.has(data.cell_at(Vector2(xf[i].origin.x, xf[i].origin.z))):
			list.append(i)
	if list.is_empty():
		return
	if _leaf == null:
		_leaf = ShaderMaterial.new()
		_leaf.shader = preload("res://shaders/thin.gdshader")
	var ghost := MultiMesh.new()
	ghost.transform_format = MultiMesh.TRANSFORM_3D
	ghost.mesh = mm.mesh
	ghost.instance_count = list.size()
	for g in list.size():
		ghost.set_instance_transform(g, HIDDEN)
		_trees.append({"model": model, "mesh": mm, "i": list[g], "g": g, "xf": xf[list[g]], "cell": data.cell_at(Vector2(xf[list[g]].origin.x, xf[list[g]].origin.z)), "thin": false})
	_ghosts[model] = ghost
	var node := MultiMeshInstance3D.new()
	node.name = model + "_thin"
	node.multimesh = ghost
	node.material_override = _leaf
	node.custom_aabb = AABB(Vector3(-40, -2, -40), Vector3(80, 20, 80))
	add_child(node)


func _multi(label: String, mesh: Mesh, xf: Array[Transform3D], mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	var house := label.begins_with("house_") or label == "chapel"
	mm.use_colors = house
	mm.instance_count = xf.size()
	if house:
		_houses[label] = mm
		for i in xf.size():
			mm.set_instance_color(i, Color.WHITE)
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = mm
	node.material_override = mat
	if label in NO_SHADOW:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	if label.begins_with("pine") or label.begins_with("tree") or label == "birch":
		_grove(label, mm, xf)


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
			_smokes["%s%d" % [model, data.props[model].find(p)]] = s


## Сгоревший дом: чернеет и оседает, труба больше не дымит.
func burn(model: String, index: int) -> void:
	var mm: MultiMesh = _houses[model]
	var t := mm.get_instance_transform(index)
	var key := "%s%d" % [model, index]
	if _smokes.has(key):
		_smokes[key].emitting = false
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		mm.set_instance_color(index, Color.WHITE.lerp(Color(0.2, 0.17, 0.19), k))
		mm.set_instance_transform(index, Transform3D(t.basis * Basis.from_scale(Vector3(1.0, 1.0 - 0.38 * k, 1.0)), t.origin)), 0.0, 1.0, 3.0)


func _process(dt: float) -> void:
	for b in _blades:
		b.rotate_z(-dt * 0.55)
