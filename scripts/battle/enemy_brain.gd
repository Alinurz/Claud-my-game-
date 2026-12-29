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
	for s in b.squads:
		if s.team != 1 or s.ship != null or s.shaken > 0.0:
			continue
		s.think -= dt
		if s.think > 0.0:
			continue
		s.think = RETHINK * b.rng.randf_range(0.8, 1.2)
		if s.fighting and s.shot <= 0.0:
			continue
		if danger == null:
			danger = danger_map()
		_decide(s, danger)


func _decide(s: Squad, danger: Dictionary) -> void:
	if s.shot > 0.0 and _shooter(s):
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
	var best: House = null
	var best_cell := Vector2i.ZERO
	var best_cost := INF
	for h in b.houses:
		if h.burnt:
			continue
		var goals := {}
		for d in h.doors:
			if not taken.has(d):
				goals[d] = true
		if goals.is_empty():
			continue
		var path := b.data.find_path(here, goals, danger)
		if path.is_empty():
			continue
		var cost := 0.0
		for c in path:
			cost += 1.0 + float(danger.get(c, 0.0))
		cost += int(taken.get(h, 0)) * 4.0
		if h == s.goal:
			cost -= 3.0  # не метаться между целями
		if cost < best_cost:
			best_cost = cost
			best = h
			best_cell = path[-1]
	if best == null:
		_hunt(s)
		return
	if s.goal != best or s.cell != best_cell:
		s.goal = best
		b.go(s, best_cell, danger)


## Домов нет или к ним не подойти - нападаем на ближайший отряд.
func _hunt(s: Squad) -> void:
	var best: Squad = null
	var d := INF
	for o in b.squads:
		if o.team == 0 and o.center.distance_to(s.center) < d:
			d = o.center.distance_to(s.center)
			best = o
	if best:
		var c := b.data.cell_at(best.center)
		if b.data.is_free(c):
			b.go(s, c)


## Стрелки держат дистанцию: встают, если отряд игрока в пределах выстрела.
func _shooter(s: Squad) -> bool:
	for o in b.squads:
		if o.team != 0:
			continue
		var d := o.center.distance_to(s.center)
		if d < s.shot * 0.95:
			if s.mode == Squad.Mode.MARCH:
				var c := b.data.cell_at(s.anchor)
				if b.data.is_free(c):
					b.go(s, c)
			return true
	return false
