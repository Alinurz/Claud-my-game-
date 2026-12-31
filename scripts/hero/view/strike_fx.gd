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
