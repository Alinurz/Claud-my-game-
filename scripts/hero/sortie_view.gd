class_name SortieView
extends Node3D
## Рисует вылазку: героев на пружинном скелете, врагов, кровь, огонь, лодку и облачка разговоров.

signal shaken(k: float)

const FOES: Array[String] = ["e_grunt", "e_shield", "e_bow", "e_runner", "e_brute"]
const MOODS := {"talk": Color("6f9fa3"), "laugh": Color("e3b84f"), "sad": Color("7a8fb8"), "angry": Color("cf5a4a"), "alarm": Color("e08a3c"), "help": Color("5fae69"), "pain": Color("b84a5a"), "fear": Color("8a6fa8"), "joy": Color("e3b84f")}
const SHOT_COLORS := {"arrow": Color(1, 0.98, 0.9, 0.5), "harpoon": Color(0.85, 0.95, 1.0, 0.7), "fire": Color("ff9a3c"), "spark": Color("bfe89a")}

## Чем бьёт враг: номер движения в шейдере воинов. 1 сбоку, 2 корпусом или щитом, 4 сверху, 5 ногой.
const BLOWS := {"back": 1, "flail": 1, "shove": 2, "tackle": 2, "head": 2, "toss": 4, "chop": 4, "leap": 4, "kick": 5, "trip": 5, "stomp": 5}

var so: Sortie
var world: World
var rigs: Dictionary = {}          ## Body -> HeroRig
var slow := 1.0                    ## замедление ярких мгновений
var chosen: Array = []             ## кого выбрал Голос
var _men: Dictionary = {}
var _rings: MultiMesh
var _stains: MultiMesh
var _dry: MultiMesh
var _slashes: MultiMesh
var _arrows: MultiMesh
var _trails: MultiMesh
var _stain: Array = []
var _dry_n := 0
var _cuts: Array = []
var _stuck: Array = []
var _puffs: Array[CPUParticles3D] = []
var _puff := 0
var _fires: Array[CPUParticles3D] = []
var _arrow: MultiMesh
var _boat: Node3D
var _boat_k := 0.0
var _sail := 0.0
var _slow_t := 0.0
var _slow_gap := 0.0
var _clock := 0.0
var _bubbles: Dictionary = {}
var _graves: Dictionary = {}


func setup(s: Sortie, w: World) -> void:
	so = s
	world = w
	for b in so.heroes:
		var r := HeroRig.create(b.hero.look, b.style)
		add_child(r)
		world.weather.add_surface(r.mat)
		rigs[b] = r
	for c in FOES:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/soldier.gdshader")
		m.set_shader_parameter("style", UnitTypes.T[c].style)
		world.weather.add_surface(m)
		_men[c] = _multi(IslandView.mesh_of("s_" + c), m, 40, true, true)
	_rings = _marks(1.0, 0.9, 12, 0.3)
	_stains = _marks(0.0, 0.9, 120, 0.12)
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE
	var dried := ShaderMaterial.new()
	dried.shader = preload("res://shaders/blood.gdshader")
	dried.render_priority = -1
	_dry = _multi(flat, dried, 90, true, false, false)
	var arc := ShaderMaterial.new()
	arc.shader = preload("res://shaders/slash.gdshader")
	arc.render_priority = 2
	_slashes = _multi(flat, arc, 40, true, false, false)
	_arrows = _multi(IslandView.mesh_of("arrow"), world.island.surface, 80)
	var streak := BoxMesh.new()
	streak.size = Vector3(0.022, 0.022, 0.6)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trails = _multi(streak, sm, 40, true, false, false)
	var am := StandardMaterial3D.new()
	am.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	am.vertex_color_use_as_albedo = true
	am.cull_mode = BaseMaterial3D.CULL_DISABLED
	_arrow = _multi(_arrow_mesh(), am, 6, true, false, false)
	for i in 22:
		_puffs.append(_make_puff())
	for i in 3:
		_fires.append(_make_fire(0.8))
	var camp := _make_fire(0.55)
	camp.position = Vector3(so.camp.x, so.data.height_at(so.camp) + 0.12, so.camp.y)
	camp.emitting = true
	var glow := OmniLight3D.new()
	glow.light_color = Color("ffb066")
	glow.light_energy = 1.4
	glow.omni_range = 5.0
	glow.position = camp.position + Vector3(0, 0.9, 0)
	add_child(glow)
	_boat = MeshInstance3D.new()
	_boat.mesh = IslandView.mesh_of("boat")
	_boat.material_override = world.island.surface
	_boat.scale = Vector3.ONE * 1.9
	_boat.position = Vector3(0, -20, 0)
	add_child(_boat)
	_boat.visible = false
	so.event.connect(_on_event)
	so.said.connect(_on_said)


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


## Четырёхгранная стрелка остриём вниз.
func _arrow_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim: Array[Vector3] = []
	var top: Array[Vector3] = []
	for i in 4:
		var a := i * PI / 2.0
		rim.append(Vector3(cos(a) * 0.26, 0.34, sin(a) * 0.26))
		top.append(Vector3(cos(a) * 0.1, 0.0, sin(a) * 0.1))
	for i in 4:
		var j := (i + 1) % 4
		var shade := Color.WHITE.darkened(0.1 + 0.12 * (i % 2))
		var a := top[i] + Vector3(0, 0.34, 0)
		var b := top[j] + Vector3(0, 0.34, 0)
		for t: Array in [[Vector3.ZERO, rim[i], rim[j]], [rim[i], Vector3(0, 0.34, 0), rim[j]], [a, a + Vector3(0, 0.42, 0), b], [b, a + Vector3(0, 0.42, 0), b + Vector3(0, 0.42, 0)], [a + Vector3(0, 0.42, 0), Vector3(0, 0.76, 0), b + Vector3(0, 0.42, 0)]]:
			for v: Vector3 in t:
				st.set_color(shade)
				st.add_vertex(v)
	return st.commit()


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
func present(dt: float) -> void:
	_clock += dt
	_slow_gap -= dt
	_slow_t -= dt
	slow = lerpf(slow, 0.25 if _slow_t > 0.0 else 1.0, 1.0 - exp(-dt * 14.0))
	for b: Body in so.heroes:
		_hero(b, rigs[b], dt * slow)
	_foes()
	_draw_marks()
	_draw_shots()
	_draw_boat(dt)
	for i in _fires.size():
		var on := i < so.pyres.size()
		if on:
			_fires[i].position = so.pyres[i].pos
		_fires[i].emitting = on
	for b: Body in _bubbles.keys():
		var u: RuneBubble = _bubbles[b]
		u.age += dt
		if u.age > u.life or b.dead or b.aboard:
			u.queue_free()
			_bubbles.erase(b)


func _hero(b: Body, r: HeroRig, dt: float) -> void:
	if b.dead and _graves.has(b):
		return
	var near := b.foe != null and not b.foe.dead and b.foe.pos.distance_to(b.pos) < 4.5
	var ready := near and b.plan != "flee" and b.carried == null
	var g := HeroRig.guard(r.style) if ready else HeroRig.rest(r.style)
	r.stiff = 240.0
	r.damp = 22.0
	var xf := Transform3D(Basis(Vector3.UP, b.face), Vector3(b.pos.x, b.y, b.pos.y))
	var clip := Sortie.clip_of(b) if b.act != "" else ""
	var pale := clampf(1.0 - b.hp / b.max_hp, 0.0, 1.0)
	if b.dead or b.down:
		g = _lying(g, r, b)
		if b.carrier:
			var c := b.carrier
			var cb := Basis(Vector3.UP, c.face)
			xf = Transform3D(cb * Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.UP, PI * 0.5), Vector3(c.pos.x, c.y, c.pos.y) + cb * Vector3(0.34, 0.5 + 0.02 * sin(c.walk * 2.0), -0.04))
		elif b.air:
			xf = _spin(xf, -0.9 - b.vy * 0.25)
		else:
			xf.basis = xf.basis * Basis(Vector3.RIGHT, -PI * 0.5)
			xf.origin.y += 0.085
	elif b.act == "roll":
		var k := clampf(b.act_t / b.act_len, 0.0, 1.0)
		if b.act_t > 0.0:
			g[HeroRig.ROOT] = Vector3(0, -0.07, 0)
			g[HeroRig.CHEST] = Vector3(0.9, 0, 0)
			g[HeroRig.HEAD] = Vector3(0.5, 0, 0)
			g[HeroRig.FOOT_L] = Vector3(0.05, 0.1, 0.1)
			g[HeroRig.FOOT_R] = Vector3(-0.05, 0.12, 0.08)
			g[HeroRig.HAND_R] = Vector3(-0.13, 0.28, 0.1)
			g[HeroRig.HAND_L] = Vector3(0.13, 0.28, 0.1)
			r.stiff = 700.0
			r.damp = 40.0
			xf.basis = Basis(Vector3.UP, atan2(b.run.x, b.run.y))
			xf = _spin(xf, TAU * (k * k * (3.0 - 2.0 * k)), 0.2)
	elif b.act == "hop":   # отскок: ноги вместе, корпус назад, руки в стороны
		var k := clampf(b.act_t / b.act_len, 0.0, 1.0)
		if b.act_t > 0.0:
			g[HeroRig.ROOT] = Vector3(0, 0.15 * sin(k * PI) - 0.02, -0.03)
			g[HeroRig.CHEST] = Vector3(0.5, 0, 0)
			g[HeroRig.HEAD] = Vector3(-0.4, 0, 0)
			g[HeroRig.FOOT_L] = Vector3(0.05, 0.08 + 0.12 * sin(k * PI), 0.1)
			g[HeroRig.FOOT_R] = Vector3(-0.05, 0.06 + 0.12 * sin(k * PI), 0.05)
			g[HeroRig.HAND_L] = Vector3(0.24, 0.4, 0.05)
			r.stiff = 700.0
			r.damp = 40.0
	elif b.lying > 0.0 or b.air:
		g = _lying(g, r, b)
		if b.air:
			xf = _spin(xf, -0.7 + b.vy * 0.3)
		else:
			var up := smoothstep(0.35, 0.0, b.lying)
			xf.basis = xf.basis * Basis(Vector3.RIGHT, -PI * 0.5 * (1.0 - up))
			xf.origin.y += 0.085 * (1.0 - up)
			if up > 0.0:
				g = HeroRig.guard(r.style)
				g[HeroRig.ROOT] = Vector3(0, -0.08, 0)
	elif b.act == "mend":
		g[HeroRig.ROOT] = Vector3(0, -0.1, 0)
		g[HeroRig.CHEST] = Vector3(0.75 + 0.05 * sin(_clock * 5.0), 0, 0)
		g[HeroRig.HEAD] = Vector3(0.1, 0, 0)
		g[HeroRig.FOOT_L] = Vector3(0.07, 0.045, 0.09)
		g[HeroRig.FOOT_R] = Vector3(-0.06, 0.05, -0.12)
		g[HeroRig.HAND_L] = Vector3(0.05, 0.25 + 0.02 * sin(_clock * 6.0), 0.2)
		g[HeroRig.HAND_R] = Vector3(-0.06, 0.25 + 0.02 * cos(_clock * 6.0), 0.2)
	elif clip != "" and r.has_clip(clip):
		g = r.clip(clip, clampf(b.act_t / b.act_len, 0.0, 1.0))
		r.stiff = 1100.0
		r.damp = 52.0
	elif b.jolt_t < 0.4 and b.stun > 0.0:
		g = r.clip("hurt", clampf(b.jolt_t / 0.4, 0.0, 1.0))
		r.stiff = 600.0
		r.damp = 32.0
	elif b.guard_t > 0.0:
		g = r.clip("parry", 0.3)
	else:
		if b.amp > 0.02:
			r.phase = b.walk
		r.gait(g, b.amp, ready, b.side)
		if b.plan == "flee" or b.falls > 0:
			g[HeroRig.CHEST] += Vector3(0.18, 0.0, 0.1)
		if b.carried:
			g[HeroRig.HAND_L] = Vector3(0.14, 0.48, 0.04)
			g[HeroRig.CHEST] += Vector3(0.22, 0, -0.08)
		elif b.talk_t > 0.0 and b.amp < 0.1 and not ready:
			g[HeroRig.HAND_L] = Vector3(0.15, 0.33 + 0.06 * sin(_clock * 6.0 + b.id), 0.14)
			g[HeroRig.HEAD] += Vector3(0.08 * sin(_clock * 7.0 + b.id), 0, 0)
		if not near and b.soul.get("danger", 0.0) > 0.15 and b.fear > 0.3:
			g[HeroRig.HEAD] += Vector3(0, 0.6 * sin(_clock * 2.2), 0)
	# после раскрутки корпус не раскручивается обратно
	if r.pose[HeroRig.TURN].y - g[HeroRig.TURN].y > PI:
		r.pose[HeroRig.TURN].y -= TAU
	r.goal = g
	r.transform = xf
	r.mat.set_shader_parameter("flash", Vector3(0.75, 0.55, 0.5) * b.flash * 0.7)
	r.mat.set_shader_parameter("pale", 1.0 if b.dead else pale * 0.8 if b.down else maxf(0.0, pale - 0.4))
	r.mat.set_shader_parameter("rim", 1.6 if chosen.has(b) else 0.0)
	r.settle(dt)
	if b.dead and b.dead_t > 5.0:
		_bury(b, r)


func _spin(xf: Transform3D, a: float, h := 0.26) -> Transform3D:
	var pivot := Vector3(0, h, 0)
	var rot := Basis(Vector3.RIGHT, a)
	return xf * Transform3D(rot, pivot - rot * pivot)


func _lying(g: PackedVector3Array, r: HeroRig, b: Body) -> PackedVector3Array:
	var live := 0.0 if b.dead else sin(_clock * 2.4 + b.id)
	g = HeroRig.rest("sword")
	g[HeroRig.HAND_R] = Vector3(-0.28, 0.36, 0.0)
	g[HeroRig.HAND_L] = Vector3(0.1, 0.27, 0.1) if not b.dead else Vector3(0.26, 0.3, 0.0)
	g[HeroRig.FOOT_L] = Vector3(0.09, 0.06, 0.03)
	g[HeroRig.FOOT_R] = Vector3(-0.08, 0.11 + 0.01 * live, 0.07)
	g[HeroRig.CHEST] = Vector3(0.05 * live, 0, 0)
	g[HeroRig.HEAD] = Vector3(0.1 * live, 0.5 if b.dead else 0.35 * live, 0)
	return g


## Тело не остаётся лежать: на его месте холмик и камни.
func _bury(b: Body, r: HeroRig) -> void:
	r.visible = false
	var m := MeshInstance3D.new()
	m.mesh = IslandView.mesh_of("grave")
	m.material_override = world.island.surface
	m.position = b.v3()
	m.rotation.y = b.face
	add_child(m)
	_graves[b] = m
	puff(b.v3(0.2), Color("b9a98c"), 1.6)


func _foes() -> void:
	var n := {}
	for c in FOES:
		n[c] = 0
	for b: Body in so.foes:
		var mm: MultiMesh = _men[b.cls]
		var i: int = n[b.cls]
		if i >= 40:
			continue
		n[b.cls] = i + 1
		var k := b.size
		var tall := 1.0
		var bend := Vector2.ZERO
		if b.jolt_t < 0.9:
			bend = b.jolt * sin(b.jolt_t * 13.0) * exp(-b.jolt_t * 4.0) * 1.8
			tall -= minf(b.jolt.length(), 0.5) * sin(b.jolt_t * 22.0) * exp(-b.jolt_t * 6.0) * 0.8
		var custom := Color(b.walk, b.amp, 0, 0)
		var close := b.foe != null and b.foe.pos.distance_to(b.pos) < 3.5
		if close and not b.dead:
			custom.g += 2.0
		if b.act != "" and b.act not in ["roll", "hop", "stumble"]:
			var q := clampf(b.act_t / b.act_len, 0.0, 0.99)
			custom.b = float(BLOWS.get(b.act, 0)) + q
			var wind := smoothstep(0.0, 0.26, q) * (1.0 - smoothstep(0.28, 0.42, q))
			var hit := smoothstep(0.3, 0.45, q) * (1.0 - smoothstep(0.55, 1.0, q))
			tall += hit * 0.07 - wind * 0.13
			bend += b.dir() * (hit * (0.75 if b.act in ["tackle", "head", "shove"] else 0.4) - wind * (0.45 if b.act == "head" else 0.2))
		var basis := Basis(Vector3.UP, b.face)
		var at := b.v3()
		var part := clampf(b.act_t / maxf(b.act_len, 0.01), 0.0, 1.0)
		if b.act == "leap":
			at.y += 0.32 * sin(PI * clampf((part - 0.12) / 0.45, 0.0, 1.0)) * k
		elif b.act == "hop" and b.act_t > 0.0:
			at.y += 0.18 * sin(part * PI) * k
			bend -= b.run.normalized() * 0.3 * sin(part * PI)
		elif b.act == "stumble":
			bend += b.dir() * 0.5 * sin(part * PI) + Vector2.from_angle(_clock * 9.0) * 0.12
		if b.dead:
			custom.a = b.way + clampf(b.dead_t / 4.4, 0.002, 0.995)
			custom.g = 0.0
			if b.air:
				basis = basis * Basis(Vector3.RIGHT, -minf(b.dead_t * 7.0, 5.0) * 0.35)
		elif b.act == "roll" and b.act_t > 0.0:
			basis = Basis(Vector3.UP, atan2(b.run.x, b.run.y))
			var rolled := _spin(Transform3D(basis, at), TAU * smoothstep(0.0, 1.0, part), 0.24 * k)
			basis = rolled.basis
			at = rolled.origin
		elif b.air:
			basis = basis * Basis(Vector3.RIGHT, -0.9 + b.vy * 0.2)
			at.y += 0.12
		elif b.lying > 0.0:
			var up := smoothstep(0.35, 0.0, b.lying)
			basis = basis * Basis(Vector3.RIGHT, -PI * 0.5 * (1.0 - up))
			at.y += 0.1 * (1.0 - up) * k
		if b.stun > 0.6:
			bend += Vector2(sin(_clock * 6.0), cos(_clock * 6.0)) * 0.14
		var wide := 1.0 / sqrt(maxf(tall, 0.4))
		var f := basis * Basis.from_scale(Vector3(wide, tall, wide) * k)
		f.y += Vector3(bend.x, 0, bend.y) * k
		mm.set_instance_transform(i, Transform3D(f, at))
		var lit := 1.0 + b.flash * 0.9
		mm.set_instance_color(i, Color(lit + (0.6 if b.burn > 0.0 else 0.0), lit, lit))
		mm.set_instance_custom_data(i, custom)
	for c in FOES:
		_men[c].visible_instance_count = n[c]


func _mark(mm: MultiMesh, i: int, p: Vector3, size: float, c: Color) -> void:
	mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size, 1, size)), p))
	mm.set_instance_color(i, Color(c.srgb_to_linear(), c.a))


func _draw_marks() -> void:
	var n := 0
	for b: Body in so.heroes:
		if b.dead or b.aboard or b.board > 0.0:
			continue
		if chosen.has(b):
			_mark(_rings, n, b.v3(0.04), 0.78 + 0.05 * sin(_clock * 5.0), Color("fff2cf"))
			n += 1
			if b.ordered == "go" and n < 9:
				_mark(_rings, n, Vector3(b.order_at.x, so.data.height_at(b.order_at) + 0.05, b.order_at.y), 0.5, Color("ffd98a"))
				n += 1
		elif b.down:
			_mark(_rings, n, b.v3(0.04), 0.95 + 0.1 * sin(_clock * 6.0), Color("e0483c"))
			n += 1
	for z in so.zones:
		if n < 12:
			_mark(_rings, n, Vector3(z.pos.x, so.data.height_at(z.pos) + 0.06, z.pos.y), z.r * 2.0, Color(0.9, 0.3, 0.22, 0.32 * minf(1.0, z.t * 0.3)))
			n += 1
	_rings.visible_instance_count = n
	_draw_signs()
	while not _stain.is_empty() and _clock - float(_stain[0][2]) > 9.0:
		_stain.pop_front()
	for i in _stain.size():
		var s: Array = _stain[i]
		var age := (_clock - float(s[2])) / 9.0
		_mark(_stains, i, s[0], s[1] * minf(1.0, 0.4 + age * 12.0), Color(0.6, 0.1, 0.13, 0.75 * (1.0 - age * age)))
	_stains.visible_instance_count = _stain.size()
	while not _cuts.is_empty() and _clock - float(_cuts[0][4]) > 0.22:
		_cuts.pop_front()
	while _cuts.size() > 40:
		_cuts.pop_front()
	for i in _cuts.size():
		var s: Array = _cuts[i]
		var age := clampf((_clock - float(s[4])) / 0.22, 0.0, 1.0)
		var to: Vector3 = s[1]
		var k: float = s[2] * (0.75 + 0.45 * age)
		_slashes.set_instance_transform(i, Transform3D(Basis(Vector3(k, 0, 0), Vector3.UP, to), s[0] + to * age * 0.15))
		_slashes.set_instance_color(i, Color((s[3] as Color).srgb_to_linear(), 1.0 - age))
	_slashes.visible_instance_count = _cuts.size()


## Стрелка с неба: падает на место и растворяется.
func _draw_signs() -> void:
	var n := mini(so.signs.size(), 6)
	for i in n:
		var z: Dictionary = so.signs[i]
		var age: float = 3.5 - z.t
		var y := so.data.height_at(z.pos) + 0.75 + 3.0 * pow(maxf(0.0, 1.0 - age * 3.0), 2.0) + 0.09 * sin(_clock * 5.0)
		var k := minf(1.0, z.t * 1.5)
		_arrow.set_instance_transform(i, Transform3D(Basis(Vector3.UP, _clock * 2.0).scaled(Vector3.ONE * k), Vector3(z.pos.x, y, z.pos.y)))
		_arrow.set_instance_color(i, (Color("ff7a5c") if z.kind in ["kill", "danger"] else Color("8fe39a") if z.kind == "save" else Color("ffe08a")).srgb_to_linear())
	_arrow.visible_instance_count = n


func _draw_shots() -> void:
	var n := 0
	var t := 0
	for s in so.shots:
		if n > 38:
			break
		var xf := _along(s.p, s.v, 1.7 if s.kind == "harpoon" else 1.4)
		if s.kind in ["arrow", "harpoon"]:
			_arrows.set_instance_transform(n, xf)
			n += 1
		elif s.kind == "fire":
			puff(s.p, Color("ffb04a"), 1.8, 0.4)
		_trails.set_instance_transform(t, Transform3D(xf.basis * (1.6 if s.kind == "fire" else 0.7), (s.p as Vector3) - (s.v as Vector3).normalized() * 0.4))
		_trails.set_instance_color(t, SHOT_COLORS[s.kind])
		t += 1
	for a: Array in _stuck:
		_arrows.set_instance_transform(n, a[0])
		n += 1
	_arrows.visible_instance_count = n
	_trails.visible_instance_count = t


func _along(p: Vector3, v: Vector3, k: float) -> Transform3D:
	var z := v.normalized()
	var x := Vector3.UP.cross(z)
	x = x.normalized() if x.length() > 0.01 else Vector3.RIGHT
	return Transform3D(Basis(x, z.cross(x), z).scaled(Vector3.ONE * k), p)


## Лодка приходит из тумана к концу пристани и уходит с теми, кто успел.
func _draw_boat(dt: float) -> void:
	var due := so.boat_in or so.boat_t < 14.0
	_boat.visible = due
	if not due:
		return
	_boat_k = minf(1.0, _boat_k + dt / 14.0) if so.result == 0 else _boat_k
	var end := Vector3(so.pier_end.x + 0.2, 0.0, so.pier_end.y + 1.25)
	var far := end + Vector3(-9.0, 0, 26.0)
	if so.result != 0:
		_sail += dt
	var k := 1.0 - pow(1.0 - _boat_k, 2.2)
	var at := far.lerp(end, k) + Vector3(_sail * _sail * 0.35, 0, _sail * _sail * 0.55)
	at.y = 0.03 * sin(_clock * 1.4)
	_boat.position = at
	_boat.rotation = Vector3(0.03 * sin(_clock * 1.1), 0.12 + (1.0 - k) * 0.9, 0.04 * sin(_clock * 1.7))
	var i := 0
	for b: Body in so.heroes:
		if b.aboard:
			var r: HeroRig = rigs[b]
			r.position = _boat.to_global(Vector3(-0.42 + 0.21 * i, 0.12, 0.08 * (1 if i % 2 else -1)))
			r.rotation = Vector3(0, PI, 0)
			i += 1


# ---------- события ----------
func _on_event(kind: String, at: Vector3, who: Variant) -> void:
	match kind:
		"hit":
			var a: Body = who[0]
			var o: Body = who[1]
			var heavy: bool = who[2]
			var to := Vector3(o.jolt.x, 0.0, o.jolt.y).normalized() if o.jolt != Vector2.ZERO else Vector3.UP
			puff(at, Color("b3222b"), 1.6 if heavy else 1.05, 2.0 if heavy else 1.5, Vector3(to.x, 0.55, to.z))
			_bleed(o, to, heavy)
			if a and _cuts.size() < 40:
				_cuts.append([at + Vector3(0, 0.05, 0), to.rotated(Vector3.UP, randf_range(-0.8, 0.8)), randf_range(0.8, 1.0) * (1.5 if heavy else 1.0), Color(1, 0.97, 0.84) if a.team == 0 else Color(1, 0.5, 0.36), _clock])
			Sfx.at("stab" if not heavy else "thump", at, -5.0, 0.12)
			if rigs.has(o):
				rigs[o].vel[HeroRig.CHEST] += Vector3(-9.0, randf_range(-8, 8), randf_range(-5, 5))
			if heavy:
				shaken.emit(0.25)
		"clash":
			puff(at, Color("fff0b8"), 1.1, 2.6)
			_cuts.append([at, Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU), 0.7, Color("fff6d0"), _clock])
			Sfx.at("clash", at, -9.0, 0.35)
			shaken.emit(0.15)
		"kill":
			Sfx.at("cry", at, -9.0, 0.4)
		"many":
			_moment(0.35)
			shaken.emit(0.5)
			Sfx.at("crash", at, -4.0, 0.3)
		"slam":
			puff(at + Vector3(0, 0.1, 0), Color("cdbb98"), 2.4, 1.8)
			shaken.emit(0.7)
			Sfx.at("slam", at, -5.0, 0.3)
		"blast":
			puff(at, Color("ffb04a"), 3.0, 2.0)
			puff(at + Vector3(0, 0.2, 0), Color("ff7a3c"), 2.6, 1.4)
			shaken.emit(0.45)
			Sfx.at("fire", at, -6.0, 0.2)
		"stumble", "bowl":
			puff(at + Vector3(0, 0.06, 0), Color("cdbb98"), 1.1, 1.0)
			Sfx.at("fall", at, -12.0, 0.25)
		"jeer":
			Sfx.at("cry", at, -12.0, 1.5)
		"roll", "land":
			puff(at + Vector3(0, 0.06, 0), Color("cdbb98"), 1.0, 0.9)
			if kind == "land":
				Sfx.at("fall", at, -10.0, 0.2)
		"heal", "raise":
			puff(at + Vector3(0, 0.35, 0), Color("bfe89a"), 1.6, 0.9)
		"block":
			puff(at, Color("e6d2a4"), 0.8, 1.2)
			Sfx.at("block", at, -8.0, 0.15)
		"stuck":
			if (who as Dictionary).kind == "arrow":
				_stuck.append([_along(at, who.v, 1.4)])
				if _stuck.size() > 36:
					_stuck.pop_front()
		"shot_arrow", "shot_harpoon":
			Sfx.at("arrow", at, -10.0, 0.15)
		"down":
			_moment(0.7)
			Sfx.at("cry", at, -2.0, 0.1)
			shaken.emit(0.4)
		"death":
			Sfx.at("lose", at, -14.0, 1.0)
		"tide":
			for i in 5:
				puff(at + Vector3(randf_range(-1, 1), 0.1, randf_range(-1, 1)), Color("8fa4ad"), 2.2, 1.7)
			Sfx.play("splash", -8.0, 0.5)
			Sfx.play("horn", -14.0, 3.0)
		"boat":
			Sfx.play("order", -6.0, 1.0)


func _moment(sec: float) -> void:
	if _slow_gap <= 0.0:
		_slow_t = sec
		_slow_gap = 7.0


func _bleed(o: Body, to: Vector3, heavy: bool) -> void:
	for i in 4 if heavy else 2:
		var d := to.rotated(Vector3.UP, randf_range(-0.6, 0.6)) * randf_range(0.1, 0.6)
		var p := o.v3(0.03) + d
		p.y = so.data.floor_at(Vector2(p.x, p.z), o.y + 0.3) + 0.03
		if absf(p.y - o.y) > 0.3:
			continue
		_stain.append([p, randf_range(0.12, 0.2) * (1.6 if heavy else 1.0), _clock])
	while _stain.size() > 120:
		_stain.pop_front()
	if heavy or randf() < 0.16:
		var p := o.v3(0.02)
		if p.y > 0.06:
			_mark(_dry, _dry_n % 90, p, randf_range(0.25, 0.5) * (1.4 if heavy else 1.0), Color(0.33, 0.055, 0.055, 0.48))
			_dry_n += 1
			_dry.visible_instance_count = mini(_dry_n, 90)


func _on_said(b: Body, mood: String, _gist: String) -> void:
	if _bubbles.has(b):
		_bubbles[b].queue_free()
	var u := RuneBubble.new()
	u.mood = mood
	u.tint = MOODS.get(mood, Color.GRAY)
	u.seed_ = hash(_gist)
	add_child(u)
	_bubbles[b] = u


## Облачка рисуются поверх экрана: их место считает экран вылазки.
func bubbles() -> Dictionary:
	return _bubbles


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
	p.amount = 8
	p.lifetime = 0.55
	p.explosiveness = 0.95
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func puff(at: Vector3, color: Color, size := 1.0, speed := 1.0, dir := Vector3.UP) -> void:
	var p := _puffs[_puff]
	_puff = (_puff + 1) % _puffs.size()
	p.position = at
	p.color = color
	p.direction = dir
	p.spread = 75.0 if dir == Vector3.UP else 38.0
	p.scale_amount_min = 0.6 * size
	p.scale_amount_max = 1.3 * size
	p.initial_velocity_min = 0.7 * speed
	p.initial_velocity_max = 1.5 * speed
	p.gravity = Vector3(0, -2.5 * speed * speed, 0)
	p.restart()


func _make_fire(k: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var s := SphereMesh.new()
	s.radius = 0.1
	s.height = 0.26
	s.radial_segments = 5
	s.rings = 2
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s.material = m
	p.mesh = s
	p.amount = 18
	p.lifetime = 0.9
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.32 * k
	p.direction = Vector3(0.15, 1, 0.05)
	p.spread = 10.0
	p.gravity = Vector3(0.1, 0.5, 0.05)
	p.initial_velocity_min = 0.35
	p.initial_velocity_max = 0.8
	p.scale_amount_min = 0.5 * k
	p.scale_amount_max = 1.1 * k
	var g := Gradient.new()
	g.set_color(0, Color("ffe08a"))
	g.set_color(1, Color(0.3, 0.28, 0.32, 0.0))
	g.add_point(0.35, Color("f39a4d"))
	g.add_point(0.6, Color(0.75, 0.32, 0.22, 0.8))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p
