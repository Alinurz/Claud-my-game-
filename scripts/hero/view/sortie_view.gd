class_name SortieView
extends Node3D
## Рисует вылазку: героев на пружинном скелете, врагов, кровь, огонь, лодку и облачка разговоров.

signal shaken(k: float)

const LOOKS := 3                   ## разных лиц у каждого вида врагов
static var SHOT_COLORS := {"arrow": Look.color("trail_arrow"), "harpoon": Look.color("trail_harpoon"), "fire": Look.color("trail_fire"), "spark": Look.color("trail_spark")}

var so: Sortie
var world: World
var rigs: Dictionary = {}          ## Body -> HeroRig
var slow := 1.0                    ## замедление ярких мгновений
var chosen: Array = []             ## кого выбрал Голос
var _idle: Dictionary = {}         ## свободные тела врагов: вид -> [HeroRig]
var _rings: MultiMesh
var _arrows: MultiMesh
var _trails: MultiMesh
var _stuck: Array = []
var _fires: Array[CPUParticles3D] = []
var _arrow: MultiMesh
var _boat: Node3D
var _climbs := Climbs.new()
var fx := StrikeFx.new()           ## следы ударов, кровь, пыль
var _boat_k := 0.0
var _sail := 0.0
var _slow_t := 0.0
var _slow_gap := 0.0
var _clock := 0.0
var _uncover_t := 0.0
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
	for c: String in Content.foes:   # тела врагов готовятся заранее, чтобы высадка не дёргала картинку
		for i in LOOKS:
			_idle["%s%d" % [c, i]] = [_raider(c, i)]
	_rings = Draw.marks(self, 1.0, 0.9, 12, 0.3)
	add_child(fx)
	fx.setup(so.data)
	_arrows = Draw.multi(self, IslandView.mesh_of("arrow"), world.island.surface, 80)
	var streak := BoxMesh.new()
	streak.size = Vector3(0.022, 0.022, 0.6)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trails = Draw.multi(self, streak, sm, 40, true, false, false)
	var am := StandardMaterial3D.new()
	am.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	am.vertex_color_use_as_albedo = true
	am.cull_mode = BaseMaterial3D.CULL_DISABLED
	_arrow = Draw.multi(self, FxShapes.arrow_mesh(), am, 6, true, false, false)
	for i in 3:
		_fires.append(FxShapes.fire_node(self, 0.8))
	if not so.trial:
		var camp := FxShapes.fire_node(self, 0.55)
		camp.position = Vector3(so.camp.x, so.data.height_at(so.camp) + 0.12, so.camp.y)
		camp.emitting = true
		var glow := OmniLight3D.new()
		glow.light_color = Look.color("camp_glow")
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


# ---------- кадр ----------
func present(dt: float) -> void:
	_clock += dt
	_slow_gap -= dt
	_slow_t -= dt
	slow = lerpf(slow, 0.25 if _slow_t > 0.0 else 1.0, 1.0 - exp(-dt * 14.0))
	for b: Body in so.heroes:
		_hero(b, rigs[b], dt * slow)
	_foes(dt * slow)
	fx.present(dt * slow)
	_uncover_t -= dt
	if _uncover_t <= 0.0:
		_uncover_t = 0.15
		_uncover()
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


## Деревья, шатры и стены перед бойцами просвечивают.
func _uncover() -> void:
	var people := PackedVector3Array()
	for b: Body in so.heroes + so.foes:
		if not b.dead and not b.aboard:
			people.append(b.v3(0.35))
	world.island.uncover(world.camera.global_position, people)


func _hero(b: Body, r: HeroRig, dt: float) -> void:
	if b.dead and _graves.has(b):
		return
	var near := b.foe != null and not b.foe.dead and b.foe.pos.distance_to(b.pos) < 4.5
	var ready := near and b.plan != "flee" and b.carried == null
	var g := HeroRig.guard(r.style) if ready else HeroRig.rest(r.style)
	r.stiff = 240.0
	r.damp = 22.0
	var xf := Transform3D(Basis(Vector3.UP, b.face), Vector3(b.pos.x, b.y, b.pos.y))
	var clip := String(Duel.MOVES.get(b.act, {}).get("clip", b.act))
	var pale := clampf(1.0 - b.hp / b.max_hp, 0.0, 1.0)
	if b.dead and b.team == 1:
		g = _lying(g, r, b)
		xf = _fallen(b, g, r, xf)
	elif b.dead or b.down:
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
	elif clip != "" and b.act_t > 0.0 and r.has_clip(clip):
		g = r.clip(clip, Duel.beat(b))
		if b.act == "roll":
			var k := b.act_t / b.act_len
			xf.basis = Basis(Vector3.UP, atan2(b.run.x, b.run.y))
			xf = _spin(xf, TAU * (k * k * (3.0 - 2.0 * k)), 0.2)
		elif b.act in ["aside", "lean"] and b.run.dot(b.dir().orthogonal()) > 0.0:   # в другую сторону
			g[HeroRig.ROOT].x *= -1.0
			g[HeroRig.TURN].z *= -1.0
			g[HeroRig.PELV].z *= -1.0
			g[HeroRig.CHEST].z *= -1.0
			g[HeroRig.HEAD].z *= -1.0
		r.stiff = 1100.0
		r.damp = 52.0
	elif b.jolt_t < 0.4 and b.stun > 0.0:
		g = r.clip("hurt", clampf(b.jolt_t / 0.2, 0.0, 2.0))
		r.stiff = 600.0
		r.damp = 32.0
	else:
		if b.amp > 0.02:
			r.phase = b.walk
		r.gait(g, b.amp, ready, b.side)
		if b.plan == "flee" or b.falls > 0:
			g[HeroRig.CHEST] += Vector3(0.18, 0.0, 0.1)
		_bearing(b, g)
		if b.carried:
			g[HeroRig.HAND_L] = Vector3(0.14, 0.48, 0.04)
			g[HeroRig.CHEST] += Vector3(0.22, 0, -0.08)
		elif b.talk_t > 0.0 and b.amp < 0.1 and not ready:
			g[HeroRig.HAND_L] = Vector3(0.15, 0.33 + 0.06 * sin(_clock * 6.0 + b.id), 0.14)
			g[HeroRig.HEAD] += Vector3(0.08 * sin(_clock * 7.0 + b.id), 0, 0)
		if not near and (b.soul.get("danger", 0.0) as float) > 0.15 and b.fear > 0.3:
			g[HeroRig.HEAD] += Vector3(0, 0.6 * sin(_clock * 2.2), 0)
	# после раскрутки корпус не раскручивается обратно
	if r.pose[HeroRig.TURN].y - g[HeroRig.TURN].y > PI:
		r.pose[HeroRig.TURN].y -= TAU
	r.goal = g
	if _climbs.of.has(b):
		xf = _climbs.pose(b, r, xf, dt)
	if b.size != 1.0:
		xf.basis = xf.basis.scaled_local(Vector3.ONE * b.size)
	r.transform = xf
	r.mat.set_shader_parameter("flash", Vector3(0.75, 0.55, 0.5) * b.flash * 0.4)
	r.mat.set_shader_parameter("pale", 1.0 if b.dead else pale * 0.8 if b.down else maxf(0.0, pale - 0.4))
	r.mat.set_shader_parameter("rim", 1.6 if chosen.has(b) else 0.0)
	r.settle(dt)
	var m: Dictionary = Duel.MOVES.get(b.act, {})
	if m.get("kind", "") in ["cut", "stab", "chop"] and not m.has("bare"):
		var beat := Duel.beat(b)
		if beat > 0.72 and beat < 1.4:
			fx.sweep(b, r)
	if b.team == 0 and b.dead and b.dead_t > 5.0:
		_bury(b, r)


## Осанка по духу: испуганный сжался и дрожит, храбрый расправил плечи, разъярённый подался вперёд.
func _bearing(b: Body, g: PackedVector3Array) -> void:
	match b.spirit:
		"fear", "panic":
			var shake := Vector3(sin(_clock * 47.0 + b.id), cos(_clock * 53.0), 0) * (0.007 if b.spirit == "fear" else 0.012)
			g[HeroRig.ROOT].y -= 0.025
			g[HeroRig.CHEST].x += 0.2
			g[HeroRig.HEAD] += Vector3(-0.12, 0.25 * sin(_clock * 3.1 + b.id), 0)
			g[HeroRig.HAND_R] += shake
			g[HeroRig.HAND_L] += Vector3(-0.02, 0.04, -0.02) - shake
		"brave":
			g[HeroRig.CHEST].x -= 0.14
			g[HeroRig.HEAD].x -= 0.04
			g[HeroRig.HAND_R].y += 0.02
		"rage":
			g[HeroRig.CHEST].x += 0.16 + 0.05 * sin(_clock * 9.0)
			g[HeroRig.HEAD].x -= 0.1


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
	fx.puff(b.v3(0.2), "grave")


## Враг сделан из тех же костей, что и герой, поэтому замахивается рукой, а не всем телом.
func _raider(c: String, i: int) -> HeroRig:
	var r := HeroRig.create(HeroLook.foe(c, i), Content.foes[c].style)
	add_child(r)
	world.weather.add_surface(r.mat)
	r.visible = false
	return r


func _foes(dt: float) -> void:
	for b: Body in so.foes:
		if not rigs.has(b):
			var key := "%s%d" % [b.cls, b.id % LOOKS]
			var free: Array = _idle[key]
			var r: HeroRig = free.pop_back() if not free.is_empty() else _raider(b.cls, b.id % LOOKS)
			r.set_meta("key", key)
			r.visible = true
			r.goal = HeroRig.guard(r.style)
			r.snap()
			rigs[b] = r
		_hero(b, rigs[b], dt)
	for b: Body in rigs.keys():
		if b.team == 1 and not so.foes.has(b):
			var r: HeroRig = rigs[b]
			r.visible = false
			_idle[r.get_meta("key")].append(r)
			rigs.erase(b)
			_climbs.of.erase(b)


## Как падает убитый враг: навзничь, ничком, набок или с оборотом. Колени подгибаются раньше.
func _fallen(b: Body, g: PackedVector3Array, r: HeroRig, xf: Transform3D) -> Transform3D:
	var k := clampf(b.dead_t / 0.55, 0.0, 1.0)
	var fall := k * k * (3.0 - 2.0 * k)
	var way := b.way % 4
	if b.air:
		return _spin(xf, -minf(b.dead_t * 7.5, 9.0), 0.3)
	g[HeroRig.ROOT] = Vector3(0, -0.12 * sin(k * PI), 0)
	if k < 1.0:
		g[HeroRig.HEAD] = Vector3(-0.5 if way == 1 else 0.6, 0.3, 0)
		g[HeroRig.HAND_R] = Vector3(-0.27, 0.42, 0.06)
		g[HeroRig.HAND_L] = Vector3(0.27, 0.45, 0.04)
	var tilt := Basis(Vector3.RIGHT, -PI * 0.5 * fall)
	match way:
		1: tilt = Basis(Vector3.RIGHT, PI * 0.5 * fall)
		2: tilt = Basis(Vector3.UP, 1.2 * fall) * Basis(Vector3.BACK, PI * 0.5 * fall)
		3: tilt = Basis(Vector3.UP, 3.4 * fall) * Basis(Vector3.RIGHT, -PI * 0.5 * fall)
	r.stiff = 170.0
	r.damp = 15.0
	xf.basis = xf.basis * tilt
	xf.origin.y += (0.085 if way != 2 else 0.12) * b.size * fall - 0.5 * smoothstep(3.6, 4.5, b.dead_t)
	return xf


func _draw_marks() -> void:
	var n := 0
	for b: Body in so.heroes:
		if b.dead or b.aboard or b.board > 0.0:
			continue
		if chosen.has(b):
			Draw.mark(_rings, n, b.v3(0.04), 0.78 + 0.05 * sin(_clock * 5.0), Look.color("ring_chosen"))
			n += 1
			if b.ordered == "go" and n < 9:
				Draw.mark(_rings, n, Vector3(b.order_at.x, so.data.height_at(b.order_at) + 0.05, b.order_at.y), 0.5, Look.color("ring_order"))
				n += 1
		elif b.down:
			Draw.mark(_rings, n, b.v3(0.04), 0.95 + 0.1 * sin(_clock * 6.0), Look.color("ring_down"))
			n += 1
	for z in so.zones:
		if n < 12:
			Draw.mark(_rings, n, Vector3(z.pos.x, so.data.height_at(z.pos) + 0.06, z.pos.y), z.r * 2.0, Color(Look.color("ring_danger"), 0.32 * minf(1.0, z.t * 0.3)))
			n += 1
	_rings.visible_instance_count = n
	_draw_signs()


## Стрелка с неба: падает на место и растворяется.
func _draw_signs() -> void:
	var n := mini(so.signs.size(), 6)
	for i in n:
		var z: Dictionary = so.signs[i]
		var age: float = 3.5 - z.t
		var y := so.data.height_at(z.pos) + 0.75 + 3.0 * pow(maxf(0.0, 1.0 - age * 3.0), 2.0) + 0.09 * sin(_clock * 5.0)
		var k := minf(1.0, z.t * 1.5)
		_arrow.set_instance_transform(i, Transform3D(Basis(Vector3.UP, _clock * 2.0).scaled(Vector3.ONE * k), Vector3(z.pos.x, y, z.pos.y)))
		_arrow.set_instance_color(i, (Look.color("sign_danger") if z.kind in ["kill", "danger"] else Look.color("sign_save") if z.kind == "save" else Look.color("sign_go")).srgb_to_linear())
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
			fx.puff(s.p, "fire_trail")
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
	at.y = so.data.sea + 0.03 * sin(_clock * 1.4)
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
			fx.puff(at, "blood_heavy" if heavy else "blood", Vector3(to.x, 0.55, to.z))
			fx.bleed(o, to, heavy)
			Sfx.at("hit_heavy" if heavy else "hit", at)
			if rigs.has(o):
				rigs[o].vel[HeroRig.CHEST] += Vector3(-9.0, randf_range(-8, 8), randf_range(-5, 5))
			if heavy:
				shaken.emit(0.25)
		"block", "clash":
			fx.puff(at, "sparks", Vector3(0, 0.6, 0) + (who[1] as Body).v3().direction_to((who[0] as Body).v3()))
			Sfx.at(kind, at)
			if who[2]:
				fx.puff((who[1] as Body).v3(0.05), "land")
				shaken.emit(0.2)
		"broken":
			fx.puff(at, "clash")
			Sfx.at("hit_heavy", at)
		"miss":
			fx.missed(who)
			if Duel.MOVES[(who as Body).act].kind == "chop":   # тяжёлое ушло в землю
				fx.puff((who as Body).v3() + Vector3(sin(who.face), 0.1, cos(who.face)) * 0.7, "land")
		"kill":
			Sfx.at("kill", at)
		"many":
			_moment(0.35)
			shaken.emit(0.5)
			Sfx.at("many", at)
		"slam":
			fx.puff(at + Vector3(0, 0.1, 0), "slam")
			shaken.emit(0.7)
			Sfx.at("slam", at)
		"blast":
			fx.puff(at, "blast")
			fx.puff(at + Vector3(0, 0.2, 0), "blast_core")
			shaken.emit(0.45)
			Sfx.at("blast", at)
		"spirit":
			if not _bubbles.has(who):
				var u := RuneBubble.new()
				u.mood = who.spirit
				u.plain = true
				u.life = 2.0
				add_child(u)
				_bubbles[who] = u
		"stumble", "bowl":
			fx.puff(at + Vector3(0, 0.06, 0), "fall")
			Sfx.at("stumble", at)
		"jeer":
			Sfx.at("jeer", at)
		"roll", "land":
			fx.puff(at + Vector3(0, 0.06, 0), "land")
			if kind == "land":
				Sfx.at("land", at)
		"heal", "raise":
			fx.puff(at + Vector3(0, 0.35, 0), "heal")
		"stuck":
			if (who as Dictionary).kind == "arrow":
				_stuck.append([_along(at, who.v, 1.4)])
				if _stuck.size() > 36:
					_stuck.pop_front()
		"shot_arrow", "shot_harpoon":
			Sfx.at("shot", at)
		"down":
			_moment(0.7)
			Sfx.at("down", at)
			shaken.emit(0.4)
		"death":
			Sfx.at("death", at)
		"tide":
			_climbs.start(so, rigs)
			for i in 5:
				fx.puff(at + Vector3(randf_range(-1, 1), 0.1, randf_range(-1, 1)), "tide")
			Sfx.play("tide_splash")
			Sfx.play("tide_horn")
		"boat":
			Sfx.play("boat")


func _moment(sec: float) -> void:
	if _slow_gap <= 0.0:
		_slow_t = sec
		_slow_gap = 7.0


func _on_said(b: Body, mood: String, _gist: String) -> void:
	if _bubbles.has(b):
		_bubbles[b].queue_free()
	var u := RuneBubble.new()
	u.mood = mood
	u.seed_ = hash(_gist)
	add_child(u)
	_bubbles[b] = u


## Облачка рисуются поверх экрана: их место считает экран вылазки.
func bubbles() -> Dictionary:
	return _bubbles
