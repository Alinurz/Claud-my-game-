class_name IslandView
extends Node3D
## Собирает остров из моделей. Одинаковые предметы рисуются одним вызовом (MultiMesh).

const MODELS := "res://assets/models/%s.glb"
static var NO_SHADOW: Array = Content.props.no_shadow
static var FINE: Array = Content.props.fine              ## травинки и цветы, издали не видны
static var BUSHES: Array = Content.props.bushes
static var GROUND: Dictionary = Content.land.ground
static var CHIMNEYS: Dictionary = Content.props.chimneys      ## откуда идёт дым

const ABYSS_Y := -20.0          ## то же число в shaders/tide_common.gdshaderinc
const HIDDEN := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0, -50, 0))
const HEAVY := 18000                     ## с этого числа вершин на все копии предмет делится на куски
const SECTOR := 18.0                     ## сторона куска, метры
const FINE_VIEW := 44.0                  ## при таком охвате кадра травинки прячутся; малый остров так далеко не виден
const TALL := 0.7                        ## выше этого предмет может заслонить бойца
var _veils: Array[Dictionary] = []      ## высокие предметы: модель, номер, место, просвечивает ли
var _ghosts: Dictionary = {}
var _rims: Array[Dictionary] = []       ## корни и кладка, торчащие из обрыва: мешают, когда к краю прирастает кусок
var _fine: Array[Node3D] = []
var _fine_on := true
var _leaf: ShaderMaterial
var data: IslandData
var part := false                ## кусок, приросший к другому острову: своего тумана под ним нет
var surface := ShaderMaterial.new()
var low := ShaderMaterial.new()  ## трава и кусты: их приминают
var wear := Wear.new()           ## вытоптанное и выжженное
var cloth := ShaderMaterial.new()
var sea: MeshInstance3D
var water: ShaderMaterial        ## реки, озёра и лава, есть не на каждом острове
var _blades: Array[Node3D] = []
var _houses: Dictionary = {}   ## модель -> MultiMesh, чтобы гасить сгоревшие дома
var _smokes: Dictionary = {}


func build(d: IslandData) -> void:
	data = d
	surface.shader = preload("res://shaders/surface.gdshader")
	cloth.shader = preload("res://shaders/cloth.gdshader")
	wear.setup(d)
	low.shader = surface.shader
	low.set_shader_parameter("soft", 1.0)
	low.set_shader_parameter("worn_map", wear.texture)
	low.set_shader_parameter("map_origin", d.map_origin)
	low.set_shader_parameter("map_size", d.map_size)
	_terrain()
	_water()
	if part:
		pass
	elif data.abyss:
		_abyss()
	else:
		_sea()
	for model: String in d.props:
		_place(model, d.props[model])
	_smoke()


## Ставит кусок на место. Земля красится по картам в координатах мира, поэтому карты едут вместе с ней.
func move_to(at: Vector3) -> void:
	position = at
	for m: ShaderMaterial in [low, (get_node("Terrain") as MeshInstance3D).material_override]:
		m.set_shader_parameter("map_origin", data.map_origin + Vector2(at.x, at.z))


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
	m.set_shader_parameter("worn_map", wear.texture)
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


## Текучее на острове: цвет и скорость у каждой земли свои.
func _water() -> void:
	var path := MODELS % (data.id + "_water")
	if data.land.is_empty() or not ResourceLoader.exists(path):
		return
	water = ShaderMaterial.new()
	water.shader = preload("res://shaders/flow.gdshader")
	var flow: Dictionary = Content.lands.lands[data.land].flow
	for k: String in flow:
		water.set_shader_parameter(k, Color(flow[k]) if flow[k] is String else flow[k])
	var mi := MeshInstance3D.new()
	mi.name = "Water"
	mi.mesh = mesh_of(data.id + "_water")
	mi.material_override = water
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
			_multi(model, mesh_of(model), xf, low if model in FINE or model in BUSHES else surface)


## Высокие предметы между камерой и бойцами просвечивают, чтобы схватку было видно. Зовут несколько раз в секунду.
func uncover(eye: Vector3, people: PackedVector3Array) -> void:
	for v: Dictionary in _veils:
		v.want = false
	for p in people:
		var to := (eye - p).normalized()
		var end := p + to * minf(eye.distance_to(p), 3.0 / maxf(to.y, 0.2))
		for v: Dictionary in _veils:
			if not v.want and (v.at as Vector3).distance_squared_to(p) < 64.0 and (v.box as AABB).intersects_segment((v.back as Transform3D) * p, (v.back as Transform3D) * end):
				v.want = true
	var changed := {}
	for v: Dictionary in _veils:
		v.hold = 3 if v.want else maxi(0, v.hold - 1)   # гаснет не сразу, чтобы не мигало
		if (v.hold > 0) != v.thin:
			v.thin = v.hold > 0
			(v.mesh as MultiMesh).set_instance_transform(v.i, HIDDEN if v.thin else v.xf)
			changed[v.model] = true
	for model: String in changed:
		var ghost: MultiMeshInstance3D = _ghosts[model]
		var n := 0
		for v: Dictionary in _veils:
			if v.model == model and v.thin:
				ghost.multimesh.set_instance_transform(n, v.xf)
				n += 1
		ghost.multimesh.visible_instance_count = n
		ghost.visible = n > 0


## У каждого высокого предмета есть просвечивающий двойник, он скрыт, пока не нужен.
func _veil(model: String, mesh: Mesh, count: int) -> void:
	var ghost := MultiMesh.new()
	ghost.transform_format = MultiMesh.TRANSFORM_3D
	ghost.mesh = mesh
	ghost.instance_count = count
	ghost.visible_instance_count = 0
	if _leaf == null:
		_leaf = ShaderMaterial.new()
		_leaf.shader = preload("res://shaders/thin.gdshader")
	var node := MultiMeshInstance3D.new()
	node.name = model + "_thin"
	node.multimesh = ghost
	node.material_override = _leaf
	node.custom_aabb = AABB(Vector3(-40, -2, -40) * data.reach, Vector3(80, 20, 80) * data.reach)
	node.visible = false
	_ghosts[model] = node
	add_child(node)


func _hide_behind(model: String, mm: MultiMesh, xf: Array[Transform3D]) -> void:
	var box := mm.mesh.get_aabb()
	for i in xf.size():
		_veils.append({"model": model, "mesh": mm, "i": i, "xf": xf[i], "back": xf[i].affine_inverse(), "box": box, "at": xf[i].origin, "want": false, "hold": 0, "thin": false})


func _multi(label: String, mesh: Mesh, xf: Array[Transform3D], mat: Material) -> void:
	var tall := mat == surface and mesh.get_aabb().size.y > TALL
	if tall:
		_veil(label, mesh, xf.size())
	var heavy := (mesh as ArrayMesh).surface_get_array_index_len(0) * xf.size() > HEAVY
	for part: Array[Transform3D] in _sectors(xf) if data.reach > 1.0 and heavy and not _is_house(label) else [xf]:
		var mm := _batch(label, mesh, part, mat)
		if tall:
			_hide_behind(label, mm, part)


static func _is_house(label: String) -> bool:
	return label.begins_with("house_") or label == "chapel"


## Всё многочисленное на большом острове рисуется кусками: вблизи видеоядро не тратит время на то, что за краем экрана.
static func _sectors(xf: Array[Transform3D]) -> Array:
	var out := {}
	for t in xf:
		var k := Vector2i(floori(t.origin.x / SECTOR), floori(t.origin.z / SECTOR))
		if not out.has(k):
			var made: Array[Transform3D] = []
			out[k] = made
		out[k].append(t)
	return out.values()


## Доля травинок и цветов. Их порядок перемешан, поэтому редеют они ровно по всему острову.
func thin(k: float) -> void:
	for n: MultiMeshInstance3D in _fine:
		n.multimesh.visible_instance_count = ceili(n.multimesh.instance_count * k)


## Сюда прирос другой кусок с таким берегом: то, что торчало из обрыва, уходит под землю.
func bury_rim(coast: Array[PackedVector2Array]) -> void:
	for r in _rims:
		var p: Vector2 = r.at + Vector2(position.x, position.z)
		if coast.any(func(q: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(p, q)):
			(r.mesh as MultiMesh).set_instance_transform(r.i, HIDDEN)


## Издали травинки мельче точки экрана, поэтому на большом острове они появляются, когда камера подошла.
func detail(view_size: float) -> void:
	var on := view_size < FINE_VIEW
	if on != _fine_on:
		_fine_on = on
		for n in _fine:
			n.visible = on


func _batch(label: String, mesh: Mesh, xf: Array[Transform3D], mat: Material) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	var house := _is_house(label)
	mm.use_colors = house
	mm.instance_count = xf.size()
	if house:
		_houses[label] = mm
		for i in xf.size():
			mm.set_instance_color(i, Color.WHITE)
	if label in FINE:
		xf = xf.duplicate()
		_mix(xf)
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	if label.ends_with("_rim"):
		for i in xf.size():
			_rims.append({"mesh": mm, "i": i, "at": Vector2(xf[i].origin.x, xf[i].origin.z)})
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = mm
	node.material_override = mat
	if label in NO_SHADOW:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if label in FINE:
		_fine.append(node)
	add_child(node)
	return mm


static func _mix(xf: Array[Transform3D]) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = xf.size()
	for i in range(xf.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var t := xf[i]
		xf[i] = xf[j]
		xf[j] = t


## Дым из труб: гранёные клубы, которые растут и тают.
func _smoke() -> void:
	var puff := SphereMesh.new()
	puff.radius = 0.14
	puff.height = 0.25
	puff.radial_segments = 7
	puff.rings = 3
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/paint.gdshader")
	puff.material = mat
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1.0))
	var fade := Gradient.new()
	fade.set_color(0, Look.color("smoke_start"))
	fade.set_color(1, Look.color("smoke_end"))
	fade.add_point(0.12, Look.color("smoke_mid"))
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
			var at := Vector3(CHIMNEYS[model][0], CHIMNEYS[model][1], CHIMNEYS[model][2])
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
		mm.set_instance_color(index, Color.WHITE.lerp(Look.color("burnt"), k))
		mm.set_instance_transform(index, Transform3D(t.basis * Basis.from_scale(Vector3(1.0, 1.0 - 0.38 * k, 1.0)), t.origin)), 0.0, 1.0, 3.0)


## Цвет голой почвы этой земли.
func soil() -> Color:
	return Color(GROUND[data.biome].soil_color)


func _process(dt: float) -> void:
	wear.present(dt)
	for b in _blades:
		b.rotate_z(-dt * 0.55)
