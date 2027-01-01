class_name Council
extends RefCounted
## Совет у лодки: пятёрка осматривается, двое предлагают разные дороги, решают все вместе.
## Дороги описаны в isles.json (шаг council, ways), числа в quest.json, раздел council. Состояние лежит в Sortie.quest.council.
## Голос может подсказать дорогу. Кто ему верит, того это склонит, остальных нет.

static var K: Dictionary = Content.quest.council


## Идёт совет. true: решили.
static func run(so: Sortie, s: Dictionary, dt: float) -> bool:
	var c: Dictionary = so.quest.council
	if c.is_empty():
		_open(so, s, c)
	watch(so, dt)
	for i in 2:
		if so.quest.t >= float(K.say[i]) and c.told == i:
			c.told = i + 1
			var b := _by(so, c.who[i])
			if b:
				so.say(b, "talk", "%s: %s" % [b.hero.name, s.ways[c.want[i]].words])
	if so.quest.t < float(c.end) and so.nearest(Sight.spotted(so), so.camp, float(Quest.K.see)) == null:
		return false
	_settle(so, s, c)
	return true


## Тянет ли человека напрямик (больше нуля) или в обход.
static func bold(so: Sortie, b: Body) -> float:
	return (float(K.steady) if b.soul.steady > 0.5 else 0.0) + float(K.big) * float(b.soul.big) + float(K.craft) * (b.craft - 0.5) - float(K.danger) * float(b.soul.danger) - float(K.fear) * b.fear + so.rng.randf_range(-1.0, 1.0) * float(K.whim)


## Мнение у каждого своё с самого начала. Говорят двое самых несогласных.
static func _open(so: Sortie, s: Dictionary, c: Dictionary) -> void:
	c.merge({"mind": {}, "hint": -1, "told": 0, "end": float(K.end)})
	var list: Array[Body] = so.heroes.filter(func(b: Body) -> bool: return b.up())
	for b in list:
		c.mind[b.id] = bold(so, b)
	list.sort_custom(func(a: Body, b: Body) -> bool: return c.mind[a.id] > c.mind[b.id])
	var straight := 0 if s.ways[0].get("bold", false) else 1
	c.want = [straight, 1 - straight]
	c.who = [list[0].id, list[-1].id if list.size() > 1 else -1]


static func _by(so: Sortie, id: int) -> Body:
	for b in so.heroes:
		if b.id == id and b.up():
			return b
	return null


static func hint(so: Sortie, way: int) -> void:
	var c: Dictionary = so.quest.council
	if not on(so) or c.is_empty():
		return
	c.hint = way
	c.end = minf(c.end, maxf(float(K.say[1]), so.quest.t) + float(K.heed))
	so.signs.append({"pos": Content.v2(Quest.step(so).ways[way].via[0]), "t": 3.5, "kind": "go"})


static func on(so: Sortie) -> bool:
	return Quest.on(so) and Quest.step(so).do == "council"


## Места, о которых спорят: начало каждой дороги или где встать.
static func marks(so: Sortie) -> Array:
	return Quest.step(so).ways.map(func(w: Dictionary) -> Vector2: return Content.v2(w.get("stand", w.via[0])))


static func _settle(so: Sortie, s: Dictionary, c: Dictionary) -> void:
	var sum := 0.0
	for b in so.heroes:
		if b.up():
			var v: float = c.mind.get(b.id, 0.0)
			if c.hint >= 0:
				v += (float(K.trust) * b.trust + float(K.awe) * b.awe + b.soul.obey) * (1.0 if c.hint == c.want[0] else -1.0)
			sum += clampf(v, -1.0, 1.0)
	var i := 0 if sum >= 0.0 else 1
	so.quest.way = c.want[i]
	var b := _by(so, c.who[i])
	if b == null:
		return
	if c.hint >= 0 and c.hint != so.quest.way:
		so.say(b, "refuse", "%s: Голосу виднее, но мы пойдём по-своему" % b.hero.name)
	else:
		so.say(b, "talk", "%s: решено. %s" % [b.hero.name, s.ways[so.quest.way].name])


## Сторона, за которой следит этот человек: вместе видят всё кругом.
static func side(so: Sortie, b: Body) -> float:
	return so.quest.dir.angle() + so.heroes.find(b) * TAU / so.heroes.size()


## Дошёл до своего места и осматривается: взгляд медленно ходит из стороны в сторону.
static func watch(so: Sortie, dt: float) -> void:
	for b in so.heroes:
		if b.up() and b.foe == null and b.act == "" and b.goal != Vector2.INF and b.pos.distance_to(b.goal) < 0.45:
			SortieMove.turn(b, b.pos + Vector2.from_angle(side(so, b) + sin(so.time * float(K.sweep) + b.id) * float(K.arc)), dt * 0.5)
