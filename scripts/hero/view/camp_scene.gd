class_name CampScene
extends Node3D
## Трёхмерная часть лагеря: люди, холл, постройки, фея и облачка со словами. Кто где стоит и куда идёт, решает Site.

const MOST_REST := 7                    ## столько людей, кроме пятёрки, видно во дворе
var s: HeroesScreen
var site: Site
var rigs: Dictionary = {}               ## номер человека -> HeroRig
var _heroes: Dictionary = {}
var _builds: Dictionary = {}            ## постройка -> Node3D
var _plots: Array[MeshInstance3D] = []  ## кольца свободных мест
var _ghost: Node3D
var _fairy: Node3D
var _wings: Array[MeshInstance3D] = []
var _dust: CPUParticles3D
var _trail: CPUParticles3D
var _over := Control.new()              ## облачка поверх сцены
var _clock := 0.0


func _init(screen: HeroesScreen) -> void:
	s = screen


func _ready() -> void:
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.theme = Ui.theme()
	s.add_child(_over)
	s.move_child(_over, 0)
	var hall := _model(Content.camp.hall.model)
	hall.position = _ground(Site.HALL)
	add_child(hall)
	_make_fairy()
	_dust = FxShapes.puff_node(self)
	_dust.amount = 40
	_dust.lifetime = 1.1
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_dust.emission_sphere_radius = 1.2
	_dust.spread = 80.0
	_dust.direction = Vector3.UP
	_dust.gravity = Vector3(0, -0.6, 0)
	_dust.initial_velocity_min = 0.4
	_dust.initial_velocity_max = 1.5
	_dust.scale_amount_min = 1.5
	_dust.scale_amount_max = 4.0
	_dust.color = Look.color("site_dust")


func _ground(p: Vector2, up := 0.0) -> Vector3:
	return Vector3(p.x, _floor(p) + up, p.y)


## В холле стоят на дощатом полу.
func _floor(p: Vector2) -> float:
	return s.world.data.height_at(Site.HALL) + 0.1 if Site.under(p) else s.world.data.height_at(p)


## Модель со всеми её частями: ткань колышется, остальное в общей краске острова.
func _model(model: String, mat: Material = null) -> Node3D:
	var n: Node3D = (load(IslandView.MODELS % model) as PackedScene).instantiate()
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		m.material_override = mat if mat else s.world.island.cloth if m.name == "cloth" else s.world.island.surface
	return n


func _make_fairy() -> void:
	_fairy = Node3D.new()
	add_child(_fairy)
	var body := MeshInstance3D.new()
	body.mesh = IslandView.mesh_of("fairy", "body")
	body.material_override = s.world.island.surface
	_fairy.add_child(body)
	for side: float in [1.0, -1.0]:
		var w := MeshInstance3D.new()
		w.mesh = IslandView.mesh_of("fairy", "wing")
		w.material_override = s.world.island.surface
		w.position = Vector3(0, 0.17, -0.03)
		w.scale.x = side
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fairy.add_child(w)
		_wings.append(w)
	var glow := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.95
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.gradient = Gradient.new()
	soft.gradient.set_color(0, Look.color("fairy_glow"))
	soft.gradient.set_color(1, Color(Look.color("fairy_glow"), 0.0))
	var m := FxShapes.paint()
	m.albedo_texture = soft
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	quad.material = m
	glow.mesh = quad
	glow.position.y = 0.15
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fairy.add_child(glow)
	_trail = FxShapes.puff_node(self)
	_trail.one_shot = false
	_trail.explosiveness = 0.0
	_trail.amount = 14
	_trail.lifetime = 1.3
	_trail.gravity = Vector3(0, -0.25, 0)
	_trail.scale_amount_min = 0.2
	_trail.scale_amount_max = 0.5
	_trail.color = Look.color("fairy_spark")
	_trail.emitting = true


# ---------- люди и постройки ----------
## Расставляет людей заново: пятёрка у костра, остальные заняты своими делами.
func gather() -> void:
	for r: HeroRig in rigs.values():
		r.queue_free()
	rigs.clear()
	_heroes.clear()
	for c in _over.get_children():
		c.queue_free()
	site = Site.new(s.world.data, s.camp.builds, s.camp.life)
	site.said.connect(func(t: String) -> void: _bubble(_fairy, "wonder", t, 0.5))
	site.opinion.connect(_heard)
	raise_builds()
	show_plots(false)
	for h: Dictionary in s.store.crew():
		_come(h, true)
	for h: Dictionary in s.store.list.filter(func(x: Dictionary) -> bool: return not s.store.team.has(x.id)).slice(0, MOST_REST):
		_come(h, false)
	s.aim()


func _come(h: Dictionary, still: bool) -> void:
	var r := HeroRig.create(h.look, HeroMaker.style(h))
	r.gait = Gait.of(Stride.manners(Content.trades[h.trade], h.traits), h.id)
	add_child(r)
	s.world.weather.add_surface(r.mat)
	var f := site.add(h.id, still, h.get("doing", {}).get("what", ""))
	r.position = _ground(f.pos)
	r.rotation.y = f.face
	r.snap()
	rigs[int(h.id)] = r
	_heroes[int(h.id)] = h


func at(kind: String) -> Vector2:
	return Content.v2(Build.PLOTS[s.camp.builds.site(kind)].at)


## Постройка ступени step на месте plot.
func _raise(kind: String, step: int, plot: int, mat: Material = null) -> Node3D:
	var n := Node3D.new()
	var p := Content.v2(Build.PLOTS[plot].at)
	n.position = _ground(p, -0.02)
	n.rotation.y = Build.PLOTS[plot].turn
	add_child(n)
	for m: Array in Content.camp.builds[kind].steps[step - 1]:
		var part := _model(m[0], mat)
		var q := p + Vector2(m[1], m[2]).rotated(-n.rotation.y)
		part.position = Vector3(m[1], s.world.data.height_at(q) - s.world.data.height_at(p), m[2])
		part.rotation.y = m[3]
		part.scale = Vector3.ONE * float(m[4])
		n.add_child(part)
	return n


func raise_builds() -> void:
	for n: Node3D in _builds.values():
		n.queue_free()
	_builds.clear()
	for k: String in Content.camp.builds:
		if s.camp.builds.at(k) > 0:
			_builds[k] = _raise(k, s.camp.builds.at(k), s.camp.builds.site(k))


## Только что куплено: вырастает из облака пыли.
func grow(kind: String) -> void:
	if _builds.has(kind):
		_builds[kind].queue_free()
	var n := _raise(kind, s.camp.builds.at(kind), s.camp.builds.site(kind))
	_builds[kind] = n
	_dust.position = n.position + Vector3(0, 0.2, 0)
	_dust.restart()
	Sfx.play("built")
	n.scale = Vector3(1.0, 0.02, 1.0)
	var t := create_tween()
	t.tween_property(n, "scale", Vector3(0.94, 1.12, 0.94), 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(n, "scale", Vector3.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Кольца на свободных местах, пока выбирают, где строить.
func show_plots(on: bool, chosen := -1) -> void:
	if _plots.is_empty():
		for p: Dictionary in Build.PLOTS:
			var m := MeshInstance3D.new()
			var ring := TorusMesh.new()
			ring.inner_radius = float(Site.W.plot) - 0.1
			ring.outer_radius = float(Site.W.plot)
			ring.rings = 32
			ring.ring_segments = 4
			ring.material = FxShapes.paint()
			ring.material.vertex_color_use_as_albedo = false
			m.mesh = ring
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.position = _ground(Content.v2(p.at), 0.08)
			add_child(m)
			_plots.append(m)
	var free := s.camp.builds.vacant()
	for i in _plots.size():
		_plots[i].visible = on and free.has(i)
		(_plots[i].mesh as TorusMesh).material.albedo_color = Look.color("ring_chosen" if i != chosen else "ring_order")


## Просвечивающий образ того, что выбрали.
func show_ghost(kind: String, plot: int) -> void:
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	for k: String in _builds:
		_builds[k].visible = true
	if kind == "" or plot < 0 or s.camp.builds.price(kind) == 0:
		return
	var thin := ShaderMaterial.new()
	thin.shader = preload("res://shaders/thin.gdshader")
	thin.set_shader_parameter("dots", 9)
	_ghost = _raise(kind, s.camp.builds.at(kind) + 1, plot, thin)
	if _builds.has(kind):
		_builds[kind].visible = false


## Какое место под пальцем, -1 если мимо.
func plot_at(p: Vector2) -> int:
	var best := -1
	var far := 90.0
	for i in Build.PLOTS.size():
		var d := s.world.camera.cam.unproject_position(_ground(Content.v2(Build.PLOTS[i].at), 0.4)).distance_to(p)
		if d < far:
			far = d
			best = i
	return best


## Кто под пальцем: {} если никого.
func who_at(p: Vector2) -> Dictionary:
	var best := {}
	var far := 60.0
	for id: int in rigs:
		var d := s.world.camera.cam.unproject_position((rigs[id] as HeroRig).position + Vector3(0, 0.35, 0)).distance_to(p)
		if d < far:
			far = d
			best = _heroes[id]
	return best


## Откуда смотреть на стройку: [точка, наклон в градусах, высота кадра]. Ведут: виден зал под крышей. Строят: виден весь двор
## справа от панели. Выходят: всё новое крупно.
func view() -> Array:
	match site.stage:
		"gather":
			return [_ground(Site.FIRE.lerp(Site.HALL, 0.55), 0.3), 21.0, 7.2]
		"build":
			return [_ground(Site.FIRE, 0.3) + Vector3(-5.5, 0, -0.6), 38.0, 12.8]
	if site.made.is_empty():
		return [_ground(Site.FIRE.lerp(Site.HALL, 0.55), 0.3), 21.0, 7.2]
	var low := Vector2(INF, INF)
	var high := -low
	for k in site.made:
		low = low.min(at(k))
		high = high.max(at(k))
	return [_ground((low + high) * 0.5, 0.7).lerp(_ground(Site.FIRE, 0.7), 0.25), 28.0, clampf(4.5 + maxf((high.x - low.x) * 0.5, high.y - low.y), 6.0, 11.0)]


func show_people(on: bool) -> void:
	for r: HeroRig in rigs.values():
		r.visible = on


# ---------- слова ----------
func _heard(f: Dictionary, o: Dictionary) -> void:
	_bubble(rigs[int(f.id)], o.mood, o.text, 0.62)
	f.cheer = 0.0 if o.act == "cheer" else -1.0


func _bubble(on: Node3D, mood: String, text: String, up: float) -> void:
	for b in _over.get_children():
		if b is SpeechBubble and b.on == on:
			b.queue_free()
	_over.add_child(SpeechBubble.new(on, mood, text, up, s.world.camera.cam))


# ---------- кадр ----------
func _process(dt: float) -> void:
	_clock += dt
	if site == null:
		return
	site.step(dt)
	for f in site.folk:
		_pose(f, dt)
	_fly(dt)


func _pose(f: Dictionary, dt: float) -> void:
	var r: HeroRig = rigs[int(f.id)]
	var v: Vector2 = f.v
	r.position = Vector3(f.pos.x, lerpf(r.position.y, _floor(f.pos), minf(1.0, dt * 10.0)), f.pos.y)
	r.rotation.y = f.face
	if v != Vector2.ZERO:
		f.walk += v.length() * dt * PI / Stride.length(v.length(), Vector2(0, 1), 1.0, r.gait.long)
	var g := HeroRig.rest(r.style)
	var busy: bool = f.do == "train" and site.stage == "free" and v == Vector2.ZERO
	if busy:   # отрабатывает удар раз в пару секунд
		f.lag = fmod(float(f.lag) + dt, 6.6)
		var k := fmod(f.lag, 2.2)
		g = r.clip({"bow": "shoot", "staff": "cast", "spear": "thrust"}.get(r.style, "chop" if f.lag < 2.2 else "slash"), k / 0.45) if k < 0.9 else HeroRig.guard(r.style)
	elif float(f.get("cheer", -1.0)) >= 0.0:
		f.cheer += dt
		g = r.clip("cheer", fmod(f.cheer, 0.8) / 0.4)
		if f.cheer > 1.6:
			f.cheer = -1.0
	r.gait.move(r, g, v, f.face, f.walk, false, dt)
	if v == Vector2.ZERO and not busy:
		r.gait.fidget(r, g)
	r.goal = g
	r.settle(dt)


func _fly(_dt: float) -> void:
	var p := Vector2(site.fairy.x, site.fairy.z)
	_fairy.position = Vector3(p.x, _floor(p) + site.fairy.y + 0.05 * sin(_clock * 2.3), p.y)
	var turn := atan2(site.fairy_v.x, site.fairy_v.y) if site.fairy_v.length() > 0.25 else 0.0
	_fairy.rotation.y = lerp_angle(_fairy.rotation.y, turn, 0.1)
	_fairy.rotation.x = minf(0.5, site.fairy_v.length() * 0.18)
	var flap := 0.55 * sin(_clock * 26.0)
	_wings[0].rotation.y = 0.45 + flap
	_wings[1].rotation.y = -0.45 - flap
	_trail.position = _fairy.position + Vector3(0, 0.1, 0)
