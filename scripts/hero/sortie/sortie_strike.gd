class_name SortieStrike
extends RefCounted
## Удары, защита и снаряды: одинаково для своих и врагов. Числа ударов в assets/content/combat.json.
## Состояние вылазки лежит в Sortie (so), здесь только правила.


## Чем ударить. Не заученная серия, а то, что подсказывают место, страх и умение.
static func choose(so: Sortie, b: Body, f: Body, l: float) -> String:
	var crowd := so.count(so.foes if b.team == 0 else so.heroes, b.pos, 1.25)
	var near := l < b.radius + f.radius + 0.42
	var raw := 1.0 - b.craft
	var light := f.mass < 4.0
	if f.lying > 0.0:
		return "stomp" if near and so.rng.randf() < 0.55 else "chop" if b.style != "spear" else "thrust"
	var w := {}
	if b.team == 0:
		var list: Array = Sortie.COMBO[b.style]
		w[list[b.chain % list.size()]] = 3.0 * (0.45 + 0.55 * b.craft)
		if crowd >= 3 and b.breath > 0.45 and b.style in ["great", "dual"] and b.craft > 0.2:
			w["spin"] = 5.0
	elif Content.foe(b.cls, "big"):
		w = {"chop": 3.0, "slash": 1.4, "kick": 1.0, "stomp": 0.6}
	else:
		w = {"slash": 1.0, "thrust": 1.0, "back": 0.8, "chop": 0.5}
	w["flail"] = 2.6 * maxf(0.0, raw - 0.35) + 1.4 * b.fear
	if light:
		w["kick"] = w.get("kick", 0.0) + (0.9 if near else 0.25) + 0.5 * raw
		w["shove"] = (0.5 if near else 0.0) + (0.9 if crowd >= 2 else 0.0) * raw + (1.0 if f.guard_t > 0.0 else 0.0) + 0.8 * b.fear + (0.7 if b.style == "shield" else 0.0)
		w["trip"] = 1.1 * maxf(0.0, b.craft - 0.25)
		w["head"] = (0.9 if near else 0.0) * (1.4 if b.team == 0 and b.soul.wrath > 0.5 else 0.55)
		w["toss"] = (1.3 if near and f.mass <= b.mass * 1.05 else 0.0) * maxf(maxf(0.0, b.craft - 0.35), 0.5 if b.mass >= 1.5 else 0.0)
	if w.has(b.last_move):
		w[b.last_move] *= 0.3
	var sum := 0.0
	for k: String in w:
		sum += w[k]
	var x := so.rng.randf() * sum
	for k: String in w:
		x -= w[k]
		if x <= 0.0:
			b.last_move = k
			return k
	return "slash"


# ---------- действия ----------
static func begin(b: Body, what: String, len: float) -> void:
	b.act = what
	b.act_t = 0.0
	b.act_len = len
	b.struck = false
	b.side = 0.0


static func roll(so: Sortie, b: Body, to: Vector2, k := 1.0) -> void:
	SortieStrike.begin(b, "roll", 0.46)
	b.run = to.normalized() * 3.6 * k
	b.breath -= 0.22
	so.event.emit("roll", b.v3(), b)


static func act(so: Sortie, b: Body, dt: float) -> void:
	b.act_t += dt
	var k := b.act_t / b.act_len
	match b.act:
		"roll":
			SortieMove.body(so, b, b.run * (1.0 - k * 0.6), dt)
		"mend":
			if b.mend == null or not b.mend.down or b.mend.dead or b.pos.distance_to(b.mend.pos) > 1.0:
				b.act = ""
				return
			b.mend.bleed += dt  # пока перевязывают, кровь не уходит
			SortieMove.turn(b, b.mend.pos, dt)
			SortieMove.body(so, b, Vector2.ZERO, dt)
			if k >= 1.0:
				SortieHurt.revive(so, b, b.mend)
		"parry", "hurt", "cheer":
			SortieMove.body(so, b, Vector2.ZERO, dt)
		"hop", "stumble":   # отскочил или споткнулся на промахе
			SortieMove.body(so, b, b.run * maxf(0.0, 1.0 - k), dt)
		_:
			var m: Array = Sortie.MOVES.get(SortieStrike.clip_move(b.act), [1.0, 0.5, 0.0, 1.0, 0.0, 0.0, 1, 0.5])
			var at: float = m[1]
			if k < at:
				if b.foe and not b.foe.dead:
					SortieMove.turn(b, b.foe.pos, dt)
				var gap := 9.0 if b.foe == null else b.foe.pos.distance_to(b.pos) - b.foe.radius - b.radius
				var go := b.dir() * (float(m[2]) / (b.act_len * at)) if k > at * 0.45 and gap > 0.12 and b.style != "bow" else Vector2.ZERO
				SortieMove.body(so, b, go, dt)
			else:
				SortieMove.body(so, b, Vector2.ZERO, dt)
			if not b.struck and k >= at:
				b.struck = true
				SortieStrike.land_blow(so, b, m)
	if b.act_t >= b.act_len:
		b.act = ""
		b.think = minf(b.think, 0.05)


static func clip_move(a: String) -> String:
	return {"bonk": "left", "sweep": "slash"}.get(a, a)


## Какой клип показывать.
static func clip_of(b: Body) -> String:
	return {"bonk": "left", "sweep": "slash", "slam": "chop", "hop": "", "harpoon": "thrust", "fire": "cast", "heal": "cast", "roll": "", "mend": ""}.get(b.act, b.act)


static func land_blow(so: Sortie, b: Body, m: Array) -> void:
	match b.act:
		"shoot":
			SortieStrike.shoot(so, b, "arrow", 15.0, b.dmg)
			return
		"cast":
			SortieStrike.shoot(so, b, "spark", 8.0, b.dmg * (0.55 if Content.job(b.trade, "casts") else 1.0))
			return
		"fire":
			SortieStrike.shoot(so, b, "fire", 6.5, b.dmg)
			return
		"harpoon":
			SortieStrike.shoot(so, b, "harpoon", 13.0, b.dmg)
			return
		"heal":
			if b.mend and b.mend.up():
				var o := b.mend
				o.hp = minf(o.max_hp, o.hp + 26.0 + 4.0 * int(b.hero.level))
				o.fear = maxf(0.0, o.fear - 0.4)
				so.event.emit("heal", o.v3(), o)
				SortieHurt.bond(b, o, 0)
			b.mend = null
			return
	var foe_list := so.foes if b.team == 0 else so.heroes
	var most: int = m[6]
	var arc: float = m[7]
	var push: float = m[4]
	var lift: float = m[5]
	var mult: float = m[3]
	var r := b.reach
	if b.act == "bonk":
		mult = 1.0
		push = 2.0
	elif b.act == "sweep":
		most = 9
		arc = 1.7
		push = 5.0
		lift = 1.5
	elif b.act == "slam":
		r = 1.5
		so.event.emit("slam", b.v3(), b)
	elif b.act == "spin":
		so.event.emit("spin", b.v3(), b)
	if b.team == 1:
		var big := Content.foe(b.cls, "big")
		most = 3 if big else 1
		push *= 1.6 if big else 0.8
		lift = 2.2 if big else lift * 0.4
	if b.team == 1 and b.act in ["trip", "tackle", "toss", "leap"]:
		lift = m[5]
	# неумелый промахивается, а с размаху ещё и теряет равновесие
	var slip := 0.26 * (1.0 - b.craft) + 0.12 * minf(b.fear, 1.0)
	if b.team == 0 and b.foe and b.foe.lying > 0.0 or b.act in ["stomp", "slam", "spin"]:
		slip *= 0.3
	if so.rng.randf() < slip:
		so.event.emit("miss", b.v3(0.35), b)
		if b.act in ["chop", "flail", "tackle", "leap", "toss", "kick"] and so.rng.randf() < 0.55 * (1.2 - b.craft):
			SortieStrike.trip_over(so, b)
		return
	var hits := 0
	var list := foe_list.filter(func(o: Body) -> bool: return not o.dead and not o.aboard and absf(o.y - b.y) < 0.7 and o.pos.distance_to(b.pos) < r + o.radius + 0.22)
	list.sort_custom(func(p: Body, q: Body) -> bool: return (p == b.foe) or q != b.foe and p.pos.distance_squared_to(b.pos) < q.pos.distance_squared_to(b.pos))
	for o: Body in list:
		if hits >= most:
			break
		var to := o.pos - b.pos
		if absf(angle_difference(b.face, atan2(to.x, to.y))) > arc:
			continue
		if o.down and o != b.foe:
			continue
		hits += 1
		var pow := b.dmg * mult * so.rng.randf_range(0.85, 1.15) * (1.3 if b.rage > 0.0 else 1.0)
		var behind := absf(angle_difference(b.face, o.face)) < 1.0
		if behind and Content.job(b.trade, "backstab"):
			pow *= float(Content.trades[b.trade].backstab)
			so.event.emit("back", o.v3(), b)
		var way := to.normalized() * push
		if b.act == "toss":   # бросает через себя
			way = -way
			o.pos = so.data.nearest_stand(b.pos - to.normalized() * 0.1, b.y) if o.mass < 4.0 and o.guard_t <= 0.0 else o.pos
		SortieStrike.hit(so, b, o, pow, way, lift, b.act)
		if b.act == "head" and o.mass < 4.0 and not o.dead and not o.down:
			o.stun = maxf(o.stun, 0.7)
	if b.act == "tackle" and hits > 0 and b.craft < 0.45:
		b.lying = 0.4   # повалились оба
	if hits == 0:
		so.event.emit("miss", b.v3(0.35), b)
	elif hits >= 3 and b.team == 0:
		so.event.emit("many", b.v3(), b)


static func trip_over(so: Sortie, b: Body) -> void:
	SortieStrike.begin(b, "stumble", 0.6)
	b.run = b.dir() * 1.5
	if b.craft < 0.3 and so.rng.randf() < 0.3:
		b.act = ""
		b.lying = 0.55
	so.event.emit("stumble", b.v3(), b)


## Удар дошёл. Живой и готовый противник может отбить его или уйти перекатом.
static func hit(so: Sortie, a: Body, o: Body, pow: float, push: Vector2, lift: float, kind: String) -> void:
	if o.act == "roll" or o.act == "hop" and o.act_t < 0.32:
		so.event.emit("miss", o.v3(0.3), a)
		return
	var front := a == null or absf(angle_difference(o.face, atan2(a.pos.x - o.pos.x, a.pos.y - o.pos.y))) < 1.35
	if a and o.guard_t > 0.0 and kind in ["shove", "tackle", "trip", "toss"]:
		o.guard_t = 0.0   # защиту клинком толчок не замечает
		o.stun = maxf(o.stun, 0.35)
		o.act = ""
	if a and front and not o.down and o.lying <= 0.0 and o.stun <= 0.0 and o.guard_t > 0.0:
		# сталь о сталь: удар отбит, нападавший теряет равновесие
		o.breath -= 0.12
		o.push += push * 0.35 / o.mass
		so.event.emit("clash", (o.v3(0.42) + a.v3(0.42)) * 0.5, o)
		if a.mass < 5.0:
			a.stun = 0.55
			a.act = ""
			a.push -= push.normalized() * 1.6 / a.mass
		if o.team == 0 and o.act == "parry":
			o.act = ""
			o.cool = 0.0
			o.foe = a
			o.chain = 2 if o.style in ["great", "shield"] else o.chain  # ответ сразу, самым сильным ударом
		return
	if kind == "bonk" and o.mass < 5.0:
		o.stun = 2.2
		so.event.emit("bonk", o.v3(0.6), a)
	if o.team == 0:
		pow *= float(Content.trades[o.trade].get("armor", 1.0))
	o.flash = 1.0
	o.jolt = push * 0.12
	o.jolt_t = 0.0
	var at := o.v3(0.35)
	so.event.emit("hit", at, [a, o, pow > o.max_hp * 0.3 or lift > 1.0])
	SortieHurt.wound(so, o, a, pow, a.cls if a else "")
	var k := 1.0 / maxf(0.6, o.mass)
	o.push += push * k * (1.6 if o.dead else 1.0)
	if o.mass < 4.0 and (lift * k > 1.0 or o.dead and push.length() > 2.0):
		o.air = true
		o.vy = maxf(o.vy, (lift if lift > 0.0 else 1.6) * minf(k, 1.2) + (0.8 if o.dead else 0.0))
		if not o.dead and not o.down:
			o.lying = 0.75
			o.act = ""
	elif not o.dead and not o.down and o.mass < 4.0 and pow > o.max_hp * 0.12:
		if o.act == "" or o.act_t < o.act_len * 0.3 and so.rng.randf() < 0.5:
			o.act = ""
			o.stun = maxf(o.stun, 0.22)
	if a and a.team == 1 and o.team == 0 and not o.down and not o.dead and o.foe == null and o.ordered != "go":
		o.foe = a


## Видит замах и отвечает: щит и клинок отбивают, ловкие перекатываются, неумелые отскакивают. Одинаково для своих и врагов.
static func warn(so: Sortie, b: Body, h: Body) -> void:
	if not h.up() or not h.ready() and h.act not in ["slash", "back", "left"] or h.carried or h.act_t > h.act_len * 0.3 and h.act != "" or h.mass > 4.0:
		return
	var see := absf(angle_difference(h.face, atan2(b.pos.x - h.pos.x, b.pos.y - h.pos.y))) < 1.5
	var skill := 0.38 + 0.5 * h.craft + float(h.soul.guard) if h.team == 0 else 0.04 + 0.5 * h.craft + 0.3 * h.wit
	skill *= (0.45 if not see else 1.0) * (1.0 - 0.3 * minf(h.fear, 1.0))
	skill *= clampf(h.breath * 1.4, 0.15, 1.0) * (0.75 if h.falls > 0 else 1.0)
	if h.team == 0 and so.zones.any(func(z: Dictionary) -> bool: return z.proven and z.how.get(h.id, "deaf") != "deaf" and z.pos.distance_to(h.pos) < z.r + 3.0):
		skill += 0.15   # предупреждён, значит готов
	if so.rng.randf() > skill:
		return
	var heavy := Content.foe(b.cls, "big")
	var agile: bool = Content.trades[h.trade].dodge > 0 if h.team == 0 else Content.foe(h.cls, "agile")
	if agile or heavy or h.style == "dual":
		var away := (h.pos - b.pos).normalized()
		var side := away.orthogonal() * (1.0 if so.rng.randf() < 0.5 else -1.0)
		var to := side + away * 0.35
		if is_nan(so.data.step(h.pos + to.normalized() * 0.9, h.y)):
			to = -side + away * 0.35
		var roll := heavy or so.rng.randf() < 0.25 + h.craft
		h.act = "wait"
		SortieStrike.begin(h, "roll" if roll else "hop", 0.46 if roll else 0.42)
		h.act_t = -maxf(0.0, b.act_len * 0.46 - 0.24)  # ждёт до последнего мига
		h.run = to.normalized() * 3.4 if roll else (away + side * 0.4).normalized() * 2.6
		h.breath -= 0.2 if h.team == 0 else 0.4
	else:
		SortieStrike.begin(h, "parry", b.act_len * 0.46 + 0.28)
		h.guard_t = h.act_len
		SortieMove.turn(h, b.pos, 1.0)
		h.foe = b
		if h.team == 1:
			h.breath -= 0.3


# ---------- снаряды ----------
static func shoot(so: Sortie, b: Body, kind: String, v: float, pow: float) -> void:
	var f := b.foe
	if f == null:
		return
	var from := b.v3(0.42) + Vector3(b.dir().x, 0, b.dir().y) * 0.3
	var lead := f.run * clampf(from.distance_to(f.v3()) / v, 0.0, 0.8) * 0.7
	var to := f.v3(0.32) + Vector3(lead.x, 0, lead.y)
	var miss := 0.12 if b.team == 0 else 0.5
	to += Vector3(so.rng.randf_range(-miss, miss), 0, so.rng.randf_range(-miss, miss))
	var t := maxf(0.08, from.distance_to(to) / v)
	var g := 5.0 if kind in ["arrow", "fire"] else 1.5
	so.shots.append({"kind": kind, "p": from, "v": (to - from) / t + Vector3(0, g * t * 0.5, 0), "g": g, "team": b.team, "by": b, "dmg": pow * so.rng.randf_range(0.9, 1.15), "t": 0.0})
	so.event.emit("shot_" + kind, from, b)


static func fly(so: Sortie, dt: float) -> void:
	for i in range(so.shots.size() - 1, -1, -1):
		var s := so.shots[i]
		s.t += dt
		s.v.y -= s.g * dt
		var was: Vector3 = s.p
		s.p += s.v * dt
		var p2 := Vector2(s.p.x, s.p.z)
		var hit: Body = null
		for o: Body in (so.foes if s.team == 0 else so.heroes):
			if o.dead or o.aboard or o.down or o.act in ["roll", "hop"]:
				continue
			if o.pos.distance_to(p2) < o.radius + 0.14 and s.p.y > o.y - 0.1 and s.p.y < o.y + 0.75 * o.size:
				hit = o
				break
		var ground := so.data.floor_at(p2, was.y)
		var over: bool = s.p.y < ground or s.p.y < 0.0 or so.data.walled(p2, s.p.y) or s.t > 4.0
		if hit == null and not over:
			continue
		so.shots.remove_at(i)
		var by: Body = s.by
		var to := Vector2(s.v.x, s.v.z).normalized()
		if s.kind == "fire":
			so.event.emit("blast", s.p, by)
			so.pyres.append({"pos": Vector3(s.p.x, maxf(ground, 0.0), s.p.z), "t": 3.0})
			for o in so.foes:
				var l := o.pos.distance_to(p2)
				if not o.dead and l < 1.45 and absf(o.y - s.p.y) < 1.2:
					SortieStrike.hit(so, by, o, s.dmg * (1.0 - l * 0.35), (o.pos - p2).normalized() * 3.6, 2.6, "fire")
					o.burn = 2.0
		elif hit:
			if hit.style == "shield" and hit.team == 1 and Content.foe(hit.cls, "wall") and s.kind == "arrow" and so.rng.randf() < 0.6:
				so.event.emit("block", s.p, hit)
				continue
			if hit.team == 0 and hit.style == "shield" and hit.ready() and so.rng.randf() < 0.55:
				so.event.emit("block", s.p, hit)
				continue
			SortieStrike.hit(so, null if by.dead else by, hit, s.dmg, to * 0.9, 0.0, s.kind)
			if s.kind == "harpoon" and not hit.dead:
				hit.push = (by.pos - hit.pos) * 3.4
				hit.stun = 1.1
				hit.act = ""
				by.foe = hit
				so.event.emit("pull", hit.v3(), by)
		else:
			so.event.emit("stuck", s.p, s)
