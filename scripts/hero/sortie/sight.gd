class_name Sight
extends RefCounted
## Кто кого видит и слышит. Правила одни для своих и врагов, числа в assets/content/sight.json.
## Взгляд идёт вперёд и чуть в стороны, стены, обрывы и кусты его закрывают. Замечают не сразу: догадка b.hunch растёт от 0 до 1.
## Заметил: запомнил (b.known: номер -> [когда видел, где]) и крикнул своим. Потерял из виду: идёт туда, где видел или слышал (b.ear).

static var K: Dictionary = Content.sight


# ---------- что уже знает ----------
## Видит его сейчас или видел только что.
static func sees(so: Sortie, b: Body, o: Body) -> bool:
	return b.known.has(o.id) and so.time - float(b.known[o.id][0]) < float(K.hold)


## Никого не видит, даже если и насторожился.
static func calm(b: Body) -> bool:
	return b.alert < float(K.surprise.calm_at)


static func seen(so: Sortie, b: Body) -> Array[Body]:
	return (so.foes if b.team == 0 else so.heroes).filter(func(o: Body) -> bool: return not o.dead and sees(so, b, o))


## Ближний к месту p враг из тех, кого человек видит.
static func nearest(so: Sortie, b: Body, p: Vector2, r: float) -> Body:
	return so.nearest(seen(so, b), p, r)


## Враги, которых видит хоть кто-то из пятёрки. Стража, которая ещё ни о чём не знает, не в счёт: её обходят или подкрадываются.
static func spotted(so: Sortie) -> Array[Body]:
	return Quest.awake(so).filter(func(f: Body) -> bool: return so.heroes.any(func(h: Body) -> bool: return h.up() and sees(so, h, f)))


## Заметил ли кто-нибудь этого человека.
static func exposed(so: Sortie, b: Body) -> bool:
	return (so.foes if b.team == 0 else so.heroes).any(func(o: Body) -> bool: return not o.dead and not o.down and sees(so, o, b))


# ---------- взгляд и слух ----------
## Зовут раз в несколько шагов, перед решением.
static func look(so: Sortie, b: Body) -> void:
	var dt := minf(so.time - b.looked, 0.6)
	b.looked = so.time
	b.veil = veiled(so, b)
	_birds(so, b)
	var others := so.foes if b.team == 0 else so.heroes
	var top := 0.0
	for o in others:
		if o.dead or o.aboard or o.climb > 0.9:
			b.known.erase(o.id)
			b.hunch.erase(o.id)
			continue
		if so.trial:
			meet(so, b, o)
			continue
		var k := _hears(b, o) + _glance(so, b, o)
		var h: float = b.hunch.get(o.id, 0.0)
		h = clampf(h + (k if k > 0.0 else -float(K.fade)) * dt, 0.0, 1.0)
		b.hunch[o.id] = h
		if h >= 1.0 and k > 0.0:
			meet(so, b, o)
		elif h > float(K.doubt) and k > 0.0 and not sees(so, b, o):
			b.ear = o.pos
		top = maxf(top, 1.0 if sees(so, b, o) else minf(h, 0.95))
	_share(so, b)
	var was := b.alert
	b.alert = maxf(top, b.alert - float(K.fade) * dt)
	if was < float(K.doubt) and b.alert >= float(K.doubt) and b.alert < 1.0:
		so.event.emit("wonder", b.v3(), b)


## Запомнил врага. Кто увидел первым, кричит своим.
static func meet(so: Sortie, b: Body, o: Body) -> void:
	var first := not sees(so, b, o)
	var woke := b.alert < 1.0
	b.known[o.id] = [so.time, o.pos]
	b.hunch[o.id] = 1.0
	b.alert = 1.0
	if not first or so.trial:
		return
	b.think = minf(b.think, 0.1)
	var mates := so.heroes if b.team == 0 else so.foes
	if mates.any(func(m: Body) -> bool: return m != b and m.up() and sees(so, m, o)):
		return
	if b.team == 0:
		if calm_side(so, o):   # врага, который о них не знает, криком не будят
			so.say(b, "watch", "%s замечает врага и молчит" % b.hero.name)
		else:
			so.say(b, "alarm", "%s видит врага" % b.hero.name)
	elif woke:
		so.event.emit("spotted", b.v3(), b)
	var loud := b.team == 1 or not calm_side(so, o)
	for m in mates:
		if m != b and m.up() and m.pos.distance_to(b.pos) < float(K.noise.shout if loud else K.voice):
			m.known[o.id] = [so.time, o.pos]
			m.alert = 1.0
			if m.role == "guard":
				m.role = ""
	if b.role == "guard":
		b.role = ""


## Этот враг и его товарищи ещё никого из пятёрки не видят.
static func calm_side(so: Sortie, o: Body) -> bool:
	return not so.foes.any(func(f: Body) -> bool: return not f.dead and f.pos.distance_to(o.pos) < float(K.noise.shout) and so.heroes.any(func(h: Body) -> bool: return sees(so, f, h)))


## Шум в точке p: кто ещё никого не видит, насторожится и пойдёт проверить. but: чья сторона шумела, ей он не в диковинку.
static func noise(so: Sortie, p: Vector2, what: String, but := -1) -> void:
	var r := float(K.noise[what])
	for b: Body in so.foes + so.heroes:
		if b.team == but or b.dead or b.down or b.aboard or b.alert >= 1.0 or b.pos.distance_to(p) > r:
			continue
		b.ear = p
		if b.alert < float(K.doubt):
			so.event.emit("wonder", b.v3(), b)
		b.alert = maxf(b.alert, 0.7)


## Стража, которую ничто не тревожит: глядит вполглаза, недалеко и перед собой.
static func idle(b: Body) -> bool:
	return b.role == "guard" and b.alert < float(K.doubt)


static func reach(so: Sortie, b: Body) -> float:
	return float(K.far) * (float(K.dark) if so.dark() else 1.0) * (float(K.guard.far) if idle(b) else 1.0)


## Насколько заметен взгляду, в догадках за секунду.
static func _glance(so: Sortie, b: Body, o: Body) -> float:
	var bored := idle(b)
	var far := reach(so, b)
	var side := float(K.guard.side if bored else K.side)
	var d := o.pos.distance_to(b.pos)
	if d > far or o.veil > 0.0 and d > float(K.bush.near) * o.veil:
		return 0.0
	var to := o.pos - b.pos
	var turn := absf(angle_difference(b.face, atan2(to.x, to.y)))
	var warned := b.team == 0 and so.zones.any(func(z: Dictionary) -> bool: return z.how.get(b.id, "deaf") != "deaf" and o.pos.distance_to(z.pos) < z.r)
	if turn > side and not warned or not clear(so, b, o):
		return 0.0
	var k := float(K.rate) * (1.15 - d / far) * (1.0 if warned else remap(clampf(turn, K.front, side), K.front, side, 1.0, K.corner))
	var s := o.run.length()
	k *= float(K.guard.rate) if bored else 1.0
	k *= float(K.frozen if s < 0.2 else K.creeping) if o.sneak else float(K.still) if s < 0.2 else float(K.running) if s > 1.6 else 1.0
	return k * (float(K.busy) if b.foe and b.foe.pos.distance_to(b.pos) < 2.0 else float(K.wary) if b.alert > float(K.doubt) else 1.0)


## Слышно со всех сторон, даже через стену.
static func _hears(b: Body, o: Body) -> float:
	var r := loudness(o)
	var d := o.pos.distance_to(b.pos)
	return float(K.loud.rate) * (1.2 - d / r) if d < r else 0.0


## За сколько метров слышно этого человека.
static func loudness(o: Body) -> float:
	var s := o.run.length()
	var l: Dictionary = K.loud
	if Duel.MOVES.has(o.act) and not o.sneak:
		return l.fight
	var r := float(l.still if s < 0.2 else l.creep if o.sneak else l.run if s > 1.6 else l.walk)
	return r * sqrt(maxf(o.mass, 0.8)) * (1.0 + float(l.mail) * minf(o.mail.size(), 3.0) / 3.0) * (float(l.quiet) if o.soft else 1.0)


## Не мешает ли взгляду стена, дом или край обрыва.
static func clear(so: Sortie, a: Body, b: Body) -> bool:
	var n := ceili(a.pos.distance_to(b.pos) / 0.5)
	for i in range(1, n):
		var k := float(i) / n
		var p := a.pos.lerp(b.pos, k)
		var eye := lerpf(a.y, b.y, k) + 0.5
		if so.data.height_at(p) > eye or so.data.walled(p, eye):
			return false
	return true


## Скрыт ли кустом или чащей: 0 весь на виду, 1 не видно, пока не подойдут вплотную. Кто дерётся или бежит, себя выдаёт.
static func veiled(so: Sortie, b: Body) -> float:
	if b.act != "" or b.run.length() > 1.2 or so.data.cover_around(b.pos, b.y, K.bush.reach).is_empty() and not so.data.woods.has(so.data.cell_at(b.pos)):
		return 0.0
	return 1.0 if b.run.length() < 0.2 else float(K.bush.walk) / float(K.bush.near)


## Товарищи рядом показывают друг другу, кого видят.
static func _share(so: Sortie, b: Body) -> void:
	for m in so.heroes if b.team == 0 else so.foes:
		if m == b or not m.up() or m.pos.distance_to(b.pos) > float(K.voice):
			continue
		for id: int in m.known:
			if float(m.known[id][0]) > float(b.known.get(id, [-99.0])[0]) + 0.5:
				b.known[id] = (m.known[id] as Array).duplicate()
				if so.time - float(b.known[id][0]) < float(K.hold):
					b.alert = 1.0


## Из иных кустов с шумом вылетают птицы, если продираться бегом. Каждая стая один раз.
static func _birds(so: Sortie, b: Body) -> void:
	if b.run.length() < float(K.birds.from):
		return
	for i in so.data.cover_around(b.pos, b.y, K.birds.reach):
		if i % int(K.birds.every) == 0 and not so.flown.has(i) and Vector2(so.data.cover[i].x, so.data.cover[i].z).distance_to(so.camp) > float(K.birds.camp):
			so.flown[i] = true
			so.event.emit("birds", so.data.cover[i], b)
			noise(so, b.pos, "birds", b.team)


# ---------- что делает тот, кто никого не видит ----------
## Стража ходит вокруг поста и проверяет шум. Остальные ищут: идут на звук, потом по свежим следам.
static func seek(so: Sortie, b: Body, dt: float) -> void:
	if b.role == "lurk":   # засада сидит тихо
		if b.pos.distance_to(b.role_at) > 0.4:
			SortieMove.walk(so, b, b.role_at, dt, 1.0)
		else:
			_sweep(so, b, so.camp, dt)
		return
	if idle(b):
		_patrol(so, b, dt)
		return
	if b.ear == Vector2.INF:
		b.ear = _trail(so, b)
		b.seek_t = 0.0
	b.hunt_t += dt
	if b.role == "guard" and b.seek_t < float(K.check.wonder):   # сперва замер и прислушался
		b.seek_t += dt
		SortieMove.turn(b, b.ear, dt * 0.6)
		Stride.stand(so, b, dt)
	elif b.pos.distance_to(b.ear) > 0.9 and b.wedge < 1.6:
		SortieMove.walk(so, b, b.ear, dt, K.check.walk if b.role == "guard" else K.seek.walk)
	else:
		b.seek_t += dt
		_sweep(so, b, b.ear, dt)
		if b.seek_t > float(K.check.wonder) + float(K.check.look if b.role == "guard" else K.seek.look):
			b.ear = Vector2.INF
			b.seek_t = 0.0
			b.wedge = 0.0
			if b.role == "guard":   # показалось
				b.alert = 0.0
				b.hunch.clear()


static func _sweep(so: Sortie, b: Body, to: Vector2, dt: float) -> void:
	var a := (to - b.pos).angle() if to.distance_to(b.pos) > 1.0 else b.spot
	SortieMove.turn(b, b.pos + Vector2.from_angle(a + sin(so.time * float(K.check.sweep) + b.id) * float(K.check.arc)), dt * 0.35)
	Stride.stand(so, b, dt)


static func _patrol(so: Sortie, b: Body, dt: float) -> void:
	b.seek_t -= dt
	if b.goal == Vector2.INF or b.seek_t <= 0.0:
		b.seek_t = so.rng.randf_range(K.patrol.every[0], K.patrol.every[1])
		b.goal = so.data.nearest_stand(b.role_at + Vector2.from_angle(so.rng.randf() * TAU) * float(K.patrol.room) * so.rng.randf(), b.y + 0.1)
		if absf(so.data.height_at(b.goal) - b.y) > 0.4:
			b.goal = b.role_at
		b.spot = so.rng.randf() * TAU
	if b.pos.distance_to(b.goal) > 0.4:
		SortieMove.walk(so, b, b.goal, dt, K.patrol.walk)
	else:
		_sweep(so, b, b.pos, dt)


## Следующее место поиска: самый свежий след в округе, а если следов нет, лагерь пятёрки. Чем дольше ищет, тем дальше смотрит.
static func _trail(so: Sortie, b: Body) -> Vector2:
	var r := float(K.seek.near) + float(K.seek.grow) * b.hunt_t
	for i in range(so.tracks.size() - 1, -1, -1):
		var t: Array = so.tracks[i]
		if float(t[0]) > b.scent and (t[1] as Vector2).distance_to(b.pos) < r:
			b.scent = t[0]
			return t[1]
	return so.data.nearest_stand(so.camp + Vector2.from_angle(so.rng.randf() * TAU) * 1.5, so.data.height_at(so.camp) + 0.1)


## Люди оставляют следы. Кто ступает тихо, тот их не оставляет.
static func track(so: Sortie, b: Body) -> void:
	if b.team == 1 or b.soft or b.sneak or b.air or b.pos.distance_to(b.track_at) < float(K.seek.steps):
		return
	b.track_at = b.pos
	so.tracks.append([so.time, b.pos])
	if so.tracks.size() > int(K.seek.most) or so.time - float(so.tracks[0][0]) > float(K.seek.keep):
		so.tracks.pop_front()


# ---------- скрытность ----------
## Застал врасплох: тот, кого бьют, этого человека не видит.
static func unaware(so: Sortie, o: Body, by: Body) -> bool:
	return not so.trial and not o.down and so.time - float(o.known.get(by.id, [-INF])[0]) > float(K.forget)


## Во сколько раз больнее удар, которого не ждали.
static func surprise(so: Sortie, o: Body, by: Body) -> float:
	return 1.0 if not unaware(so, o, by) else float(K.surprise.calm if calm(o) else K.surprise.busy)


## Ближний к месту p куст, в котором ещё никто не прячется. INF, если такого нет.
static func cover_near(so: Sortie, b: Body, p: Vector2, r: float) -> Vector2:
	var best := Vector2.INF
	for c: Vector3 in so.data.cover:
		var at := Vector2(c.x, c.z)
		var d := at.distance_to(p)
		if d < r and absf(c.y - so.data.height_at(p)) < 0.6 and so.data.can_stand(at, c.y) and not (so.heroes if b.team == 0 else so.foes).any(func(m: Body) -> bool: return m != b and m.lair.distance_to(at) < 0.5):
			r = d
			best = at
	return best


## Кому засада по нраву: тихим, стрелкам и робким.
static func sly(b: Body) -> bool:
	return b.soft or b.style == "bow" or Content.job(b.trade, "prey") or float(b.soul.danger) > float(K.hide.shy)


## Крадётся ли: рядом враг, который о пятёрке не знает. Вспыльчивому и самоуверенному терпения хватает не до конца.
static func creeps(so: Sortie, b: Body, list: Array[Body]) -> bool:
	if b.rage > 0.0 or b.carried or list.is_empty():
		return false
	if (float(b.soul.wrath) > 0.5 or float(b.soul.big) > 1.0) and list.any(func(f: Body) -> bool: return f.pos.distance_to(b.pos) < float(K.hide.rash)):
		return false
	return list.all(func(f: Body) -> bool: return not so.heroes.any(func(h: Body) -> bool: return h.up() and sees(so, f, h)))


## Крался и попал под чужой взгляд: замирает, пока тот не отвернётся. Вплотную или если терпение кончилось, идёт дальше.
static func freezes(so: Sortie, b: Body, dt: float) -> bool:
	var eyed := b.wait_t < float(K.hide.patience) and seen(so, b).any(func(f: Body) -> bool: return float(f.hunch.get(b.id, 0.0)) > float(K.hide.freeze) and f.pos.distance_to(b.pos) > float(K.hide.close))
	b.wait_t = b.wait_t + dt if eyed else maxf(0.0, b.wait_t - dt * 0.5)
	return eyed


## Засесть в кусте, пока враг ищет: куда, INF если незачем или негде.
static func lair(so: Sortie, b: Body, near: Body, gap: float) -> Vector2:
	var told := b.ordered == "hide"
	if exposed(so, b) or near and gap < float(K.hide.spring) or not told and (near == null or near.role == "guard" or gap < float(K.hide.least) or not sly(b) or so.heroes.any(func(h: Body) -> bool: return h.foe != null)):   # сам прячется, только пока драка не началась
		b.lair = Vector2.INF
	elif told:
		b.lair = b.order_at
	elif b.lair == Vector2.INF:
		b.lair = cover_near(so, b, b.pos, K.hide.near)
	return b.lair


## Сидит в засаде и не шевелится.
static func lying_low(b: Body) -> bool:
	return b.veil >= 1.0 and (b.plan == "hide" or b.role == "lurk")
