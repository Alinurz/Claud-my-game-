class_name BattleBot
extends RefCounted
## Простой игрок для проверки баланса: встречает корабли на берегу, стрелков ставит рядом, при затишье ведёт раненых к домам.

var b: Battle
var _wait := 0.0
var _forts := 0


func _init(battle: Battle) -> void:
	b = battle


func think(dt: float) -> void:
	# запас уходит на шипы и рогатки у домов
	while b.supplies > 0 and _forts < 30:
		_forts += 1
		var h := b.houses[_forts % b.houses.size()]
		b.fortify(["spikes", "barricade", "tower"][_forts % 3], _beside(h.doors[_forts % h.doors.size()]))
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = 1.2
	var away: Array[Squad] = []
	for s in b.player_squads():
		if _in_trouble(s) and _retreat(s):
			away.append(s)
	var threats: Array = []
	for sh in b.ships:
		if sh.state <= Ship.State.UNLOAD and not sh.queue.is_empty():
			threats.append([sh.cell, sh.queue.size(), sh.dist])
	for s in b.squads:
		if s.team == 1 and s.ship == null:
			threats.append([s.cell if s.goal else b.data.cell_at(s.center), s.men.size() * (6 if UnitTypes.T[s.cls].size > 1.2 else 1), 0.0])
	threats.sort_custom(func(x: Array, y: Array) -> bool: return x[2] < y[2])
	var free: Array[Squad] = []
	for s in b.player_squads():
		if not s.fighting and s not in away and s.shelter == null:
			free.append(s)
	for t: Array in threats:
		var need: int = t[1]
		while need > 0 and not free.is_empty():
			var best: Squad = null
			var d := INF
			for s in free:
				var q := s.center.distance_to(b.data.cell_center(t[0])) / s.speed
				if q < d:
					d = q
					best = s
			free.erase(best)
			need -= best.men.size()
			var cell: Vector2i = t[0]
			if best.shot > 0.0:
				cell = _back(t[0], best)
			if b.occupant(cell, 0) and b.occupant(cell, 0) != best:
				cell = _beside(cell)
			if best.cell != cell and b.data.is_free(cell):
				b.order(best, cell)
			if best.ability_cd <= 0.0 and best.near.size() > 0:
				if not UnitTypes.ABILITIES[best.ability].aim:
					if best.fighting or best.ability == "rage":
						b.use_ability(best)
				elif best.ability == "barricade":
					b.use_ability(best, b.data.cell_center(_beside(best.cell)))
				elif best.ability == "charge":
					var to := b.data.cell_at(best.near[0].center)
					if b.can_charge(best, to):
						b.use_ability(best, b.data.cell_center(to))
				elif best.ability == "volley":
					b.use_ability(best, best.near[0].center)
	for s in free:
		if s.men.size() < s.full * 0.75 and b.refill_house(s) == null and s.mode == Squad.Mode.HOLD:
			for h in b.houses:
				if not h.burnt:
					var ok := false
					for c in h.doors:
						if b.enter_house(s, h) or b.occupant(c, 0) == null and b.order(s, c):
							ok = true
							break
					if ok:
						break


## Живой игрок отводит остатки отряда и стрелков, до которых добрались.
func _in_trouble(s: Squad) -> bool:
	if s.men.size() > s.full * 0.35 and s.shot <= 0.0:
		return false
	return s.near.any(func(e: Squad) -> bool: return e.center.distance_to(s.center) < 3.6)


func _retreat(s: Squad) -> bool:
	var best := Vector2i(-1, -1)
	var top := 4.0
	for h in b.houses:
		for c in h.doors:
			if b.occupant(c, 0):
				continue
			var risk := INF
			for e in b.squads:
				if e.team == 1:
					risk = minf(risk, e.center.distance_to(b.data.cell_center(c)))
			var score := minf(risk, 14.0) - b.data.cell_center(c).distance_to(s.center) * 0.4
			if score > top:
				top = score
				best = c
	return best.x >= 0 and (best == s.cell or b.order(s, best))


func _beside(c: Vector2i) -> Vector2i:
	for n in b.data.neighbours(c):
		if b.occupant(n, 0) == null:
			return n
	return c


func _back(c: Vector2i, _s: Squad) -> Vector2i:
	var inland := c
	var best := INF
	for n in b.data.neighbours(c):
		for q in b.data.neighbours(n):
			var d := b.data.cell_center(q).length() + (4.0 if b.occupant(q, 0) else 0.0)
			if q != c and d < best:
				best = d
				inland = q
	return inland
