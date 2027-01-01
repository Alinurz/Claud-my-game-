class_name SortieFoe
extends RefCounted
## Враги: высадка и её замысел, кого бить, когда ждать своих, окружать и отходить.
## Состояние вылазки лежит в Sortie (so), здесь только правила.


static var K: Dictionary = Content.mind.foe     ## замыслы, выбор цели, отход
static var TURNS: Dictionary = Content.combat.turns   ## очередь вокруг одного героя


## Где враг перелезет через край: по прямой от лагеря наружу. Далеко от края (или его нет) выходит на своём месте.
static func _brink(so: Sortie, p: Vector2) -> Vector2:
	var out := (p - so.camp).normalized()
	var edge := p
	while not so.data.rim.is_empty() and Geometry2D.is_point_in_polygon(edge, so.data.rim):
		edge += out * 0.15
		if edge.distance_to(p) > 7.0:
			return p
	return so.data.nearest_stand(edge - out * 0.6, so.data.height_at(edge - out * 0.6))


## Чёрный прилив выносит врагов: они лезут через край острова. На пробе оружия просто стоят напротив.
## guard: стоят на острове с самого начала и ждут, пока кто-нибудь подойдёт.
static func land(so: Sortie, side: String, list: Array, guard := false) -> void:
	var from := Content.v2(so.isle.sides[side])
	var at := Vector3.ZERO
	so._party += 1
	list = list.duplicate()
	var more := (so.level - 1) * float(Content.combat.extra)   # чем опаснее, тем многочисленнее и пестрее; дробь копится от высадки к высадке
	for k in 0 if so.trial else int(more * so._party) - int(more * (so._party - 1)):
		var extra: Array = Content.combat.reinforce
		list.append(extra[(so._party + k) % extra.size()])
	var plan := "rush" if guard else SortieFoe.scheme(so, list)
	var mid := so.data.nearest_stand(from.lerp(so.camp, 0.45), so.data.height_at(from.lerp(so.camp, 0.45)) + 0.1)
	for i in list.size():
		var c: String = list[i]
		var f := Body.new()
		so._id += 1
		f.id = so._id
		f.team = 1
		f.cls = c
		var foe: Dictionary = Content.foes[c]
		f.size = float(foe.size) * (1.15 if float(foe.size) < 1.25 else 1.07)   # на экране враг крупнее модели, великаны чуть меньше
		var k := (1.0 + Sortie.FORCE * (so.level - 1)) * so.ease_
		f.max_hp = float(foe.hp) * k
		f.hp = f.max_hp
		Scramble.arm(f, foe.look.weapon, foe.look.off, float(foe.dmg) * k)
		f.speed = float(foe.speed) * 1.05
		f.reach = foe.get("reach", f.reach)
		f.pocket = foe.get("stones", 0)
		f.mail = foe.mail
		f.mass = float(foe.mass)
		Stride.measure(f)
		f.radius = 0.2 * f.size
		f.pos = so.data.nearest_stand(from + Vector2((i % 3 - 1) * 0.7, (i / 3) * 0.7 - 0.5), so.data.height_at(from))
		if not so.trial and not guard:
			f.pos = _brink(so, f.pos)
			f.climb = float(K.climb) + 0.16 * i
		f.y = so.data.floor_at(f.pos, so.data.height_at(f.pos) + 0.3)
		f.face = atan2(so.camp.x - f.pos.x, so.camp.y - f.pos.y)
		f.spot = so.rng.randf() * TAU
		f.party = so._party
		f.craft = clampf(float(foe.craft) + Sortie.CRAFT * (so.level - 1) + so.rng.randf_range(-0.06, 0.1), 0.05, 0.95)
		f.wit = clampf((0.3 + 0.06 * (so.level - 1) + float(foe.wit) + 0.1 * sin(so._id * 2.4)) * HeroRules.k("wits"), 0.0, 1.0)
		f.nerve = so.rng.randf() + (1.0 if foe.get("big", false) else 0.0)
		if guard:
			f.y = so.data.floor_at(f.pos, so.data.height_at(from) + 0.3)
			f.air = false
			f.role = "guard"
			f.role_at = f.pos
			f.role_t = INF
		else:
			f.ear = so.camp
		SortieFoe.assign(so, f, plan, i, from, mid)
		f.think = i * 0.05
		f.show_t = so.rng.randf() * 5.0
		at = f.v3()
		so.foes.append(f)
	if guard:
		return
	so.event.emit("tide", at, side)
	so.event.emit("scheme", at, plan)
	for h in so.heroes:
		if h.up() and h.hero.weak == "water":
			Mind.scare(so, h, Content.people.weak.water.jolt)
	for h in so.heroes:   # рог слышно всем, но самих врагов ещё надо разглядеть
		h.ear = from


# ---------- враги ----------
## Замысел высадки. Чем опаснее место, тем реже прут напролом.
static func scheme(so: Sortie, list: Array) -> String:
	if list.size() < int(K.scheme.least) or so.rng.randf() > float(K.scheme.base) + float(K.scheme.level) * so.level:
		return "rush"
	var can := ["split", "bait"]
	if list.any(Content.foe.bind("wall")) and list.any(Content.foe.bind("archer")):
		can.append("wall")
	return can[so.rng.randi() % can.size()]


static func assign(so: Sortie, f: Body, plan: String, i: int, from: Vector2, mid: Vector2) -> void:
	if Content.foe(f.cls, "big"):
		return
	match plan:
		"split":   # половина заходит сбоку
			if i % 2 == 1:
				var side := (so.camp - from).normalized().orthogonal() * (float(K.scheme.flank) if so._party % 2 else -float(K.scheme.flank))
				f.role = "flank"
				f.role_at = so.data.nearest_stand(so.camp + side, so.data.height_at(so.camp + side) + 0.1)
				f.role_t = K.scheme.time.flank
		"bait":    # двое дразнят и отбегают, остальные ждут
			f.role = "bait" if i < 2 else "lurk"
			f.role_at = so.data.nearest_stand(mid + Vector2.from_angle(i * 1.7) * 0.9, so.data.height_at(mid) + 0.1)
			var bush := Sight.cover_near(so, f, mid, Sight.K.hide.near) if i >= 2 else Vector2.INF
			if bush != Vector2.INF:   # засада садится в кусты
				f.role_at = bush
				f.lair = bush
			f.role_t = K.scheme.time.bait
		"wall":    # щиты впереди, остальные за ними
			if not Content.foe(f.cls, "wall"):
				f.role = "behind"
				f.role_t = K.scheme.time.behind


## Замыслы врага: true, если он занят своим делом и в драку пока не лезет.
static func act_role(so: Sortie, b: Body, h: Body, dt: float) -> bool:
	b.role_t -= dt
	if b.role == "" or h == null and b.role not in ["raze", "flank"]:   # остальным замыслам нужен тот, кого видно
		return false
	var l := h.pos.distance_to(b.pos) if h else INF
	if b.role_t <= 0.0 or b.jolt_t < 0.5 and b.role != "back":
		b.role = ""
		return false
	match b.role:
		"raze":
			return Quest.raze(so, b, dt)
		"flank":
			if b.pos.distance_to(b.role_at) < 1.0 or l < 1.7:
				b.role = ""
				return false
			SortieMove.walk(so, b, b.role_at, dt, 1.2)
		"bait":
			if b.role_at != Vector2.INF and b.ran:   # отбегает к засаде
				if b.pos.distance_to(b.role_at) > 0.9:
					SortieMove.walk(so, b, b.role_at, dt, 1.25)
					return true
				b.ran = false
				if l < 4.5:
					b.role = ""
				return true
			if l < 2.3:
				b.ran = true
				so.event.emit("jeer", b.v3(), b)
				return true
			SortieMove.walk(so, b, h.pos, dt, 1.1)
		"lurk":
			if l < float(Sight.K.hide.spring) * 1.7 or so.foes.any(func(f: Body) -> bool: return f.party == b.party and f != b and f.role == "" and f.jolt_t < 1.0):
				for f in so.foes:   # все разом
					if f.party == b.party:
						f.role = ""
				return false
			Sight.seek(so, b, dt)
		"behind":
			var s: Body = null
			for f in so.foes:
				if not f.dead and Content.foe(f.cls, "wall") and f.party == b.party and (s == null or f.pos.distance_to(b.pos) < s.pos.distance_to(b.pos)):
					s = f
			if s == null or l < 2.4 or s.foe and s.pos.distance_to(s.foe.pos) < 1.4 or Content.foe(b.cls, "archer") and l < 5.5:
				b.role = ""
				return false
			SortieMove.walk(so, b, s.pos - (h.pos - s.pos).normalized() * 0.9 + Vector2.from_angle(b.spot) * 0.3, dt, 1.0)
		"back":   # ранен или остался один: отходит к своим
			var o := SortieFoe.comrade(so, b)
			var to: Vector2 = o.pos + (o.pos - h.pos).normalized() * 0.9 if o else b.pos + (b.pos - h.pos).normalized() * 2.0
			if l > 4.5 and (o == null or o.pos.distance_to(b.pos) < 1.4):
				SortieMove.turn(b, h.pos, dt)
				Stride.stand(so, b, dt)
				return true
			SortieMove.walk(so, b, so.data.nearest_stand(to, b.y), dt, 1.2)
	return true


static func comrade(so: Sortie, b: Body) -> Body:
	var best: Body = null
	for f in so.foes:
		if f != b and not f.dead and f.role != "back" and (best == null or f.pos.distance_squared_to(b.pos) < best.pos.distance_squared_to(b.pos)):
			best = f
	return best


static func think(so: Sortie, b: Body) -> void:
	# раненый и нестойкий один раз отходит к своим, одиночка ждёт подмоги
	if b.role == "" and not b.ran and b.mass < 4.0:
		var o := SortieFoe.comrade(so, b)
		var weak := b.hp < b.max_hp * float(K.retreat.hp) and b.nerve < float(K.retreat.nerve)
		var alone := b.nerve < float(K.retreat.alone) + float(K.retreat.level) * so.level and o != null and o.pos.distance_to(b.pos) > float(K.retreat.mates) and so.count(so.heroes, b.pos, K.retreat.foes) >= 2
		if weak or alone:
			b.ran = true
			b.role = "back"
			b.role_t = K.scheme.time.back
			so.event.emit("fled", b.v3(), b)
	var w: Dictionary = K.target
	var best: Body = null
	var best_v := -INF
	for h in so.heroes:
		if h.dead or h.aboard or h.carrier or h.board > 0.0 or not Sight.sees(so, b, h):
			continue
		var d := h.pos.distance_to(b.pos)
		var v := -d + (float(w.same) if h == b.foe else 0.0)
		if h.down:
			# лежачего добивают, только если рядом никто не держит оборону
			if so.count(so.heroes.filter(func(q: Body) -> bool: return q.up()), h.pos, w.guard) > 0:
				continue
			v -= float(w.down)
		if h.carried:
			v += float(w.carries)
		if Content.foe(b.cls, "stalker") and Content.job(h.trade, "prey"):
			v += float(w.prey)
		v -= float(w.busy) * SortieFoe.attackers(so, h, b)
		# умелый враг ищет слабое место: раненого, отставшего, стоящего спиной
		v += b.craft * (float(w.hurt) * (1.0 - h.hp / h.max_hp) + (float(w.lone) if so.count(so.heroes, h.pos, w.apart) <= 1 else 0.0) + (float(w.turned) if h.foe and h.foe != b else 0.0))
		if v > best_v:
			best_v = v
			best = h
		if Content.foe(b.cls, "archer"):   # стрелок с головой бьёт по раненым и по тем, кто лечит
			v += b.wit * (float(w.shot_hurt) * (1.0 - h.hp / h.max_hp) + (float(w.shot_support) if Content.job(h.trade, "support") else 0.0))
			if v > best_v:
				best_v = v
				best = h
	if best == null and b.foe:   # потерял из виду: пойдёт туда, где видел
		b.ear = b.known[b.foe.id][1] if b.known.has(b.foe.id) else b.pos
		b.seek_t = 0.0
		b.hunt_t = 0.0
	b.foe = best
	b.sneak = best != null and Content.foe(b.cls, "stalker") and Sight.unaware(so, best, b) and best.up()   # головорез подбирается со спины


## Ждёт отставших своих, чтобы навалиться вместе. Под стрелами не ждёт.
static func gather(so: Sortie, b: Body, h: Body, l: float, dt: float) -> bool:
	var w: Dictionary = K.gather
	if b.wit < float(w.wit) or l < float(w.near) or l > float(w.far) or b.wait_t > float(w.wait) or b.jolt_t < float(w.calm) or b.mass > 4.0:
		return false
	var late := 0
	var here := 0
	for f in so.foes:
		if f != b and not f.dead and f.party == b.party and f.role == "":
			var d := f.pos.distance_to(h.pos)
			late += 1 if d > l + float(w.behind) and d < float(w.reach) else 0
			here += 1 if d <= l + float(w.behind) else 0
	if late <= here:
		return false
	b.wait_t += dt
	SortieMove.turn(b, h.pos, dt)
	Stride.stand(so, b, dt)
	return true


static func attackers(so: Sortie, h: Body, but: Body) -> int:
	var n := 0
	for f in so.foes:
		if f != but and not f.dead and f.foe == h:
			n += 1
	return n


## Пора ли вступить в схватку: место свободно и никто из ждущих не стоит удобнее. sly: бьёт вторым, вне очереди.
static func my_turn(so: Sortie, b: Body, h: Body, l: float, sly := false) -> bool:
	if b.mass >= 4.0:   # громила очереди не ждёт
		return true
	var busy := 0
	for f in so.foes:
		if f == b or f.dead or f.foe != h or f.mass >= 4.0:
			continue
		if f.turn_t > 0.0:
			busy += 1
		elif not sly and f.cool <= 0.0 and f.ready() and f.pos.distance_to(h.pos) < l - 0.3:
			return false
	return busy < int(TURNS.at_once) + (1 if sly or Bind.on(h) or b.wit > float(TURNS.clever) else 0)


static func do_turn(so: Sortie, b: Body, dt: float) -> void:
	var h := b.foe
	if h and (h.dead or h.aboard):
		h = null
	if SortieFoe.act_role(so, b, h, dt):
		return
	if h == null:
		Sight.seek(so, b, dt)
		return
	var d := h.pos - b.pos
	var l := d.length()
	SortieMove.turn(b, h.pos, dt)
	if Content.foe(b.cls, "archer"):
		var w: Dictionary = K.archer
		if l <= float(w.near) and b.last_move == "shoot":   # тетиву ещё не натянул, но ударить луком это не мешает
			b.cool = minf(b.cool, 0.2)
		if l < float(w.far) and l > float(w.near) and so.sight(b, h):
			if b.cool <= 0.0:
				b.cool = float(w.pause) + so.rng.randf()
				b.last_move = "shoot"
				SortieStrike.begin(b, "shoot", float(Duel.MOVES.shoot.len) * Duel.tempo(b))
			elif l < float(w.back) + float(w.back_wit) * b.wit:   # отходит, а сообразительный ещё и за спины своих
				var o := SortieFoe.comrade(so, b) if b.wit > float(w.hide_wit) else null
				if o and not Content.foe(o.cls, "archer") and o.pos.distance_to(b.pos) < 6.0:
					SortieMove.walk(so, b, so.data.nearest_stand(o.pos + (o.pos - h.pos).normalized() * 1.6, b.y), dt, 1.0)
				else:
					SortieMove.body(so, b, -d.normalized() * b.speed * 0.6, dt)
			else:
				Stride.stand(so, b, dt)
			return
		if l > float(w.near):
			SortieMove.walk(so, b, h.pos, dt, 1.0)
			return
	var need := Duel.dare(b, h)
	if SortieFoe.gather(so, b, h, l, dt):
		return
	if l > 2.6 or SortieMove.apart_by_cliff(b, h):   # до стоящего на обрыве идут в обход, а не топчутся под ним
		SortieMove.walk(so, b, h.pos + Vector2.from_angle(b.spot) * 0.7, dt, 1.12)
		return
	# дерутся по очереди: один в схватке, остальные ходят кругом, пугают выпадами и ждут щели
	if b.turn_t > 0.0 and (b.turn_t <= dt * 1.5 or b.jolt_t < 0.3 and b.cool > 0.3):   # выдохся или получил: уступает место
		b.turn_t = 0.0
		b.cool = maxf(b.cool, float(TURNS.rest))
	if b.turn_t <= 0.0 and b.cool <= 0.0 and SortieFoe.my_turn(so, b, h, l):
		b.turn_t = TURNS.bout
	elif b.turn_t <= 0.0 and l < 2.0 and b.act == "" and b.wit > 0.15 and Duel.open(h, b.pos) and so.rng.randf() < dt * float(TURNS.sly) * b.wit and SortieFoe.my_turn(so, b, h, l, true):
		b.turn_t = 0.9   # поймал на ошибке: бьёт вне очереди
		b.cool = 0.0
	if b.turn_t > 0.0 or h.down:
		if l < need and b.cool <= 0.0:
			Duel.strike(so, b, h, Duel.choose(so, b, h, l), so.rng.randf_range(0.3, 1.1) * (1.15 - 0.5 * b.craft))
			b.turn_t = maxf(b.turn_t, b.act_len)
			return
		if b.cool <= 0.0 and l > 1.2 and l < 2.0 and b.mass < 4.0 and absf(h.y - b.y) < 0.3 and not h.down and so.rng.randf() < dt * SortieHero.daring(b):
			Duel.strike(so, b, h, "leap" if Content.foe(b.cls, "stalker") else "tackle", 0.8)
			b.turn_t = maxf(b.turn_t, b.act_len)
			return
		if b.cool > 0.0 and l < float(Duel.ARMS[b.style].stand) + 0.15:   # между ударами держит дистанцию, а не стоит грудь в грудь
			SortieMove.body(so, b, Stride.push(b, (d.orthogonal() * (0.5 if b.id % 2 == 0 else -0.5) - d * 0.4).normalized() * b.speed * 0.45, dt), dt)
			return
		SortieMove.walk(so, b, h.pos, dt, 1.05)
		return
	# ударил и сразу назад, пока не ответили
	if b.wit > 0.2 and l < 1.15 and b.cool > 0.25 and b.breath > 0.35 and b.mass < 4.0 and h.foe == b and h.ready() and so.facing(h, b) and so.rng.randf() < dt * 3.0 * b.wit * (1.8 if Content.foe(b.cls, "stalker") else 1.0):
		SortieStrike.begin(b, "back", 0.42)
		b.run = -d.normalized() * 3.4
		b.breath -= 0.3
		return
	if h.ready() and l < 2.3 and b.mass < 4.0 and Flesh.armed(b) and so.rng.randf() < dt * float(TURNS.feint):
		SortieStrike.begin(b, "feint", 0.55)
		Duel.feint(so, h, b)
		return
	var ring := float(TURNS.ring) + 0.12 * (b.id % 4)
	var turn := 1.0 if b.id % 2 == 0 else -1.0
	var gap := Crew.squeeze(so.foes, b, h) if b.wit > 0.3 else 0.0
	if absf(gap) > 0.15:
		turn = -signf(gap) * 1.6
	elif b.craft > 0.25 and h.foe != b:   # пока герой занят другим, заходит за спину
		turn = signf(angle_difference(atan2(-d.x, -d.y), h.face + PI))
	var v := d.normalized() * clampf(l - ring, -0.8, 0.8) * 1.4 + d.orthogonal().normalized() * turn * float(TURNS.circle)
	SortieMove.body(so, b, Stride.push(b, v * b.speed * 0.6, dt), dt)
