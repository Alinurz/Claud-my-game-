class_name Despair
extends RefCounted
## Крайние меры: что делает человек, когда его зажали. Выбор идёт от характера, а не по жребию: вспыльчивый таранит,
## себялюбец прикрывается врагом, трус прыгает с обрыва, неумелый бросает землю в глаза. Таблица: combat.json, despair.

static var WAYS: Dictionary = Content.combat.despair.ways
static var RULES: Dictionary = Content.combat.despair


## Зовут в начале хода. true: решился и делает.
static func turn(so: Sortie, b: Body, dt: float) -> bool:
	b.wild -= dt
	if b.held:
		_drag(so, b, dt)
		return true
	if b.wild > 0.0 or b.mass >= 4.0 or b.carried or b.board > 0.0:
		return false
	var foes := _around(so, b)
	if foes.size() < 2 or foes.size() < 3 and b.hp > b.max_hp * float(RULES.weak):
		return false
	b.wild = float(RULES.look)
	var best := ""
	var top := float(RULES.least)
	for way: String in WAYS:
		var v := leaning(so, b, way)
		if v > top and _can(so, b, way, foes):
			top = v
			best = way
	if best == "":
		return false
	b.wild = float(RULES.rest)
	_do(so, b, best, foes)
	if b.team == 0:
		so.say(b, WAYS[best].mood, Content.say(WAYS[best].say, b.hero.fem) % b.hero.name)
	return true


static func _around(so: Sortie, b: Body) -> Array[Body]:
	var out: Array[Body] = []
	for f in so.foes if b.team == 0 else so.heroes:
		if f.up() and absf(f.y - b.y) < 0.6 and f.pos.distance_to(b.pos) < float(RULES.near):
			out.append(f)
	return out


## Насколько такой поступок в характере этого человека.
static func leaning(so: Sortie, b: Body, way: String) -> float:
	var v := float(WAYS[way].base) + so.rng.randf() * float(RULES.whim)
	var like: Dictionary = WAYS[way].like
	var self_ := {"fear": minf(b.fear, 1.0), "craft": b.craft, "raw": 1.0 - b.craft, "heavy": b.mass - 1.0, "empty": 1.0 if b.tool == "" else 0.0}
	for k: String in like:
		v += float(like[k]) * float(self_[k] if self_.has(k) else b.soul.get(k, Content.usual[k]))
	return v


static func _can(so: Sortie, b: Body, way: String, foes: Array[Body]) -> bool:
	match way:
		"ram":
			return b.breath > 0.3
		"grab":
			return "arm_l" not in b.lost and _victim(b, foes) != null
		"leap":
			return _ledge(so, b) != Vector2.INF
	return not so.data.on_deck(b.pos, b.y)


static func _victim(b: Body, foes: Array[Body]) -> Body:
	for f in foes:
		if f.mass <= b.mass * 1.2 and f.held == null and f.held_by == null and not f.air and f.pos.distance_to(b.pos) < 1.0:
			return f
	return null


## Куда спрыгнуть: край рядом, внизу твёрдая земля, высота такая, что не разобьётся.
static func _ledge(so: Sortie, b: Body) -> Vector2:
	for i in 12:
		var to := Vector2.from_angle(i * TAU / 12.0)
		if not is_nan(so.data.step(b.pos + to * 0.7, b.y)):
			continue
		var p := b.pos + to * 1.6
		var h := so.data.floor_at(p, b.y - 0.4)
		if so.data.nav(p) == 1 and h > 0.03 and h < b.y - 0.5 and h > b.y - float(RULES.drop) and not so.data.near_wall(p):
			return to
	return Vector2.INF


static func _do(so: Sortie, b: Body, way: String, foes: Array[Body]) -> void:
	match way:
		"ram":   # туда, где стоит один, а не двое
			var weak := foes[0]
			for f in foes:
				if so.count(foes, f.pos, 0.8) * 2.0 + f.mass < so.count(foes, weak.pos, 0.8) * 2.0 + weak.mass:
					weak = f
			b.foe = weak
			b.face = atan2(weak.pos.x - b.pos.x, weak.pos.y - b.pos.y)
			b.breath = maxf(b.breath, 0.35)
			Duel.strike(so, b, weak, "ram", 0.2)
		"grab":
			var f := _victim(b, foes)
			b.held = f
			b.held_t = float(RULES.hold) * (0.7 + 0.6 * b.craft)
			f.held_by = b
			f.act = ""
			f.guard_t = 0.0
			so.event.emit("seized", f.v3(0.3), [b, f])
		"leap":
			var to := _ledge(so, b)
			b.face = atan2(to.x, to.y)
			b.air = true
			b.vy = 2.3
			b.push = to * 3.2
			b.foe = null
			so.event.emit("leap", b.v3(), b)
		_:
			b.face = atan2(b.foe.pos.x - b.pos.x, b.foe.pos.y - b.pos.y) if b.foe else b.face
			SortieStrike.begin(b, "sand", float(Duel.MOVES.sand.len))


## Пятится, держа врага перед собой, лицом к остальным. Потом швыряет его в них.
static func _drag(so: Sortie, b: Body, dt: float) -> void:
	var f := b.held
	b.held_t -= dt
	if f.dead or f.down or f.lying > 0.0:
		loose(b)
		return
	var rest := _around(so, b).filter(func(q: Body) -> bool: return q != f)
	var threat: Body = null
	for q: Body in rest:
		if threat == null or q.pos.distance_squared_to(b.pos) < threat.pos.distance_squared_to(b.pos):
			threat = q
	if threat:
		SortieMove.turn(b, threat.pos, dt)
	SortieMove.body(so, b, -b.dir() * 0.55 if threat else Vector2.ZERO, dt)
	if b.held_t > 0.0 and threat:
		return
	loose(b)
	f.push += b.dir() * 6.5 / maxf(0.7, f.mass)
	f.air = true
	f.vy = 1.8
	f.lying = 0.8
	so.event.emit("hurled", f.v3(0.3), [b, f])


## Схваченный висит на руке: двигается вместе с державшим и сам ударить не может. true: он в чужих руках.
static func bound(so: Sortie, b: Body) -> bool:
	var a := b.held_by
	if a == null:
		return false
	if a.held != b or not a.up() or a.lying > 0.0 or a.stun > 0.0 or a.air:
		loose(a)
		b.held_by = null
		return false
	var p := a.pos + a.dir() * (a.radius + b.radius) * 0.95
	if not is_nan(so.data.step(p, a.y)):
		b.pos = b.pos.move_toward(p, 0.07)
	b.y = a.y
	b.face = lerp_angle(b.face, a.face, 0.2)
	b.act = ""
	b.amp = 0.3
	b.walk += 0.06
	return true


static func loose(a: Body) -> void:
	if a.held:
		a.held.held_by = null
	a.held = null


## Горсть земли в лицо всем, кто перед ним: на миг слепнут и открываются.
static func sand(so: Sortie, b: Body) -> void:
	so.event.emit("sand", b.v3(0.35), b)
	for f in _around(so, b):
		if Duel.facing(b, f.pos, 1.0) and Duel.facing(f, b.pos, 1.5) and f.mass < 4.0:
			f.stun = maxf(f.stun, float(RULES.blind) * so.rng.randf_range(0.7, 1.2))
			f.guard_t = 0.0
			f.act = ""
			f.jolt_t = 0.0
