class_name Quest
extends RefCounted
## Задание острова по шагам: посоветоваться (council, см. Council), дойти (reach), поработать (work), удержать место (hold), уйти к лодке (leave).
## Шаги описаны в isles.json, раздел quest, числа в quest.json, состояние лежит в Sortie.quest.
## Пятёрка идёт за точкой сбора so.camp: она движется по дороге и ждёт отставших. Mind взвешивает дело наравне с остальными желаниями.

static var K: Dictionary = Content.quest


static func setup(so: Sortie) -> void:
	if so.isle.has("quest"):
		so.quest = {"n": 0, "t": 0.0, "work": 0.0, "wave": 0, "won": false, "home": false, "road": [], "dir": Vector2.UP, "wait": 0.0, "hands": [],
			"way": -1, "leg": 0, "look": 0.0, "flow": false, "harm": 0.0, "council": {}}
		for g: Array in so.isle.quest.guards:
			SortieFoe.land(so, g[0], g[1], true)


static func on(so: Sortie) -> bool:
	return not so.quest.is_empty()


static func step(so: Sortie) -> Dictionary:
	return so.isle.quest.steps[so.quest.n]


## Сколько работы сделано, от 0 до 1.
static func part(so: Sortie) -> float:
	return minf(1.0, float(so.quest.work) / float(so.isle.quest.get("need", INF)))


## Сколько сделано в нынешнем шаге, от 0 до 1. -1: мерить нечего.
static func share(so: Sortie) -> float:
	var s := step(so)
	return part(so) if s.do == "work" else minf(1.0, float(so.quest.t) / float(s.secs)) if s.do == "hold" else -1.0


## Выбранная на совете дорога, пусто до совета и там, где его нет.
static func way(so: Sortie) -> Dictionary:
	for s: Dictionary in so.isle.quest.steps:
		if s.do == "council" and so.quest.way >= 0:
			return s.ways[so.quest.way]
	return {}


## Куда идти и что держать: на совете могли выбрать своё место.
static func place(so: Sortie) -> Vector2:
	var s := step(so)
	return so.pier if s.do == "leave" else Content.v2(way(so).get("stand", s.at)) if s.do in ["reach", "hold"] else Content.v2(s.at) if s.has("at") else so.camp


## С какого расстояния стража замечает пятёрку: зашли с тыла, заметит поздно.
static func wake(so: Sortie) -> float:
	return float(way(so).get("wake", K.wake)) if on(so) else float(K.wake)


## Враги, которые уже идут в бой: стража, пока не заметила пятёрку, не в счёт.
static func awake(so: Sortie) -> Array[Body]:
	return so.foes.filter(func(f: Body) -> bool: return not f.dead and f.role != "guard")


static func run(so: Sortie, dt: float) -> void:
	var q := so.quest
	var s := step(so)
	q.t += dt
	# у работы время мерит сделанная доля: врагов зовёт шум
	var list: Array = [] if q.home else way(so).get("waves", []) if s.do == "reach" else s.get("waves", [])
	while q.wave < list.size() and (part(so) if s.do == "work" else float(q.t)) >= float(list[q.wave][0]):
		SortieFoe.land(so, list[q.wave][1], list[q.wave][2])
		if list[q.wave].size() > 3:
			_send(so, int(list[q.wave][3]))
		q.wave += 1
	if not q.won and not q.home and so.alive() <= int(K.few):   # дальше не справиться: уводят, кого можно
		_cheer(so, "нас слишком мало, уходим", "fear")
		home(so)
		return
	match s.do:
		"council":
			if Council.run(so, s, dt):
				_next(so)
		"reach":
			var via: Array = way(so).get("via", [])
			if q.look > 0.0:   # дошли до поворота: постояли, посмотрели, пошли дальше
				q.look -= dt
				Council.watch(so, dt)
			elif _march(so, Content.v2(via[q.leg]) if q.leg < via.size() else place(so), dt):
				if q.leg >= via.size():
					_next(so)
				else:
					q.merge({"leg": q.leg + 1, "look": float(K.look), "wait": 0.0}, true)
		"leave":
			_march(so, so.pier, dt)
		"work":
			_hands(so, int(s.hands))
			if part(so) >= 1.0:
				q.flow = true
				so.event.emit("spring", _spot(so, s), null)
				_cheer(so, "вода пошла!")
				_next(so)
				_won(so)
		"hold":
			if q.harm >= 1.0:
				so.event.emit("ruined", _spot(so, s), null)
				_cheer(so, s.lost, "sad")
				home(so)
			elif q.t >= float(s.secs) and (q.t >= float(s.secs) + float(K.extra) or awake(so).is_empty()):
				_cheer(so, s.cheer)
				_next(so)
				_won(so)


static func _next(so: Sortie) -> void:
	so.quest.merge({"n": so.quest.n + 1, "t": 0.0, "wave": 0, "road": [], "wait": 0.0, "hands": [], "leg": 0, "look": 0.0}, true)
	if step(so).do == "hold":   # на шум и воду сходятся и те, кого обошли стороной
		for f in so.foes:
			if f.role == "guard":
				f.role = ""


## Осталось только уйти: задание сделано, пора звать лодку.
static func _won(so: Sortie) -> void:
	if step(so).do == "leave":
		so.quest.won = true
		call_boat(so)


static func _spot(so: Sortie, s: Dictionary) -> Vector3:
	return Vector3(s.at[0], so.data.height_at(Content.v2(s.at)), s.at[1])


static func _cheer(so: Sortie, words: String, mood := "laugh") -> void:
	for b in so.heroes:
		if b.up():
			so.say(b, mood, "%s: %s" % [b.hero.name, words])
			return


static func call_boat(so: Sortie) -> void:
	so.boat_at = so.time + float(K.boat)


## Бросить дело и уходить к лодке. Остров останется неспасённым.
static func home(so: Sortie) -> void:
	so.quest.merge({"home": true, "n": so.isle.quest.steps.size() - 2}, true)
	_next(so)
	call_boat(so)


## Ведёт точку сбора по дороге. true: дошли все, кто может идти.
static func _march(so: Sortie, to: Vector2, dt: float) -> bool:
	var q := so.quest
	if q.road.is_empty():
		if so.camp.distance_to(to) > 0.6:
			if Sortie.trails == null or Sortie.trails.data != so.data:
				Sortie.trails = Trails.new(so.data)
			q.road = Array(Sortie.trails.path(so.camp, so.data.height_at(so.camp), to, so.data.height_at(to)))
			q.road.append(to)
	var folk := so.heroes.filter(func(b: Body) -> bool: return b.up() and b.board <= 0.0)
	if folk.is_empty() or so.nearest(awake(so), so.middle(null), float(K.see)):
		return false
	var late: bool = folk.any(func(b: Body) -> bool: return b.pos.distance_to(so.camp) > float(K.far)) or so.heroes.any(func(b: Body) -> bool: return b.down and not b.dead and b.carrier == null)
	q.wait = q.wait + dt if late else 0.0
	if q.road.is_empty():
		return not late or q.wait > float(K.patience)
	if late and q.wait < float(K.patience):
		return false
	var go := float(K.pace) * dt
	while go > 0.0 and not q.road.is_empty():
		var next: Vector2 = q.road[0]
		var l := so.camp.distance_to(next)
		if l > 0.01:
			q.dir = (next - so.camp).normalized()
		so.camp = so.camp.move_toward(next, go)
		go -= l
		if go >= 0.0:
			q.road.remove_at(0)
	return false


## Кто разбирает: те, кто хуже дерётся. Умелые и стрелки прикрывают.
static func _hands(so: Sortie, most: int) -> void:
	if so.steps % 30 != 0:
		return
	var list := so.heroes.filter(func(b: Body) -> bool: return b.up() and b.carried == null and b.ordered == "" and Flesh.armed(b))
	list.sort_custom(func(a: Body, b: Body) -> bool: return _skill(a) < _skill(b))
	so.quest.hands = list.slice(0, mini(most, maxi(1, list.size() - 1))).map(func(b: Body) -> int: return b.id)


static func _skill(b: Body) -> float:
	return b.craft + (0.5 if Crew.rank(b) == 2 else 0.0) + b.id * 0.001


static func hand(so: Sortie, b: Body) -> bool:
	return on(so) and b.id in so.quest.hands


## Работник отвлекается, только если враг уже рядом или прикрытия не хватает.
static func busy(so: Sortie, b: Body, gap: float) -> bool:
	if not hand(so, b) or gap < float(K.grab):
		return false
	var near := so.count(awake(so), so.camp, float(K.see))
	return near <= so.heroes.filter(func(h: Body) -> bool: return h.up() and not hand(so, h)).size()


## Место этого человека в общем деле, INF если дела нет.
static func post(so: Sortie, b: Body) -> Vector2:
	if not on(so) or b.board > 0.0:
		return Vector2.INF
	var s := step(so)
	var mine := so.heroes.filter(func(h: Body) -> bool: return h.up() and hand(so, h) == hand(so, b))
	var i := mine.find(b)
	var y := so.data.height_at(so.camp)
	var p := so.camp
	if s.do == "council" or s.do == "reach" and so.quest.look > 0.0:   # кругом, спиной друг к другу
		p += Vector2.from_angle(Council.side(so, b)) * float(K.circle)
	elif s.do == "hold":   # между врагом и тем, что берегут
		p = place(so) + Vector2.from_angle((so.camp - Content.v2(s.at)).angle() + (i - (mine.size() - 1) * 0.5) * float(K.fan)) * (float(K.guard) if place(so) == Content.v2(s.at) else float(K.circle))
	elif s.do == "work":
		var a := (so.camp - Content.v2(s.at)).angle()
		if hand(so, b):
			p = Content.v2(s.at) + Vector2.from_angle(a + (i - (mine.size() - 1) * 0.5) * 0.95) * float(K.ring)
		else:
			p = Content.v2(s.at) + Vector2.from_angle(a + (i - (mine.size() - 1) * 0.5) * 1.1) * float(K.guard)
	else:
		var dir: Vector2 = so.quest.dir
		p += dir * float(K.rows[Crew.rank(b)]) + dir.orthogonal() * float(K.gap) * (i - (mine.size() - 1) * 0.5) * (0.6 if Crew.rank(b) else 1.0)
	p = so.data.nearest_stand(p, y + 0.1)
	return p if absf(so.data.height_at(p) - y) < 0.5 else so.data.nearest_stand(so.camp, y + 0.1)


static func why(so: Sortie, b: Body) -> String:
	return "разбирает завал" if hand(so, b) else {"work": "прикрывает своих", "hold": "держит место", "council": "осматривается"}.get(step(so).do, "идёт со всеми")


## Стоит у завала и бьёт по нему. Крепкие работают быстрее.
static func toil(so: Sortie, b: Body) -> bool:
	if b.plan != "work" or not hand(so, b) or b.pos.distance_to(Content.v2(step(so).at)) > float(K.ring) + 0.7:
		return false
	SortieStrike.begin(b, "work", float(K.stroke))
	return true


## Вредители: последние num ближних бойцов этой высадки идут не на людей, а ломать.
static func _send(so: Sortie, num: int) -> void:
	for i in range(so.foes.size() - 1, -1, -1):
		var f := so.foes[i]
		if num > 0 and f.party == so._party and not Content.foe(f.cls, "archer"):
			f.role = "raze"
			f.role_t = INF
			num -= 1


## Вредитель идёт к тому, что берегут, и ломает. Ударили: забывает о деле и дерётся.
static func raze(so: Sortie, f: Body, dt: float) -> bool:
	var s := step(so)
	if s.do != "hold":
		f.role = ""
		return false
	var at := Content.v2(s.at)
	if f.pos.distance_to(at) > float(s.room):
		SortieMove.walk(so, f, at + (f.pos - at).normalized() * (float(s.room) - 0.3), dt, 1.1)
	else:
		SortieStrike.begin(f, "work", float(K.stroke))
	return true


## Вредитель, которого пора остановить этому человеку, если его самого никто не держит.
static func threat(so: Sortie, b: Body, gap: float) -> Body:
	if not on(so) or step(so).do != "hold" or gap < float(K.grab):
		return null
	var at := Content.v2(step(so).at)
	var best: Body = null
	for f in so.foes:
		if f.dead or f.role != "raze" or f.climb > 0.0 or f.pos.distance_to(at) > float(K.alarm) or so.heroes.filter(func(h: Body) -> bool: return h != b and h.up() and h.foe == f).size() >= 2:
			continue
		if best == null or f.pos.distance_squared_to(b.pos) < best.pos.distance_squared_to(b.pos):
			best = f
	return best


## Удар дошёл: завал тает или, если бьёт враг, рушится то, что берегут.
static func stroke(so: Sortie, b: Body, dt: float) -> void:
	var s := step(so)
	if s.do != ("hold" if b.team else "work"):
		b.act = ""
		return
	SortieMove.turn(b, Content.v2(s.at), dt)
	SortieMove.body(so, b, Vector2.ZERO, dt)
	if not b.struck and b.act_t > b.act_len * 0.5:
		b.struck = true
		if b.team:
			so.quest.harm = minf(1.0, so.quest.harm + float(K.stroke) * b.mass / float(s.tough))
		else:
			so.quest.work += float(K.stroke) * b.mass
		so.event.emit("work", b.v3(0.2) + Vector3(sin(b.face), 0.0, cos(b.face)) * 0.6, b)
