class_name WarCouncil
extends RefCounted
## Отряды игрока сами строят оборону: издалека видят лодки, делят берег и роли, приходят на помощь.
## Командует только теми, кому игрок ничего не приказывал (Squad.own). Приказ игрока всегда важнее.

const PERIOD := 1.0
const SHORE := 3.1            ## ближе этого к месту причаливания не стоят
static var CLEAR := 6.5            ## стрелки без прикрытия держатся от врага не ближе
static var FIRM := 4.0
const BUNCH := 5.0            ## корабли и отряды ближе этого считаются одной угрозой
## Насколько далеко видно корабль. Ночью его выдают факелы.
const SEE := {"clear": 40.0, "night": 30.0, "rain": 26.0, "fog": 17.0}

static var K := {"back": 2.0, "need": 1.25, "all": 0.0, "near": 0.5, "top": 2.0, "lazy": 0.15, "bowlazy": 0.15, "strike": 1.0, "cover": 1.0, "save": 1.0}

var b: Battle
var _wait := 0.4
var _todo: Array[Dictionary] = []
var _free: Array[Squad] = []
var _ways := {}              ## клетка -> сколько идти до остальных: остров не меняется, второй раз не считаем
var _might := 1.0            ## сила всех своих, кто решает сам


func _init(battle: Battle) -> void:
	b = battle


## Сила отряда в налётчиках: здоровье и урон вместе.
static func worth(s: Squad) -> float:
	return s.men.size() * sqrt(s.hp * (1.0 + s.block) * s.dmg / s.cd * (1.0 + 0.4 * (s.sweep - 1))) / 4.35


## Угрозы: что плывёт и что уже на берегу. {id, at, cell, eta, force, sea, foes}
func threats() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var far: float = SEE.get(b.weather, 40.0)
	for sh in b.ships:
		if sh.state == Ship.State.SAIL and sh.dist <= far or sh.state == Ship.State.UNLOAD:
			for s in sh.squads:
				if s.alive() and s.team == 1:
					_add(out, s, sh.land, sh.cell, sh.dist / (Ship.SPEED * b.sail) + 1.5, true)
	for s in b.squads:
		if s.team == 1 and s.ship == null and s.shaken <= 0.0 and s.alive():
			var c := b.data.cell_at(s.center)
			_add(out, s, s.center, c if b.data.is_free(c) else s.cell, 0.0, false)
	return out


func _add(out: Array[Dictionary], s: Squad, at: Vector2, cell: Vector2i, eta: float, sea: bool) -> void:
	for t in out:
		if t.sea == sea and (t.at as Vector2).distance_to(at) < BUNCH and absf(t.eta - eta) < 9.0:
			t.force += worth(s)
			t.foes.append(s)
			t.eta = minf(t.eta, eta)
			return
	out.append({"id": s.id, "at": at, "cell": cell, "eta": eta, "force": worth(s), "sea": sea, "foes": [s]})


func think(dt: float) -> void:
	_wait -= dt
	if not _todo.is_empty():
		_next()
		return
	if _wait > 0.0:
		return
	_wait = PERIOD
	var free: Array[Squad] = []
	var sum := 0.0
	for s in b.squads:
		if s.team != 0 or not s.own or s.shaken > 0.0 or s.ship != null:
			continue
		sum += worth(s)
		if s.fighting or s.chase_id > 0 or not s.todo.is_empty() or s.ambush or s.assault or s.charge or s.volley != Vector2.INF or s.wall_t > 0.0 or s.shelter and s.men.size() < s.full * 0.7 or b.time < s.halt_t:
			continue
		free.append(s)
	_might = maxf(sum, 0.1)
	_halt()
	_dodge()
	_escape()
	if free.is_empty():
		return
	var all := threats()
	if all.is_empty():
		_calm(free)
		return
	all.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.eta < y.eta)
	if K.save > 0.0:
		_save()
	_skills()
	if K.cover > 0.0:
		_hide(free)
	if K.strike > 0.0:
		_strike(free)
	_todo = all
	_free = free


## Угрозы разбираются по одной за шаг: иначе совет большого войска задержал бы кадр.
func _next() -> void:
	var free := _free
	free.assign(free.filter(func(s: Squad) -> bool: return s.alive() and s.own and s.shaken <= 0.0 and not s.fighting and s.chase_id == 0))
	var t: Dictionary = _todo.pop_front()
	if not free.is_empty() and t.foes.any(func(e: Squad) -> bool: return e.alive()):
		_defend(t, free)
	if not _todo.is_empty():
		return
	# кому не хватило дела - запас: держится у домов, поближе к самому трудному месту
	for s in free:
		if _firm(s):
			continue
		if s.shot > 0.0 and not s.near.is_empty():
			_step_back(s)
		if s.role != "reserve":
			s.role = "reserve"
			s.duty = 0


## Стрелков уже рубят, а враг медленнее: вырываются и бегут за свою пехоту, а не гибнут на месте.
func _escape() -> void:
	for s in b.squads:
		if s.team != 0 or not s.own or s.shot <= 0.0 or not s.fighting or s.back_t > 0.0 or s.mode != Squad.Mode.HOLD or s.shaken > 0.0 or s.ship or s.shelter:
			continue
		var foe: Squad = null
		var d := 2.0
		for e in s.near:
			if e.shot <= 0.0 and e.shaken <= 0.0 and e.ship == null and e.center.distance_to(s.center) < d:
				d = e.center.distance_to(s.center)
				foe = e
		if foe == null or foe.speed > s.speed - 0.1 or b.odds(s, foe) > 1.6:
			continue
		var was := s.cell
		_step_back(s)
		if s.cell != was:
			s.back_t = 5.0
			b.shout(s, "Прикройте нас!")


## Стрелки без дела не ждут, пока до них дойдут.
func _step_back(s: Squad) -> void:
	var foe: Squad = null
	var d := CLEAR
	for e in s.near:
		if e.shot <= 0.0 and e.shaken <= 0.0 and e.ship == null and e.center.distance_to(s.center) < d:
			d = e.center.distance_to(s.center)
			foe = e
	if foe == null:
		return
	var t := {"id": foe.id, "at": foe.center, "eta": 0.0, "sea": false, "foes": [foe]}
	var none: Array[Vector2i] = []
	var c := _nest(s, s.cell, t, none, false)
	if c != s.cell and b.go(s, c):
		s.cover_post = Vector2i(-1, -1)


## Свои, кто уже занят этой угрозой.
func _busy(t: Dictionary) -> Array[Squad]:
	return b.squads.filter(func(s: Squad) -> bool: return s.team == 0 and s.alive() and s.shaken <= 0.0 and s.shelter == null and (s.fighting or not s.own) and s.center.distance_to(t.at) < 5.0)


func _defend(t: Dictionary, free: Array[Squad]) -> void:
	var way := _way(t.cell)
	if way.is_empty():
		return
	var need: float = t.force * float(K.need)
	var front: Squad = null
	var line := way[mini(1, way.size() - 1)]
	for s in _busy(t):
		need -= worth(s)
		if s.shot <= 0.0:
			front = s
			line = s.cell
	for s: Squad in free.duplicate():
		if s.shot <= 0.0 and _firm(s) and _on(s, t):  # уже идёт сюда: пусть дойдёт
			need -= worth(s)
			if front == null:
				front = s
				line = s.cell
			free.erase(s)
	var melee: Array[Squad] = free.filter(func(s: Squad) -> bool: return s.shot <= 0.0 and not _hurt(s) and not _firm(s))
	var bows: Array[Squad] = free.filter(func(s: Squad) -> bool: return s.shot > 0.0 and (_on(s, t) or not _firm(s)))
	while not melee.is_empty() and (need > 0.0 or front == null):
		var best: Squad = null
		var top := -INF
		var to := line
		for s: Squad in melee:
			var w := 2.0 if _on(s, t) else 0.0
			var c := line
			if front == null:
				var r := _line(t, way, s)
				c = r[0]
				w += float(r[1]) + (1.0 if s.cls in ["spear", "pike", "heavy", "sword"] else 0.0)
			else:
				w -= s.center.distance_to(b.data.cell_center(line)) / s.speed
			if w > top:
				top = w
				best = s
				to = c
		if best == null:
			break  # с этого берега до дороги врага не дойти
		line = to
		melee.erase(best)
		free.erase(best)
		need -= worth(best)
		if front == null:
			front = best
			_send(best, t, "front", line, "Лодки! Встречаем!" if t.sea else "Держим строй!")
		else:
			_send(best, t, "flank", _side(line, way, best), "Захожу сбоку!")
	for s: Squad in bows:
		if need <= -t.force and front != null:
			break
		free.erase(s)
		need -= worth(s) * 1.5
		_send(s, t, "shoot", _nest(s, line, t, way, front != null), "Встаём за пехотой!" if front != null else "Стрелки, на высоту!")


## Сколько клеток идти отряду до любого места острова.
func _reach(s: Squad) -> Dictionary:
	var c := b.data.cell_at(s.center)
	if s.mode == Squad.Mode.HOLD or not b.data.is_free(c):
		c = s.cell
	if not _ways.has(c):
		_ways[c] = b.data._steps(c, 99.0)
	return _ways[c]


## Куда враг пойдёт с места c: дорога к ближайшему целому дому.
func _way(c: Vector2i) -> Array[Vector2i]:
	var doors := {}
	for h in b.houses:
		if not h.burnt:
			for d in h.doors:
				doors[d] = true
	return b.data.find_path(c, doors)


## Где встретить: на дороге врага, там, куда отряд успеет раньше него. Верх подъёма и узкое место лучше. [клетка, оценка]
func _line(t: Dictionary, way: Array[Vector2i], s: Squad) -> Array:
	var steps := _reach(s)
	var best := s.cell
	var top := -INF
	var want := minf(K.back if t.sea else 1.0, way.size() - 1.0)
	var foe_v := 1.2
	var wary := 0.0 if t.sea else clampf(t.force / _might * 1.6 - 0.6, 0.0, 1.0)  # врагов больше: не бежим навстречу, держим выгодное место
	if s.spears() and not t.sea:
		wary = 1.0
	for e: Squad in t.foes:
		foe_v = maxf(foe_v, e.speed)
	var at := 0.0
	for i in way.size():
		var c := way[i]
		if i > 0:
			at += b.data.hop(way[i - 1], c)
		if not steps.has(c) or b.occupant(c, 0) and not b.occupant(c, 0).own:
			continue
		var w: float = -absf(i - want) * K.near * (1.0 - wary)
		if way.size() > 1 and _wash(b.data.cell_center(c)):
			w -= 5.0  # нос корабля сбивает стоящих у воды
		if i > 0 and b.data.level(way[i - 1]) < b.data.level(c):
			w += K.top * (1.0 + wary)
		w += (8 - b.data.neighbours(c).size()) * 0.12
		var mine := float(steps[c]) * b.data.cell / s.speed
		var foe: float = t.eta + at * b.data.cell / foe_v
		w -= mine * (K.lazy + wary * 0.5) + (3.0 + minf(mine - foe, 12.0) * 0.3 if mine > foe - 1.0 else 0.0)
		if w > top:
			top = w
			best = c
	return [best, top]


## Место для захода сбоку: рядом со строем, но не за спиной у него и не на дороге.
func _side(line: Vector2i, way: Array[Vector2i], s: Squad) -> Vector2i:
	var best := line
	var low := INF
	for x in range(-2, 3):
		for z in range(-2, 3):
			var c := line + Vector2i(x, z)
			if c == line or not b.data.is_free(c) or b.occupant(c, 0) not in [null, s] or b.data.level(c) != b.data.level(line):
				continue
			var w := absf(Vector2(x, z).length() - 1.0) + (0.8 if c in way else 0.0) + (4.0 if _wash(b.data.cell_center(c)) else 0.0) + 0.04 * s.center.distance_to(b.data.cell_center(c))
			if w < low:
				low = w
				best = c
	return best


## Ближайшее место причаливания, куда вот-вот придёт корабль. Стоять ближе SHORE нельзя: нос сбивает с ног.
func _wash(p: Vector2) -> bool:
	for sh in b.ships:
		if sh.state == Ship.State.SAIL and sh.land.distance_to(p) < SHORE:
			return true
	return false


## Закрывает ли своя пехота место p от врага, стоящего в foe. line - где встанет строй, который ещё идёт.
func _covered(p: Vector2, foe: Vector2, line: Vector2) -> bool:
	var far := foe.distance_to(p)
	if line != Vector2.INF and _between(line, p, foe, far):
		return true
	for g in b.squads:
		if g.team == 0 and g.shot <= 0.0 and g.shaken <= 0.0 and g.shelter == null and g.ship == null and g.alive() and _between(g.center, p, foe, far):
			return true
	return false


func _between(g: Vector2, p: Vector2, foe: Vector2, far: float) -> bool:
	return g.distance_to(p) > 1.0 and foe.distance_to(g) < far and Geometry2D.get_closest_point_to_segment(g, p, foe).distance_to(g) < 1.7


## Насколько стрелкам опасно в месте p: до врага без своих впереди должно быть не меньше CLEAR.
func _peril(p: Vector2, t: Dictionary, line: Vector2) -> float:
	var out := 0.0
	var y := b.data.height_at(p)
	var spots: Array[Vector2] = []
	if t.sea:
		spots.append(t.at)
	for e in b.squads:
		if e.team == 1 and e.ship == null and e.shaken <= 0.0 and e.shot <= 0.0 and e.alive():
			spots.append(e.center)
	for q in spots:
		var d := q.distance_to(p)
		if d >= CLEAR:
			continue
		var gap := (CLEAR - d) * (0.45 if absf(y - b.data.height_at(q)) > 0.7 else 1.0)
		out = maxf(out, gap * (0.25 if _covered(p, q, line) else 1.0) + (2.0 if d < 1.8 else 0.0))
	return out


## Гнездо стрелков: достаёт до места боя, за спиной у своих или на высоте. К врагу без прикрытия не подходят и мимо него не бегут.
func _nest(s: Squad, line: Vector2i, t: Dictionary, way: Array[Vector2i], front: bool) -> Vector2i:
	var at := b.data.cell_center(line)
	var foe: Vector2 = t.at
	var guard := at if front else Vector2.INF
	var out := (at - foe).normalized() if at.distance_to(foe) > 0.5 else -at.normalized()
	var good: Array = []
	var h0 := b.data.height_at(at)
	var steps := _reach(s)
	var list := {s.cell: true}
	for x in range(-4, 5):
		for z in range(-4, 5):
			list[line + Vector2i(x, z)] = true
	for c: Vector2i in list:
		if front and c == line or not b.data.is_free(c) or b.occupant(c, 0) not in [null, s] or b.data.woods.has(c) or not steps.has(c):
			continue
		var p := b.data.cell_center(c)
		var d := p.distance_to(foe)
		var up := b.data.height_at(p) - h0
		var reach := s.shot + clampf(up * 0.7, -1.5, 2.8) - 0.6
		var w := up * 1.4 + (p - at).normalized().dot(out) * 1.2 - (maxf(0.0, d - reach) * 1.5 + 2.0 if d > reach else 0.0)
		if d < reach and b.wall_between(p, b.data.height_at(p), foe, b.data.height_at(foe), s.pierce):
			w -= 2.5  # дом загораживает
		if front:
			w -= absf(p.distance_to(at) - 2.4) * 0.5  # сразу за строем: и достают, и под защитой
		w -= _peril(p, t, guard) * 2.2 + (1.2 if c in way else 0.0) + (5.0 if _wash(p) else 0.0)
		var mine := float(steps[c]) * b.data.cell / s.speed
		w -= mine * float(K.bowlazy) + (2.0 if mine > t.eta + 3.0 else 0.0)
		if c == s.cell:
			w += 1.3  # без заметной выгоды не бегают
		good.append([w, c])
	good.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	for q: Array in good.slice(0, 5):
		if q[1] == s.cell or _safe_way(s, q[1], t, guard):
			return q[1]
	return s.cell


## Настоящая дорога к новому месту, со всеми обходами скал, не ведёт под мечи.
func _safe_way(s: Squad, c: Vector2i, t: Dictionary, line: Vector2) -> bool:
	if not b._clean_way(s, c):
		return false
	var route := b.find_route(s, c, b._blades(s))
	if route.is_empty():
		return false
	var limit := maxf(_peril(s.center, t, line), 1.2) + 0.3
	for i in range(1, route.size()):
		var a: Vector2 = route[i - 1][0]
		var z: Vector2 = route[i][0]
		var n := maxi(1, ceili(a.distance_to(z) / 2.0))
		for k in range(1, n + 1):
			if _peril(a.lerp(z, float(k) / n), t, line) > limit:
				return false
	return true


## Отряд уже занят этой угрозой: первый из врагов мог погибнуть, но угроза та же.
func _on(s: Squad, t: Dictionary) -> bool:
	return s.duty == t.id or s.duty > 0 and t.foes.any(func(e: Squad) -> bool: return e.id == s.duty)


## Только что вышел выполнять решение: несколько секунд его не меняют, если впереди не причаливает корабль.
func _firm(s: Squad) -> bool:
	return s.mode == Squad.Mode.MARCH and b.time - s.sent_t < FIRM and not _wash(b.data.cell_center(s.cell))


func _hurt(s: Squad) -> bool:
	return s.men.size() < s.full * 0.34


func _send(s: Squad, t: Dictionary, role: String, c: Vector2i, text: String) -> void:
	var fresh: bool = not _on(s, t) or s.role != role
	s.duty = t.id if _on(s, t) else s.duty
	var wet: bool = t.sea and _wash(b.data.cell_center(s.cell))
	if role == "shoot":
		if c == s.cell or not fresh and s.mode == Squad.Mode.MARCH and _peril(b.data.cell_center(s.cell), t, Vector2.INF) < 1.0:
			s.role = role
			s.duty = t.id
			return
	elif not fresh and not wet and (s.near.any(func(e: Squad) -> bool: return e.ship == null and e.center.distance_to(s.center) < 5.5) or s.cell_far(c) < 2):
		return  # уже на месте или рядом враг: дальше решают сами бойцы
	if c != s.cell:
		if b.occupant(c, 0) not in [null, s]:
			c = b._beside(s, c)
		if c.x < 0 or c != s.cell and not b.go(s, c):
			return
		s.sent_t = b.time
		s.cover_post = Vector2i(-1, -1)
		if fresh and s.cell_far(b.data.cell_at(s.center)) > 1:
			b.shout(s, text)
	s.role = role
	s.duty = t.id


## Корабль сейчас причалит прямо в строй: отступают на шаг.
func _dodge() -> void:
	for sh in b.ships:
		if sh.state != Ship.State.SAIL or sh.dist > 14.0:
			continue
		for s in b.squads:
			if s.team != 0 or not s.own or s.fighting or s.ship or s.shelter or s.shaken > 0.0 or s.mode != Squad.Mode.HOLD or s.center.distance_to(sh.land) > SHORE - 0.2:
				continue
			var best := Vector2i(-1, -1)
			var low := INF
			var steps := b.data._steps(s.cell, 3.5)
			for c: Vector2i in steps:
				var p := b.data.cell_center(c)
				if b.occupant(c, 0) == null and not _wash(p) and steps[c] + absf(p.distance_to(sh.land) - SHORE) * 0.3 < low:
					low = steps[c] + absf(p.distance_to(sh.land) - SHORE) * 0.3
					best = c
			if best.x >= 0 and b.go(s, best):
				s.cover_post = Vector2i(-1, -1)
				b.shout(s, "От воды! Сейчас причалят!")


## Враг уже близко и идёт на отряд: на ходу его не встречают, останавливаются и смыкают строй. Копьям это важнее всего.
func _halt() -> void:
	for s in b.squads:
		if s.team != 0 or not s.own or s.mode != Squad.Mode.MARCH or s.shot > 0.0 or s.chase_id > 0 or s.charge or s.shaken > 0.0 or s.ship or s.shelter or s.role == "cover":
			continue
		for e in s.near:
			if e.ship or e.shaken > 0.0 or e.shot > 0.0 or e.center.distance_to(s.center) > (5.5 if s.spears() else 3.6):
				continue
			if e.mode != Squad.Mode.MARCH or e.sample(e.gone + 1.0).distance_to(s.center) > e.sample(e.gone).distance_to(s.center) - 0.4:
				continue  # сам не подходит: ждать нечего, иначе отряд то идёт, то останавливается
			var c := b._nearest_free(s.center, s.men[0].y)
			if c.x < 0 or c == s.cell or b.occupant(c, 0) not in [null, s]:
				break
			s.cell = c
			s.anchor = b.data.cell_center(c)
			s.mode = Squad.Mode.HOLD
			s.path.clear()
			s.path_cells.clear()
			s.lengths = PackedFloat32Array()
			s.gone = 0.0
			for m in s.men:
				m.prog = 1e6
				m.best = m.prog
				m.trail.clear()
			s.face = atan2(e.center.x - s.anchor.x, e.center.y - s.anchor.y)
			s.reform()
			s.duty = -1
			s.halt_t = b.time + 3.0
			break


## Остатки отряда не гибнут зря: если рядом намного больше врагов, уходят в целый дом лечиться. Цена отхода та же, что у приказа.
func _save() -> void:
	for s in b.squads:
		if s.team != 0 or not s.own or not s.fighting or s.men.size() > s.full * 0.4 or s.shaken > 0.0 or s.ship or s.shelter or s.mode != Squad.Mode.HOLD or s.back_t > 0.0 or s.relic == "phoenix":
			continue
		var close := 0.0
		for e in s.near:
			if e.center.distance_to(s.center) < 4.0 and e.shaken <= 0.0:
				close += worth(e)
		if close < worth(s) * 1.5:
			continue
		s.back_t = 6.0
		for h in b.houses:
			if h.burnt or h.heat > 0.0 or b.guest(h) != null or h.pos.distance_to(s.center) > 16.0 or b.squads.any(func(e: Squad) -> bool: return e.team == 1 and e.ship == null and e.center.distance_to(h.pos) < 5.0):
				continue
			var price := b._price(s, h.doors[0])
			if b.enter_house(s, h):
				s.toll = price
				s.toll_t = 6.0
				s.cover_post = Vector2i(-1, -1)
				b.shout(s, "Нас мало, отходим!", true)
				break


## Приёмы пускают в ход сами: щиты под стрелами и против толпы, удар оземь в гуще, залп по скоплению.
func _skills() -> void:
	for s in b.squads:
		if s.team != 0 or not s.own or s.ability_cd > 0.0 or s.shaken > 0.0 or s.shelter or s.ship or s.near.is_empty() or s.mode != Squad.Mode.HOLD:
			continue
		var close := 0.0
		var pack: Squad = null
		var low := INF
		for e in s.near:
			if e.ship != null or e.shaken > 0.0:
				continue
			var d := e.center.distance_to(s.center)
			if d < 3.0:
				close += worth(e)
			if d < low:
				low = d
				pack = e
		if pack == null:
			continue
		match s.ability:
			"wall":
				if s.fire_t > 1.0 and not s.fighting or s.fighting and close > worth(s) * 1.4:
					b.use_ability(s)
			"rage":
				if s.fighting and close > worth(s) * 0.5:
					b.use_ability(s)
			"slam":
				if s.fighting and b._enemies_near(s.center, 2.4, 0).size() >= 4:
					b.use_ability(s)
			"volley":
				if pack.men.size() >= 5 and low > 2.5 and low < 8.5 and not pack.fighting:
					b.use_ability(s, pack.center + (pack.sample(pack.gone + pack.speed) - pack.sample(pack.gone) if pack.mode == Squad.Mode.MARCH else Vector2.ZERO))
			"charge":
				if not s.fighting and low > 2.6 and low < 6.5 and not pack.spears() and b.odds(s, pack) > 0.8:
					var c := b.data.cell_at(pack.center)
					if b.data.is_free(c) and b.can_charge(s, c):
						b.use_ability(s, b.data.cell_center(c))


## Под стрелами без дела не стоят: ближники бросаются на стрелков, если те без охраны, иначе уходят за дом или скалу.
func _hide(free: Array[Squad]) -> void:
	for s: Squad in free.duplicate():
		if s.fire_t <= 0.0 or s.shot > 0.0 or s.mode != Squad.Mode.HOLD or s.back_t > 0.0:
			continue
		var foe: Squad = null
		var low := 11.0
		var guard := false
		for e in b.squads:
			if e.team == 1 and e.ship == null and e.shaken <= 0.0 and e.alive():
				var d := e.center.distance_to(s.center)
				if e.shot > 0.0 and d < low:
					low = d
					foe = e
				guard = guard or e.shot <= 0.0 and d < 5.0
		if foe == null or guard:
			continue
		var steps := b.data._steps(s.cell, 5.5)
		var at := b.data.cell_at(foe.center)
		if steps.has(at) and s.cls != "pike" and b.odds(s, foe) > 1.3:
			var was := s.cell
			var c := b._meet(s, foe)
			if c.x >= 0 and (c == s.cell or b.go(s, c)):
				s.cover_post = was
				s.chase_id = foe.id
				free.erase(s)
				b.shout(s, "На стрелков!")
				continue
		var best := Vector2i(-1, -1)
		var top := 0.0
		for c: Vector2i in steps:
			if steps[c] > 3.0 or b.occupant(c, 0) not in [null, s]:
				continue
			var w := _shelter(c, foe) - float(steps[c]) * 0.2
			if w > top:
				top = w
				best = c
		if best == s.cell:
			free.erase(s)
		elif best.x >= 0 and _shelter(s.cell, foe) < 0.5 and b.go(s, best):
			s.cover_post = Vector2i(-1, -1)
			s.back_t = 5.0
			s.role = "cover"
			free.erase(s)
			b.shout(s, "В укрытие!")


## Насколько клетка закрыта от стрелков: между ними дом или уступ, или туда не достают.
func _shelter(c: Vector2i, foe: Squad) -> float:
	var p := b.data.cell_center(c)
	if p.distance_to(foe.center) > foe.shot + 1.0:
		return 0.6
	var to := (foe.center - p).normalized()
	for h in b.houses:
		var v := h.pos - p
		if v.length() < 2.6 and v.dot(to) > 0.0 and absf(v.cross(to)) < 0.7 and absf(h.y - b.data.height_at(p)) < 0.6:
			return 1.0
	if b.data.height_at(p + to * 1.6) > b.data.height_at(p) + 0.6:
		return 0.9
	return 0.0


## Пока одни держат врага, свободный отряд рядом бьёт его сбоку или со спины.
func _strike(free: Array[Squad]) -> void:
	for s: Squad in free.duplicate():
		if s.shot > 0.0 or s.cls == "pike" or s.cls == "spear" and not b._few(s) or s.role == "front" or _hurt(s) or s.back_t > 0.0:
			continue
		var best: Squad = null
		var low := 7.0
		for e in s.near:
			if not e.fighting or e.shaken > 0.0 or e.ship != null or e.boss != "" and s.cls == "cavalry":
				continue
			var held := b.squads.any(func(o: Squad) -> bool: return o.team == 0 and o != s and o.fighting and o.shot <= 0.0 and o.center.distance_to(e.center) < 2.6)
			var bows := e.men.any(func(m: Soldier) -> bool: return m.target != null and m.target.squad.team == 0 and m.target.squad.shot > 0.0)
			var d := e.center.distance_to(s.center)
			if (held or bows) and d < low and b.data._steps(s.cell, 5.5).has(b.data.cell_at(e.center)):
				low = d
				best = e
		if best == null:
			continue
		var f := Vector2(sin(best.face), cos(best.face))
		var into := Vector2i(-1, -1)
		var top := -INF
		for n: Vector2i in b.data.neighbours(b.data.cell_at(best.center)):
			if b.occupant(n, 0) in [null, s]:
				var v := (b.data.cell_center(n) - best.center).normalized()
				var w := -v.dot(f) - s.center.distance_to(b.data.cell_center(n)) * 0.25
				if w > top:
					top = w
					into = n
		var was := s.cell
		if into.x < 0 or into != s.cell and not b.go(s, into):
			continue
		if s.cover_post.x < 0:
			s.cover_post = was
		s.chase_id = best.id
		s.role = "flank"
		free.erase(s)
		b.shout(s, "Бьём сбоку!")


## Врага нет: израненные идут по домам лечиться.
func _calm(free: Array[Squad]) -> void:
	for s in free:
		s.duty = 0
		s.role = ""
		if s.shelter == null and s.men.size() < s.full * 0.75 and s.mode == Squad.Mode.HOLD:
			var h := b.nearest_shelter(s)
			if h and b.enter_house(s, h):
				return
