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
		care = 0.25 if who.big() else 3.2 if who.plan in ["flank", "hunt", "burn"] else 1.0
	for s in b.squads:
		if s.team != 0 or s.inside() or s.hid:
			continue
		if care > 2.0 and s.shot > 0.0:  # под стрелы тоже не лезут
			var q := b.data.cell_at(s.center)
			for x in range(-3, 4):
				for z in range(-3, 4):
					var e := q + Vector2i(x, z)
					out[e] = float(out.get(e, 0.0)) + 1.2
		var f := Vector2(sin(s.face), cos(s.face))
		if s == but:  # к жертве подходят не спереди
			var at := b.data.cell_at(s.center)
			for x in range(-2, 3):
				for z in range(-2, 3):
					if Vector2(x, z).dot(f) > 0.5:
						out[at + Vector2i(x, z)] = float(out.get(at + Vector2i(x, z), 0.0)) + 4.0
			continue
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
		if s.stage != "" and _wait(s, dt):
			s.mark = s.center
			s.mark_t = 0.0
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
				s.evade = false
				s.goal = null
				s.think = 0.0
		if s.evade and s.plan == "burn" and s.men.size() < s.wait_men * 0.6:
			s.evade = false
			s.plan = "front"
		if s.shot <= 0.0 and (s.fighting and _skirt(s, dt) or not s.fighting and _pin(s)):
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
	if b.arena:  # здесь дерутся войска, а не жгут дома
		_hunt(s)
		return
	if s.big() and s.storm <= 0.0 and not (s.goal and s.mode == Squad.Mode.HOLD and s.cell in s.goal.doors):  # великан не проходит мимо строя, который стоит рядом
		var o := _foe(s, 5.5)
		if o and (o.shot <= 0.0 or s.boss == "") and absf(b.data.height_at(o.center) - s.men[0].y) < 0.6 and _at(s, o):
			s.goal = null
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
	elif s.storm <= 0.0 and _own_plan(s):
		return
	# уже у дома - жжём
	if s.goal and s.mode == Squad.Mode.HOLD and s.cell in s.goal.doors:
		s.evade = false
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
	var old_cost := INF
	var old_cell := Vector2i.ZERO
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
		if s.plan == "burn":  # поджигатели ищут дом, у которого никого нет
			for o in b.squads:
				if o.team == 0 and not o.hid and not o.inside():
					cost += maxf(0.0, 8.0 - o.center.distance_to(h.pos)) * 1.5
		if h == s.goal:
			cost = cost * 0.7 - 3.0  # новая цель должна быть заметно лучше, иначе отряд мечется
			old_cost = cost
			old_cell = s.cell if s.mode == Squad.Mode.MARCH and s.cell in h.doors and not taken.has(s.cell) else door
		if cost < best_cost:
			best_cost = cost
			best = h
			best_cell = door
	if best == null:
		_hunt(s)
		return
	if s.goal and best != s.goal and s.mode == Squad.Mode.MARCH and old_cost < INF and (b.time < s.goal_t or best_cost > old_cost * 0.6):
		best = s.goal  # уже идут: с полдороги не поворачивают из-за мелкой выгоды
	if best == s.goal and old_cost < INF:
		best_cell = old_cell
	if s.goal != best or s.cell != best_cell:
		if s.goal != best:
			s.goal_t = b.time + 12.0
		s.goal = best
		if b.go(s, best_cell, danger) and s.plan == "burn" and s.shot <= 0.0 and s.storm <= 0.0:
			_once(s, "К домам! В драку не лезть!")
			_run_past(s)


## Отряд только что высадился: решает, чего ждать, и говорит только то, что делает.
func landed(s: Squad) -> void:
	if s.shot > 0.0:
		s.think = 3.0  # стрелки пропускают вперёд щиты и мечи
	if s.boss != "" or s.guard_id > 0 or s.cls == "e_jarl" or s.shaken > 0.0:
		return
	s.wait_men = s.men.size()
	if s.plan == "bait":
		s.stage = "bait"
		s.wait_t = 50.0
		s.post = _taunt_place(s)
		if s.post != s.cell:
			b.go(s, s.post)
	elif s.plan == "front" and b.squads.any(func(o: Squad) -> bool: return o != s and o.team == 1 and o.wave_no == s.wave_no and o.plan == "front" and o.ship != null):
		s.stage = "gather"
		s.wait_t = 12.0
		b.shout(s, "Стой! Ждём своих!")


func _foe(s: Squad, r: float) -> Squad:
	var best: Squad = null
	for o in b.squads:
		if o.team == 0 and not o.inside() and not o.hid and o.center.distance_to(s.center) < r:
			r = o.center.distance_to(s.center)
			best = o
	return best


## Ожидание. false - ждать больше нечего, отряд думает как обычно.
func _wait(s: Squad, dt: float) -> bool:
	s.wait_t -= dt
	b.last_action = b.time  # ждут нарочно, а не застряли
	var hurt := s.men.size() < s.wait_men * 0.75
	match s.stage:
		"gather":
			var coming := b.squads.any(func(o: Squad) -> bool: return o.team == 1 and o.wave_no == s.wave_no and o.plan == "front" and o.ship != null)
			if not coming or hurt or s.wait_t <= 0.0 or _foe(s, 4.0):
				_release(s, "Вперёд, на них!")
		"bait":
			var back := b.squads.filter(func(o: Squad) -> bool: return o.team == 1 and o.wave_no == s.wave_no and o.plan == "flank")
			if back.any(func(o: Squad) -> bool: return o.stage == "strike"):
				_release(s, "Навались!")
			elif back.is_empty() or hurt or s.wait_t <= 0.0 or _foe(s, 3.0):
				_release(s, "Вперёд, на них!")
			elif s.mode == Squad.Mode.HOLD:
				var o := _foe(s, 16.0)
				if o:
					s.face = atan2(o.center.x - s.center.x, o.center.y - s.center.y)
				for m in s.men:  # машут оружием, но не подходят
					if m.swing < 0.0 and b.rng.randf() < dt * 0.35:
						m.swing = 0.0
						m.fired = true
				s.think -= dt
				if s.think <= 0.0:
					s.think = 6.0
					b.shout(s, ["Эй, сюда!", "Струсили?", "Выходи!"][b.rng.randi() % 3])
		"pin":
			var t := b.by_id(s.twin_id)
			if t == null or t.stage == "strike" or t.shaken > 0.0 or s.wait_t <= 0.0 or hurt or _foe(s, 1.4):
				s.stage = ""
				s.think = 0.0
				b.shout(s, "Навались!")
		"strike":
			return false
	return s.stage != ""


## Бежит мимо. Если по дороге слишком потрепали, дальше прорываться нет смысла: дерутся.
func _run_past(s: Squad) -> void:
	if not s.evade:
		s.evade = true
		s.wait_men = s.men.size()


func _once(s: Squad, text: String) -> void:
	if s.told != text:
		s.told = text
		b.shout(s, text)


func _release(s: Squad, text: String) -> void:
	b.shout(s, text)
	for o in b.squads:
		if o.team == 1 and o.wave_no == s.wave_no and o.stage == s.stage and o != s:
			o.stage = ""
			o.plan = "front"
			o.think = 0.0
	s.stage = ""
	s.plan = "front"
	s.think = 0.0


## Откуда дразнить: видно издалека, но стрелы не достают и до ближников шагов шесть.
func _taunt_place(s: Squad) -> Vector2i:
	var reach := b.data.spread(s.cell, {})
	var best := s.cell
	var low := INF
	for c: Vector2i in reach:
		if not b.data.is_free(c) or b.occupant(c, 1) not in [null, s] or float(reach[c]) > 12.0:
			continue
		var p := b.data.cell_center(c)
		var w := float(reach[c]) * 0.15
		var near := 99.0
		for o in b.squads:
			if o.team == 0 and not o.hid:
				var d := o.center.distance_to(p)
				near = minf(near, d)
				if o.shot > 0.0:
					w += maxf(0.0, o.shot * b.sight(o) + 1.5 - d) * 2.0
		w += absf(near - 7.0)
		if w < low:
			low = w
			best = c
	return best


## Замыслы, где цель - не дом. true - решение принято.
func _own_plan(s: Squad) -> bool:
	match s.plan:
		"hunt", "flank":
			var o := b.by_id(s.prey_id)
			if o == null or o.inside() or o.hid or s.plan == "hunt":
				o = _bait_target(s) if s.plan == "flank" else prey(s)
			if o == null:
				return false
			var fresh := s.prey_id != o.id
			s.prey_id = o.id
			s.goal = null
			if s.shot > 0.0:
				return _at(s, o, danger_map(s, o))
			if o.center.distance_to(s.center) < (4.2 if s.plan == "flank" else 3.0) or s.evade and s.men.size() < s.wait_men * 0.7:
				if s.evade or s.stage != "strike" and s.plan == "flank":
					s.evade = false
					if s.plan == "flank":
						s.stage = "strike"
						b.shout(s, "Бей в спину!", true)
				return _at(s, o)
			if not _at(s, o, danger_map(s, o)):
				return false
			_run_past(s)
			if fresh:
				_once(s, "Тихо, заходим сзади!" if s.plan == "flank" else {"archer": "Бей лучников!", "crossbow": "Бей арбалетчиков!", "engineer": "Бей инженеров!"}.get(o.cls, "Вон те слабее, бей их!"))
			return true
		"front":
			if s.big():
				return false
			# кого заметили, того и держатся: иначе на границе видимости отряд ходит туда-сюда
			var o := _foe(s, 13.0)
			var old := b.by_id(s.prey_id)
			if old and (old.inside() or old.hid or old.team != 0 or old.center.distance_to(s.center) > 20.0):
				old = null
			if old and (o == null or o.center.distance_to(s.center) > old.center.distance_to(s.center) - 3.0):
				o = old
			s.prey_id = o.id if o else 0
			return o != null and _at(s, o, danger_map(s))
	return false


## Кому бить в спину: отряду, который смотрит на отвлекающих.
func _bait_target(s: Squad) -> Squad:
	for q in b.squads:
		if q.team == 1 and q.wave_no == s.wave_no and q.stage in ["bait", "pin"] and q.ship == null:
			var o := _foe(q, 30.0)
			if o:
				return o
	return prey(s)


## Впереди копья: половина встаёт перед ними, половина уходит в обход.
func _pin(s: Squad) -> bool:
	if s.evade or s.plan == "flank" or s.big() or s.boss != "" or s.guard_id > 0 or s.men.size() < 8 or s.skirt_cd > 0.0 or s.mode != Squad.Mode.MARCH or s.storm > 0.0:
		return false
	for o in s.near:
		var d := s.center - o.center
		if not o.pikes() or o.hid or d.length() > 5.5 or d.length() < 2.3 or d.normalized().dot(Vector2(sin(o.face), cos(o.face))) < 0.2:
			continue
		var here := _stand_off(s)
		if here.x < 0 or absf(b.data.height_at(o.center) - s.men[0].y) > 0.6:
			continue
		s.skirt_cd = 40.0
		var t := b.split(s)
		t.skirt_cd = 40.0
		t.plan = "flank"
		t.prey_id = o.id
		t.evade = true
		t.wait_men = t.men.size()
		if not _at(t, o, danger_map(t, o)):
			t.plan = "front"
			t.evade = false
			return false
		s.stage = "pin"
		s.twin_id = t.id
		s.wait_t = 11.0
		s.wait_men = s.men.size()
		s.goal = null
		b.go(s, here)
		b.shout(s, "Держим копья! Обходите сбоку!", true)
		return true
	return false


## Ближайшее место, где копья не достают.
func _stand_off(s: Squad) -> Vector2i:
	var best := Vector2i(-1, -1)
	var low := INF
	var home := b.data.cell_at(s.center)
	for x in range(-3, 4):
		for z in range(-3, 4):
			var c := home + Vector2i(x, z)
			if not b.data.is_free(c) or b.occupant(c, 1) not in [null, s] or absf(b.data.height_at(b.data.cell_center(c)) - s.men[0].y) > 0.6:
				continue
			var p := b.data.cell_center(c)
			var near := INF
			for o in s.near:
				near = minf(near, o.center.distance_to(p))
			var w := p.distance_to(s.center) + maxf(0.0, 3.6 - near) * 4.0
			if near > 2.8 and w < low:
				low = w
				best = c
	return best


## Кого враг убьёт первым: малый отряд, раненый, стрелки без прикрытия. Жертву без нужды не меняет.
func prey(s: Squad) -> Squad:
	var best: Squad = null
	var low := INF
	for o in b.squads:
		if o.team != 0 or not o.alive() or o.inside() or o.hid:
			continue
		var w := o.men.size() / 12.0 * o.power * (0.35 if o.shot > 0.0 else 1.0) + o.center.distance_to(s.center) * 0.035
		if o.shaken > 0.0:
			w -= 0.3
		if o.pikes():
			w += 0.4
		for p in b.squads:
			if p.team == 0 and p != o and p.shot <= 0.0 and p.alive() and p.center.distance_to(o.center) < 3.5:
				w += 0.12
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
	var list := b.squads.filter(func(o: Squad) -> bool: return o.team == 0 and not o.inside() and not o.hid)
	list.sort_custom(func(x: Squad, y: Squad) -> bool: return x.center.distance_squared_to(s.center) < y.center.distance_squared_to(s.center))
	for o: Squad in list:
		# к этому отряду уже идут другие: не стоят в очереди за спинами, а заходят с другого бока
		var c := b.data.cell_at(o.center)
		if s.shot <= 0.0 and s.center.distance_to(o.center) > 3.4 and b.squads.any(func(q: Squad) -> bool: return q != s and q.team == 1 and q.shot <= 0.0 and q.ship == null and q.shaken <= 0.0 and (q.cell == c or q.fighting and q.center.distance_to(o.center) < 1.5)):
			var best := Vector2i(-1, -1)
			var low := INF
			for n: Vector2i in b.data.neighbours(c):
				if b.occupant(n, 1) in [null, s] and b.data.level(n) == b.data.level(c):
					var w := b.data.cell_center(n).distance_to(s.center) + (0.0 if n != s.cell else -1.0)
					for q in b.squads:
						if q != s and q.team == 1 and q.ship == null and q.center.distance_to(b.data.cell_center(n)) < 1.5:
							w += 2.0
					if w < low:
						low = w
						best = n
			if best.x >= 0 and (s.cell == best or b.go(s, best, danger_map(s, o))):
				return
		if _at(s, o):
			return


func _in_shot(s: Squad) -> bool:
	for o in b.squads:
		if o.team == 0 and not o.inside() and not o.hid and o.center.distance_to(s.center) < s.shot * b.sight(s):
			return true
	return false


## Стрелки держат дистанцию: встают, если отряд игрока в пределах выстрела, и отходят от ближников.
func _shooter(s: Squad) -> bool:
	var close: Squad = null
	var d := s.shot * 0.95 * b.sight(s)  # ночью и в тумане видно ближе: иначе встанет и будет смотреть, не стреляя
	for o in b.squads:
		if o.team == 0 and not o.inside() and not o.hid and o.center.distance_to(s.center) < d:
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
