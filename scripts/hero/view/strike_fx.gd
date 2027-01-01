class_name StrikeFx
extends Node3D
## Следы боя: лента за клинком, кровь, искры и пыль. По ним видно, чей был удар и чем он кончился:
## лента цветом стороны, попадание даёт кровь, отбив сноп искр, промах оставляет бледную ленту.

const KEEP := 0.16                 ## столько секунд живёт лента

var data: IslandData
var _clock := 0.0
var _stains: MultiMesh
var _dry: MultiMesh
var _stain: Array = []
var _dry_n := 0
var _puffs: Array[CPUParticles3D] = []
var _puff := 0
var _ribbon := ImmediateMesh.new()
var _paths: Dictionary = {}        ## Body -> [[время, основание, остриё] ...]
var _paint: Dictionary = {}        ## Body -> цвет ленты
var _parts: Array = []              ## отлетевшие части: [тело, скорость, вращение, земля, возраст]
var _bare: PackedInt64Array = []   ## у кого удар ушёл в пустоту


func setup(island: IslandData) -> void:
	data = island
	_stains = Draw.marks(self, 0.0, 0.9, 120, 0.12)
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE
	var dried := ShaderMaterial.new()
	dried.shader = preload("res://shaders/blood.gdshader")
	dried.render_priority = -1
	_dry = Draw.multi(self, flat, dried, 90, true, false, false)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = 2
	var mi := MeshInstance3D.new()
	mi.mesh = _ribbon
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 30, 120))
	add_child(mi)
	for i in 22:
		_puffs.append(FxShapes.puff_node(self))


func present(dt: float) -> void:
	_clock += dt
	while not _stain.is_empty() and _clock - float(_stain[0][2]) > 9.0:
		_stain.pop_front()
	for i in _stain.size():
		var s: Array = _stain[i]
		var age := (_clock - float(s[2])) / 9.0
		Draw.mark(_stains, i, s[0], s[1] * minf(1.0, 0.4 + age * 12.0), Color(Look.color("blood"), 0.75 * (1.0 - age * age)))
	_stains.visible_instance_count = _stain.size()
	_draw_ribbons()
	_draw_parts(dt)


# ---------- лента за клинком ----------
## Запоминает, где прошёл клинок. Зовут каждый кадр, пока он в размахе.
func sweep(b: Body, r: HeroRig) -> void:
	if not _paths.has(b):
		_paths[b] = []
		_paint[b] = Look.color("cut_ours") if b.team == 0 else Look.color("cut_theirs")
		_bare.erase(b.get_instance_id())
	var ends := r.blade()
	_paths[b].append([_clock, ends[0], ends[1]])


func missed(b: Body) -> void:
	_bare.append(b.get_instance_id())


func _draw_ribbons() -> void:
	_ribbon.clear_surfaces()
	for b: Body in _paths.keys():
		var path: Array = _paths[b]
		while not path.is_empty() and _clock - float(path[0][0]) > KEEP:
			path.pop_front()
		if path.is_empty():
			_paths.erase(b)
			_paint.erase(b)
			continue
		if path.size() < 2:
			continue
		var c: Color = (_paint[b] as Color).srgb_to_linear()
		var full := 0.22 if _bare.has(b.get_instance_id()) else 0.75
		_ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for p: Array in path:
			var k := 1.0 - (_clock - float(p[0])) / KEEP
			_ribbon.surface_set_color(Color(c, 0.0))
			_ribbon.surface_add_vertex((p[1] as Vector3).lerp(p[2], 0.35))
			_ribbon.surface_set_color(Color(c, full * k))
			_ribbon.surface_add_vertex(p[2])
		_ribbon.surface_end()


# ---------- отрубленное ----------
## Копия того же тела, где видны только отрубленные кости: летит, падает и потом исчезает.
func part(r: HeroRig, bits: int, at: Vector3, push: Vector2, floor_y: float) -> void:
	var p := MeshInstance3D.new()
	p.mesh = r.mesh
	p.material_override = r.keep_only(bits)
	add_child(p)
	var hub := Node3D.new()   # крутится вокруг себя, а не вокруг ног хозяина
	add_child(hub)
	hub.position = at
	p.reparent(hub)
	p.global_transform = r.global_transform
	_parts.append([hub, Vector3(push.x * 0.5 + randf_range(-0.6, 0.6), randf_range(2.0, 2.8), push.y * 0.5 + randf_range(-0.6, 0.6)), Vector3(randf_range(-7, 7), randf_range(-5, 5), randf_range(-7, 7)), data.floor_at(Vector2(at.x, at.z), floor_y + 0.3) + 0.05, 0.0])


func _draw_parts(dt: float) -> void:
	for i in range(_parts.size() - 1, -1, -1):
		var q: Array = _parts[i]
		var hub: Node3D = q[0]
		q[4] += dt
		if q[4] > 7.0:
			hub.queue_free()
			_parts.remove_at(i)
			continue
		var v: Vector3 = q[1]
		if v == Vector3.ZERO:
			hub.position.y = float(q[3]) - 0.3 * smoothstep(6.0, 7.0, q[4])
			continue
		v.y -= 9.0 * dt
		hub.position += v * dt
		hub.rotation += (q[2] as Vector3) * dt
		if hub.position.y < float(q[3]) and v.y < 0.0:
			hub.position.y = q[3]
			v = Vector3(v.x * 0.45, -v.y * 0.3, v.z * 0.45) if v.y < -1.2 else Vector3.ZERO
			q[2] = (q[2] as Vector3) * 0.4
		q[1] = v


# ---------- кровь и брызги ----------
func bleed(o: Body, to: Vector3, heavy: bool) -> void:
	for i in 4 if heavy else 2:
		var d := to.rotated(Vector3.UP, randf_range(-0.6, 0.6)) * randf_range(0.1, 0.6)
		var p := o.v3(0.03) + d
		p.y = data.floor_at(Vector2(p.x, p.z), o.y + 0.3) + 0.03
		if absf(p.y - o.y) > 0.3:
			continue
		_stain.append([p, randf_range(0.12, 0.2) * (1.6 if heavy else 1.0), _clock])
	while _stain.size() > 120:
		_stain.pop_front()
	if heavy or randf() < 0.16:
		var p := o.v3(0.02)
		if p.y > 0.06:
			Draw.mark(_dry, _dry_n % 90, p, randf_range(0.25, 0.5) * (1.4 if heavy else 1.0), Look.color("blood_dry"))
			_dry_n += 1
			_dry.visible_instance_count = mini(_dry_n, 90)


## Брызги, пыль и искры. Виды лежат в look.json, раздел puffs: [цвет, размер, скорость].
func puff(at: Vector3, kind: String, dir := Vector3.UP) -> void:
	var how := Look.puff(kind)
	var size: float = how[1]
	var speed: float = how[2]
	var p := _puffs[_puff]
	_puff = (_puff + 1) % _puffs.size()
	p.position = at
	p.color = how[0]
	p.direction = dir
	p.spread = 75.0 if dir == Vector3.UP else 38.0
	p.scale_amount_min = 0.6 * size
	p.scale_amount_max = 1.3 * size
	p.initial_velocity_min = 0.7 * speed
	p.initial_velocity_max = 1.5 * speed
	p.gravity = Vector3(0, -2.5 * speed * speed, 0)
	p.restart()


## Тело отвечает тем местом, куда попали.
func flinch(rigs: Dictionary, o: Body) -> void:
	if not rigs.has(o):
		return
	var v := (rigs[o] as HeroRig).vel
	match o.hit_at:
		"head", "neck":
			v[HeroRig.HEAD] += Vector3(-16.0, randf_range(-12, 12), randf_range(-6, 6))
		"arm_r":
			v[HeroRig.HAND_R] += Vector3(-1.2, -0.8, -2.0)
			v[HeroRig.ARMS] += Vector3(6.0, -8.0, 0)
		"arm_l":
			v[HeroRig.HAND_L] += Vector3(1.2, -0.8, -2.0)
		"leg_l", "leg_r":
			v[HeroRig.ROOT] += Vector3(0, -1.6, 0)
			v[HeroRig.CHEST] += Vector3(6.0, 0, 5.0 if o.hit_at == "leg_l" else -5.0)
		_:
			v[HeroRig.CHEST] += Vector3(-9.0, randf_range(-8, 8), randf_range(-5, 5))
	rigs[o].vel = v


## Клинки столкнулись: отдача идёт в руки и корпус обоим, тем сильнее, чем тяжелее удар.
func ring(rigs: Dictionary, a: Body, o: Body, heavy: bool) -> void:
	for q: Array in [[a, 0.7], [o, 1.0]]:
		if rigs.has(q[0]):
			var k := float(q[1]) * (1.7 if heavy else 1.0)
			rigs[q[0]].vel[HeroRig.HAND_R] += Vector3(randf_range(-0.8, 0.8), 0.6, -2.2) * k
			rigs[q[0]].vel[HeroRig.CHEST] += Vector3(-5.0, randf_range(-4, 4), 0) * k
