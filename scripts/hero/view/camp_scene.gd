class_name CampScene
extends RefCounted
## Трёхмерная часть лагеря: пятёрка у костра, постройки, кто чем занят, камера-прогулка.
## Состояние экрана лежит в HeroesScreen (s).


## Пятёрка стоит у костра.
static func gather(s: HeroesScreen) -> void:
	for r in s._rigs:
		r.queue_free()
	s._rigs.clear()
	for f in s._folk:
		if not f.still:
			f.rig.queue_free()
	s._folk.clear()
	CampScene.raise_builds(s)
	var crew := s.store.crew()
	for i in crew.size():
		var h: Dictionary = crew[i]
		var r := HeroRig.create(h.look, HeroMaker.style(h))
		r.gait = Gait.of(Stride.manners(Content.trades[h.trade], h.traits), h.id)
		s.world.add_child(r)
		s.world.weather.add_surface(r.mat)
		var a := -1.2 + i * 0.62
		var p := HeroesScreen.CAMP + Vector2(sin(a), -cos(a)) * 1.3
		r.position = Vector3(p.x, s.world.data.height_at(p), p.y)
		r.rotation.y = -a * 0.55
		r.snap()
		s._rigs.append(r)
		s._folk.append({"h": h, "rig": r, "pos": p, "still": true})
	# остальные заняты своими делами вокруг костра
	var rest := s.store.list.filter(func(h: Dictionary) -> bool: return not s.store.team.has(h.id))
	for i in mini(rest.size(), 7):
		var h: Dictionary = rest[i]
		var r := HeroRig.create(h.look, HeroMaker.style(h))
		r.gait = Gait.of(Stride.manners(Content.trades[h.trade], h.traits), h.id)
		s.world.add_child(r)
		s.world.weather.add_surface(r.mat)
		var p := HeroesScreen.YARD + Vector2.from_angle(i * 1.3) * 0.55 if h.get("doing", {}).get("what", "") == "train" else CampScene.spot(s, i)
		r.position = Vector3(p.x, s.world.data.height_at(p), p.y)
		r.rotation.y = i * 1.9
		r.snap()
		s._folk.append({"h": h, "rig": r, "pos": p, "to": p, "wait": 1.5 + i, "walk": 0.0, "pace": s.rng.randf_range(0.42, 0.68), "still": false, "do": h.get("doing", {}).get("what", "")})
	s.aim()


## Построенное людьми стоит вокруг костра, чем выше ступень, тем больше.
static func raise_builds(s: HeroesScreen) -> void:
	for b in s._builds:
		b.queue_free()
	s._builds.clear()
	var spots := {"tents": [Vector2(-4.4, 0.4), 0.9], "kitchen": [Vector2(3.1, 2.8), -0.9], "hospital": [Vector2(-4.6, 3.0), 1.3], "yard": [Vector2(1.6, 1.4), -0.6]}
	for k: String in spots:
		var at := s.camp.routine.built(k)
		if at < 1:
			continue
		var m := MeshInstance3D.new()
		m.mesh = IslandView.mesh_of(Content.camp.builds[k].model)
		m.material_override = s.world.island.surface
		var p: Vector2 = spots[k][0]
		m.position = Vector3(p.x, s.world.data.height_at(p) - 0.02, p.y)
		m.rotation.y = spots[k][1]
		m.scale = Vector3.ONE * (0.55 + 0.15 * at)
		s.world.add_child(m)
		s._builds.append(m)


## Место для прогулки: вокруг костра, но не на пятёрке.
static func spot(s: HeroesScreen, i: int) -> Vector2:
	for t in 12:
		var p := HeroesScreen.CAMP + Vector2.from_angle(i * 0.9 + s.rng.randf() * TAU) * s.rng.randf_range(2.4, 5.5)
		var q := s.world.data.nearest_stand(p, s.world.data.height_at(HeroesScreen.CAMP) + 0.1)
		if q.distance_to(p) < 0.4 and absf(s.world.data.height_at(q) - s.world.data.height_at(HeroesScreen.CAMP)) < 0.4:
			return q
	return HeroesScreen.CAMP + Vector2(2.4, 1.0)


static func stroll(s: HeroesScreen, f: Dictionary, dt: float) -> void:
	var r: HeroRig = f.rig
	var d: Vector2 = f.to - f.pos
	var g := HeroRig.rest(r.style)
	var v := Vector2.ZERO
	if d.length() > 0.08:
		v = d.normalized() * minf(d.length() / maxf(dt, 0.001), f.pace)
		f.pos += v * dt
		f.walk += v.length() * dt * PI / Stride.length(v.length(), Vector2(0, 1), 1.0, r.gait.long)
		r.rotation.y = lerp_angle(r.rotation.y, atan2(d.x, d.y), dt * 5.0)
		r.position = Vector3(f.pos.x, lerpf(r.position.y, s.world.data.floor_at(f.pos, r.position.y + 0.3), minf(1.0, dt * 10.0)), f.pos.y)
	else:
		f.wait -= dt
		if f.wait <= 0.0:
			f.wait = s.rng.randf_range(4.0, 11.0)
			var to := CampScene.spot(s, s.rng.randi() % 7)
			if s.world.data.clear_line(f.pos, r.position.y, to):
				f.to = to
	if f.do == "train":   # отрабатывает удар раз в пару секунд и никуда не ходит
		f.wait = 9.0
		f.walk += dt
		var k := fmod(f.walk, 2.2)
		g = r.clip({"bow": "shoot", "staff": "cast", "spear": "thrust"}.get(r.style, "chop" if int(f.walk / 2.2) % 3 == 0 else "slash"), k / 0.45) if k < 0.9 else HeroRig.guard(r.style)
	r.gait.move(r, g, v, r.rotation.y, f.walk, false, dt)
	if v == Vector2.ZERO and f.do != "train":
		r.gait.fidget(r, g)
	r.goal = g
	r.settle(dt)
