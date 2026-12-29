class_name EnemyBrain
extends RefCounted
## Поведение налётчиков: где высадиться, какой дом жечь, каким путём обойти заслон.

const RETHINK := 2.5
var b: Battle


func _init(battle: Battle) -> void:
	b = battle


## Опасность клеток: рядом с отрядами игрока путь дороже, поэтому враг ищет обход.
func danger_map() -> Dictionary:
	var out := {}
	for s in b.squads:
		if s.team != 0 or s.inside():
			continue
		var c := b.data.cell_at(s.center)
		var w := s.men.size() / 12.0 * s.power
		for x in range(-2, 3):
			for z in range(-2, 3):
				var d := Vector2(x, z).length()
				if d < 2.4:
					var k := c + Vector2i(x, z)
					out[k] = float(out.get(k, 0.0)) + w * (2.6 - d) * 1.5
	for r in b.barriers:
		if r.kind != "spikes":  # шипов налётчики не замечают
			out[r.cell] = float(out.get(r.cell, 0.0)) + 7.0
	return out


## Берег выбирается из пригодных: чем он дальше от отрядов игрока, тем вероятнее.
func pick_landing(side: int) -> Dictionary:
	var best: Dictionary = b.landing_cells[0]
	var best_score := -INF
	for l: Dictionary in b.landing_cells:
		var p: Vector2 = l.land
		var score := b.rng.randf() * 6.0
		if side >= 0:
			var want := Vector2.from_angle(side * TAU / 8.0)
			score += p.normalized().dot(want) * 9.0
		for s in b.squads:
			if s.team == 0:
				score += minf(s.center.distance_to(p), 9.0) * 0.22
		for sh in b.ships:
			if sh.land.distance_to(p) < 4.5 and sh.state != Ship.State.LEAVE:
				score -= 30.0
		if score > best_score:
			best_score = score
			best = l
	return best


func think(dt: float) -> void:
	var danger: Variant = null
	var busy := false
	for s in b.squads:
		if s.team != 1 or s.ship != null or s.shaken > 0.0:
			continue
		s.back_t -= dt
		s.storm -= dt
		if s.fighting or s.center.distance_to(s.mark) > 1.2 or s.goal and s.mode == Squad.Mode.HOLD and s.cell in s.goal.doors:
			s.mark = s.center
			s.mark_t = 0.0
		else:
			s.mark_t += dt
			if s.mark_t > 5.0 and not (s.shot > 0.0 and s.mode == Squad.Mode.HOLD and _in_shot(s)):
				# пять секунд топчется: бросаем обход и идём напролом кратчайшим путём
				s.mark_t = 0.0
				s.storm = 12.0
				s.goal = null
				s.think = 0.0
		s.think -= dt
		if s.think > 0.0 or busy:  # за шаг думает один отряд, чтобы кадр не дёргался
			continue
		s.think = (RETHINK if s.shot <= 0.0 else 0.8) * b.rng.randf_range(0.8, 1.2)
		if s.fighting and s.shot <= 0.0:
			continue
		if danger == null:
			danger = danger_map()
		busy = true
		_decide(s, danger if s.storm <= 0.0 else {})


func _decide(s: Squad, danger: Dictionary) -> void:
	if s.shot > 0.0 and s.storm <= 0.0 and _shooter(s):
		return
	if s.goal and s.goal.burnt:
		s.goal = null
	# уже у дома - жжём
	if s.goal and s.mode == Squad.Mode.HOLD and s.cell in s.goal.doors:
		return
	var here := b.data.cell_at(s.anchor)
	if not b.data.is_free(here):
		here = s.cell
	var taken := {}
	for o in b.squads:
		if o.team == 1 and o != s:
			taken[o.cell] = true
			if o.goal:
				taken[o.goal] = int(taken.get(o.goal, 0)) + 1
	var reach := b.data.spread(here, danger)
	var best: House = null
	var best_cell := Vector2i.ZERO
	var best_cost := INF
	for h in b.houses:
		if h.burnt:
			continue
		var cost := INF
		var door := Vector2i.ZERO
		for d in h.doors:
			if not taken.has(d) and float(reach.get(d, INF)) < cost:
				cost = reach[d]
				door = d
		if cost == INF:
			continue
		cost += int(taken.get(h, 0)) * 4.0
		if h == s.goal:
			cost = cost * 0.7 - 3.0  # новая цель должна быть заметно лучше, иначе отряд мечется
		if cost < best_cost:
			best_cost = cost
			best = h
			best_cell = door
	if best == null:
		_hunt(s)
		return
	if s.goal != best or s.cell != best_cell:
		s.goal = best
		b.go(s, best_cell, danger)


## Домов нет или к ним не подойти - нападаем на ближайший отряд, до которого можно дойти.
func _hunt(s: Squad) -> void:
	var list := b.squads.filter(func(o: Squad) -> bool: return o.team == 0 and not o.inside())
	list.sort_custom(func(x: Squad, y: Squad) -> bool: return x.center.distance_squared_to(s.center) < y.center.distance_squared_to(s.center))
	for o: Squad in list:
		var c := b.data.cell_at(o.center)
		if not b.data.is_free(c):
			c = o.cell
		if s.cell == c and (s.mode == Squad.Mode.MARCH or s.center.distance_to(b.data.cell_center(c)) < 2.0) or b.go(s, c):
			return


func _in_shot(s: Squad) -> bool:
	for o in b.squads:
		if o.team == 0 and not o.inside() and o.center.distance_to(s.center) < s.shot:
			return true
	return false


## Стрелки держат дистанцию: встают, если отряд игрока в пределах выстрела, и отходят от ближников.
func _shooter(s: Squad) -> bool:
	var close: Squad = null
	var d := s.shot * 0.95
	for o in b.squads:
		if o.team == 0 and not o.inside() and o.center.distance_to(s.center) < d:
			d = o.center.distance_to(s.center)
			close = o
	if close == null:
		return false
	var here := b.data.cell_at(s.center)
	if d < 3.4 and close.shot <= 0.0 and s.back_t <= 0.0:
		var best := Vector2i(-1, -1)
		var far := d + 1.0
		for x in range(-2, 3):
			for z in range(-2, 3):
				var c := here + Vector2i(x, z)
				if b.data.is_free(c) and b.data.level(c) == b.data.level(here) and b.occupant(c, 1) == null:
					var w := b.data.cell_center(c).distance_to(close.center) - Vector2(x, z).length() * 0.3
					if w > far and b.data.straight(s.center, b.data.cell_center(c)):
						far = w
						best = c
		if best.x >= 0:
			s.back_t = 7.0  # отбежали и снова стреляют, а не убегают без конца
			b.go(s, best)
			return true
	if s.mode == Squad.Mode.MARCH and s.back_t < 4.5 and b.data.is_free(here) and b.occupant(here, 1) in [null, s]:
		b.go(s, here)
	return true
