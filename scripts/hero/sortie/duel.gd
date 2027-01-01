class_name Duel
extends RefCounted
## Поединок: удар выбирают по тому, что делает противник, на чужой замах отвечают, за ошибку наказывают.
## Правила одни для своих и врагов и для любого оружия. Все числа в assets/content/combat.json:
## moves: удары, arms: чем отвечает оружие и когда какой удар хорош, answers: сколько дыхания стоит ответ.

static var MOVES: Dictionary = Content.combat.moves
static var ARMS: Dictionary = Content.combat.arms
static var COST: Dictionary = Content.combat.answers
static var BIND: Dictionary = Content.combat.bind   ## сколько клинки остаются сцеплены
const LEAD := 0.24            ## за столько до попадания начинают уходить: раньше ударят вдогонку
const DOWN_AT := 0.96         ## до этой доли движения боец ещё не вернул стойку


## Докуда достаёт оружие, если стоять на месте.
static func span(b: Body, f: Body) -> float:
	return b.reach + f.radius + 0.18


## С какого расстояния начинает удар: новичок на глаз ошибается и бьёт издалека, поэтому чаще мажет.
static func dare(b: Body, f: Body) -> float:
	return span(b, f) + lerpf(0.72, 0.18, b.craft)


static func facing(b: Body, p: Vector2, wide := 1.35) -> bool:
	return absf(angle_difference(b.face, atan2(p.x - b.pos.x, p.y - b.pos.y))) < wide


## Замахнулся, но ещё не ударил.
static func winding(b: Body) -> bool:
	return b.act != "" and not b.struck and MOVES.has(b.act)


## Такт движения для глаз: 1 приходится точно на попадание, 2 на возврат в стойку.
static func beat(b: Body) -> float:
	var k := clampf(b.act_t / b.act_len, 0.0, 1.0)
	var at: float = MOVES[b.act].at if MOVES.has(b.act) else 0.5
	return k / at if k < at else 1.0 + (k - at) / (1.0 - at)


## Открыт: провалился за своим ударом, оглушён, лежит или стоит спиной.
static func open(b: Body, from: Vector2) -> bool:
	return Bind.on(b) and b.tied.pos != from or b.stun > 0.1 or b.lying > 0.0 or b.act in ["recoil", "stumble"] or b.act != "" and b.struck and MOVES.has(b.act) and b.act_t < b.act_len * DOWN_AT or not facing(b, from, 1.9)


## Прикрыт щитом с этой стороны.
static func covered(b: Body, from: Vector2) -> bool:
	return facing(b, from) and (b.guard_t > 0.0 or Flesh.shielded(b) and b.ready())


## Что бросается в глаза перед ударом. По этим словам таблица arms оценивает удары.
static func facts(so: Sortie, b: Body, f: Body, l: float) -> Array[String]:
	var out: Array[String] = ["base"]
	if f.lying > 0.0:
		out.append("down")
	elif open(f, b.pos) or Sight.unaware(so, f, b):
		out.append("open")
	elif covered(f, b.pos):
		out.append("covered")
	else:
		out.append("plain")
	if f.mail.size() >= 2:
		out.append("plate")
	if b.turned > 0.0:
		out.append("turned")
	if winding(f):
		out.append("early")
	if l < b.radius + f.radius + 0.42:
		out.append("close")
	var around := so.count(so.foes if b.team == 0 else so.heroes, b.pos, 1.5)
	if around >= 2:
		out.append("crowd")
	if around >= 3:
		out.append("swarm")
	if f.mass >= 4.0:
		out.append("big")
	if b.fear > 0.6:
		out.append("fear")
	if b.rage > 0.0:
		out.append("rage")
	if b.craft < 0.3:
		out.append("raw")
	elif b.craft > 0.4:
		out.append("skilled")
	return out


## Лучший удар для этого мгновения. Неумелый ошибается в выборе, умелый почти нет.
static func choose(so: Sortie, b: Body, f: Body, l: float) -> String:
	var see := facts(so, b, f, l)
	var list: Dictionary = ARMS[b.style].moves
	var best := ""
	var hands := Flesh.armed(b)
	var top := -INF
	for n: String in list:
		var m: Dictionary = MOVES[n]
		if m.has("light") and (f.mass >= 4.0 or n == "toss" and f.mass > b.mass * 1.05) or b.breath < float(m.get("breath", 0.0)):
			continue
		if not hands and not m.has("free") or m.has("with") and not b.tool in m["with"] or m.has("needs") and not Flesh.shielded(b):
			continue
		var v := so.rng.randf() * (0.7 + 1.8 * (1.0 - b.craft)) - (0.9 if n == b.last_move else 0.0)
		for w in see:
			v += float(list[n].get(w, 0.0))
		if v > top:
			top = v
			best = n
	return best


## Быстрота движений: умение, ярость, раны, нрав врага.
static func tempo(b: Body) -> float:
	return lerpf(1.16, 0.92, b.craft) * Flesh.slack(b) * (0.85 if b.rage > 0.0 else 1.0) * (1.2 if b.falls > 0 else 1.0) * (float(Content.foes[b.cls].get("tempo", 1.0)) if b.team == 1 else 1.0)


## Бьёт. pause: сколько передохнёт после удара.
static func strike(so: Sortie, b: Body, f: Body, n: String, pause: float) -> void:
	if Bind.snatch(so, b, f):
		return
	var m: Dictionary = MOVES[n]
	SortieStrike.begin(b, n, float(m.len) * tempo(b))
	b.last_move = n
	b.edge = Sight.surprise(so, f, b)
	b.aim = Flesh.aim(so, b, f, m)
	b.breath -= float(m.get("breath", 0.0))
	b.cool = b.act_len + pause
	answer(so, b, f)


## Продолжает размах следующим ударом: клинок уже разогнан. Начинающему хватает умения на один.
static func follow(so: Sortie, b: Body) -> bool:
	var n := b.then
	b.then = ""
	var f := b.foe
	if n == "" or not Flesh.armed(b) and not MOVES[n].has("free") or f == null or f.dead or f.down or b.chain >= 1 + int(b.craft * 2.6) or b.breath < 0.2 or f.pos.distance_to(b.pos) > span(b, f) + float(MOVES[n].step):
		b.chain = 0
		return false
	b.chain += 1
	strike(so, b, f, n, maxf(0.0, b.cool - (b.act_len - b.act_t)))
	return true


## За сколько секунд человек замечает угрозу и решает, что делать.
static func react(so: Sortie, h: Body, from: Vector2) -> float:
	var t := lerpf(Content.combat.react[0], Content.combat.react[1], h.craft) + so.rng.randf() * float(Content.combat.react[2])
	t *= 1.0 + 0.35 * minf(h.fear, 1.0) - (float(h.soul.guard) if h.team == 0 else 0.3 * h.wit)
	if h.team == 0 and so.zones.any(func(z: Dictionary) -> bool: return z.proven and z.how.get(h.id, "deaf") != "deaf" and z.pos.distance_to(h.pos) < z.r + 3.0):
		t *= 0.75   # предупреждён, значит готов
	return t * (1.0 if facing(h, from, 1.5) else 2.2)


## Может ли сейчас ответить: на ногах и не занят собственным ударом. Умелый успевает бросить начатый замах и раньше возвращается в стойку.
static func able(h: Body) -> bool:
	return h.up() and h.stunt in ["", "pant"] and h.mass < 4.0 and h.carried == null and h.carrier == null and h.board <= 0.0 and not h.air and h.lying <= 0.0 and h.stun <= 0.1 and (h.act == "" or h.act == "absorb" or MOVES.has(h.act) and (h.act_t < h.act_len * (0.1 + 0.22 * h.craft) or h.struck and h.act_t > h.act_len * (0.85 - 0.25 * h.craft)))


## Противник замахнулся. Кто успел заметить, закрывается или уходит, остальные получают удар.
static func answer(so: Sortie, a: Body, h: Body) -> void:
	if Sight.unaware(so, h, a):
		return
	if h.guard_t > 0.0 and h.act in ["block", "parry"] and facing(h, a.pos):   # уже закрыт: держит стойку и против второго
		h.act_len = maxf(h.act_len, h.act_t + float(MOVES[a.act].at) * a.act_len + 0.12)
		h.guard_t = h.act_len - h.act_t
		return
	if not able(h):
		return
	var m: Dictionary = MOVES[a.act]
	var due := float(m.at) * a.act_len
	if react(so, h, a.pos) > due:
		return
	var how := pick(so, h, m.kind)
	h.aim = a.aim
	if a.mass >= 4.0 and how in ["block", "parry"]:   # громилу клинком и щитом не удержать
		how = "aside"
	respond(so, h, a.pos, how, due)


## Ложный выпад: неопытный верит и закрывается впустую, мастер не ведётся.
static func feint(so: Sortie, h: Body, a: Body) -> void:
	if able(h) and facing(h, a.pos) and so.rng.randf() < (1.0 - h.craft) * float(Content.combat.turns.flinch):
		respond(so, h, a.pos, pick(so, h, "cut"), 0.3)


## Летит стрела: щит навстречу или корпус в сторону.
static func answer_shot(so: Sortie, by: Body, h: Body, due: float) -> void:
	if not Sight.unaware(so, h, by) and able(h) and react(so, h, by.pos) < due:
		respond(so, h, by.pos, pick(so, h, "shot"), due)


## Чем ответит на такой удар: веса из таблицы arms. Безоружному остаётся отскочить.
static func pick(so: Sortie, h: Body, kind: String) -> String:
	var list: Dictionary = ARMS[h.style].answer[kind]
	var hands := Flesh.armed(h)
	var sum := 0.0
	for how: String in list:
		sum += float(list[how]) if can(h, how, hands) else 0.0
	var k := so.rng.randf() * sum
	for how: String in list:
		k -= float(list[how]) if can(h, how, hands) else 0.0
		if sum > 0.0 and k <= 0.0:
			return how
	return "back"


static func can(h: Body, how: String, hands: bool) -> bool:
	return not (how == "parry" and not hands or how == "block" and not Flesh.shielded(h))


static func respond(so: Sortie, h: Body, from: Vector2, how: String, due: float) -> void:
	var cost := float(COST[how]) * lerpf(1.2, 0.6, h.craft)   # умелый не тратит лишних сил
	if h.breath < cost + 0.05:
		return
	h.breath -= cost
	h.then = ""
	h.chain = 0
	if how in ["block", "parry"]:
		SortieStrike.begin(h, how, due + 0.26)
		h.guard_t = h.act_len
		h.face = atan2(from.x - h.pos.x, from.y - h.pos.y)
		return
	var away := (h.pos - from).normalized()
	var side := away.orthogonal() * (1.0 if so.rng.randf() < 0.5 else -1.0)
	var to: Vector2 = {"back": away, "aside": side + away * 0.25, "roll": side + away * 0.35, "lean": side}[how].normalized()
	if is_nan(so.data.step(h.pos + to * 0.8, h.y)):
		to = (away * 0.4 - side).normalized()
	SortieStrike.begin(h, how, {"back": 0.42, "aside": 0.42, "roll": 0.46, "lean": 0.44}[how])
	h.act_t = -maxf(0.0, due - LEAD)   # ждёт до последнего мига
	h.run = to * Flesh.pace(h) * float({"back": 4.2, "aside": 3.8, "roll": 3.4, "lean": 1.9}[how])


## Удар пришёлся в щит или клинок. Возвращает, выдержал ли.
static func hold(so: Sortie, a: Body, o: Body, m: Dictionary, push: Vector2) -> bool:
	var heavy: bool = m.kind == "chop" or a.mass >= 4.0
	o.breath -= (0.18 if o.style == "great" else 0.3) if heavy else 0.07
	o.push += push * (0.8 if heavy else 0.35) / o.mass
	so.event.emit("block" if Flesh.shielded(o) else "clash", (o.v3(0.42) + a.v3(0.42)) * 0.5, [a, o, heavy])
	if o.breath <= 0.0:   # руки опустились
		o.breath = 0.1
		o.guard_t = 0.0
		SortieStrike.begin(o, "recoil", 0.8)
		so.event.emit("broken", o.v3(0.4), o)
		if heavy and Scramble.slips(so, o, "broken"):
			Scramble.lose(so, o, "broken", push)
		return false
	if not m.has("bare") and Bind.meet(so, a, o, heavy):
		return true
	var parried := not Flesh.shielded(o)
	if parried and m.kind == "chop" and Scramble.TOOLS[o.tool].has("wood") and Scramble.slips(so, o, "snapped"):
		Scramble.lose(so, o, "snapped", push)
	elif parried and not heavy and not m.has("bare") and o.craft > a.craft + float(Scramble.LOSS.skill) and Flesh.armed(a) and Scramble.slips(so, a, "twisted"):
		Scramble.lose(so, a, "twisted", push.rotated(1.6))   # выкрутил клинок из рук
	SortieStrike.begin(o, "absorb", float(BIND.absorb_heavy if heavy else BIND.absorb))
	o.guard_t = 0.16
	o.turned = 0.7
	o.cool = minf(o.cool, 0.0)   # ответ сразу, пока тот открыт
	if o.foe == null or o.foe.pos.distance_to(o.pos) > 1.6:
		o.foe = a
	if not heavy:
		SortieStrike.begin(a, "recoil", float(BIND.recoil))
		a.push -= push.normalized() * 1.1 / a.mass
	a.then = ""
	return true
