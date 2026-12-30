class_name BattleView
extends Node3D
## Рисует бой: воинов, флаги, стрелы, корабли, пожары, метки приказов. Решений не принимает.

const CAPACITY := 160
const DRY := 420                 ## пятен засохшей крови не больше: дальше растут старые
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
var _wood := {}                ## лесные клетки, где сейчас бойцы
var _wood_was := {}
var _wood_step := -1
var _men: Dictionary = {}      ## класс -> Pack
var _poles: MultiMesh
var _cloths: MultiMesh
var _arrows: MultiMesh
var _trails: MultiMesh
var _barriers: Dictionary = {}  ## вид укрепления -> MultiMesh
var _torches: MultiMesh
var _glows: MultiMesh
var _graves: MultiMesh
var _tomb: Array = []           ## [место, цвет]
var lighthouse := 0
var plans: Dictionary = {}      ## нарисованный план боя, пока его правят
var _burst := 0                 ## облачков пыли и брызг за этот кадр
var _blow_mark: Array = []
var fort := ""                  ## какое укрепление ставит игрок до боя
var free_place := false         ## расстановка до боя
var _dry: MultiMesh
var _slashes: MultiMesh
var _slash: Array = []         ## росчерки ударов: [место, направление, размер, цвет, когда]
var _beat := 0.0               ## сколько ударов пришлось почти одновременно там, куда смотрит камера
var _beat_at := 0.0
var shaken := Callable()       ## тряхнуть камеру и телефон: сила 0..1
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
var _rides: Dictionary = {}  ## отряд на палубе -> положение его корабля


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
		var dye := PackedColorArray([Color("cf6f5e")])
		for c: String in BattleScreen.COLORS:
			dye.append(Color(c))
		m.set_shader_parameter("team", dye)
		weather.add_surface(m)
		var mm := _multi(IslandView.mesh_of("s_" + cls), m, CAPACITY, true, true)
		var pack := Pack.new()
		pack.mm = mm
		pack.buf.resize(CAPACITY * 20)
		pack.size = UnitTypes.body(cls)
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
	_barriers = {"barricade": _multi(IslandView.mesh_of("barricade"), island.surface, 40), "spikes": _multi(IslandView.mesh_of("spikes"), island.surface, 24, false, false, false), "tower": _multi(IslandView.mesh_of("fort_tower"), island.surface, 12)}
	_graves = _multi(IslandView.mesh_of("grave"), island.surface, 12)
	_torches = _multi(IslandView.mesh_of("torch"), island.surface, 120, false, false, false)
	_glows = _marks(0.0, 0.9, 120, 0.3)
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE
	var dried := ShaderMaterial.new()
	dried.shader = preload("res://shaders/blood.gdshader")
	dried.render_priority = -1  # под метками и свежей кровью
	_dry = _multi(flat, dried, DRY, true, false, false)
	for g: Array in battle.gore.values():  # продолжение сохранённого боя
		_show_dry(g)
	_stains = _marks(0.0, 0.9, 150, 0.12)
	var arc := ShaderMaterial.new()
	arc.shader = preload("res://shaders/slash.gdshader")
	arc.render_priority = 2
	_slashes = _multi(flat, arc, 48, true, false, false)
	_tiles = _marks(1.0, 0.4, 320, 0.45)
	_dots = _marks(0.0, 0.9, 400, 0.7)
	_rings = _marks(1.0, 0.5, 40, 0.35)
	for i in 26:
		_puffs.append(_make_puff())
	battle.event.connect(_on_event)
	battle.commit()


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


func _exit_tree() -> void:
	if is_instance_valid(island):  # бой кончился: деревья снова обычные
		island.thin({})


# ---------- кадр ----------
func sync(alpha: float) -> void:
	fill(alpha)
	present(alpha)


## Числа для видеоядра на каждого воина. Узлы сцены не трогает: работает и на другом ядре.
func fill(alpha: float) -> void:
	for k: String in _men:
		_men[k].n = 0
	_rides.clear()
	if not battle.data.woods.is_empty() and battle.step_no != _wood_step:
		_wood_step = battle.step_no
		var now := {}
		for s in battle.squads:
			for m in s.men:
				var c := battle.data.cell_at(m.pos)
				if battle.data.woods.has(c):
					now[c] = true
		_wood = now
	for sh in battle.ships:
		if not sh.queue.is_empty():
			var xf := _ship_xf(sh, alpha)
			for s in sh.squads:
				_rides[s] = xf
	for s in battle.squads:
		var pack: Pack = _men[s.cls]
		for m in s.men:
			if m.shown and not m.v_hidden:
				_man(pack, m, alpha, s)
	for m in battle.corpses:
		if m.shown and not m.v_hidden:
			_man(_men[m.squad.cls], m, alpha, m.squad)


func present(alpha: float) -> void:
	_burst = 0
	var cam := get_viewport().get_camera_3d()
	if cam and not (_wood.is_empty() and _wood_was.is_empty()):  # лес просвечивает там, где бойцы, и на клетку ближе к камере
		var to := Vector2(cam.global_basis.z.x, cam.global_basis.z.z).normalized()
		var all := _wood.duplicate()
		for c: Vector2i in _wood:
			all[c + Vector2i(to.round())] = true
		if all != _wood_was:
			_wood_was = all
			island.thin(all)
	var flags := 0
	for s in battle.squads:
		if s.team == 0 and flags < 40 and not s.men.is_empty():
			var lead := s.men[mini(s.men.size() - 1, s.men.size() / 2)]
			var p := lead.v_from.lerp(lead.v_to, alpha)
			var xf := Transform3D(Basis.from_scale(Vector3(1.9, 2.15, 1.9)), Vector3(p.x, lerpf(lead.v_y0, lead.v_y1, alpha) + (0.25 if s.mounted else 0.0), p.y))
			if lead.v_hidden and s.shelter:  # знамя над крышей: видно, в каком доме отряд
				xf.origin.y = s.shelter.y + 1.7
			_poles.set_instance_transform(flags, xf)
			_cloths.set_instance_transform(flags, xf)
			_cloths.set_instance_color(flags, Color(1, 1, 1) if s.shaken > 0.0 and fmod(battle.time, 0.5) < 0.25 else s.color.srgb_to_linear() * 1.25)
			flags += 1
	for g: Array in _tomb:
		if flags < 40:  # знамя погибшего отряда стоит над могилой
			var xf := Transform3D(Basis.from_euler(Vector3(0.1, 0, -0.16)) * Basis.from_scale(Vector3(1.25, 1.2, 1.25)), g[0] + Vector3(0.42, -0.05, -0.4))
			_poles.set_instance_transform(flags, xf)
			_cloths.set_instance_transform(flags, xf)
			_cloths.set_instance_color(flags, (g[1] as Color).srgb_to_linear())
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
	_draw_slashes()
	_draw_barriers()
	_draw_fires()
	_draw_torches(alpha)


func _man(pack: Pack, m: Soldier, alpha: float, s: Squad) -> void:
	var i := pack.n
	if i >= CAPACITY:
		return
	pack.n = i + 1
	var o := i * 20
	var a := lerp_angle(m.v_yaw0, m.v_yaw1, alpha)
	var k := pack.size * (1.0 + 0.05 * s.rank)  # бывалые враги чуть рослее
	var c := cos(a) * k
	var n := sin(a) * k
	pack.buf[o] = c
	# упругость: удар сжимает и отклоняет тело, оно качается обратно; перед своим ударом боец приседает и выпрямляется в выпаде
	var bend := Vector2.ZERO
	var tall := 1.0
	var jt := m.v_jolt_t + alpha * Battle.TICK
	if jt < 0.9 and m.v_jolt != Vector2.ZERO:
		bend = m.v_jolt * sin(jt * 13.0) * exp(-jt * 4.0) * 1.7
		tall -= m.v_jolt.length() * sin(jt * 22.0) * exp(-jt * 6.0) * 0.8
	if m.v_swing >= 0.0 and not pack.ranged and m.v_dead < 0.0:
		var q := (m.v_swing + alpha * Battle.TICK) / 0.72
		var wind := smoothstep(0.0, 0.26, q) * (1.0 - smoothstep(0.28, 0.42, q))
		var hit := smoothstep(0.3, 0.45, q) * (1.0 - smoothstep(0.55, 1.0, q))
		tall += hit * 0.07 - wind * 0.13
		bend += Vector2(sin(a), cos(a)) * (hit * 0.42 - wind * 0.2)
	tall += absf(sin(lerpf(m.v_walk0, m.v_walk1, alpha))) * m.v_amp * 0.05
	var wide := 1.0 / sqrt(maxf(tall, 0.4))
	c *= wide
	n *= wide
	pack.buf[o] = c
	pack.buf[o + 2] = n
	pack.buf[o + 1] = bend.x * k
	pack.buf[o + 2] = n
	pack.buf[o + 3] = lerpf(m.v_from.x, m.v_to.x, alpha)
	pack.buf[o + 4] = 0.0
	var high := lerpf(m.v_y0, m.v_y1, alpha)
	if m.v_deck and _rides.has(s):  # качается вместе с палубой
		var deck: Transform3D = _rides[s]
		var up := deck.basis.y
		high += deck.origin.y - 0.02 - (up.x * (pack.buf[o + 3] - deck.origin.x) + up.z * (lerpf(m.v_from.y, m.v_to.y, alpha) - deck.origin.z)) / up.y
	pack.buf[o + 5] = k * tall
	pack.buf[o + 6] = 0.0
	pack.buf[o + 7] = high
	pack.buf[o + 8] = -n
	pack.buf[o + 9] = bend.y * k
	pack.buf[o + 10] = c
	pack.buf[o + 11] = lerpf(m.v_from.y, m.v_to.y, alpha)
	var f := 1.0 + m.v_flash * 0.9
	var r := 1.0 + (0.35 if s.rage_t > 0.0 else 0.0)
	pack.buf[o + 12] = f * r
	var cold := 0.35 if m.chill > 2.3 else 0.0
	pack.buf[o + 12] -= cold
	pack.buf[o + 13] = f
	pack.buf[o + 14] = f + cold
	pack.buf[o + 15] = 1.0
	pack.buf[o + 16] = lerpf(m.v_walk0, m.v_walk1, alpha)
	pack.buf[o + 17] = m.v_amp + (2.0 if m.v_stance else 0.0) + 4.0 * s.dye
	pack.buf[o + 18] = 0.0
	if m.v_guard > 0.0 and not pack.ranged and m.v_dead < 0.0:
		pack.buf[o + 18] = 3.0 + clampf(1.0 - (m.v_guard - alpha * Battle.TICK) / 0.5, 0.0, 0.99)
	elif m.v_swing >= 0.0:
		pack.buf[o + 18] = (0 if pack.ranged else m.v_move) + clampf((m.v_swing + alpha * Battle.TICK) / (0.95 if pack.ranged else 0.72), 0.0, 0.99)
	pack.buf[o + 19] = m.way + clampf((m.v_dead - 0.05 + alpha * Battle.TICK) / (Battle.LIE - 0.05), 0.002, 0.995) if m.v_dead >= 0.0 else m.id % 5 + m.v_low if m.v_low > 0.0 else 0.0


func _draw_arrows(alpha: float) -> void:
	var n := 0
	for a in battle.shown_arrows:
		if n >= 280:
			break
		var p := (a[0] as Vector3).lerp(a[1], alpha)
		var xf := _along(p, a[2])
		_arrows.set_instance_transform(n, xf)
		# светлый след: по нему видно, кто стреляет и куда
		_trails.set_instance_transform(n, Transform3D(xf.basis, p - (a[2] as Vector3).normalized() * 0.75))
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


## Положение корабля с качкой: общее для корпуса и для бойцов на палубе.
func _ship_xf(sh: Ship, alpha: float) -> Transform3D:
	var d := lerpf(sh.seen_from, sh.seen, alpha)
	var p: Vector2 = sh.land + sh.dir * (d + Ship.LENGTH[sh.model] * 0.5)
	var t := battle.shown_time + alpha * Battle.TICK
	var swim := clampf(d / 3.0, 0.15, 1.0)
	var roll := sin(t * 0.9 + sh.land.x) * 0.05 * swim
	var b := Basis(Vector3.UP, sh.yaw()) * Basis.from_euler(Vector3(sin(t * 1.3) * 0.045 * swim, 0, roll))
	return Transform3D(b, Vector3(p.x, 0.02 + sin(t * 1.1) * 0.05 * swim, p.y))


## С какого расстояния видно корабль. Маяк помогает в туман и ночью.
func ship_sight() -> float:
	return {"fog": 9.0, "night": 11.0, "rain": 24.0}.get(battle.weather, 99.0) + 6.0 * mini(lighthouse, 2)


func _draw_ships(alpha: float) -> void:
	var far := ship_sight()
	for sh in battle.ships:
		if not _ships.has(sh):
			var mi := MeshInstance3D.new()
			mi.mesh = IslandView.mesh_of(sh.model)
			mi.material_override = island.surface
			add_child(mi)
			_ships[sh] = mi
		var node: MeshInstance3D = _ships[sh]
		node.transform = _ship_xf(sh, alpha)
		node.visible = sh.state == Ship.State.STAY or lerpf(sh.seen_from, sh.seen, alpha) < far
	for sh: Ship in _ships.keys():
		if sh.state == Ship.State.GONE:
			_ships[sh].queue_free()
			_ships.erase(sh)


## Кровь: брызги в сторону удара и пятна, которые за несколько секунд впитываются.
func _bleed(m: Soldier, heavy: bool) -> void:
	var p := Vector3(m.pos.x, m.y, m.pos.y)
	var to := m.jolt.normalized()
	puff(p + Vector3(0, 0.34, 0), Color("b3222b"), 1.6 if heavy else 1.1, 2.1 if heavy else 1.6, Vector3(to.x, 0.55, to.y))
	for i in 5 if heavy else 2:  # капли ложатся в сторону удара
		var o := (to * randf_range(0.1, 0.65)).rotated(randf_range(-0.6, 0.6)) + Vector2.from_angle(randf() * TAU) * 0.12
		_stain.append([Vector3(p.x + o.x, p.y + 0.03, p.z + o.y), randf_range(0.1, 0.19) * (1.7 if heavy else 1.0), battle.time])
		_soak(_stain[-1][0], 0.16 if heavy else 0.07)
	while _stain.size() > 150:
		_stain.pop_front()


## Кровь засыхает и остаётся до конца боя. Близкие капли сливаются: где много погибло, там лужа.
func _soak(p: Vector3, amount: float) -> void:
	var k := Vector2i(floori(p.x / 0.45), floori(p.z / 0.45))
	var g: Array = battle.gore.get(k, [])
	if g.is_empty():
		var at := Vector2(p.x, p.z)
		var y := battle.data.floor_at(at, p.y + 0.3)
		if y < 0.06 or battle.gore.size() >= DRY:
			return
		# у обрыва и на лестнице лужа не висит в воздухе: наибольший размер считается один раз
		var most := 1.35
		for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			while most > 0.3 and absf(battle.data.floor_at(at + d * most * 0.45, p.y + 0.3) - y) > 0.07:
				most -= 0.15
		g = [Vector3(p.x, y + 0.02, p.z), 0.0, most, battle.gore.size()]
		battle.gore[k] = g
	if float(g[1]) < 5.0:
		g[1] = float(g[1]) + amount
		_show_dry(g)


func _show_dry(g: Array) -> void:
	_mark(_dry, g[3], g[0], minf(g[2], 0.2 + 0.52 * sqrt(float(g[1]))), Color(0.33, 0.055, 0.055, minf(0.85, 0.5 + float(g[1]) * 0.15)))
	_dry.visible_instance_count = maxi(_dry.visible_instance_count, int(g[3]) + 1)


## Удар оружием: светлый серп у своих, красный у врагов. Дружный удар нескольких бойцов слышен и отдаётся в руку.
func _blow(m: Soldier, pos: Vector3) -> void:
	if m.cut == 0:
		return
	var big := m.cut == 2
	var to := m.jolt.normalized().rotated(randf_range(-0.7, 0.7))
	if _slash.size() < 48:
		_slash.append([pos, to, randf_range(0.75, 1.0) * (1.9 if big else 1.0), Color(1.0, 0.97, 0.84) if m.team == 1 else Color(1.0, 0.5, 0.36), battle.time])
	if Vector2(pos.x - Sfx.ear.x, pos.z - Sfx.ear.z).length() < Sfx.zoom * 0.7:
		_beat = _beat * exp((_beat_at - battle.time) * 9.0) + (4.0 if big else 1.0)
		_beat_at = battle.time
		if _beat >= 3.5:
			_beat = -2.0
			Sfx.at("crash", pos, -3.0, 0.3)
			if shaken.is_valid():
				shaken.call(0.55 if big else 0.25)


func _draw_slashes() -> void:
	while not _slash.is_empty() and battle.time - float(_slash[0][4]) > 0.22:
		_slash.pop_front()
	for i in _slash.size():
		var s: Array = _slash[i]
		var age := clampf((battle.time - float(s[4])) / 0.22, 0.0, 1.0)
		var to := Vector3(s[1].x, 0.0, s[1].y)
		var k: float = s[2] * (0.75 + 0.45 * age)
		_slashes.set_instance_transform(i, Transform3D(Basis(Vector3(k, 0, 0), Vector3.UP, to if to != Vector3.ZERO else Vector3.BACK), s[0] + to * age * 0.15))
		_slashes.set_instance_color(i, Color((s[3] as Color).srgb_to_linear(), 1.0 - age))
	_slashes.visible_instance_count = _slash.size()


func _draw_stains() -> void:
	while not _stain.is_empty() and battle.time - float(_stain[0][2]) > 9.0:
		_stain.pop_front()
	for i in _stain.size():
		var s: Array = _stain[i]
		var age := (battle.time - float(s[2])) / 9.0
		_mark(_stains, i, s[0], s[1] * minf(1.0, 0.4 + age * 12.0), Color(0.6, 0.1, 0.13, 0.75 * (1.0 - age * age)))
	_stains.visible_instance_count = _stain.size()


func _draw_torches(alpha: float) -> void:
	var n := 0
	for s in battle.squads:
		if s.team != 1 or battle.weather != "night" and s.plan != "burn":  # днём факелы несут только поджигатели
			continue
		for i in range(0, s.men.size(), 4 if s.plan != "burn" else 2):
			if n >= 120:
				break
			var m := s.men[i]
			var p := m.v_from.lerp(m.v_to, alpha)
			var y := lerpf(m.v_y0, m.v_y1, alpha)
			var k := UnitTypes.body(s.cls)
			_torches.set_instance_transform(n, Transform3D(Basis(Vector3.UP, m.yaw).scaled(Vector3.ONE * 1.15), Vector3(p.x + cos(m.yaw) * 0.16 * k, y + 0.3 * k, p.y - sin(m.yaw) * 0.16 * k)))
			_mark(_glows, n, Vector3(p.x, y + 0.04, p.y), 2.3 + 0.2 * sin(battle.time * 9.0 + i * 3.0), Color(1.0, 0.62, 0.25, 0.3))
			n += 1
	_torches.visible_instance_count = n
	_glows.visible_instance_count = n


func _draw_barriers() -> void:
	var n := {"barricade": 0, "spikes": 0, "tower": 0}
	for r in battle.barriers:
		var mm: MultiMesh = _barriers[r.kind]
		var i: int = n[r.kind]
		if i >= mm.instance_count:
			continue
		n[r.kind] = i + 1
		var b := Basis(Vector3.UP, r.yaw).scaled(Vector3.ONE * (0.78 if r.kind == "barricade" else 1.0))
		# чем сильнее изрублена, тем ниже осела
		mm.set_instance_transform(i, Transform3D(b * Basis.from_scale(Vector3(1, 0.6 + 0.4 * r.hp / r.max_hp, 1)), Vector3(r.pos.x, r.y, r.pos.y)))
	for k: String in n:
		_barriers[k].visible_instance_count = n[k]


# ---------- метки приказов ----------
func select(s: Squad) -> void:
	selected = s
	aim = ""
	_refresh_reach()


func set_aim(kind: String) -> void:
	aim = kind
	_refresh_reach()


func refresh_place() -> void:
	_refresh_reach()


func _refresh_reach() -> void:
	_reach.clear()
	if free_place and (fort != "" or selected):
		for r in battle.data.rows:
			for c in battle.data.cols:
				var k := Vector2i(c, r)
				if battle.data.is_free(k) and (selected or battle.can_build(k) or battle.barriers.any(func(b: Barrier) -> bool: return b.cell == k)):
					_reach.append(k)
		return
	if selected == null:
		return
	var d := battle.data
	var seen := d.reachable_from(selected.cell if d.is_free(selected.cell) else d.cell_at(selected.anchor))
	for c: Vector2i in seen:
		if aim == "barricade" and not battle.can_build(c) or aim == "charge" and not battle.can_charge(selected, c):
			continue
		if aim == "" or d.cell_center(c).distance_to(selected.center) <= float(UnitTypes.ABILITIES[aim].reach):
			_reach.append(c)


func has_targets() -> bool:
	return not _reach.is_empty()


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
	if selected and selected.alive() or fort != "":
		var pulse := 0.5 + 0.12 * sin(Time.get_ticks_msec() * 0.004)
		for c in _reach:
			if n >= 320:
				break
			var p := d.cell_center(c)
			var col := Color(1, 0.98, 0.9, pulse * 0.75)
			if aim != "" or fort != "":
				col = Color(1.0, 0.72, 0.5, pulse + 0.2)
			elif battle.occupant(c, 0):
				col = Color(0.75, 0.9, 1.0, pulse)
			_mark(_tiles, n, Vector3(p.x, d.height_at(p) + 0.05, p.y), 1.72, col)
			n += 1
		if selected and aim == "" and fort == "" and not free_place and selected.wounded():
			for h in battle.houses:  # куда можно зайти восстановиться
				if not h.burnt and h.heat <= 0.0 and battle.guest(h) in [null, selected]:
					_mark(_rings, rings, Vector3(h.pos.x, h.y + 0.08, h.pos.y), 3.0, Color(0.45, 0.95, 0.5, 0.7 + pulse * 0.5))
					rings += 1
		if selected and aim == "" and fort == "" and not free_place:
			for sh in battle.ships:  # пустые лодки: на них можно уплыть
				if rings < 40 and battle.can_board(selected, sh):
					var at: Vector2 = sh.land + sh.dir * Ship.LENGTH[sh.model] * 0.5
					_mark(_rings, rings, Vector3(at.x, 0.35, at.y), 3.2, Color(0.55, 0.9, 1.0, 0.6 + pulse * 0.5))
					rings += 1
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
		if s.windup > 0.0 and s.alive() and rings < 40:  # круг растёт до края удара: успей отойти
			var m := s.men[0]
			var part := clampf(1.0 - s.windup / (1.4 if s.boss != "sigga" else 0.9), 0.0, 1.0)
			_mark(_rings, rings, Vector3(m.pos.x, m.y + 0.07, m.pos.y), s.windup_r * 2.0 * lerpf(0.45, 1.0, part), Color(1.0, 0.25, 0.15, 0.6 + 0.4 * part) if s.boss != "frost" else Color(0.5, 0.9, 1.0, 0.6 + 0.4 * part))
			rings += 1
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
	for s: Squad in plans:
		var q: Dictionary = plans[s]
		var col := Color(s.color.lightened(0.25), 1.0)
		var high := s.men[0].y
		for i in range(1, q.road.size()):
			var a: Vector2 = q.road[i - 1]
			var z: Vector2 = q.road[i]
			var parts := maxi(1, roundi(a.distance_to(z) / 0.9))
			for k in parts:
				if dots < 400:
					var at := a.lerp(z, float(k + 1) / parts)
					high = d.floor_at(at, high)
					_mark(_dots, dots, Vector3(at.x, high + 0.12, at.y), 0.42, col)
					dots += 1
		for c: Vector2i in q.bad:  # сюда не пройти
			var p := d.cell_center(c)
			if dots < 400:
				_mark(_dots, dots, Vector3(p.x, maxf(d.floor_at(p, 99.0), 0.05) + 0.12, p.y), 0.55, Color(1.0, 0.2, 0.12, 0.95))
				dots += 1
		if rings < 40:
			var p := d.cell_center(q.cells[-1])
			_mark(_rings, rings, Vector3(p.x, d.height_at(p) + 0.1, p.y), 2.0, {"attack": Color(1.0, 0.3, 0.2, 1.0), "signal": Color(1.0, 0.8, 0.2, 1.0), "ambush": Color(0.3, 0.75, 0.35, 1.0)}.get(q.kind, col))
			rings += 1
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


func puff(at: Vector3, color: Color, size := 1.0, speed := 1.0, dir := Vector3.UP) -> void:
	_burst += 1
	if _burst > 5 and size < 2.0:  # в большой свалке десятки брызг за кадр дают рывок, а глазу хватает нескольких
		return
	var p := _puffs[_puff]
	_puff = (_puff + 1) % _puffs.size()
	p.position = at
	p.color = color
	p.direction = dir
	p.spread = 75.0 if dir == Vector3.UP else 38.0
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
			_blow(extra, pos)
			Sfx.at(["thump", "thump", "stab", "hit", "clash"].pick_random(), pos, -5.0, 0.14)
		"block":
			puff(pos, Color("ffe9a8"), 0.6)
			Sfx.at("block", pos, -8.0, 0.26)
		"parry":  # клинок о клинок: искры и глухой стук
			for i in 2:
				puff(pos + Vector3(0, 0.05, 0), Color("fff0b0"), 0.7, 2.2)
			if _slash.size() < 48:
				_slash.append([pos, Vector2.from_angle(randf() * TAU), 0.6, Color(1.0, 0.95, 0.7), battle.time])
			Sfx.at("block", pos, -6.0, 0.3)
		"stomp":
			for i in 5:
				var d := Vector2.from_angle(i * TAU / 5) * 0.7
				puff(pos + Vector3(d.x, 0.1, d.y), Color("cdbb9a"), 1.9, 1.2)
			Sfx.at("slam", pos, -6.0, 0.3)
			if shaken.is_valid():
				shaken.call(0.45)
		"death":
			_bleed(extra, true)
			Sfx.at("thump", pos, -3.0, 0.12)
			Sfx.at(["cry", "fall"].pick_random(), pos, -9.0, 0.45)
		"shot":
			Sfx.at("arrow", pos, -12.0, 0.12)
		"leap":
			puff(pos + Vector3(0, 0.1, 0), Color("cdbb9a"), 1.6)
			Sfx.at("slam", pos, -12.0, 0.15)
		"slam":
			for i in 6:
				var d := Vector2.from_angle(i * TAU / 6) * 1.2
				puff(pos + Vector3(d.x, 0.1, d.y), Color("cdbb9a"), 2.4)
			Sfx.play("slam", 0.0)
			if shaken.is_valid():
				shaken.call(1.0)
		"ability":
			puff(pos + Vector3(0, 0.6, 0), (extra as Squad).color.lightened(0.3), 2.0)
			var kind_of: String = (extra as Squad).ability
			Sfx.play("charge" if kind_of == "charge" else "build" if kind_of == "barricade" else "shout", -5.0)
		"launch":
			puff(pos, Color("d8c7a2"), 1.1, 1.3)
			Sfx.at("crash", pos, -4.0, 0.25)
		"pierced":
			for i in 7:
				var d := Vector2.from_angle(i * TAU / 7) * 0.8
				puff(pos + Vector3(d.x, 0.1, d.y), Color("cdbb9a"), 2.0, 1.3)
			Sfx.at("crash", pos, 1.0, 0.3)
			if shaken.is_valid():
				shaken.call(0.7)
			Sfx.at("shout", pos, -7.0, 0.5)
		"sink":
			puff(pos, Color("e8f6f6"), 1.8, 2.0)
			Sfx.at("splash", pos, -6.0, 0.15)
		"trap":
			Sfx.at("trap", pos, -6.0, 0.25)
		"frost":
			for i in 10:
				var d := Vector2.from_angle(i * TAU / 10) * (1.6 + 1.4 * (i % 2))
				puff(pos + Vector3(d.x, 0.2, d.y), Color("bfe8f5"), 2.6)
			Sfx.at("boss", pos, -4.0)
		"roar":
			puff(pos + Vector3(0, 0.8, 0), Color("ff8a4a"), 3.0)
			Sfx.at("boss", pos, -4.0)
		"windup":
			Sfx.at("shout", pos, -1.0, 0.3)
		"broken":
			puff(pos + Vector3(0, 0.7, 0), Color("ffffff"), 1.8)
			Sfx.at("shout", pos, -8.0, 0.5)
		"phoenix":
			puff(pos + Vector3(0, 0.4, 0), Color("ffb050"), 3.0, 2.0)
			Sfx.play("horn", -8.0)
		"squad_lost":
			if (extra as Squad).team == 0:
				var y := battle.data.floor_at(Vector2(pos.x, pos.z), pos.y)
				if y > 0.05 and _tomb.size() < 12:
					_tomb.append([Vector3(pos.x, y, pos.z), (extra as Squad).color])
					_graves.set_instance_transform(_tomb.size() - 1, Transform3D(Basis(Vector3.UP, 0.5), _tomb[-1][0]))
					_graves.visible_instance_count = _tomb.size()
		"refill":
			puff(pos + Vector3(0, 0.3, 0), Color("fff6d8"), 1.0)
		"barrier_lost":
			puff(pos + Vector3(0, 0.2, 0), Color("a98a63"), 2.2)
			Sfx.play("block", -2.0)
		"landed":
			Sfx.play("splash", -4.0)
			Sfx.play("horn", -7.0)
		"house_lost":
			var h: House = extra
			island.burn(h.model, h.index)
			Sfx.play("fire", 0.0)
