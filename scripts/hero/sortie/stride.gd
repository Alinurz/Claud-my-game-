class_name Stride
extends RefCounted
## Как человек идёт: длина шага, разгон и торможение, прыжок через бревно, заминки в пути.
## Числа в assets/content/gait.json. Позы рисует Gait, здесь только то, что меняет место и время.

static var K: Dictionary = Content.gait.stride
static var F: Dictionary = Content.gait.force
static var S: Dictionary = Content.gait.stunts


## Манеры человека: of это его ремесло или вид врага, плюс каждая черта.
static func manners(of: Dictionary, traits: Array) -> Array[String]:
	var out: Array[String] = []
	for o: Dictionary in [of] + traits.map(func(t: String) -> Dictionary: return Content.traits[t]):
		if o.has("gait"):
			out.append(o.gait)
	return out


static func measure(b: Body) -> void:
	for m in manners(Content.foes[b.cls] if b.team == 1 else Content.trades[b.trade], b.hero.get("traits", [])):
		b.long += float(Content.gait.manners[m].get("long", 0.0))
		b.soft = b.soft or Content.gait.manners[m].has("soft")


## Длина одного шага. way: куда идёт относительно взгляда, x вбок, y вперёд.
static func length(speed: float, way: Vector2, size := 1.0, long := 1.0) -> float:
	var l := minf(float(K.base) + float(K.per) * speed / size, K.most)
	return l * size * long * lerpf(1.0, K.aside, absf(way.x)) * (1.0 if way.y > -0.3 else float(K.back))


## Куда движется тело относительно своего взгляда.
static func local(v: Vector2, face: float) -> Vector2:
	return Vector2(v.dot(Vector2(cos(face), -sin(face))), v.dot(Vector2(sin(face), cos(face))))


## Ноги переступают ровно на столько, сколько тело прошло: один шаг это PI.
static func tread(b: Body, v: Vector2, dt: float) -> void:
	var s := v.length()
	if s > 0.05:
		b.walk += s * dt * PI / length(s, local(v, b.face) / s, b.size, b.long)


## Разгон и торможение: тяжёлого труднее сдвинуть и труднее остановить.
static func push(b: Body, want: Vector2, dt: float) -> Vector2:
	var back := want.dot(b.run) < 0.0 and b.run.length() > float(S.vault.from)
	return b.run.move_toward(want, float(F.brake if back else F.gain) / maxf(1.0, pow(minf(b.mass, 2.5), F.heavy)) * dt)


## Останавливается: с бега не встают как вкопанные.
static func stand(so: Sortie, b: Body, dt: float) -> void:
	SortieMove.body(so, b, push(b, Vector2.ZERO, dt), dt)


static func begin(b: Body, what: String, len: float) -> void:
	b.stunt = what
	b.stunt_t = 0.0
	b.stunt_len = len


## true: тело занято, своих решений пока нет.
static func live(so: Sortie, b: Body, dt: float) -> bool:
	b.hurdle -= dt
	if b.stunt == "":
		return false
	if b.act != "" or b.held_by or b.carrier:
		b.stunt = ""
		return false
	b.stunt_t += dt
	match b.stunt:
		"vault":
			var left := b.stunt_len - b.stunt_t
			var go := b.stunt_to - b.pos
			b.pos = b.stunt_to if left <= 0.0 else b.pos + go * minf(1.0, dt / (left + dt))
			b.y = move_toward(b.y, so.data.floor_at(b.pos, b.y + 0.1), dt * 3.0)
			if left <= 0.0:
				so.event.emit("step", b.v3(), b)
				if so.rng.randf() < float(S.vault.chance) * clampf((float(S.vault.clumsy) - b.craft) / float(S.vault.clumsy), 0.0, 1.0):   # неуклюжий цепляется ногой
					begin(b, "trip", S.trip.len)
					return true
		"trip":
			SortieMove.body(so, b, b.run * exp(-dt * 2.5), dt)
		"teeter":
			SortieMove.body(so, b, b.run * exp(-dt * 9.0), dt)
		"pant":
			if b.breath > float(S.pant.till) and b.stunt_t > float(S.pant.least) or b.foe or Sight.nearest(so, b, b.pos, S.pant.calm):
				b.stunt = ""
				return false
			SortieMove.body(so, b, push(b, Vector2.ZERO, dt), dt)
	if b.stunt_t >= b.stunt_len:
		b.stunt = ""
	return true


## На бегу: перемахнуть через бревно или споткнуться. true, если шаг уже занят этим.
static func run(so: Sortie, b: Body, to: Vector2, dt: float) -> bool:
	var s := b.run.length()
	if b.carried or b.mass >= 4.0:
		return false
	if s > float(S.vault.from) and b.hurdle <= 0.0 and b.breath > float(S.vault.breath) and Flesh.bad(b, "leg_l") + Flesh.bad(b, "leg_r") < 0.3:
		var way := b.run / s
		var low := so.data.low_ahead(b.pos, way, S.vault.span)
		if not low.is_empty():
			b.hurdle = 0.5
			var o: Vector3 = low[0]
			var at := Vector2(o.x, o.y) + way * (o.z + b.radius + 0.14)
			at += (b.pos + way * (at - b.pos).dot(way) - at) * 0.7   # летит прямо, а не к середине бревна
			if to.distance_to(b.pos) > at.distance_to(b.pos) and so.data.push_out(at, b.radius * 0.8).distance_to(at) < 0.02 and absf(so.data.floor_at(at, b.y) - b.y) < 0.2 and so.data.can_stand(at, b.y) and not so.data.near_wall(at):
				begin(b, "vault", maxf(at.distance_to(b.pos) / maxf(s, 1.7), S.vault.len))
				b.stunt_to = at
				b.breath -= float(S.vault.breath)
				so.event.emit("vault", b.v3(), b)
				return true
	if s > float(S.trip.from):
		var t: Dictionary = S.trip
		var risk := float(t.raw) * (1.0 - b.craft) + float(t.base) + (float(t.fear) if b.fear > 0.6 else 0.0) + (float(t.tired) if b.breath < 0.2 else 0.0) + float(t.leg) * maxf(Flesh.bad(b, "leg_l"), Flesh.bad(b, "leg_r"))
		if so.rng.randf() < risk * dt:
			so.event.emit("trip", b.v3(), b)
			if so.rng.randf() < float(t.fall) * (1.0 - b.craft):
				b.lying = 0.5
			else:
				begin(b, "trip", t.len)
			return true
	return false


## Толкнули к обрыву, но не столкнули: машет руками на самом краю.
static func edge(so: Sortie, b: Body) -> void:
	var p := b.push.length()
	if b.stunt == "" and b.act == "" and p > float(S.teeter.least) and p <= float(S.teeter.most) and b.mass < 4.0 and so.data.floor_at(b.pos + b.push.normalized() * 0.5, b.y) < b.y - 0.5:
		begin(b, "teeter", float(S.teeter.len) * (1.3 - 0.6 * b.craft))
		b.face = atan2(b.push.x, b.push.y)
		so.event.emit("teeter", b.v3(), b)


## После рывка или драки, когда рядом никого, переводит дух, уперев руки в колени.
static func tired(so: Sortie, b: Body) -> bool:
	if b.breath > float(S.pant.breath) or b.foe or Sight.nearest(so, b, b.pos, S.pant.calm):
		return false
	begin(b, "pant", 6.0)
	return true
