class_name Crew
extends RefCounted
## Пятёрка как команда: держит подъём, берёт врага в кольцо.
## Общего приказа нет: Mind взвешивает место в строю наравне с остальными желаниями человека.
## Состояние лежит в Sortie.crew, числа в assets/content/combat.json, раздел crew.

static var K: Dictionary = Content.combat.crew


## Раз в полсекунды смотрит, не пойдёт ли враг по подъёму, где его можно встретить внизу по одному.
## В чистом поле строй не нужен: замер показал, что стоящие и ждущие теряют больше людей.
static func plan(so: Sortie, dt: float) -> void:
	var c := so.crew
	c.t -= dt
	c.rush -= dt
	if c.t > 0.0:
		return
	c.t = 0.5
	var ours := so.heroes.filter(func(h: Body) -> bool: return h.up() and h.board <= 0.0 and h.carried == null)
	var mid := so.middle(null)
	var lead := so.nearest(Quest.awake(so), mid, 99.0)   # рог слышали все: с какой стороны ждать, знают и не видя врага
	if lead == null or ours.size() < 2 or c.rush > 0.0:
		c.at = Vector2.INF
		return
	if c.at == Vector2.INF:
		if c.party == lead.party or lead.climb > 0.0:
			return   # для этой высадки уже решено или враг ещё не на земле
		c.party = lead.party
		c.wait = 0.0
		c.near = INF
		_choose(so, mid, lead)
		return
	# бьют тех, кто сошёл, и дальше не лезут. Бросают место, если врагов внизу больше, чем своих, ударили с другой стороны или никто не идёт
	var gap := lead.pos.distance_to(c.at)
	c.wait = 0.0 if so.count(so.foes, c.at, float(K.contact)) > 0 or gap < c.near - 0.3 else c.wait + 0.5   # подходит: ждут дальше
	c.near = minf(c.near, gap)
	var beset := ours.any(func(h: Body) -> bool: return h.pos.distance_to(c.at) > float(K.contact) and so.count(so.foes, h.pos, 1.5) > 0)
	if beset or so.count(so.foes, c.at, float(K.contact)) > ours.size() or c.wait > float(K.patience) and gap < float(K.reach):
		c.rush = float(K.rush)
		c.at = Vector2.INF


## Ближний к своим конец подъёма, по которому идёт дорога врага, если до него успевают раньше.
static func _choose(so: Sortie, mid: Vector2, lead: Body) -> void:
	var stand := so.data.nearest_stand(mid, so.data.height_at(mid) + 0.1)
	if Sortie.trails == null or Sortie.trails.data != so.data:
		Sortie.trails = Trails.new(so.data)
	var road := Sortie.trails.path(lead.pos, lead.y, stand, so.data.floor_at(stand, so.data.height_at(stand) + 0.2))
	for q: Dictionary in so.data.ramps:
		var low: Vector2 = q.low
		var top: Vector2 = q.low + q.d * q.run
		if not road.any(func(p: Vector2) -> bool: return Geometry2D.get_closest_point_to_segment(p, low, top).distance_to(p) < 0.6):
			continue
		var end := low if low.distance_to(stand) < top.distance_to(stand) else top
		var out := (end - (top if end == low else low)).normalized()
		var at := so.data.nearest_stand(end + out * float(K.throat), so.data.height_at(end + out * float(K.throat)) + 0.1)
		if at.distance_to(stand) < float(K.walk) and at.distance_to(stand) * 1.3 < _long(road, end):
			so.crew.at = at
			so.crew.dir = -out
			return


## Сколько врагу идти по дороге до этого места.
static func _long(road: Array[Vector2], to: Vector2) -> float:
	var way := 0.0
	for i in range(1, road.size()):
		way += road[i].distance_to(road[i - 1])
		if road[i].distance_to(to) < 0.8:
			break
	return way


## Место этого человека в строю, INF если держать нечего. Щиты впереди, копья за плечом, стрелки сзади.
static func post(so: Sortie, b: Body) -> Vector2:
	var c := so.crew
	if c.at == Vector2.INF or b.board > 0.0:
		return Vector2.INF
	var mine := rank(b)
	var n := 0
	for h in so.heroes:
		if h.up() and h.id < b.id and rank(h) == mine:
			n += 1
	var dir: Vector2 = c.dir
	var side := dir.orthogonal() * float(K.gap) * (ceilf(n * 0.5) * (1.0 if n % 2 else -1.0) + (0.5 if mine == 1 else 0.0))
	var p: Vector2 = c.at - dir * float(K.rows[mine]) + side
	return so.data.nearest_stand(p, so.data.height_at(p) + 0.1)


static func rank(b: Body) -> int:
	return 2 if b.style == "bow" or Content.job(b.trade, "support") else 1 if b.style == "spear" else 0


## Насколько тесно своим с этой стороны от врага: по знаку видно, куда обходить, чтобы взять его в кольцо.
static func squeeze(list: Array[Body], b: Body, h: Body) -> float:
	var me := (b.pos - h.pos).angle()
	var pull := 0.0
	for f in list:
		if f != b and not f.dead and not f.down and f.foe == h and f.pos.distance_to(h.pos) < 3.0:
			var a := angle_difference((f.pos - h.pos).angle(), me)
			pull += signf(a) * maxf(0.0, 1.0 - absf(a) / 2.2)
	return pull


## Враг отбился от своих: его берут втроём.
static func astray(so: Sortie, f: Body) -> bool:
	return so.count(so.foes, f.pos, float(K.alone)) <= 1
