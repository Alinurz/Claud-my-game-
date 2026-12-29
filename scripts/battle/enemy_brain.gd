class_name EnemyBrain
extends RefCounted
## Поведение налётчиков: где высадиться, какой дом жечь, каким путём обойти заслон.

const RETHINK := 2.5
var b: Battle


func _init(battle: Battle) -> void:
	b = battle


## Опасность клеток: рядом с отрядами игрока путь дороже, поэтому враг ищет обход.
## Перед копьями дороже всего, за спиной у копейщиков дешевле. Великаны идут прямо и рогаток не боятся.
func danger_map(who: Squad = null, but: Squad = null) -> Dictionary:
	var out := {}
	var care := 1.0
	if who:
		care = 0.25 if who.big() else 2.4 if who.plan == "flank" else 1.5 if who.plan == "burn" else 1.0
	for s in b.squads:
		if s.team != 0 or s.inside() or s == but:
			continue
		var f := Vector2(sin(s.face), cos(s.face))
		var c := b.data.cell_at(s.center)
		var w := s.men.size() / 12.0 * s.power
		for x in range(-2, 3):
			for z in range(-2, 3):
				var d := Vector2(x, z).length()
				if d < 2.4:
					var k := c + Vector2i(x, z)
					out[k] = float(out.get(k, 0.0)) + w * (2.6 - d) * 1.5 * care * (1.0 if not s.pikes() else 1.8 if Vector2(x, z).dot(f) > 0.3 else 0.5)
	if who and who.big():
		return out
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
			if sh.land.distance_to(p) < 4.5 and sh.state != Ship.State.LEAVE:  # место занято
				score -= 30.0
		if score > best_score:
			best_score = score
			best = l
	return best


func think(dt: float) -> void:
	var busy := false
	for s in b.squads:
		if s.team != 1 or s.ship != null or s.shaken > 0.0 or s.daze > 0.0 or s.windup > 0.0:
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
		if s.shot <= 0.0 and s.fighting and _skirt(s, dt):
			continue
		s.think -= dt
		if s.think > 0.0 or busy:  # за шаг думает один отряд, чтобы кадр не дёргался
			continue
		s.think = (RETHINK if s.shot <= 0.0 else 0.8) * b.rng.randf_range(0.8, 1.2)
		if s.fighting and s.shot <= 0.0:
			continue
		busy = true
		_decide(s, danger_map(s) if s.storm <= 0.0 else {})


func _decide(s: Squad, danger: Dictionary) -> void:
	if s.shot > 0.0 and s.storm <= 0.0 and _shooter(s):
		return
	if s.goal and s.goal.burnt:
		s.goal = null
	var lead := b.by_id(s.guard_id)
	if lead and lead.ship == null and s.storm <= 0.0:  # свита держится у вожака
		if lead.fighting:
			_hunt(s)
			return
		if lead.center.distance_to(s.center) > 3.0 and _beside(s, lead):
			return
	elif s.plan == "hunt" and s.storm <= 0.0:
		var o := prey(s)
		if o:
			s.prey_id = o.id
			s.goal = null
			if _at(s, o, danger_map(s, o)):
				return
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


## Кого враг убьёт первым: малый отряд, раненый, стрелки без прикрытия. Жертву без нужды не меняет.
func prey(s: Squad) -> Squad:
	var best: Squad = null
	var low := INF
	for o in b.squads:
		if o.team != 0 or not o.alive() or o.inside():
			continue
		var w := o.men.size() / 12.0 * o.power * (0.55 if o.shot > 0.0 else 1.0) + o.center.distance_to(s.center) * 0.035
		if o.shaken > 0.0:
			w -= 0.3
		if o.pikes():
			w += 0.4
		for p in b.squads:
			if p.team == 0 and p != o and p.shot <= 0.0 and p.alive() and p.center.distance_to(o.center) < 3.5:
				w += 0.25
		if o.id == s.prey_id:
			w -= 0.25
		if s.boss == "sigga" and o.shot > 0.0:
			w -= 0.6
		if w < low:
			low = w
			best = o
	return best


func _at(s: Squad, o: Squad, danger := {}) -> bool:
	var c := b.data.cell_at(o.center)
	if not b.data.is_free(c):
		c = o.cell
	return s.cell == c and (s.mode == Squad.Mode.MARCH or s.center.distance_to(b.data.cell_center(c)) < 2.0) or b.go(s, c, danger)


func _beside(s: Squad, lead: Squad) -> bool:
	var best := Vector2i(-1, -1)
	var low := INF
	for x in range(-1, 2):
		for z in range(-1, 2):
			var c := lead.cell + Vector2i(x, z)
			if c != lead.cell and b.data.is_free(c) and b.occupant(c, 1) in [null, s]:
				var w := b.data.cell_center(c).distance_to(s.center)
				if w < low:
					low = w
					best = c
	return best.x >= 0 and (s.cell == best and s.mode == Squad.Mode.MARCH or b.go(s, best))


## Три секунды упирались в копья: не лезем дальше, а заходим сбоку или сзади.
func _skirt(s: Squad, dt: float) -> bool:
	if s.big() or s.boss != "" or s.skirt_cd > 0.0 or s.men.size() < 4 or s.guard_id > 0:
		return false
	var wall: Squad = null
	for o in s.near:
		var d := s.center - o.center
		if o.pikes() and d.length() < 2.8 and d.normalized().dot(Vector2(sin(o.face), cos(o.face))) > 0.3:
			wall = o
	if wall == null:
		s.poke = maxf(0.0, s.poke - dt)
		return false
	s.poke += dt
	if s.poke < 3.0:
		return false
	s.poke = 0.0
	s.skirt_cd = 14.0
	var f := Vector2(sin(wall.face), cos(wall.face))
	var danger := danger_map(s)
	var list: Array = []
	for x in range(-1, 2):
		for z in range(-1, 2):
			var c := wall.cell + Vector2i(x, z)
			var side := Vector2(x, z).normalized().dot(f)
			if c != wall.cell and side < 0.2 and b.data.is_free(c) and b.data.level(c) == b.data.level(wall.cell) and b.occupant(c, 0) == null and b.occupant(c, 1) == null:
				list.append([side + b.data.cell_center(c).distance_to(s.center) * 0.2, c])
	list.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	for k: Array in list.slice(0, 3):
		if b.go(s, k[1], danger) and s.total_len() < 9.0:
			s.skirt = s.total_len() / s.speed + 1.0
			s.goal = null
			for m in s.men:
				m.target = null
			b.shout(s, "Обходи копья!")
			return true
	return false


## Домов нет или к ним не подойти - нападаем на ближайший отряд, до которого можно дойти.
func _hunt(s: Squad) -> void:
	var list := b.squads.filter(func(o: Squad) -> bool: return o.team == 0 and not o.inside())
	list.sort_custom(func(x: Squad, y: Squad) -> bool: return x.center.distance_squared_to(s.center) < y.center.distance_squared_to(s.center))
	for o: Squad in list:
		if _at(s, o):
			return


func _in_shot(s: Squad) -> bool:
	for o in b.squads:
		if o.team == 0 and not o.inside() and o.center.distance_to(s.center) < s.shot * b.sight(s):
			return true
	return false


## Стрелки держат дистанцию: встают, если отряд игрока в пределах выстрела, и отходят от ближников.
func _shooter(s: Squad) -> bool:
	var close: Squad = null
	var d := s.shot * 0.95 * b.sight(s)  # ночью и в тумане видно ближе: иначе встанет и будет смотреть, не стреляя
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
