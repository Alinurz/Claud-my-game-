class_name Bind
extends RefCounted
## Сцепка: клинки упёрлись друг в друга, двое давят, и кто-то первым находит выход. Захват: один поймал руку или древко другого.
## Пока двое связаны, остальные видят обоих открытыми. Числа, выходы и слова: assets/content/combat.json, раздел tie.
## Ведёт пару один из двоих (lead), при захвате это тот, кто держит. Перевес grip_p у них всегда противоположный.

static var T: Dictionary = Content.combat.tie
const ACTS: Array[String] = ["bind", "grip", "pinned"]


static func on(b: Body) -> bool:
	return b.tied != null and b.act in ACTS


## Может ли связаться: на ногах, не великан и ничем другим не занят.
static func fit(b: Body) -> bool:
	return b.up() and not on(b) and b.mass < 4.0 and b.lying <= 0.0 and b.stun <= 0.1 and not b.air and b.held == null and b.held_by == null and b.carried == null and b.carrier == null and b.board <= 0.0


static func armed(b: Body) -> bool:
	return fit(b) and b.tool != "" and Flesh.armed(b)


## Левая рука свободна для захвата.
static func hand(b: Body) -> bool:
	return b.off == "" and "arm_l" not in b.lost and Flesh.bad(b, "arm_l") < 0.5


# ---------- начало ----------
## Клинок пришёлся в клинок или упёрся в щит. cross: оба били навстречу. true: оружие сцепилось.
static func meet(so: Sortie, a: Body, o: Body, heavy: bool, cross := false) -> bool:
	if not armed(a) or not armed(o) or absf(a.y - o.y) > 0.3 or a.pos.distance_to(o.pos) > float(T.near):
		return false
	if so.rng.randf() > float(T.cross if cross else T.start if o.act == "parry" else T.shield) * (float(T.heavy) if heavy else 1.0) * _dares(so, a) * _dares(so, o):
		return false
	_tie(a, o, "bind", "bind", (float(T.weight) if heavy and not cross else 0.0) + (a.craft - o.craft) * 0.3)
	so.event.emit("bind", (a.v3(0.42) + o.v3(0.42)) * 0.5, [a, o])
	return true


## Чужие под боком: чем умелее человек, тем реже даёт себя связать.
static func _dares(so: Sortie, b: Body) -> float:
	return maxf(0.0, 1.0 - float(T.wary) * b.craft * _others(so, b))


## Сколько врагов рядом, кроме того, с кем дерётся.
static func _others(so: Sortie, b: Body) -> int:
	return maxi(0, so.count(so.foes if b.team == 0 else so.heroes, b.pos, 1.9) - 1)


## Удар прошёл мимо, а противник рядом и с пустой рукой: ловит за кисть или за древко.
static func catch(so: Sortie, a: Body, o: Body) -> void:
	if o.act in ["aside", "lean"] and o.foe == a and armed(a) and fit(o) and hand(o) and a.pos.distance_to(o.pos) < float(T.near) and absf(a.y - o.y) < 0.3:
		if so.rng.randf() < float(T["catch"]) * o.craft + (float(T.empty) if o.tool == "" else 0.0):
			seize(so, o, a)


## Безоружному выгоднее всего отобрать чужое: лезет к руке с оружием, пока она не занесена.
static func snatch(so: Sortie, b: Body, f: Body) -> bool:
	if b.tool != "" or not fit(b) or not hand(b) or not armed(f) or Duel.winding(f) or f.guard_t > 0.0 or absf(b.y - f.y) > 0.3 or b.pos.distance_to(f.pos) > float(T.near):
		return false
	if so.rng.randf() > float(T.snatch) * (0.5 + b.craft):
		return false
	seize(so, b, f)
	return true


## a хватает o за руку с оружием.
static func seize(so: Sortie, a: Body, o: Body) -> void:
	_tie(a, o, "grip", "pinned", float(T.first) + (a.craft - o.craft) * 0.5)
	so.event.emit("gripped", o.v3(0.35), [a, o])
	if a.team == 0:
		so.say(a, "angry", String(T.words.shaft if o.style == "spear" else T.words.grip) % a.hero.name)


static func _tie(a: Body, o: Body, his: String, other: String, p: float) -> void:
	loose(a)
	loose(o)
	for q: Array in [[a, o, his, p], [o, a, other, -p]]:
		var b: Body = q[0]
		SortieStrike.begin(b, q[2], float(T.most) + 1.0)
		b.tied = q[1]
		b.foe = q[1]
		b.lead = b == a
		b.grip_p = q[3]
		b.grip_t = float(T.least)
		b.then = ""
		b.chain = 0


static func loose(b: Body) -> void:
	for q: Body in [b.tied, b]:
		if q and q.tied:
			if q.act in ACTS:
				q.act = ""
			q.tied = null


# ---------- ход ----------
static func live(so: Sortie, b: Body, dt: float) -> void:
	var f := b.tied
	if f == null or f.tied != b or not on(f) or f.pos.distance_to(b.pos) > 1.4 or absf(f.y - b.y) > 0.4:
		loose(b)
		b.act = ""
		return
	if b.lead:
		_sway(so, b, f, dt)
	b.turn_t = maxf(b.turn_t, 0.3)   # связан, значит и очередь его
	SortieMove.turn(b, f.pos, dt)
	var d := f.pos - b.pos
	var to := d.normalized()
	var v := to * ((d.length() - float(T.gap[b.act])) * 4.0 + b.grip_p * float(T.drive)) + to.orthogonal() * float(T.circle)
	SortieMove.body(so, b, v, dt)
	if b.lead and absf(b.grip_p) >= 1.0:
		_won(so, b if b.grip_p > 0.0 else f, f if b.grip_p > 0.0 else b)
		return
	b.grip_t -= dt
	if b.grip_t > 0.0:
		return
	b.grip_t = lerpf(T.pulse[0], T.pulse[1], b.craft) * so.rng.randf_range(0.8, 1.2)
	var way := "leave" if b.act_t > float(T.most) else _choose(so, b, f)
	if way == "press":
		so.event.emit("grind", (b.v3(0.42) + f.v3(0.42)) * 0.5, b)
	else:
		_go(so, b, f, way)


## Кто кого пересиливает: вес, дыхание, раны рук, тяжесть оружия. Усилие неровное, поэтому перевес гуляет.
static func _sway(so: Sortie, b: Body, f: Body, dt: float) -> void:
	var x := strength(b)
	var y := strength(f)
	b.grip_p += dt * (float(T.push) * (x - y) / (x + y) + so.rng.randf_range(-1.0, 1.0) * float(T.sway))
	f.grip_p = -b.grip_p
	b.breath = maxf(0.05, b.breath - dt * float(T.tire))
	f.breath = maxf(0.05, f.breath - dt * float(T.tire))


static func strength(b: Body) -> float:
	return sqrt(b.mass) * (0.6 + 0.4 * b.craft) * (0.4 + 0.6 * b.breath) * (1.0 - 0.5 * Flesh.bad(b, "arm_r")) * (1.25 if b.rage > 0.0 else 1.0) * (1.2 if Scramble.TOOLS[b.tool].has("haul") else 1.0)


## Выход из сцепки: умелый обводит клинок, вспыльчивый бьёт лбом, испуганный отскакивает, в окружении не держат долго.
static func _choose(so: Sortie, b: Body, f: Body) -> String:
	var list: Dictionary = T.ways[b.act]
	var see := {"win": maxf(0.0, b.grip_p), "lose": maxf(0.0, -b.grip_p), "craft": b.craft, "raw": 1.0 - b.craft, "fear": minf(b.fear, 1.0), "tired": 1.0 - b.breath,
		"crowd": float(_others(so, b)), "rage": 1.0 if b.rage > 0.0 or b.spirit == "rage" else 0.0, "called": 1.0 if b.ordered in ["go", "boat"] else 0.0}
	var best := "press"
	var top := -INF
	for way: String in list:
		if way == "seize" and not hand(b) or way == "slip" and not Flesh.armed(b) or way == "toss" and f.mass > b.mass * 1.05:
			continue
		var v := so.rng.randf() * float(T.whim)
		for k: String in list[way]:
			v += float(list[way][k]) * (1.0 if k == "base" else float(see[k] if see.has(k) else b.soul.get(k, Content.usual[k])))
		if v > top:
			top = v
			best = way
	return best


## Делает выход. Противник может прочитать его и успеть ответить, иначе открыт.
static func _go(so: Sortie, b: Body, f: Body, way: String) -> void:
	var saw := so.rng.randf() < clampf(float(T.read) + (f.craft - b.craft) * 0.8 + f.grip_p * 0.2, 0.05, 0.8)
	var push := f.grip_p
	if way == "seize":
		if saw:   # убрал руку
			b.grip_p -= 0.25
			f.grip_p += 0.25
		else:
			seize(so, b, f)
		return
	loose(b)
	var away := (b.pos - f.pos).normalized()
	if way == "leave":
		SortieStrike.begin(b, "back", 0.42)
		b.run = away * Flesh.pace(b) * 4.0
		if push > 0.2 and not saw:   # давил всем весом и провалился вперёд
			SortieStrike.begin(f, "stumble", 0.45)
			f.run = away * 1.2
		return
	if not saw:
		SortieStrike.begin(f, "recoil", float(T.open))
	f.cool = minf(f.cool, 0.25)
	Duel.strike(so, b, f, String(T.slip[b.style]) if way == "slip" else way, so.rng.randf_range(0.1, 0.4))


## Пересилил: из сцепки отбрасывает, из захвата вырывает оружие или, если сильнее схваченный, освобождает руку.
static func _won(so: Sortie, a: Body, o: Body) -> void:
	var wrest := a.act == "grip"
	var to := (o.pos - a.pos).normalized()
	loose(a)
	if wrest:
		Scramble.wrest(so, o, a, to)
	SortieStrike.begin(o, "recoil", float(T.beaten))
	o.push += to * float(T.shove) / o.mass
	o.breath = maxf(0.05, o.breath - 0.15)
	a.cool = 0.0
	a.turned = 0.7
	so.event.emit("overpowered", o.v3(0.4), [a, o])
