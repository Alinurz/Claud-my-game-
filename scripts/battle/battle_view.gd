class_name BattleView
extends Node3D
## Рисует бой: воинов, флаги, стрелы, корабли, пожары, метки приказов. Решений не принимает.

const CAPACITY := 160
const STYLE := {"cavalry": 0.27}

class Pack:
	var mm: MultiMesh
	var buf: PackedFloat32Array
	var n := 0
	var size := 1.0
	var ranged := false

var battle: Battle
var island: IslandView
var weather: Weather
var selected: Squad
var aim := ""                  ## способность, для которой выбирается цель
var _men: Dictionary = {}      ## класс -> Pack
var _poles: MultiMesh
var _cloths: MultiMesh
var _arrows: MultiMesh
var _trails: MultiMesh
var _barriers: MultiMesh
var _stains: MultiMesh
var _stain: Array = []         ## капли на земле: [место, размер, время]
var _tiles: MultiMesh
var _dots: MultiMesh
var _rings: MultiMesh
var _ships: Dictionary = {}
var _fires: Dictionary = {}
var _puffs: Array[CPUParticles3D] = []
var _puff := 0
var _reach: Array[Vector2i] = []


func setup(b: Battle, view: IslandView, w: Weather) -> void:
	battle = b
	island = view
	weather = w
	for cls: String in UnitTypes.T:
		var t: Dictionary = UnitTypes.T[cls]
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/soldier.gdshader")
		m.set_shader_parameter("style", t.style)
		m.set_shader_parameter("lift", STYLE.get(cls, 0.0))
		weather.add_surface(m)
		var mm := _multi(IslandView.mesh_of("s_" + cls), m, CAPACITY, true, true)
		var pack := Pack.new()
		pack.mm = mm
		pack.buf.resize(CAPACITY * 20)
		pack.size = t.size
		pack.ranged = t.range > 0.0
		_men[cls] = pack
	_poles = _multi(IslandView.mesh_of("squad_flag", "pole"), island.surface, 40)
	_cloths = _multi(IslandView.mesh_of("squad_flag", "cloth"), island.cloth, 40, true)
	_arrows = _multi(IslandView.mesh_of("arrow"), island.surface, 400)
	var streak := BoxMesh.new()
	streak.size = Vector3(0.035, 0.035, 1.0)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(1, 0.98, 0.9, 0.5)
	_trails = _multi(streak, sm, 280, false, false, false)
	_barriers = _multi(IslandView.mesh_of("barricade"), island.surface, 40)
	_stains = _marks(0.0, 0.9, 90, 0.12)
	_tiles = _marks(1.0, 0.4, 320, 0.45)
	_dots = _marks(0.0, 0.9, 160, 0.7)
	_rings = _marks(1.0, 0.5, 40, 0.35)
	for i in 26:
		_puffs.append(_make_puff())
	battle.event.connect(_on_event)


func _multi(mesh: Mesh, mat: Material, n: int, colors := false, custom := false, shadow := true) -> MultiMesh:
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
	add_child(node)
	return mm


func _marks(ring: float, radius: float, n: int, bias: float) -> MultiMesh:
	var p := PlaneMesh.new()
	p.size = Vector2.ONE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/tile.gdshader")
	m.set_shader_parameter("ring", ring)
	m.set_shader_parameter("round_", radius)
	m.set_shader_parameter("bias", bias)
	return _multi(p, m, n, true, false, false)


# ---------- кадр ----------
func sync(alpha: float) -> void:
	fill(alpha)
	present(alpha)


## Числа для видеоядра на каждого воина. Узлы сцены не трогает: работает и на другом ядре.
func fill(alpha: float) -> void:
	for k: String in _men:
		_men[k].n = 0
	for s in battle.squads:
		var pack: Pack = _men[s.cls]
		for m in s.men:
			_man(pack, m, alpha, s)
	for m in battle.corpses:
		_man(_men[m.squad.cls], m, alpha, m.squad)


func present(alpha: float) -> void:
	var flags := 0
	for s in battle.squads:
		if s.team == 0 and flags < 40 and not s.men.is_empty():
			var lead := s.men[mini(s.men.size() - 1, s.men.size() / 2)]
			var p := lead.prev.lerp(lead.pos, alpha)
			var xf := Transform3D(Basis.from_scale(Vector3.ONE * 1.55), Vector3(p.x, lerpf(lead.prev_y, lead.y, alpha) + (0.25 if s.mounted else 0.0), p.y))
			_poles.set_instance_transform(flags, xf)
			_cloths.set_instance_transform(flags, xf)
			_cloths.set_instance_color(flags, s.color.srgb_to_linear())
			flags += 1
	_poles.visible_instance_count = flags
	_cloths.visible_instance_count = flags
	for k: String in _men:
		var p: Pack = _men[k]
		if p.n > 0:
			p.mm.buffer = p.buf
		p.mm.visible_instance_count = p.n
	_draw_arrows(alpha)
	_draw_ships(alpha)
	_draw_marks()
	_draw_stains()
	_draw_barriers()
	_draw_fires()


func _man(pack: Pack, m: Soldier, alpha: float, s: Squad) -> void:
	var i := pack.n
	if i >= CAPACITY:
		return
	pack.n = i + 1
	var o := i * 20
	var a := lerp_angle(m.prev_yaw, m.yaw, alpha)
	var k := pack.size
	var c := cos(a) * k
	var n := sin(a) * k
	pack.buf[o] = c
	pack.buf[o + 1] = 0.0
	pack.buf[o + 2] = n
	pack.buf[o + 3] = lerpf(m.prev.x, m.pos.x, alpha)
	pack.buf[o + 4] = 0.0
	pack.buf[o + 5] = k
	pack.buf[o + 6] = 0.0
	pack.buf[o + 7] = lerpf(m.prev_y, m.y, alpha)
	pack.buf[o + 8] = -n
	pack.buf[o + 9] = 0.0
	pack.buf[o + 10] = c
	pack.buf[o + 11] = lerpf(m.prev.y, m.pos.y, alpha)
	var f := 1.0 + m.flash * 0.9
	var r := 1.0 + (0.35 if s.rage_t > 0.0 else 0.0)
	pack.buf[o + 12] = f * r
	pack.buf[o + 13] = f
	pack.buf[o + 14] = f
	pack.buf[o + 15] = 1.0
	pack.buf[o + 16] = lerpf(m.prev_walk, m.walk, alpha)
	var stance := m.target != null or m.torch or m.swing >= 0.0 or s.wall_t > 0.0 or s.charge
	pack.buf[o + 17] = m.amp + (2.0 if stance else 0.0)
	pack.buf[o + 18] = 0.0 if m.swing < 0.0 else clampf((m.swing + alpha * Battle.TICK) / (0.95 if pack.ranged else 0.72), 0.0, 1.0)
	pack.buf[o + 19] = 0.0 if m.dead < 0.0 else clampf((m.dead + alpha * Battle.TICK) / 2.2, 0.001, 1.0)


func _draw_arrows(alpha: float) -> void:
	var n := 0
	for a in battle.arrows:
		if n >= 280:
			break
		var p := (a.q as Vector3).lerp(a.p, alpha)
		var xf := _along(p, a.v)
		_arrows.set_instance_transform(n, xf)
		# светлый след: по нему видно, кто стреляет и куда
		_trails.set_instance_transform(n, Transform3D(xf.basis, p - (a.v as Vector3).normalized() * 0.75))
		n += 1
	_trails.visible_instance_count = n
	for a in battle.stuck:
		_arrows.set_instance_transform(n, _along(a.p, a.v))
		n += 1
	_arrows.visible_instance_count = n


func _along(p: Vector3, v: Vector3) -> Transform3D:
	var z := v.normalized()
	var x := Vector3.UP.cross(z)
	x = x.normalized() if x.length() > 0.01 else Vector3.RIGHT
	return Transform3D(Basis(x, z.cross(x), z).scaled(Vector3.ONE * 1.5), p)


func _draw_ships(alpha: float) -> void:
	for sh in battle.ships:
		if not _ships.has(sh):
			var mi := MeshInstance3D.new()
			mi.mesh = IslandView.mesh_of(sh.model)
			mi.material_override = island.surface
			add_child(mi)
			_ships[sh] = mi
		var node: MeshInstance3D = _ships[sh]
		var d := lerpf(sh.prev_dist, sh.dist, alpha)
		var p: Vector2 = sh.land + sh.dir * (d + Ship.LENGTH[sh.model] * 0.5)
		var t := battle.time + alpha * Battle.TICK
		var swim := clampf(d / 3.0, 0.15, 1.0)
		var b := Basis(Vector3.UP, sh.yaw()) * Basis.from_euler(Vector3(sin(t * 1.3) * 0.045 * swim, 0, sin(t * 0.9 + p.x) * 0.05 * swim))
		node.transform = Transform3D(b, Vector3(p.x, 0.02 + sin(t * 1.1) * 0.05 * swim, p.y))
	for sh: Ship in _ships.keys():
		if sh.state == Ship.State.GONE:
			_ships[sh].queue_free()
			_ships.erase(sh)


## Кровь: брызги в сторону удара и пятна, которые за несколько секунд впитываются.
func _bleed(m: Soldier, heavy: bool) -> void:
	var p := Vector3(m.pos.x, m.y, m.pos.y)
	puff(p + Vector3(0, 0.34, 0), Color("b3222b"), 1.25 if heavy else 0.85, 2.0 if heavy else 1.45)
	for i in 3 if heavy else 1:
		var o := Vector2.from_angle(randf() * TAU) * randf_range(0.05, 0.38)
		_stain.append([Vector3(p.x + o.x, p.y + 0.03, p.z + o.y), randf_range(0.1, 0.17) * (1.7 if heavy else 1.0), battle.time])
	while _stain.size() > 90:
		_stain.pop_front()


func _draw_stains() -> void:
	while not _stain.is_empty() and battle.time - float(_stain[0][2]) > 9.0:
		_stain.pop_front()
	for i in _stain.size():
		var s: Array = _stain[i]
		var age := (battle.time - float(s[2])) / 9.0
		_mark(_stains, i, s[0], s[1] * minf(1.0, 0.4 + age * 12.0), Color(0.6, 0.1, 0.13, 0.75 * (1.0 - age * age)))
	_stains.visible_instance_count = _stain.size()


func _draw_barriers() -> void:
	var n := mini(battle.barriers.size(), 40)
	for i in n:
		var r := battle.barriers[i]
		var b := Basis(Vector3.UP, r.yaw).scaled(Vector3.ONE * 0.78)
		# чем сильнее изрублена, тем ниже осела
		_barriers.set_instance_transform(i, Transform3D(b * Basis.from_scale(Vector3(1, 0.5 + 0.5 * r.hp / r.max_hp, 1)), Vector3(r.pos.x, r.y, r.pos.y)))
	_barriers.visible_instance_count = n


# ---------- метки приказов ----------
func select(s: Squad) -> void:
	selected = s
	aim = ""
	_refresh_reach()


func set_aim(kind: String) -> void:
	aim = kind
	_refresh_reach()


func _refresh_reach() -> void:
	_reach.clear()
	if selected == null:
		return
	var d := battle.data
	var seen := d.reachable_from(selected.cell if d.is_free(selected.cell) else d.cell_at(selected.anchor))
	for c: Vector2i in seen:
		if aim == "barricade" and not battle.can_build(c):
			continue
		if aim == "" or d.cell_center(c).distance_to(selected.center) <= float(UnitTypes.ABILITIES[aim].reach):
			_reach.append(c)


func can_target(c: Vector2i) -> bool:
	return c in _reach


func _mark(mm: MultiMesh, i: int, p: Vector3, size: float, c: Color) -> void:
	mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size, 1, size)), p))
	mm.set_instance_color(i, c.srgb_to_linear())


func _draw_marks() -> void:
	var d := battle.data
	var n := 0
	var rings := 0
	var dots := 0
	if selected and selected.alive():
		var pulse := 0.5 + 0.12 * sin(Time.get_ticks_msec() * 0.004)
		for c in _reach:
			if n >= 320:
				break
			var p := d.cell_center(c)
			var col := Color(1, 0.98, 0.9, pulse * 0.75)
			if aim != "":
				col = Color(1.0, 0.72, 0.5, pulse + 0.2)
			elif battle.occupant(c, 0):
				col = Color(0.75, 0.9, 1.0, pulse)
			_mark(_tiles, n, Vector3(p.x, d.height_at(p) + 0.05, p.y), 1.72, col)
			n += 1
		# подъёмы и мосты: цепочка точек показывает, где можно пройти наверх
		for l: Dictionary in d.links:
			for i in 6:
				var p: Vector2 = (l.via[0] as Vector2).lerp(l.via[1], (i + 0.5) / 6.0)
				if dots < 150:
					_mark(_dots, dots, Vector3(p.x, d.floor_at(p, 99.0) + 0.1, p.y), 0.26, Color(1, 0.93, 0.62, 0.95))
					dots += 1
	elif selected:
		select(null)
	for s in battle.squads:
		if s.team != 0:
			continue
		if s == selected and rings < 40:
			var y := d.floor_at(s.center, s.men[0].y if s.alive() else 0.0)
			_mark(_rings, rings, Vector3(s.center.x, y + 0.05, s.center.y), 2.1, Color(s.color.lightened(0.35), 1.0))
			rings += 1
		if s.mode == Squad.Mode.MARCH:
			var goal := d.cell_center(s.cell)
			if rings < 40:
				_mark(_rings, rings, Vector3(goal.x, d.height_at(goal) + 0.05, goal.y), 1.7, Color(s.color.lightened(0.25), 0.95))
				rings += 1
			var y := s.men[0].y
			var at := s.gone + 0.7
			at = ceilf(at / 0.45) * 0.45
			while at < s.total_len() - 0.7 and dots < 160:
				var p := s.sample(at)
				y = d.floor_at(p, y)
				_mark(_dots, dots, Vector3(p.x, y + 0.08, p.y), 0.17, Color(s.color.lightened(0.45), 1.0))
				dots += 1
				at += 0.45
	_tiles.visible_instance_count = n
	_rings.visible_instance_count = rings
	_dots.visible_instance_count = dots


# ---------- эффекты ----------
func _make_puff() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var s := SphereMesh.new()
	s.radius = 0.05
	s.height = 0.09
	s.radial_segments = 5
	s.rings = 2
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s.material = m
	p.mesh = s
	p.one_shot = true
	p.emitting = false
	p.amount = 7
	p.lifetime = 0.55
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 75.0
	p.gravity = Vector3(0, -2.5, 0)
	p.initial_velocity_min = 0.7
	p.initial_velocity_max = 1.5
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func puff(at: Vector3, color: Color, size := 1.0, speed := 1.0) -> void:
	var p := _puffs[_puff]
	_puff = (_puff + 1) % _puffs.size()
	p.position = at
	p.color = color
	p.scale_amount_min = 0.7 * size
	p.initial_velocity_min = 0.7 * speed
	p.initial_velocity_max = 1.5 * speed
	p.gravity = Vector3(0, -2.5 * speed * speed, 0)
	p.scale_amount_max = 1.5 * size
	p.restart()


func _draw_fires() -> void:
	for h in battle.houses:
		if h.heat > 0.0 and not _fires.has(h):
			_fires[h] = _make_fire(Vector3(h.pos.x, h.y + 0.75, h.pos.y))
		if _fires.has(h):
			var f: CPUParticles3D = _fires[h]
			f.emitting = h.heat > 0.0
			var part := 1.0 - clampf(h.hp / h.max_hp, 0.0, 1.0)
			f.scale_amount_max = 1.0 + 1.8 * part


func _make_fire(at: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var s := SphereMesh.new()
	s.radius = 0.12
	s.height = 0.3
	s.radial_segments = 5
	s.rings = 2
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s.material = m
	p.mesh = s
	p.amount = 34
	p.lifetime = 1.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.6, 0.35, 0.45)
	p.direction = Vector3(0.25, 1, 0.1)
	p.spread = 12.0
	p.gravity = Vector3(0.3, 0.6, 0.1)
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.1
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var g := Gradient.new()
	g.set_color(0, Color("ffe08a"))
	g.set_color(1, Color(0.3, 0.28, 0.32, 0.0))
	g.add_point(0.25, Color("f39a4d"))
	g.add_point(0.45, Color(0.75, 0.32, 0.22, 0.95))
	g.add_point(0.62, Color(0.32, 0.29, 0.33, 0.6))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = at
	add_child(p)
	return p


func _on_event(kind: String, pos: Vector3, extra: Variant) -> void:
	match kind:
		"hit":
			_bleed(extra, false)
			Sfx.play(["hit", "clash"].pick_random(), -9.0, 0.09)
		"block":
			puff(pos, Color("ffe9a8"), 0.6)
			Sfx.play("block", -9.0, 0.1)
		"death":
			_bleed(extra, true)
			Sfx.play("fall", -8.0, 0.12)
		"shot":
			Sfx.play("arrow", -12.0, 0.07)
		"leap":
			puff(pos + Vector3(0, 0.1, 0), Color("cdbb9a"), 1.6)
			Sfx.play("slam", -12.0, 0.1)
		"slam":
			for i in 6:
				var d := Vector2.from_angle(i * TAU / 6) * 1.2
				puff(pos + Vector3(d.x, 0.1, d.y), Color("cdbb9a"), 2.4)
			Sfx.play("slam", 0.0)
		"ability":
			puff(pos + Vector3(0, 0.6, 0), (extra as Squad).color.lightened(0.3), 2.0)
			Sfx.play("order", -4.0)
		"refill":
			puff(pos + Vector3(0, 0.3, 0), Color("fff6d8"), 1.0)
		"barrier_lost":
			puff(pos + Vector3(0, 0.2, 0), Color("a98a63"), 2.2)
			Sfx.play("block", -2.0)
		"landed":
			Sfx.play("splash", -4.0)
		"house_lost":
			var h: House = extra
			island.burn(h.model, h.index)
			Sfx.play("fire", 0.0)
