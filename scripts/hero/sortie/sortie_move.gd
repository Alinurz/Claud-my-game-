class_name SortieMove
extends RefCounted
## Как тела ходят по острову: поворот, дорога, толчки, обрывы, теснота.
## Состояние вылазки лежит в Sortie (so), здесь только правила.

const EASE := 2.0             ## м/с: так быстро тело выталкивает из препятствия


# ---------- движение ----------
static func turn(b: Body, p: Vector2, dt: float) -> void:
	var d := p - b.pos
	if d.length_squared() > 0.0004:
		b.face = lerp_angle(b.face, atan2(d.x, d.y), 1.0 - exp(-dt * 11.0))


## Рядом только на карте: один на обрыве, другой под ним.
static func apart_by_cliff(a: Body, b: Body) -> bool:
	return absf(a.y - b.y) > 0.8 and not a.air and not b.air


static func walk(so: Sortie, b: Body, to: Vector2, dt: float, k: float) -> void:
	if b.wedge <= 2.2 and (b.pos.distance_to(b.wedge_at) > 0.35 or b.pos.distance_to(to) < 0.6):
		b.wedge_at = b.pos
		b.wedge = 0.0
	b.wedge += dt
	if b.wedge > 2.2 and Sortie.trails:   # зажат по-настоящему: выбирается к ближайшей дороге, не глядя на помехи
		var out := Sortie.trails.haven(b.pos, so.camp)
		b.pos = b.pos.move_toward(out, dt * 1.7)
		b.y = move_toward(b.y, so.data.floor_at(b.pos, maxf(b.y, so.data.height_at(b.pos)) + 0.3), dt * 4.0)
		b.run = (out - b.pos).normalized() * 1.7
		b.amp = 0.7
		Stride.tread(b, b.run, dt)
		SortieMove.turn(b, out, dt)
		if b.pos.distance_to(out) < 0.05:
			b.wedge = 0.0
			b.path_t = 0.0
		return
	b.path_t -= dt
	if b.path_to == Vector2.INF or b.path_to.distance_to(to) > 0.8 or b.path_t <= 0.0:
		b.path_to = to
		b.path_t = 0.7 + so.rng.randf() * 0.3
		b.path = SortieMove.route(so, b, to)
	while b.path.size() > 1 and b.pos.distance_to(b.path[0]) < 0.35:
		b.path.pop_front()
	var next: Vector2 = b.path[0] if not b.path.is_empty() else to
	if b.path.size() <= 1 and (b.path.is_empty() or b.path[0].distance_to(to) < 1.0):
		next = to
	var d := next - b.pos
	var fast := b.speed * Flesh.pace(b) * k * (float(Sight.K.creep) if b.sneak else 1.0) * (0.72 if b.falls > 0 else 1.0) * (0.6 if b.slow > 0.0 else 1.0)
	var v := d.normalized() * minf(fast, d.length() * 6.0)
	if Stride.run(so, b, to, dt):
		return
	if d.length() > 0.05 and (b.foe == null or b.foe.pos.distance_to(b.pos) > 1.8 or b.plan in ["flee", "carry", "save", "go"]) and (v.dot(b.run) >= 0.0 or b.run.length() < 0.8):   # с разбега сперва тормозит, потом разворачивается
		SortieMove.turn(b, next, dt)
	if b.skirt > 0.0:
		b.skirt -= dt
		v = v.rotated(1.25 * b.skirt_s)
	v = Stride.push(b, v, dt)
	var was := b.pos
	SortieMove.body(so, b, v, dt)
	# упёрся: обходит то с одной, то с другой стороны
	b.stall = b.stall + dt if b.pos.distance_to(was) < v.length() * dt * 0.25 and v.length() > 0.4 else maxf(0.0, b.stall - dt * 2.0)
	if b.stall > 0.25:
		b.stall = 0.0
		b.skirt = 0.45
		b.skirt_s = -b.skirt_s
		b.path_t = 0.0


static func route(so: Sortie, b: Body, to: Vector2) -> Array[Vector2]:
	var pts: Array[Vector2] = [to]
	if not so.data.clear_line(b.pos, b.y, to):
		if Sortie.trails == null or Sortie.trails.data != so.data:
			Sortie.trails = Trails.new(so.data)
		pts = Sortie.trails.path(b.pos, b.y, to, so.data.floor_at(to, so.data.height_at(to) + 0.2))
		if pts.is_empty() or pts[-1].distance_to(to) < 1.0:
			pts.append(to)
		# срезаем углы: идём сразу к самой дальней видимой точке
		while pts.size() > 1 and so.data.clear_line(b.pos, b.y, pts[1]):
			pts.pop_front()
	if b.team == 0 and b.plan not in ["save", "carry", "flee"]:
		for z in so.zones:
			if z.how.get(b.id, "") in ["shun", "watch"]:
				pts = _around(so, b, z, pts)
	return pts


## Осторожный огибает по дуге место, о котором предупредил Голос. Если сама цель внутри, идёт как шёл.
static func _around(so: Sortie, b: Body, z: Dictionary, pts: Array[Vector2]) -> Array[Vector2]:
	var mid: Vector2 = z.pos
	var r: float = z.r + 0.5
	if pts[-1].distance_to(mid) < r or b.pos.distance_to(mid) < z.r * 0.8:
		return pts
	var from := b.pos
	for i in pts.size():
		if Geometry2D.get_closest_point_to_segment(mid, from, pts[i]).distance_to(mid) < z.r:
			var last := i   # точка дороги уже за опасным местом
			while pts[last].distance_to(mid) < r:
				last += 1
			var turn_ := angle_difference((from - mid).angle(), (pts[last] - mid).angle())
			for all: float in [turn_, turn_ - signf(turn_) * TAU]:   # сперва короткой стороной
				var arc: Array[Vector2] = []
				var steps := ceili(absf(all) / 0.5)
				for k in range(1, steps):
					arc.append(so.data.nearest_stand(mid + Vector2.from_angle((from - mid).angle() + all * k / steps) * r, b.y))
				if arc.all(func(p: Vector2) -> bool: return p.distance_to(mid) > z.r and absf(p.distance_to(mid) - r) < 0.6):
					return pts.slice(0, i) + arc + pts.slice(last)
			return pts
		from = pts[i]
	return pts


## Двигает тело с учётом толчка, полёта, стен и обрывов.
static func body(so: Sortie, b: Body, v: Vector2, dt: float) -> void:
	b.run = v
	var all := v + b.push
	b.push *= exp(-dt * (1.6 if b.air else 6.5))
	if b.push.length_squared() < 0.0025:
		b.push = Vector2.ZERO
	if b.air:
		b.vy -= 9.0 * dt
		b.y += b.vy * dt
		var np := b.pos + all * dt
		var fl := so.data.floor_at(np, b.y + 0.2)
		if fl <= b.y + 0.25 and not so.data.near_wall(np):
			b.pos = np
		else:
			b.push *= 0.3
		var g := so.data.floor_at(b.pos, b.y + 0.2)
		if g < -0.2 and b.team == 0:   # своих волна выносит обратно на берег
			b.pos = so.data.nearest_stand(b.pos, 0.4)
			g = so.data.floor_at(b.pos, 0.6)
		if b.y <= g and b.vy <= 0.0:
			b.y = g
			b.air = false
			if b.vy < -5.0 and not b.dead:
				SortieHurt.wound(so, b, null, (-b.vy - 4.0) * 9.0, "обрыв")
			if b.lying > 0.0 or b.dead:
				so.event.emit("land", b.v3(), b)
			b.vy = 0.0
			b.push *= 0.45
		return
	if all.length_squared() > 0.00001:
		var p := so.data.push_out(b.pos + all * dt, b.radius * 0.8)
		var h := so.data.step(p, b.y)
		if is_nan(h):
			# скользит вдоль стены
			for q: Vector2 in [Vector2(p.x, b.pos.y), Vector2(b.pos.x, p.y)]:
				h = so.data.step(q, b.y)
				if not is_nan(h):
					p = q
					break
		if not is_nan(h):
			b.pos = b.pos.move_toward(p, all.length() * dt + EASE * dt)   # из куста или камня выбирается, а не перескакивает
			b.y = move_toward(b.y, h, dt * 3.0)
		elif b.push.length() > 2.5 and so.data.floor_at(b.pos + b.push.normalized() * 0.5, b.y) < b.y - 0.5:
			b.air = true   # столкнули с обрыва
			b.lying = maxf(b.lying, 0.8)
			b.vy = 1.2
		else:
			Stride.edge(so, b)
	var s := v.length()
	b.amp = lerpf(b.amp, clampf(s / 2.1, 0.0, 1.1), 1.0 - exp(-dt * 12.0))
	Stride.tread(b, all, dt)   # от толчка тоже переступает


static func apart(so: Sortie) -> void:
	var all: Array[Body] = []
	for b in so.heroes:
		if b.up() and b.board <= 0.0:
			all.append(b)
	for b in so.foes:
		if not b.dead:
			all.append(b)
	for i in all.size():
		var a := all[i]
		for j in range(i + 1, all.size()):
			var b := all[j]
			var d := b.pos - a.pos
			var need := (a.radius + b.radius) * 1.15
			var l2 := d.length_squared()
			if l2 >= need * need or absf(a.y - b.y) > 0.6 or a.act == "roll" or b.act == "roll":
				continue
			if a.team == b.team and a.team == 1:
				SortieMove.bowl(so, a, b)
				SortieMove.bowl(so, b, a)
			if a.air or b.air:   # летящий проходит над головами
				continue
			var l := sqrt(l2)
			var n := d / l if l > 0.01 else Vector2.from_angle(a.id)
			var w := b.mass / (a.mass + b.mass)
			for q: Array in [[a, -n * (need - l) * w * 0.5], [b, n * (need - l) * (1.0 - w) * 0.5]]:
				var p := so.data.push_out((q[0] as Body).pos + (q[1] as Vector2), 0.15)
				if not is_nan(so.data.step(p, (q[0] as Body).y)):
					q[0].pos = (q[0] as Body).pos.move_toward(p, (q[1] as Vector2).length() + EASE / 60.0)


## Отброшенный сбивает с ног того, в кого влетел.
static func bowl(so: Sortie, a: Body, b: Body) -> void:
	if a.air and a.push.length() > 2.4 and not b.air and b.lying <= 0.0 and b.mass < 3.0:
		b.lying = 0.55
		b.act = ""
		b.push += a.push * 0.4
		a.push *= 0.5
		so.event.emit("bowl", b.v3(), b)
