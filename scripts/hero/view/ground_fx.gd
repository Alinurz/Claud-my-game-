class_name GroundFx
extends Node3D
## Земля отвечает на драку: топчется, пылит, летит комьями, хранит борозды и вмятины, кусты ломаются.
## Что именно остаётся после каждого дела, записано в look.json, раздел ground:
## press [радиус, сила], burn то же для огня, scar [вид, размер], dust [клубов, размер, скорость], clods комьев, rare доля случаев с пылью.

const SCARS := 280                 ## столько глубоких меток помнит земля, старые тают
const DUST := 128
const CLODS := 72
const KINDS: Array[String] = ["furrow", "dent", "print"]
const BROKEN := 0.55               ## куст, вытоптанный сильнее, сломан

var data: IslandData
var island: IslandView
var _scars: MultiMesh
var _ink := ShaderMaterial.new()
var _n := 0
var _dust: MultiMesh
var _clods: MultiMesh
var _air: Array = []               ## клубы: [место, скорость, размер, возраст, жизнь]
var _bits: Array = []              ## комья и ветки: [место, скорость, размер, возраст, поворот, пол, цвет]
var _steps: Dictionary = {}        ## Body -> номер шага
var _skids: Dictionary = {}        ## Body -> где подошвы пахали землю в прошлый раз
var _cuts: Dictionary = {}         ## Body -> где клинок коснулся земли в прошлый раз
var _bushes: Dictionary = {}       ## клетка метр на метр -> [место куста ...]
var _pale := Color()
var _soil := Color()


func setup(view: IslandView) -> void:
	island = view
	data = view.data
	_soil = island.soil()
	_pale = _soil.lerp(Color.WHITE, 0.55)
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE
	_ink.shader = preload("res://shaders/scar.gdshader")
	_ink.render_priority = -2
	_ink.set_shader_parameter("soil_color", _soil)
	_ink.set_shader_parameter("keep", float(SCARS))
	_scars = Draw.multi(self, flat, _ink, SCARS, false, true, false)
	_dust = Draw.multi(self, FxShapes.ball(0.2, 7, 3), FxShapes.paint(), DUST, true, false, false)
	_clods = Draw.multi(self, FxShapes.ball(0.03, 4, 1), FxShapes.paint(), CLODS, true, false, false)
	for model: String in IslandView.BUSHES:
		for p: Array in data.props.get(model, []):
			var k := Vector2i(floori(p[0]), floori(p[2]))
			if not _bushes.has(k):
				_bushes[k] = []
			_bushes[k].append(Vector3(p[0], p[1], p[2]))


## Тело идёт или бежит: каждый шаг давит землю, а с разбега поднимает пыль. soft: ступает тихо.
func tread(b: Body, soft := false) -> void:
	if b.air or b.lying > 0.0 or b.act == "roll":
		return
	var n := floori(b.walk / PI)
	if n == int(_steps.get(b, n)):
		_steps[b] = n
		return
	_steps[b] = n
	var side := b.dir().orthogonal() * (0.045 if n % 2 == 0 else -0.045) * b.size
	var p := b.pos + side + b.run.normalized() * 0.1 * b.size
	leave("stomp" if b.mass >= 4.0 else "rush" if b.amp > 0.78 and not soft else "step", Vector3(p.x, b.y, p.y), b.run)


## Тормозит юзом: подошвы пашут землю, пока тело не встанет.
func skid(b: Body) -> void:
	if not b.air and b.pos.distance_to(_skids.get(b, Vector2.INF)) > 0.16:
		_skids[b] = b.pos
		leave("brake", b.v3(), b.run)


## Клинок прошёл над самой землёй: борозда от прошлой точки до этой.
func scrape(b: Body, tip: Vector3) -> void:
	var g := data.floor_at(Vector2(tip.x, tip.z), b.y + 0.3)
	if tip.y > g + 0.07 or absf(g - b.y) > 0.3:
		_cuts.erase(b)
		return
	var at := Vector3(tip.x, g, tip.z)
	if not _cuts.has(b):
		_cuts[b] = at
		return
	var way: Vector3 = at - _cuts[b]
	if way.length() > 0.14:
		leave("scrape", (at + _cuts[b]) * 0.5, Vector2(way.x, way.z), way.length() * 1.5)
		_cuts[b] = at


func lift(b: Body) -> void:
	_cuts.erase(b)


## Оставляет на земле всё, что положено этому делу. way: куда двигалось, long: длина борозды.
func leave(kind: String, at: Vector3, way := Vector2.ZERO, long := 0.0) -> void:
	var how := Look.ground(kind)
	var p := Vector2(at.x, at.z)
	var g := data.floor_at(p, at.y + 0.3)
	if g < 0.0 or absf(g - at.y) > 0.6 or data.on_deck(p, g):   # над обрывом и на досках земли нет
		return
	at.y = g
	if how.has("press"):
		_trample(p, at.y, how.press[0], how.press[1])
	if how.has("burn"):
		island.wear.press(p, how.burn[0], how.burn[1], true)
	if how.has("scar"):
		_scar(KINDS.find(how.scar[0]), at, how.scar[1], long, way)
	if how.has("dust") and randf() < float(how.get("rare", 1.0)):
		for i in int(how.dust[0]):
			_puff(at, how.dust[1], how.dust[2])
	if randf() < float(how.get("rare", 1.0)):
		_throw(at, int(how.get("clods", 0)), way, _soil)


## Давит землю и смотрит, не сломался ли при этом куст.
func _trample(p: Vector2, y: float, r: float, k: float) -> void:
	var near: Array = []
	for x in range(floori(p.x - r), floori(p.x + r) + 1):
		for z in range(floori(p.y - r), floori(p.y + r) + 1):
			for q: Vector3 in _bushes.get(Vector2i(x, z), []):
				if absf(q.y - y) < 0.6 and Vector2(q.x, q.z).distance_to(p) < r + 0.25:
					near.append(q)
	for q: Vector3 in near:   # в куст врезались: он страдает сильнее травы
		var c := Vector2(q.x, q.z)
		var was := island.wear.at(c)
		island.wear.press(c, 0.22, k * 2.0)
		if was < BROKEN and island.wear.at(c) >= BROKEN:
			_throw(q + Vector3(0, 0.15, 0), int(Look.ground("leaves").clods), Vector2.ZERO, Look.color("leaf"))
	island.wear.press(p, r, k)


func _scar(kind: int, at: Vector3, size: float, long: float, way: Vector2) -> void:
	var e := 0.15
	var p := Vector2(at.x, at.z)
	var dx := data.floor_at(p + Vector2(e, 0), at.y + 0.3) - data.floor_at(p - Vector2(e, 0), at.y + 0.3)
	var dz := data.floor_at(p + Vector2(0, e), at.y + 0.3) - data.floor_at(p - Vector2(0, e), at.y + 0.3)
	var up := Vector3(-dx, 2.0 * e, -dz).normalized() if absf(dx) + absf(dz) < 0.35 else Vector3.UP
	var to := Vector3(way.x, 0, way.y) if way.length() > 0.01 else Vector3.BACK.rotated(Vector3.UP, randf() * TAU)
	var x := up.cross(to).normalized()
	var z := x.cross(up)
	var l := long if long > 0.0 else size * (1.3 if kind != 1 else 1.0)
	_scars.set_instance_transform(_n % SCARS, Transform3D(Basis(x * size * (0.55 if kind == 2 else 1.0), up, z * l), at + up * 0.012))
	_scars.set_instance_custom_data(_n % SCARS, Color(kind, randf(), _n, 0.0))
	_n += 1
	_scars.visible_instance_count = mini(_n, SCARS)
	_ink.set_shader_parameter("latest", float(_n))


func _puff(at: Vector3, size: float, speed: float) -> void:
	if _air.size() >= DUST:
		_air.pop_front()
	var to := Vector2.from_angle(randf() * TAU) * speed * randf_range(0.3, 1.0)
	_air.append([at + Vector3(to.x, 0.0, to.y) * 0.22 + Vector3(0, 0.05, 0), Vector3(to.x, speed * randf_range(0.15, 0.5), to.y), size * randf_range(0.7, 1.3), 0.0, randf_range(0.9, 1.8)])


## Горсть земли, брошенная в лицо.
func fling(from: Vector3, to: Vector2) -> void:
	for i in 14:
		_puff(from + Vector3(to.x, 0, to.y) * (0.2 + 0.06 * i), 0.35 + 0.05 * i, 0.5)
	for i in 3:
		_throw(from + Vector3(to.x, 0, to.y) * 0.3, 4, to * 3.0, _soil)


func _throw(at: Vector3, n: int, way: Vector2, c: Color) -> void:
	for i in n:
		if _bits.size() >= CLODS:
			_bits.pop_front()
		var to := Vector2.from_angle(randf() * TAU) * randf_range(0.3, 1.5) + way.limit_length(1.5) * 0.5
		_bits.append([at + Vector3(0, 0.04, 0), Vector3(to.x, randf_range(1.2, 2.7), to.y), randf_range(0.6, 1.5), 0.0, Vector3(randf() * TAU, randf() * TAU, 0), at.y, c.darkened(randf_range(0.0, 0.25))])


func present(dt: float) -> void:
	for i in range(_air.size() - 1, -1, -1):
		var q: Array = _air[i]
		q[3] += dt
		if q[3] > q[4]:
			_air.remove_at(i)
			continue
		q[1] *= exp(-dt * 3.2)
		q[0] += (q[1] as Vector3) * dt
		var k: float = q[3] / q[4]
		_dust.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1.0, 0.75, 1.0) * float(q[2]) * (0.45 + 0.9 * sqrt(k))), q[0]))
		_dust.set_instance_color(i, Color(_pale, (0.6 if q[2] < 1.2 else 0.36) * (1.0 - k)).srgb_to_linear())
	_dust.visible_instance_count = _air.size()
	for i in range(_bits.size() - 1, -1, -1):
		var q: Array = _bits[i]
		q[3] += dt
		if q[3] > 2.5:
			_bits.remove_at(i)
			continue
		if (q[1] as Vector3) != Vector3.ZERO:
			q[1].y -= 9.0 * dt
			q[0] += (q[1] as Vector3) * dt
			q[4] += Vector3(7.0, 4.0, 0) * dt
			if q[0].y < q[5] and q[1].y < 0.0:
				q[0].y = q[5]
				q[1] = Vector3.ZERO
		_clods.set_instance_transform(i, Transform3D(Basis.from_euler(q[4]).scaled(Vector3.ONE * float(q[2]) * smoothstep(2.5, 1.9, q[3])), q[0]))
		_clods.set_instance_color(i, (q[6] as Color).srgb_to_linear())
	_clods.visible_instance_count = _bits.size()
