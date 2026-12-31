class_name Battle
extends RefCounted
## Бой без графики. Шаг фиксирован (TICK), поэтому бой одинаков в игре, в тестах и в нагрузочных прогонах.

signal event(kind: String, pos: Vector3, extra: Variant)

const TICK := 0.05
const PIKE_WEAR := 0.01        ## износ копейной стены от одного упёршегося врага, в секунду
const ASHORE := 7                ## больше кораблей у берега не держим: старые уходят
const CROWD := 80               ## пока врагов на острове больше, новая волна ждёт в море: иначе телефон не успевает
const G := 9.0
const AGGRO := 2.1             ## на каком расстоянии ввязываются стрелки и копейщики
const SIGHT := 4.0             ## ближники видят врага за две клетки
const LEASH := 3.5             ## и не уходят дальше этого от своего места
const CHASE := 6.5              ## на сколько ближники отбегают от своего места за тем, кто пробегает мимо
const RADIUS := 0.15
const GRIT := 0.5             ## насколько слабее ранит обычный удар: стычка длится дольше двух-трёх взмахов
const LIE := 3.9               ## сколько секунд от гибели до того, как тело ушло в землю

var data: IslandData
var rng := RandomNumberGenerator.new()
var squads: Array[Squad] = []
var corpses: Array[Soldier] = []
var away: Array = []             ## командиры, уплывшие с острова: они живы
var gore := {}                   ## засохшая кровь: клетка сетки -> [место, сколько натекло]. На бой не влияет
var arrows: Array[Dictionary] = []
var stuck: Array[Dictionary] = []
var ships: Array[Ship] = []
var houses: Array[House] = []
var time := 0.0
var step_no := 0
var landing_cells: Array[Dictionary] = []
var waves: Array = []          ## [{at, ships: [{model, squads: [[класс, число]], side}]}]
var wave := 0
var wave_timer := 6.0
var over := 0                  ## 0 идёт, 1 победа, -1 поражение
var brain: EnemyBrain
var council: WarCouncil
var arena := false            ## бой для просмотра: кончается, когда одной стороны не стало
var self_rule := false        ## отряды без приказа сами строят оборону
var barriers: Array[Barrier] = []
var kills := 0
var hold := 0.0              ## «Продержаться ночь»: сколько секунд до рассвета с начала боя, 0 - обычный бой
var army := 0                ## сколько воинов у игрока было в лучший момент
var wave_men := 0            ## сколько было, когда вышла последняя волна
var eased := false           ## передышка после тяжёлой волны уже добавлена
var since := 0.0             ## сколько прошло после выхода последней волны
var _shout_t := 0.0
var weather := "clear"
# регуляторы осады (Siege.apply), 1 - как обычно
var swarm := 1.0             ## во сколько раз больше врагов в волне
var might := 1.0             ## сила врагов
var sail := 1.0              ## скорость кораблей
var rest := 1.0              ## пауза между волнами
var grit := GRIT
var supplies := 0            ## запас на укрепления перед боем
var last_action := 0.0       ## когда в последний раз кого-то ранили или жгли дом
var queue_events := false
var _queue: Array = []
var _next := 1
var _grid: Dictionary = {}
var _all: Array[Soldier] = []
var rescued := 0             ## сколько раз застрявшего пришлось перенести к своим (для проверок)
var _searched := -1          ## шаг, на котором уже искали обход
var _seek := 0


func _init(d: IslandData, seed_value := 1) -> void:
	data = d
	d.bake_nav()
	rng.seed = seed_value
	landing_cells = d.landings()
	brain = EnemyBrain.new(self)
	council = WarCouncil.new(self)
	for m: String in ["house_a", "house_b", "house_c", "house_d", "chapel"]:
		var i := 0
		for p: Array in d.props.get(m, []):
			var h := House.new()
			h.model = m
			h.index = i
			h.pos = Vector2(p[0], p[2])
			h.y = p[1]
			h.cell = d.cell_at(h.pos)
			for o: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
				if d.is_free(h.cell + o) and d.level(h.cell + o) == d.level(h.cell):
					h.doors.append(h.cell + o)
			if h.doors.is_empty():  # дом у самой кромки: подходят с ближних клеток
				for x in range(-2, 3):
					for z in range(-2, 3):
						var k := h.cell + Vector2i(x, z)
						if d.is_free(k) and d.level(k) == d.level(h.cell):
							h.doors.append(k)
			if h.doors.is_empty():
				i += 1
				continue
			houses.append(h)
			i += 1


## Пока шаг считается на другом ядре, события копятся и раздаются потом в главном потоке.
func _say(kind: String, pos: Vector3, extra: Variant) -> void:
	if queue_events:
		_queue.append([kind, pos, extra])
	else:
		event.emit(kind, pos, extra)


func flush_events() -> void:
	var q := _queue
	_queue = []
	for e: Array in q:
		event.emit(e[0], e[1], e[2])


## Возглас над отрядом: игрок видит, что задумал враг. Не чаще раза в секунду с лишним.
func shout(s: Squad, text: String, loud := false) -> void:
	if s.men.is_empty() or not loud and _shout_t > time:
		return
	_shout_t = time + 1.4
	_say("shout", Vector3(s.center.x, s.men[0].y, s.center.y), [s, text])


func by_id(id: int) -> Squad:
	if id > 0:
		for s in squads:
			if s.id == id and s.alive():
				return s
	return null


## Есть ли ещё корабли с людьми.
func at_sea() -> bool:
	return ships.any(func(s: Ship) -> bool: return s.state == Ship.State.SAIL or s.state == Ship.State.UNLOAD)


# ---------- состав ----------
func add_squad(team: int, cls: String, count: int, cell: Vector2i, power := 1.0) -> Squad:
	var s := Squad.new()
	s.setup(cls, power)
	s.id = _next
	s.team = team
	s.full = count
	s.cell = cell
	s.anchor = data.cell_center(cell)
	s.center = s.anchor
	s.title = UnitTypes.T[cls].title
	s.face = atan2(s.anchor.x, s.anchor.y)
	for i in count:
		_add_man(s)
	s.take_slots()
	for m in s.men:
		_place(m, spot(s, m.slot))
	squads.append(s)
	_next += 1
	return s


func _add_man(s: Squad) -> Soldier:
	var m := Soldier.new()
	m.id = _next * 100 + s.men.size()
	m.temper = Soldier.nature(m.id) if not s.elite else Soldier.CALM
	m.squad = s
	m.team = s.team
	m.hp = s.hp
	m.yaw = s.face
	m.cool = rng.randf() * 0.6
	m.walk = rng.randf() * TAU
	s.men.append(m)
	return m


func _place(m: Soldier, p: Vector2) -> void:
	var y := data.height_at(m.squad.anchor)
	m.pos = data.nearest_stand(data.push_out(p, RADIUS), y)
	m.prev = m.pos
	m.home = p
	m.y = data.floor_at(m.pos, y + 0.3)
	m.prev_y = m.y


## Место бойца в строю. Если там стена, дом или дерево, берётся ближайшее свободное на том же ярусе.
func spot(s: Squad, i: int) -> Vector2:
	var key := [s.anchor, snappedf(s.face, 0.01), s.men.size(), s.form, s.wall_t > 0.0, barriers.size(), s.wide, s.shift]
	if key != s.spots_key:
		s.spots_key = key
		s.spots.clear()
		var y := data.height_at(s.anchor)
		var free := data.room(data.cell_at(s.anchor))
		var late: Array[int] = []
		for k in s.men.size():
			var p := s.hold_slot(k)
			s.spots.append(p)
			if not data.can_stand(p, y) or not data.clear_line(s.anchor, y, p) or _fenced(p, y):
				late.append(k)
		for k in late:
			var want := s.spots[k]
			var gap := 0.3 if s.spacing() < 0.4 else s.spacing() * 0.95
			while gap > 0.1:
				var best := Vector2.INF
				var low := INF
				for q in free:
					var w := q.distance_squared_to(want)
					if w < low:
						var ok := not _fenced(q, y)
						for j in s.men.size() if ok else 0:
							if (not j in late or j < k) and s.spots[j].distance_squared_to(q) < gap * gap:
								ok = false
								break
						if ok:
							low = w
							best = q
				if best != Vector2.INF:
					s.spots[k] = best
					break
				gap -= 0.09
			if gap <= 0.1 and not free.is_empty():  # совсем тесно: лучше стоять вплотную, чем целиться в скалу
				s.spots[k] = free[(k * 7) % free.size()]
	return s.spots[i] if i < s.spots.size() else s.anchor


func player_squads() -> Array[Squad]:
	return squads.filter(func(s: Squad) -> bool: return s.team == 0)


func count(team: int) -> int:
	var n := 0
	for s in squads:
		if s.team == team:
			n += s.men.size()
	return n


## Клетки для начальной расстановки: у дверей домов, по одной на дом.
func deploy_cells(n: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for pass_no in 2:
		for h in houses:
			for c in h.doors:
				if out.size() < n and not c in out:
					out.append(c)
					if pass_no == 0:
						break
	return out


## Отряд из похода: {cls, level, title, hero}.
func add_squad_hero(t: Dictionary, cell: Vector2i) -> Squad:
	var h: Dictionary = t.get("hero", {})
	var n := UnitTypes.squad_size(t.cls, t.level) + (2 if h.get("trait", "") == "drill" else 0)
	var s := add_squad(0, t.cls, n, cell, UnitTypes.LEVEL_POWER[t.level])
	s.title = t.get("title", s.title)
	s.hero = h
	Roster.apply(s, h)
	return s


## Доводит отряд до n бойцов: новые встают рядом со своими, лишние уходят.
func resize_squad(s: Squad, n: int) -> void:
	n = maxi(1, int(n * 0.6) if s.mounted else n)
	while s.men.size() > n:
		s.men.pop_back()
	var lead: Soldier = s.men[0]
	while s.men.size() < n:
		var id := 0
		for o in s.men:
			id = maxi(id, o.id)
		var m := _add_man(s)
		m.id = id + 1
		m.temper = Soldier.nature(m.id) if not s.elite else Soldier.CALM
		m.pos = data.nearest_stand(data.push_out(lead.pos + Vector2.from_angle(rng.randf() * TAU) * 0.35, RADIUS), lead.y)
		m.prev = m.pos
		m.y = data.floor_at(m.pos, lead.y + 0.3)
		m.prev_y = m.y
		m.home = lead.home
		m.prog = lead.prog
		m.best = m.prog
	s.full = n
	s.take_slots()
	if s.mode == Squad.Mode.HOLD and time <= 0.0:
		for m in s.men:
			_place(m, spot(s, m.slot))


## Где поставить подкрепление: у дома, подальше от врага.
func muster_cell() -> Vector2i:
	var best := Vector2i(-1, -1)
	var top := 0.0
	for c in deploy_cells(40):
		if occupant(c, 0) != null:
			continue
		var w := 12.0
		for e in squads:
			if e.team == 1 and e.ship == null and e.alive():
				w = minf(w, e.center.distance_to(data.cell_center(c)))
		if w > top + 0.01:
			top = w
			best = c
	return best


# ---------- приказы ----------
func can_go(s: Squad, cell: Vector2i) -> bool:
	return data.is_free(cell) and not find_route(s, cell).is_empty()


func occupant(cell: Vector2i, team: int) -> Squad:
	for s in squads:
		if s.team == team and s.cell == cell:
			return s
	return null


## Приказ игрока. Если клетка занята своим отрядом, отряды меняются местами.
func order(s: Squad, cell: Vector2i, charge := false) -> bool:
	if not s.alive() or s.shaken > 0.0 or not data.is_free(cell) or not _off_boat(s):
		return false
	s.own = false
	s.escort_id = 0
	s.cover_post = Vector2i(-1, -1)
	s.todo.clear()
	s.assault = false
	s.chase_id = 0
	s.ambush = false
	s.hid = false
	s.wait_signal = false
	var other := occupant(cell, s.team)
	var from := s.cell
	var price := 0.0 if charge else _price(s, cell)
	if not go(s, cell, {}, charge):
		return false
	if price > 0.0 and s.toll_t <= 0.0:
		s.toll = price
		s.toll_t = 6.0
	if other and other != s:
		go(other, from)
	s.firm_t = 0.0
	s.firm = squads.any(func(e: Squad) -> bool: return e.team != s.team and e.alive() and e.ship == null and e.shaken <= 0.0 and minf(e.center.distance_to(data.cell_center(cell)), e.center.distance_to(s.center)) < 9.0)
	return true


## Сколько бойцов стоит отход из схватки: при равных силах чуть меньше половины, против толпы больше, при явном перевесе единицы.
func _price(s: Squad, cell: Vector2i) -> float:
	var held := 0
	for m in s.men:
		held += int(m.target != null and m.target.squad.shot <= 0.0 and m.target.pos.distance_to(m.pos) < 1.6)
	if held * 4 < s.men.size():
		return 0.0
	var foes := 0.0
	var side := Vector2.ZERO
	for e in s.near:
		if e.shot <= 0.0 and e.shaken <= 0.0 and e.center.distance_to(s.center) < 4.0:
			foes += e.men.size() * (5.0 if e.big() or e.boss != "" else 1.0)
			side += e.center - s.center
	if foes <= 0.0 or (data.cell_center(cell) - s.center).normalized().dot(side.normalized()) > 0.6:
		return 0.0  # идут вперёд, сквозь врага
	return s.men.size() * clampf(0.42 * pow(foes / s.men.size(), 0.9), 0.08, 0.75)


## Отходящих рубят в спину, пока не выйдут из схватки. Только тех, до кого враг дотянется.
func _toll(s: Squad) -> void:
	s.toll_t = maxf(0.0, s.toll_t - TICK)
	if s.toll < 0.5 or s.toll_t <= 0.0:
		return
	if step_no % 3 == s.id % 3:
		for m in s.men:
			for e in _enemies_near(m.pos, 1.3, m.team):
				if e.squad.shot <= 0.0 and e.down <= 0.0 and absf(e.y - m.y) < 0.75:
					e.swing = maxf(e.swing, 0.0)
					e.fired = true
					_hurt(m, 1e4, (m.pos - e.pos).normalized() * 1.5, e)
					return


## Расстановка до боя: отряд сразу встаёт на клетку, занятая клетка меняется местами.
func station(s: Squad, cell: Vector2i) -> void:
	var other := occupant(cell, s.team)
	var from := s.cell
	for p: Array in [[s, cell], [other, from]]:
		var q: Squad = p[0]
		if q == null:
			continue
		q.cell = p[1]
		q.todo.clear()
		q.assault = false
		q.chase_id = 0
		q.ambush = false
		q.wait_signal = false
		q.anchor = data.cell_center(q.cell)
		q.center = q.anchor
		q.mode = Squad.Mode.HOLD
		q.path.clear()
		q.lengths = PackedFloat32Array()
		q.face = atan2(q.anchor.x, q.anchor.y)
		for m in q.men:
			_place(m, spot(q, m.slot))
			m.yaw = q.face
			m.prev_yaw = q.face
			m.show()


## Натиск идёт только по прямой: тот же ярус, ровная свободная полоса, есть где разогнаться.
func can_charge(s: Squad, cell: Vector2i) -> bool:
	var to := data.cell_center(cell)
	var d := to.distance_to(s.center)
	var from := data.cell_at(s.center)
	return d > 2.2 and d <= float(UnitTypes.ABILITIES.charge.reach) and data.is_free(from) and data.is_free(cell) and data.level(from) == data.level(cell) and data.straight(s.center, to)


func _charge(s: Squad, cell: Vector2i) -> bool:
	if not can_charge(s, cell):
		return false
	s.anchor = s.center
	s.path.assign([s.center, data.cell_center(cell)])
	s.path_cells.assign([Vector2i(-1, -1), cell])
	s.lengths = PackedFloat32Array([0.0, s.path[0].distance_to(s.path[1])])
	s.cell = cell
	s.gone = 0.0
	s.charge = true
	s.wall_t = 0.0
	s.volley = Vector2.INF
	s.mode = Squad.Mode.MARCH
	var u := (s.path[1] - s.path[0]).normalized()
	s.face = atan2(u.x, u.y)
	s.reform()
	for m in s.men:
		m.prog = clampf((m.pos - s.path[0]).dot(u), 0.0, s.lengths[1])
		m.best = m.prog
	return true


func set_form(s: Squad, f: int) -> void:
	s.form = f
	for m in s.men:
		m.calm = false
	s.reform()


## Отправляет отряд в дом: там он в безопасности и понемногу пополняется, пока дом не подожгут.
func enter_house(s: Squad, h: House) -> bool:
	if h.burnt or h.heat > 0.0 or not s.wounded() or s.shaken > 0.0 or guest(h) not in [null, s]:
		return false
	if s.shelter == h:
		return true
	var best := Vector2i(-1, -1)
	var low := INF
	for c in h.doors:
		var o := occupant(c, 0)
		if o and o != s:
			continue
		var way := data.find_path(data.cell_at(s.anchor) if data.is_free(data.cell_at(s.anchor)) else s.cell, {c: true})
		if not way.is_empty() and way.size() < low:
			low = way.size()
			best = c
	if best.x < 0:
		return false
	if not (s.mode == Squad.Mode.HOLD and s.cell == best) and not go(s, best):
		return false
	s.shelter = h
	return true


## Кто уже занял дом.
func guest(h: House) -> Squad:
	for s in squads:
		if s.shelter == h:
			return s
	return null


## Ближайший дом, где отряд может восстановиться.
func nearest_shelter(s: Squad) -> House:
	var list := houses.duplicate()
	list.sort_custom(func(a: House, b: House) -> bool: return a.pos.distance_squared_to(s.center) < b.pos.distance_squared_to(s.center))
	for h in list:
		if not h.burnt and h.heat <= 0.0 and guest(h) in [null, s] and h.doors.any(func(c: Vector2i) -> bool: return occupant(c, 0) in [null, s]):
			return h
	return null


## Выход к двери, веером, лицом наружу.
func leave_house(s: Squad) -> void:
	var h := s.shelter
	s.shelter = null
	if h == null:
		return
	var out := (data.cell_center(s.cell) - h.pos).normalized()
	for m in s.men:
		if m.hidden:
			m.hidden = false
			m.aboard = false
			m.prog = 1e6
			_place(m, h.pos + out * (1.0 + 0.3 * (m.slot % 4)) + out.orthogonal() * rng.randf_range(-0.6, 0.6))
	s.center = h.pos + out * 1.4
	s.reform()


## Отдых в доме: каждые 6 с возвращается боец, раны затягиваются, дух растёт.
func _rest(s: Squad) -> void:
	var h := s.shelter
	if h.burnt or h.heat > 0.0:
		leave_house(s)
		_say("driven_out", Vector3(s.center.x, h.y, s.center.y), s)
		return
	if s.mode != Squad.Mode.HOLD:
		return
	if not s.inside():
		# враг у порога: не время прятаться
		if s.fighting or s.near.any(func(e: Squad) -> bool: return e.center.distance_to(s.anchor) < 3.0):
			leave_house(s)
		return
	s.morale = minf(1.0, s.morale + TICK * 0.1)
	for m in s.men:
		m.hp = minf(s.hp, m.hp + s.hp * TICK * 0.025)
	s.heal_t += TICK * s.regen
	if s.heal_t >= 6.0 and s.men.size() < s.full:
		s.heal_t = 0.0
		var m := _add_man(s)
		m.slot = s.men.size() - 1
		_place(m, h.pos)
		m.pos = h.pos
		m.hidden = true
		m.aboard = true
		_say("refill", Vector3(h.pos.x, h.y + 1.2, h.pos.y), s)
	if s.shaken <= 0.0 and s.men.size() >= s.full and s.men.all(func(m: Soldier) -> bool: return m.hp >= s.hp * 0.99):
		leave_house(s)
		_say("healed", Vector3(s.center.x, h.y, s.center.y), s)


func go(s: Squad, cell: Vector2i, extra: Dictionary = {}, charge := false, via: Array[Vector2i] = []) -> bool:
	if s.team == 0 and s.shot > 0.0 and not charge and extra.is_empty():
		extra = _blades(s)
	var route := find_route(s, cell, extra, via)
	if route.is_empty():
		return false
	leave_house(s)
	var tail := _tail(s, route)
	route = tail + route
	s.path.assign(route.map(func(r: Array) -> Vector2: return r[0]))
	s.path_cells.assign(route.map(func(r: Array) -> Vector2i: return r[1]))
	s.lengths = PackedFloat32Array([0.0])
	for i in range(1, s.path.size()):
		s.lengths.append(s.lengths[-1] + s.path[i].distance_to(s.path[i - 1]))
	s.cell = cell
	s.gone = s.lengths[tail.size()]
	s.charge = charge
	s.wall_t = 0.0
	s.volley = Vector2.INF
	s.mode = Squad.Mode.MARCH
	# каждый продолжает с ближайшего к нему места дороги; первыми идут те, кто уже впереди
	for m in s.men:
		m.prog = s.nearest_on_path(m.pos, s.gone + 3.0)
		m.best = m.prog
		m.trail.clear()
		var next := s.sample(m.prog)
		var gap := m.pos.distance_squared_to(next)
		if not charge and gap > 0.3 and (absf(data.floor_at(next, m.y) - m.y) > 0.5 or gap < 9.0 and not _open_line(m.pos, m.y, next, _walled(m))):
			m.idle = maxf(m.idle, 1.2)  # отстал за скалой или на другом ярусе: сразу ищет дорогу к своим, а не упирается в край
			m.trail_t = 0.0
	if not charge:
		s.men.sort_custom(func(a: Soldier, z: Soldier) -> bool: return a.prog > z.prog or a.prog == z.prog and a.id < z.id)
		s.take_slots()
	return true


## Клетки рядом с вражеской пехотой: стрелки обходят их стороной, даже если так дальше.
func _blades(s: Squad) -> Dictionary:
	var out := {}
	for e in squads:
		if e.team == s.team or e.shot > 0.0 or e.ship != null or e.shaken > 0.0 or not e.alive() or e.center.distance_to(s.center) > 18.0:
			continue
		var y := e.men[0].y
		var at := data.cell_at(e.center)
		for x in range(-2, 3):
			for z in range(-2, 3):
				var c := at + Vector2i(x, z)
				if data.is_free(c):
					var p := data.cell_center(c)
					var k := (4.5 - p.distance_to(e.center)) * (0.5 if absf(data.height_at(p) - y) > 0.7 else 1.3)
					if k > 0.0:
						out[c] = maxf(k, float(out.get(c, 0.0)))
	return out


## Настоящая дорога до клетки нигде не подводит к вражеской пехоте ближе, чем отряд стоит сейчас.
func _clean_way(s: Squad, cell: Vector2i) -> bool:
	var foes: Array[Squad] = s.near.filter(func(e: Squad) -> bool: return e.shot <= 0.0 and e.ship == null and e.shaken <= 0.0 and e.alive() and e.center.distance_to(s.center) < 9.0)
	if foes.is_empty():
		return true
	var route := find_route(s, cell, _blades(s))
	if route.is_empty():
		return false
	for e in foes:
		var low := minf(e.center.distance_to(s.center), 4.5) - 0.5
		for i in range(1, route.size()):
			var q := Geometry2D.get_closest_point_to_segment(e.center, route[i - 1][0], route[i][0])
			if q.distance_to(e.center) < low and not _screened(q, e):
				return false
	return true


## Кусок уже пройденной дороги за спиной: хвост колонны идёт по нему, а не толпится у новой первой точки.
## При развороте назад он не нужен.
func _tail(s: Squad, route: Array) -> Array:
	var out: Array = []
	if s.mode != Squad.Mode.MARCH or s.path.size() < 2 or route.size() < 2:
		return out
	var len := 0.0
	var at := s.anchor
	var i := s.path.size() - 1
	while i > 0 and s.lengths[i] >= s.gone - 0.05:
		i -= 1
	while i >= 0 and len < 3.0:
		if s.path[i].distance_to(at) > 0.05:
			len += s.path[i].distance_to(at)
			at = s.path[i]
			out.push_front([at, s.path_cells[i]])
		i -= 1
	if not out.is_empty():
		var was := (s.anchor - (out[-1][0] as Vector2)).normalized()
		if was.dot(((route[1][0] as Vector2) - s.anchor).normalized()) < -0.3:
			return []
	return out


## Маршрут: массив [точка, клетка]. На подъёме отряд сначала доходит до ближайшего его конца.
## via: клетки, через которые обязательно пройти; между ними дорога кратчайшая.
func find_route(s: Squad, cell: Vector2i, extra: Dictionary = {}, via: Array[Vector2i] = []) -> Array:
	if s.team == 0 and s.shaken <= 0.0 and not barriers.is_empty():  # свои укрепления отряд по возможности обходит
		extra = extra.duplicate()
		for r in barriers:
			if r.kind != "spikes" and r.cell != cell:
				extra[r.cell] = float(extra.get(r.cell, 0.0)) + 1.5
	var starts: Array = []       # [клетка, точки до неё]
	if s.mode == Squad.Mode.MARCH and s.path.size() > 1:
		var i := 1
		while i < s.path.size() - 1 and s.lengths[i] < s.gone:
			i += 1
		var ahead: Array = []
		for k in range(i, s.path.size()):
			ahead.append([s.path[k], s.path_cells[k]])
			if s.path_cells[k].x >= 0:
				starts.append([s.path_cells[k], ahead])
				break
		var back: Array = []
		for k in range(i - 1, -1, -1):
			back.append([s.path[k], s.path_cells[k]])
			if s.path_cells[k].x >= 0:
				starts.append([s.path_cells[k], back])
				break
	var on := data.cell_at(s.anchor)
	if not starts.is_empty() and data.is_free(on) and data.nav(s.anchor) == 1 and data.clear_line(s.anchor, data.height_at(s.anchor), data.cell_center(on)):
		starts.append([on, []])  # на ровном месте можно свернуть сразу, не доходя до точки пути
	if starts.is_empty():
		starts.append([data.cell_at(s.anchor) if data.is_free(data.cell_at(s.anchor)) else s.cell, []])
	var best: Array = []
	var best_len := INF
	for st: Array in starts:
		var pts: Array = [[s.anchor, Vector2i(-1, -1)]]
		pts.append_array(st[1])
		var out: Array = []
		var from: Vector2i = st[0]
		for stop: Vector2i in via + ([cell] as Array[Vector2i]):
			var cells := data.find_path(from, {stop: true}, extra)
			if cells.is_empty():
				out = []
				break
			if out.is_empty() and st[1].is_empty():
				pts[0][1] = cells[0]
			for i in range(1, cells.size()):
				for v in data.link_between(cells[i - 1], cells[i]):
					pts.append([v, Vector2i(-1, -1)])
				pts.append([data.cell_center(cells[i]), cells[i]])
			if pts.size() == 1:
				pts.append([data.cell_center(cells[0]), cells[0]])
			pts = _shorten(pts, extra)
			out.append_array(pts if out.is_empty() else pts.slice(1))
			pts = [out[-1]]
			from = stop
		if out.is_empty():
			continue
		pts = out
		var l := 0.0
		for i in range(1, pts.size()):
			l += (pts[i][0] as Vector2).distance_to(pts[i - 1][0])
		if l < best_len:
			best_len = l
			best = pts
	return _round(best)


## Огибает предметы посреди клеток. Концы лестниц и мостов не трогает.
func _round(pts: Array) -> Array:
	if pts.size() < 2:
		return pts
	var out: Array = [pts[0]]
	for i in range(1, pts.size()):
		var a: Vector2 = pts[i - 1][0]
		var b: Vector2 = pts[i][0]
		if data.level(data.cell_at(a)) == data.level(data.cell_at(b)) and (pts[i - 1][1].x >= 0 or i == 1) and pts[i][1].x >= 0:
			for p in data.detour(a, b):
				out.append([p, Vector2i(-1, -1)])
		if i == pts.size() - 1 or pts[i][1].x < 0 or data._roomy(b):
			out.append(pts[i])
	return out


## Спрямляет путь по клеткам. Через опасные клетки, которые путь обходил, не срезает.
func _shorten(pts: Array, extra: Dictionary) -> Array:
	var out: Array = [pts[0]]
	var i := 0
	while i < pts.size() - 1:
		var last := i + 1
		while last < pts.size() - 1 and last < i + 16 and pts[last][1].x >= 0:
			last += 1
		var k := last
		while k > i + 1:
			var by_a: bool = pts[i][1].x < 0 and i > 0
			var by_b: bool = pts[k][1].x < 0
			if (data.straight_to_ramp(pts[i][0], pts[k][0], by_a, by_b) if by_a or by_b else data.straight(pts[i][0], pts[k][0])) and _safe(pts, i, k, extra):
				break
			k -= 1
		out.append(pts[k])
		i = k
	return out


func _safe(pts: Array, i: int, k: int, extra: Dictionary) -> bool:
	if extra.is_empty():
		return true
	var worst := 0.6
	for q in range(i, k + 1):
		worst = maxf(worst, float(extra.get(pts[q][1], 0.0)))
	var a: Vector2 = pts[i][0]
	var b: Vector2 = pts[k][0]
	var n := ceili(a.distance_to(b))
	for q in range(1, n):
		if float(extra.get(data.cell_at(a.lerp(b, float(q) / n)), 0.0)) > worst:
			return false
	return true


func use_ability(s: Squad, at := Vector2.INF) -> bool:
	if s.ability_cd > 0.0 or not s.alive() or s.shaken > 0.0 or s.shelter and s.men.any(func(m: Soldier) -> bool: return m.hidden):
		return false
	var ok := true
	match s.ability:
		"wall":
			s.wall_t = 9.0
			s.reform()
		"rage":
			s.rage_t = 7.0
		"slam":
			for m in s.men:
				m.swing = 0.0
				m.fired = true
			for e in _enemies_near(s.center, 2.4, s.team):
				var d := (e.pos - s.center)
				_hurt(e, s.dmg * 1.1 * _might(s), d.normalized() * 2.0, null)
				_launch(e, d.normalized(), 3.2)
			s.might_t = 7.0
			_say("slam", Vector3(s.center.x, data.height_at(s.center), s.center.y), s)
		"barricade":
			ok = at != Vector2.INF and s.center.distance_to(at) <= float(UnitTypes.ABILITIES.barricade.reach) + 0.5 and _build(s, data.cell_at(at))
		"charge":
			ok = at != Vector2.INF and s.center.distance_to(at) <= float(UnitTypes.ABILITIES.charge.reach) + 0.5 and _charge(s, data.cell_at(at))
		"volley":
			ok = at != Vector2.INF and s.mode == Squad.Mode.HOLD and s.center.distance_to(at) <= float(UnitTypes.ABILITIES.volley.reach) + 0.5
			if ok:
				s.volley = at
				s.volley_n = s.men.size() * (1 if s.pierce else 3)
				for m in s.men:
					m.cool = rng.randf() * 0.4
	if ok:
		s.ability_cd = UnitTypes.T[s.cls].cooldown * s.cool_k
		_say("ability", Vector3(s.center.x, data.height_at(s.center), s.center.y), s)
	return ok


func _might(s: Squad) -> float:
	return 1.4 if s.relic == "ram" else 1.0


## Укрепление из запаса, которое ставит игрок перед боем. Повторное касание убирает его и возвращает запас.
func fortify(kind: String, c: Vector2i) -> bool:
	for r in barriers:
		if r.cell == c:
			barriers.erase(r)
			supplies += int(Barrier.COST[r.kind])
			return true
	if supplies < int(Barrier.COST[kind]) or not can_build(c):
		return false
	var p := data.cell_center(c)
	_raise(kind, c, atan2(p.x, p.y), 1.0)
	supplies -= int(Barrier.COST[kind])
	return true


func _raise(kind: String, c: Vector2i, yaw: float, power: float) -> Barrier:
	var r := Barrier.new()
	r.kind = kind
	r.cell = c
	r.pos = data.push_out(data.cell_center(c), 0.4)
	r.y = data.height_at(r.pos)
	r.yaw = snappedf(yaw, PI / 4)
	r.max_hp = float(Barrier.HP[kind]) * power
	r.hp = r.max_hp
	barriers.append(r)
	return r


## Рогатка встаёт поперёк направления от отряда. У отряда их не больше трёх: четвёртая заменяет первую.
func _build(s: Squad, c: Vector2i) -> bool:
	if not can_build(c):
		return false
	var mine := barriers.filter(func(r: Barrier) -> bool: return r.owner == s)
	if mine.size() >= 3:
		barriers.erase(mine[0])
	var d := data.cell_center(c) - s.center
	_raise("barricade", c, atan2(d.x, d.y), s.power * _might(s)).owner = s
	return true


func can_build(c: Vector2i) -> bool:
	return data.is_free(c) and not data.woods.has(c) and occupant(c, 0) == null and not barriers.any(func(r: Barrier) -> bool: return r.cell == c)


func _barriers() -> void:
	for r: Barrier in barriers.duplicate():
		if r.hp <= 0.0:
			barriers.erase(r)
			_say("barrier_lost", Vector3(r.pos.x, r.y, r.pos.y), r)
		elif r.kind == "tower":
			r.cool -= TICK
			if r.cool <= 0.0:
				r.cool = 0.4
				var t := _nearest_enemy(r.pos, 7.5 * sight(null))
				if t:
					r.cool = 1.15
					_loose(r.pos, r.y + 1.7, t.pos + _lead(t), 0.35, 9.5, 0, 4.0, false)
		elif r.kind == "spikes" and step_no % 3 == 0:
			for m in _enemies_near(r.pos, 0.78, 0):
				if m.chill <= 0.0 and not m.air and m.leap < 0.0 and absf(m.y - r.y) < 0.4:
					m.chill = 2.2
					r.hp -= 1.0
					_say("trap", Vector3(m.pos.x, m.y, m.pos.y), m)
					_hurt(m, 6.0, Vector2.ZERO, null)
					if r.hp <= 0.0:
						break


func _nearest_enemy(p: Vector2, r: float) -> Soldier:
	var best: Soldier = null
	var d := r * r
	for s in squads:
		if s.team == 1 and s.ship == null and s.center.distance_to(p) < r + 3.0:
			for m in s.men:
				var q := m.pos.distance_squared_to(p)
				if q < d and m.hp > 0.0 and not m.aboard:
					d = q
					best = m
	return best


## Насколько далеко видят стрелки в эту погоду. Фонарь смотрителя снимает помеху.
func sight(s: Squad) -> float:
	if s and s.relic == "lantern":
		return 1.0
	return {"fog": 0.72, "night": 0.75, "rain": 0.82}.get(weather, 1.0)


# ---------- шаг ----------
const UNITS := 10            ## на столько долей делится шаг: доли считаются в разных кадрах
var _unit := 0               ## следующая доля, 0 - шаг ещё не начат
var shown_time := 0.0        ## что сейчас рисуется: снимок последнего готового шага
var shown_arrows: Array = []

## Шаг целиком: для проверок и на случай, когда кадр запоздал.
func tick() -> void:
	finish()
	commit()


## Досчитать начатый шаг или сделать новый.
func finish() -> void:
	part(UNITS)


func ready_units() -> int:
	return UNITS - _unit


## Считает n долей шага. Дальше конца шага не идёт: следующий начинается после commit().
func part(n: int) -> void:
	for i in n:
		if _unit >= UNITS:
			return
		if _unit == 0:
			_begin()
		elif _unit < UNITS - 1:
			var k := UNITS - 2
			for q in range(_all.size() * (_unit - 1) / k, _all.size() * _unit / k):
				var m := _all[q]
				if m.hp > 0.0:
					_man(m)
		else:
			_end()
		_unit += 1


## Готовый шаг становится тем, что видно на экране. Картинка и расчёт следующего шага друг другу не мешают.
func commit() -> void:
	_unit = 0
	shown_time = time
	for s in squads:
		for m in s.men:
			m.show()
	for m in corpses:
		m.show()
	shown_arrows.clear()
	for a in arrows:
		shown_arrows.append([a.q, a.p, a.v])
	for sh in ships:
		sh.seen_from = sh.prev_dist
		sh.seen = sh.dist


func _begin() -> void:
	time += TICK
	step_no += 1
	if over == 0:
		_waves()
	for sh in ships:
		_ship(sh)
	_barriers()
	_all.clear()
	for s in squads:
		var c := Vector2.ZERO
		for m in s.men:
			c += m.pos
			_all.append(m)
		if not s.men.is_empty():
			s.center = c / s.men.size()
	if step_no % 5 == 0:
		_find_near()
		for m in _all:
			m.eyes = 0
		for m in _all:
			if m.target and m.squad.shot <= 0.0:
				m.target.eyes += 1
	for s in squads:
		_squad(s)
	if step_no % 2 == 0:
		_fill_grid()
	for s in squads:
		if s.mode == Squad.Mode.HOLD and not s.men.is_empty():
			spot(s, 0)  # места в строю пересчитываются раз за шаг, если отряд изменился


func _end() -> void:
	_arrows()
	_houses()
	for m in corpses:
		m.jolt_t += TICK
		# картинка плавно ведёт бойца от прошлого места к новому: у погибшего прошлое место тоже надо сдвигать, иначе он дёргается
		m.prev = m.pos
		m.prev_y = m.y
		m.prev_yaw = m.yaw
		m.prev_walk = m.walk
		m.amp *= 0.8
		m.climb = move_toward(m.climb, 0.0, TICK * 5.0)
		m.flash = maxf(0.0, m.flash - TICK * 5.0)
		if m.swing >= 0.0:
			m.swing = m.swing + TICK if m.swing < 0.7 else -1.0
		if m.air:  # убитый натиском долетает и только потом исчезает
			_tumble(m)
			m.dead = minf(m.dead + TICK, 0.5)
		else:
			m.dead += TICK
			if m.y < 0.05 and data.floor_at(m.pos, 0.3) < 0.02:  # упал в море: тонет, а не лежит на воде
				m.y -= TICK * 0.55
			elif m.push.length_squared() > 0.01:  # тело проезжает по инерции
				var p := m.pos + m.push * TICK
				if data.can_stand(p, m.y):
					m.pos = p
					m.y = data.floor_at(p, m.y + 0.3)
				m.push *= 0.75
	corpses = corpses.filter(func(m: Soldier) -> bool: return m.dead < LIE)
	squads = squads.filter(func(s: Squad) -> bool: return s.alive())
	ships = ships.filter(func(s: Ship) -> bool: return s.state != Ship.State.GONE)
	brain.think(TICK)
	if self_rule and wits:
		council.think(TICK)
	if over == 0:
		_check_end()


func _find_near() -> void:
	for a in squads:
		a.near.clear()
	for i in squads.size():
		for j in range(i + 1, squads.size()):
			var a := squads[i]
			var b := squads[j]
			if a.team == b.team or a.inside() or b.inside():
				continue
			var d := a.center.distance_to(b.center)
			if d < 6.6:
				a.near.append(b)
				b.near.append(a)
			else:
				if a.shot > 0.0 and d < a.shot + 5.0:
					a.near.append(b)
				if b.shot > 0.0 and d < b.shot + 5.0:
					b.near.append(a)


func _squad(s: Squad) -> void:
	s.ability_cd = maxf(0.0, s.ability_cd - TICK)
	s.wall_t = maxf(0.0, s.wall_t - TICK)
	s.rage_t = maxf(0.0, s.rage_t - TICK)
	s.might_t = maxf(0.0, s.might_t - TICK)
	s.daze = maxf(0.0, s.daze - TICK)
	s.skirt = maxf(0.0, s.skirt - TICK) if s.mode == Squad.Mode.MARCH else 0.0
	s.skirt_cd = maxf(0.0, s.skirt_cd - TICK)
	s.recent = maxf(0.0, s.recent - TICK * s.full * 0.03)
	s.lost_t = maxf(0.0, s.lost_t - TICK)
	s.fire_t = maxf(0.0, s.fire_t - TICK)
	s.turn_t = maxf(0.0, s.turn_t - TICK)
	if s.team == 0:
		s.back_t = maxf(0.0, s.back_t - TICK)
		s.firm_t += TICK
		if s.firm and s.near.is_empty() and s.firm_t > 6.0:
			s.firm = false
		if step_no % 10 == s.id % 10:
			_own_wits(s)
	if s.team == 0 and s.mode == Squad.Mode.HOLD:
		_embark(s)
	_spirit(s)
	if s.toll_t > 0.0:
		_toll(s)
	if s.men.is_empty():
		return
	if s.spears():
		_brace(s)
	if step_no % 10 == s.id % 10:
		_unfold(s)
	if s.boss != "":
		_boss(s)
	s.fighting = false
	for m in s.men:
		if m.target != null:
			s.fighting = true
			break
	if s.fighting:
		s.fight_t += TICK
		s.lull = 0.0
	else:
		s.lull += TICK
		if s.lull > 1.5:  # миг затишья схватку не прерывает
			s.fight_t = 0.0
	if s.mode == Squad.Mode.MARCH:
		# враг останавливается, чтобы принять бой; игрок идёт куда приказано
		if (s.team == 0 and not s.eager() or not s.fighting or s.shot > 0.0 or s.evade) and s.daze <= 0.0 and s.windup <= 0.0:
			var v := s.speed * (2.3 if s.charge else 1.3 if s.shaken > 0.0 else 0.72 if s.form == 3 else 1.3 if s.evade or s.chase_id > 0 else 1.0) * (1.35 if s.rage_t > 0.0 else 1.2 if s.might_t > 0.0 else 1.0)
			if data.woods.has(data.cell_at(s.anchor)):
				v *= 0.5 if s.mounted else 0.7
			# голова колонны ждёт отставших
			if s.center.distance_to(s.sample(s.gone - s.men.size() * 0.06)) > 1.5 and not s.charge and s.shaken <= 0.0:
				v *= 0.35
			s.gone += v * TICK
		var tail := (s.men.size() / 3) * 0.3
		s.anchor = s.sample(s.gone)
		var ahead := s.sample(s.gone + 0.4) - s.sample(s.gone - 0.2)
		if ahead.length() > 0.05:
			s.face = atan2(ahead.x, ahead.y)
		if s.gone >= s.total_len() + minf(tail, 0.4):
			s.mode = Squad.Mode.HOLD
			s.charge = false
			s.anchor = data.cell_center(s.cell)
			s.reform()
	elif step_no % 40 == s.id % 40 and s.ship == null and s.shelter == null and not s.fighting and s.center.distance_to(s.anchor) > 2.0 and s.shaken <= 0.0:
		# бой увёл отряд в сторону: возвращаемся по дороге, а не через обрыв
		var c := _nearest_free(s.center, s.men[0].y)
		if c != s.cell and c.x >= 0:
			s.anchor = data.cell_center(c)
			go(s, s.cell)
	elif step_no % (50 if s.cls == "pike" else 10) == s.id % 10:
		# строй поворачивается к ближайшей угрозе
		var best := 7.0
		var to := Vector2.ZERO
		var ahead := INF  # ближайший враг, к которому строй уже стоит лицом
		for e in s.near:
			if e.shaken > 0.0 or e.ship != null:
				continue
			var d := e.center.distance_to(s.anchor)
			if absf(angle_difference(s.face, atan2(e.center.x - s.anchor.x, e.center.y - s.anchor.y))) <= 0.6:
				ahead = minf(ahead, d)
			if d < best:
				best = d
				to = e.center - s.anchor
		# лицом к одному врагу: ради другого, не намного ближе, не вертимся
		if to != Vector2.ZERO and (best < 2.4 or s.turn_t <= 0.0) and ahead > best + 1.2 and absf(angle_difference(s.face, atan2(to.x, to.y))) > 0.6:
			s.face = atan2(to.x, to.y)
			s.turn_t = 3.0
			s.reform()
	if s.mode == Squad.Mode.HOLD and step_no % 10 == s.id % 10 and not s.fighting and s.shelter == null:
		_trade(s)
	if moods and s.fighting and s.mode == Squad.Mode.HOLD and step_no % 12 == s.id % 12 and s.shot <= 0.0 and s.men.size() > 5:
		_relieve(s)
	if s.shelter:
		_rest(s)
	if s.cls == "engineer":
		var home := _tended(s)
		if home:  # чинят дом, у которого стоят
			home.hp = minf(home.max_hp, home.hp + TICK * 0.35 * s.men.size())


## Перед схваткой отряд раскрывается из колонны в линию: чем просторнее, тем шире. В проходе строй остаётся узким.
## Соседние отряды занимают каждый свой участок, и выходит один общий фронт.
func _unfold(s: Squad) -> void:
	s.wide_t -= TICK * 10.0
	if s.mounted or s.big() or s.boss != "" or s.evade or s.ship or s.shelter or s.form != 0 or s.wall_t > 0.0 or s.shaken > 0.0 or s.charge or s.men.size() < 5 or not lines:
		if s.wide > 0:
			s.wide = 0
			s.reform()
		return
	for e in s.near:
		if e.ship == null and e.shaken <= 0.0 and e.center.distance_to(s.center) < 8.0:
			s.wide_t = 2.5
			break
	if s.wide_t <= 0.0:
		if s.wide > 0:
			s.wide = 0
			s.shift = 0.0
			if s.mode == Squad.Mode.HOLD:
				s.reform()
		return
	if s.fighting and s.wide > 0 and absi(s.men.size() - s.wide * 2) < 8:
		return  # в разгар драки не перестраиваются
	var sp := s.spacing()
	var side := Vector2(cos(s.face), -sin(s.face))
	var ahead := Vector2(sin(s.face), cos(s.face))
	var y := data.height_at(s.anchor)
	var arm := [0, 0]
	var most := ceili(s.men.size() / (3.0 if s.spears() else 2.0))  # копья стоят глубже: им важна плотность
	for k in 2:
		for i in range(1, most + 1):
			var p := s.anchor + side * sp * i * (1.0 if k == 0 else -1.0)
			if not data.can_stand(p, y) or not data.clear_line(s.anchor, y, p) or _fenced(p, y):
				break
			if squads.any(func(o: Squad) -> bool: return o != s and o.team == s.team and o.ship == null and o.shelter == null and not o.big() and absf((o.anchor - s.anchor).dot(ahead)) < 1.2 and o.anchor.distance_to(p) < absf((p - s.anchor).dot(side)) - 0.1):
				break
			arm[k] = i
	var cols := clampi(arm[0] + arm[1] + 1, 3, maxi(3, most))
	var shift := clampf((arm[0] - arm[1]) * 0.5, -1.0, 1.0) * sp if arm[0] + arm[1] + 1 <= most else 0.0
	if absi(cols - s.wide) > 1 or s.wide == 0:
		s.wide = cols
		s.shift = shift
		if s.mode == Squad.Mode.HOLD:
			s.reform()


## На каком крыле отряда боец: -1 левое, 1 правое. На крыльях ищут врага сбоку, поэтому свалка растекается вширь группами.
func _wing(m: Soldier) -> float:
	var cols := m.squad.columns()
	return 0.0 if cols < 3 else (m.slot % cols) / (cols - 1.0) * 2.0 - 1.0


## Смена в первом ряду: тяжело раненый уходит за спины, на его место встаёт целый.
func _relieve(s: Squad) -> void:
	for m in s.men:
		if m.hp > s.hp * 0.4 or m.rest > 0.0 or m.target == null or m.swing >= 0.0 or m.temper == Soldier.HOT and m.anger > 0.3:
			continue
		var best: Soldier = null
		var far := 0.25
		for o in s.men:
			if o.hp > s.hp * 0.7 and o.rest <= 0.0 and (o.target == null or o.target.pos.distance_squared_to(o.pos) > 1.0):
				var d := o.pos.distance_to(m.target.pos) - m.pos.distance_to(m.target.pos)
				if d > far:
					far = d
					best = o
		if best:
			var k := m.slot
			m.slot = best.slot
			best.slot = k
			s.men[m.slot] = m
			s.men[k] = best
			m.rest = 4.0
			best.target = m.target
		return


## Боевой дух: падает от потерь, растёт в затишье. Сломленный отряд бежит.
func _spirit(s: Squad) -> void:
	s.clash_t = s.clash_t + TICK if s.fighting else 0.0
	s.morale = minf(1.0, s.morale + TICK * (0.012 if s.fighting else 0.05))
	if s.shaken > 0.0:
		s.shaken -= TICK
		if s.team == 1 and (s.shaken <= 0.0 or s.mode == Squad.Mode.HOLD):
			# добежали до воды: больше не вернутся
			for m: Soldier in s.men.duplicate():
				_say("fled", Vector3(m.pos.x, m.y, m.pos.y), m)
				m.hp = 0.0
				kills += 1
			s.men.clear()
		elif s.shaken <= 0.0:
			s.shaken = 0.0
			s.morale = 0.5
		elif s.mode == Squad.Mode.HOLD and s.shaken > 1.0 and step_no % 15 == s.id % 15 and s.near.any(func(e: Squad) -> bool: return e.shaken <= 0.0 and e.center.distance_to(s.center) < 4.5):
			_flee(s)  # догнали: бегут дальше
		elif s.mode == Squad.Mode.HOLD:
			s.shaken = minf(s.shaken, 2.0)  # добежали: скоро снова слушаются
	elif s.morale < 0.22 and s.men.size() > 0 and not s.big() and s.boss == "" and s.ship == null and s.relic != "drum":
		_break(s)


func _break(s: Squad) -> void:
	s.shaken = 7.0 if s.team == 0 else 16.0
	s.charge = false
	s.escort_id = 0
	s.todo.clear()
	s.assault = false
	s.ambush = false
	s.hid = false
	s.wait_signal = false
	s.stage = ""
	s.evade = false
	s.goal = null
	s.volley = Vector2.INF
	for m in s.men:
		m.target = null
	if s.team == 0:
		_flee(s)
		s.shaken = clampf(s.total_len() / (s.speed * 1.3) + 2.0, 6.0, 14.0)
	else:
		var best := Vector2i(-1, -1)
		var score := INF
		for l: Dictionary in landing_cells:
			var w := data.cell_center(l.cell).distance_to(s.center)
			if w < score:
				score = w
				best = l.cell
		if best.x >= 0:
			go(s, best)
	_say("broken", Vector3(s.center.x, s.men[0].y, s.center.y), s)


## Сломленный отряд игрока уносит ноги: прежде всего к соседним своим, иначе в дом, но не мимо врагов.
func _flee(s: Squad) -> void:
	var foes: Array[Vector2] = []
	for e in squads:
		if e.team == 1 and e.alive() and e.ship == null and e.shaken <= 0.0 and e.center.distance_to(s.center) < 16.0:
			foes.append(e.center)
	var gap := func(p: Vector2) -> float:
		var d := 12.0
		for f in foes:
			d = minf(d, f.distance_to(p))
		return d
	var danger := {}
	var list: Array = []
	for r in data.rows:
		for c in data.cols:
			var k := Vector2i(c, r)
			if not data.is_free(k):
				continue
			var p := data.cell_center(k)
			var g: float = gap.call(p)
			if g < 4.0:
				danger[k] = (4.0 - g) * 2.0
			var far := p.distance_to(s.center)
			if far > 15.0 or occupant(k, 0) not in [null, s]:
				continue
			var bonus := 0.0
			var home: House = null
			for h in houses:
				if not h.burnt and h.heat <= 0.0 and k in h.doors and guest(h) in [null, s]:
					bonus = 3.5
					home = h
			for o in squads:
				if o.team == 0 and o != s and o.alive() and o.shaken <= 0.0 and o.shelter == null and data.cell_center(o.cell).distance_to(p) < data.cell * 1.5 and absf(data.height_at(data.cell_center(o.cell)) - data.height_at(p)) < 0.6:
					bonus = 7.0
					home = null
			list.append([minf(g, 7.0) + bonus - maxf(0.0, far - 6.0) * 0.5, k, home])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var best := Vector2i(-1, -1)
	var into: House = null
	var score := -INF
	for i in mini(6, list.size()):
		var route := find_route(s, list[i][1], danger)
		if route.size() < 2:
			continue
		var w: float = list[i][0]
		var near: float = gap.call(s.center)
		var l := 0.0
		for j in range(1, route.size()):
			l += (route[j][0] as Vector2).distance_to(route[j - 1][0])
			w -= maxf(0.0, minf(near, 3.0) - float(gap.call(route[j][0]))) * 3.0  # дорога сквозь врага
		w -= maxf(0.0, l - 12.0) * 0.4
		if w > score:
			score = w
			best = list[i][1]
			into = list[i][2]
	if best.x >= 0 and go(s, best, danger):
		s.shelter = into


## Приёмы вожаков. Перед ударом вожак заметно замахивается: от круга на земле можно уйти.
## На половине здоровья он злее, и следующий приём сильнее обычного (один раз за бой).
func _boss(s: Squad) -> void:
	var m := s.men[0]
	if m.aboard:
		return
	if s.windup > 0.0:
		s.windup -= TICK
		if s.windup <= 0.0:
			m.swing = 0.3
			_boss_blow(s, m)
		return
	if not s.angry and m.hp < s.hp * 0.5:
		s.angry = true
		s.great = true
		s.speed *= 1.2
		s.dmg *= 1.2
		s.cd *= 0.85
		s.boss_cd = 0.5
		s.lost_hits = 0
		shout(s, {"iron": "Щит вам не поможет!", "frost": "Море замёрзнет!", "sigga": "Всех порублю!"}.get(s.boss, ""), true)
	if s.boss == "frost" and step_no % 10 == 0:  # рядом с Матерью Льдов холодно всегда
		for e in _enemies_near(m.pos, 1.7, 1):
			e.chill = maxf(e.chill, 1.0)
	s.boss_cd -= TICK
	if s.boss_cd > 0.0 or m.air or m.leap >= 0.0 or m.down > 0.0:
		return
	var r: float = {"iron": 2.3, "frost": 3.8, "sigga": 5.0}[s.boss] * (1.45 if s.great else 1.0)
	if _enemies_near(m.pos, r * 0.8, 1).size() < (1 if s.great or s.boss == "sigga" else 3):
		return
	s.windup = 1.4 if s.boss != "sigga" else 0.9
	s.windup_r = r
	m.target = null
	_say("windup", Vector3(m.pos.x, m.y, m.pos.y), s)


func _boss_blow(s: Squad, m: Soldier) -> void:
	var p := Vector3(m.pos.x, m.y, m.pos.y)
	var k := 1.6 if s.great else 1.0
	match s.boss:
		"iron":
			s.boss_cd = 8.0
			for e in _enemies_near(m.pos, s.windup_r, 1):
				var d := (e.pos - m.pos).normalized()
				_hurt(e, 5.0 * k, d, null)
				_launch(e, d, 3.4 * sqrt(k))
			_say("slam", p, s)
		"frost":
			s.boss_cd = 11.0
			for e in _enemies_near(m.pos, s.windup_r, 1):
				e.chill = 5.0 * k
				_hurt(e, 2.0 * k, Vector2.ZERO, null)
			_say("frost", p, s)
		"sigga":
			# клич: свита рядом приходит в ярость, сама сразу готова прыгать
			s.boss_cd = 14.0
			m.leap_cool = 0.0
			for o in squads:
				if o.team == 1 and o.center.distance_to(m.pos) < 6.0 * k:
					o.rage_t = 5.0 * k
			_say("roar", p, s)
	s.great = false
	if s.angry:
		s.boss_cd *= 0.7


## План боя: путь по точкам. В конце: hold держать место, attack самому искать врага, ambush засада,
## signal стоять до общего сигнала, а потом идти и нападать.
func set_plan(s: Squad, points: Array[Vector2i], kind: String) -> void:
	s.own = false
	s.cover_post = Vector2i(-1, -1)
	s.escort_id = 0
	s.chase_id = 0
	s.todo.assign(points)
	s.assault = kind in ["attack", "signal"]
	s.ambush = kind == "ambush"
	s.hid = false
	s.wait_signal = kind == "signal"
	if s.wait_signal:
		return
	_set_off(s)


## Весь путь плана проходится без остановок.
func _set_off(s: Squad) -> void:
	if s.shaken > 0.0 or s.todo.is_empty():
		return
	var end: Vector2i = s.todo.pop_back()
	if occupant(end, 0) not in [null, s]:
		end = _beside(s, end)
	if end.x >= 0 and (end != s.cell or not s.todo.is_empty()) and not go(s, end, {}, false, s.todo):
		go(s, end)
	s.todo.clear()


func _beside(s: Squad, c: Vector2i) -> Vector2i:
	for n: Vector2i in data.neighbours(c):
		if data.is_free(n) and occupant(n, 0) in [null, s]:
			return n
	return Vector2i(-1, -1)


## Общий сигнал: все, кто его ждал, идут разом.
func give_signal() -> void:
	for s in squads:
		if s.team == 0 and s.wait_signal:
			s.wait_signal = false
			shout(s, "Вперёд!", true)
			_set_off(s)


func _follow_plan(s: Squad) -> void:
	if s.wait_signal:
		return
	if s.ambush and s.todo.is_empty():
		s.hid = data.woods.has(s.cell)
		for e in squads:
			if e.team == 1 and e.ship == null and e.shaken <= 0.0 and e.center.distance_to(s.center) < (6.5 if s.shot > 0.0 else 5.0):
				s.ambush = false
				s.hid = false
				s.assault = s.shot <= 0.0
				s.might_t = 6.0
				shout(s, "Засада! Бей!", true)
				break
		if s.ambush:
			return
	if s.fighting and not s.todo.is_empty():
		return  # путь преградили враги: сперва бой
	if not s.todo.is_empty():
		_set_off(s)
		return
	if s.fighting or s.shot > 0.0 and s.near.any(func(e: Squad) -> bool: return e.center.distance_to(s.center) < s.shot * sight(s) * 0.9):
		return
	var best: Squad = null
	var d := 14.0
	for e in squads:
		if e.team == 1 and e.ship == null and e.shaken <= 0.0 and e.center.distance_to(s.center) < d:
			d = e.center.distance_to(s.center)
			best = e
	if best:
		var c := _meet(s, best)
		if c.x >= 0 and (c == s.cell or go(s, c)):
			s.chase_id = best.id


## Мелкие самостоятельные ходы: стрелки отступают от ближников и ходят за отрядом, который прикрывают.
func _own_wits(s: Squad) -> void:
	if s.chase_id > 0 and s.shaken <= 0.0 and s.shelter == null:
		_chase(s)
		return
	if s.mode == Squad.Mode.HOLD and s.shaken <= 0.0 and s.shelter == null and (not s.todo.is_empty() or s.assault or s.ambush):
		_follow_plan(s)
		return
	if not wits or s.mode != Squad.Mode.HOLD or s.shaken > 0.0 or s.shelter != null or s.volley != Vector2.INF or s.wall_t > 0.0:
		return
	if s.shot <= 0.0:
		s.mop = _few(s)
		if not _intercept(s) and not s.firm:
			_guard(s)
		return
	var lead := by_id(s.escort_id)
	if lead == null:
		s.escort_id = 0
	elif lead.shelter == null:
		_pair(s, lead)
		return
	_shy(s)


var moods := true            ## характеры и чувства бойцов (выключаются в проверках)
var lines := true            ## раскрываются в линию и растекаются в свалке (выключается в проверках)
var wits := true             ## самостоятельность отрядов игрока (выключается в проверках)


## Клетка, где отряд перехватит врага: считаем, куда тот успеет дойти, пока свои бегут.
func _meet(s: Squad, e: Squad) -> Vector2i:
	var p := e.center
	if e.mode == Squad.Mode.MARCH and e.path.size() > 1 and not e.fighting:
		var v := e.speed * (1.3 if e.evade else 1.0)
		for i in 13:
			var t := i * 0.25
			p = e.sample(minf(e.gone + v * t, e.total_len()))
			if p.distance_to(s.center) <= s.speed * 1.3 * t + 0.5:
				break
	var c := data.cell_at(p)
	if data.is_free(c) and occupant(c, 0) in [null, s]:
		return c
	return _nearest_open(s, p)


func _nearest_open(s: Squad, p: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	var d := 1.8
	for n: Vector2i in data.neighbours(data.cell_at(p)):
		if data.is_free(n) and occupant(n, 0) in [null, s] and data.cell_center(n).distance_to(p) < d:
			d = data.cell_center(n).distance_to(p)
			best = n
	return best


## Враг пробегает мимо стоящих ближников: они бросаются на него сами и потом возвращаются на место.
## Так и после приказа игрока, и у рогаток. Кто идёт прямо на отряд, того ждут на месте. Длинные копья строй не ломают.
func _intercept(s: Squad) -> bool:
	if s.fighting or s.back_t > 0.0 or s.firm_t < 1.0:
		return false
	if s.pikes() and (s.cls == "pike" or s.near.size() > 1):
		return false  # короткие копья выходят, только если больше никто не грозит
	var post := s.cover_post if s.cover_post.x >= 0 else s.cell
	var home := data.cell_center(post)
	var steps := {}
	var best: Squad = null
	var into := Vector2i(-1, -1)
	var low := 5.6
	for e in s.near:
		var d := e.center.distance_to(s.center)
		if d >= low or not e.alive() or e.hid or e.ship != null or e.shaken > 0.0 or e.mode != Squad.Mode.MARCH or e.fighting or e.path.size() < 2 or odds(s, e) < 0.8:
			continue
		var comes := false  # дорога врага ведёт через это место: сам придёт
		for i in 14:
			var g := e.gone + i * 0.4
			if g > e.total_len() + 0.4:
				break
			comes = comes or e.sample(g).distance_to(home) < 1.0
		if comes:
			continue
		var c := _meet(s, e)
		if steps.is_empty():
			steps = data._steps(s.cell, 5.5)
		if c.x < 0 or not steps.has(c) or data.cell_center(c).distance_to(home) > CHASE - 1.0:
			continue
		low = d
		best = e
		into = c
	if best == null or into != s.cell and not go(s, into):
		return false
	s.chase_id = best.id
	s.cover_post = post
	shout(s, "Бей их!")
	return true


## Погоня: пока врага не догнали, каждые полсекунды бегут ему наперерез. Далеко от своего места не уходят.
func _chase(s: Squad) -> void:
	if s.fighting:
		return
	var e := by_id(s.chase_id)
	var home := data.cell_center(s.cover_post) if s.cover_post.x >= 0 else s.center
	if e and e.alive() and e.ship == null and e.shaken <= 0.0 and (s.assault or e.center.distance_to(home) < CHASE):
		var c := _meet(s, e)
		if c.x >= 0 and (s.assault or data.cell_center(c).distance_to(home) < CHASE) and (c == s.cell or go(s, c)):
			return
	s.chase_id = 0
	if not s.assault and s.cover_post.x >= 0:
		if occupant(s.cover_post, 0) in [null, s] and (s.cell == s.cover_post or go(s, s.cover_post)):
			s.back_t = 1.5
		s.cover_post = Vector2i(-1, -1)


## Рядом только горстка врагов, и отряд втрое сильнее: можно выйти из строя и добить.
func _few(s: Squad) -> bool:
	var foes := 0.0
	for e in s.near:
		if e.alive() and e.ship == null and e.center.distance_to(s.center) < 6.5:
			foes += e.men.size() * e.power * (12.0 if e.boss != "" else 6.0 if e.big() else 1.0)
	return foes > 0.0 and foes * 3.0 <= s.men.size() * s.power


## Идёт ли враг именно на этот отряд. Кто жжёт дом, дерётся с другими или идёт мимо, тот не в счёт.
func _after(e: Squad, s: Squad) -> bool:
	var other := false
	for m in e.men:
		if m.target:
			if m.target.squad == s:
				return true
			other = true
	if other or e.stage == "bait":
		return false
	if e.mode == Squad.Mode.MARCH and e.path.size() > 1:
		return e.path[-1].distance_to(s.center) < 2.6
	return e.goal == null and e.center.distance_to(s.center) < 2.4


## Кто из вражеских ближников идёт на отряд и может дойти за несколько шагов.
func _threat(s: Squad, r: float) -> Squad:
	var best: Squad = null
	for e in s.near:
		var d := e.center.distance_to(s.center)
		if e.alive() and e.shot <= 0.0 and e.shaken <= 0.0 and e.daze <= 0.0 and e.ship == null and d < r and _after(e, s):
			if d > 2.2 and not data._steps(data.cell_at(e.center) if data.is_free(data.cell_at(e.center)) else e.cell, 5.2).has(s.cell):
				continue  # до уступа ему ещё идти вокруг
			r = d
			best = e
	return best


## Стоит ли между врагом и местом p свой отряд ближнего боя.
func _screened(p: Vector2, foe: Squad) -> bool:
	for g in squads:
		if g.team == 0 and g.shot <= 0.0 and g.shaken <= 0.0 and g.shelter == null and g.center.distance_to(p) > 0.8:
			var q := Geometry2D.get_closest_point_to_segment(g.center, p, foe.center)
			if q.distance_to(g.center) < 1.6 and foe.center.distance_to(g.center) < foe.center.distance_to(p):
				return true
	return false


## Стрелки не ждут, пока их начнут рубить: отходят за своих ближников или повыше, потом возвращаются.
func _shy(s: Squad) -> void:
	if s.back_t > 0.0:
		return
	var foe := _threat(s, 3.9)
	if foe and (s.firm_t < 8.0 or foe.men.size() * foe.power < s.men.size() * s.power * 0.6 and not foe.big()):
		return  # недавний приказ важнее, а от горстки врагов не бегут
	if s.firm and foe and (s.firm_t < 8.0 or foe.center.distance_to(s.center) > 2.4):
		return  # приказ игрока важнее: пока враг не вплотную, стоят и стреляют
	if foe == null:
		if s.cover_post.x >= 0 and s.near.all(func(e: Squad) -> bool: return e.shot > 0.0 or e.shaken > 0.0 or e.center.distance_to(data.cell_center(s.cover_post)) > 7.5):
			if occupant(s.cover_post, 0) == null:
				go(s, s.cover_post)
			s.cover_post = Vector2i(-1, -1)
		return
	var gap := foe.center.distance_to(s.center)
	if gap < 1.3 or _screened(s.center, foe) and (gap > 2.6 or foe.fighting) or foe.fighting and gap > 3.6:
		return
	var post := s.cover_post if s.cover_post.x >= 0 else s.cell
	var to := (foe.center - s.center).normalized()
	var steps := data._steps(s.cell, 4.6)
	var here := gap + (3.0 if _screened(s.center, foe) else 0.0) + 1.2
	var best := Vector2i(-1, -1)
	var list: Array = []
	for c: Vector2i in steps:
		if c == s.cell or occupant(c, 0) != null or Vector2(c - post).length() > 3.0:
			continue
		var p := data.cell_center(c)
		if p.distance_to(foe.center) > s.shot:
			continue  # туда не достать стрелой
		if (p - s.center).normalized().dot(to) > 0.35:
			continue
		var w := 9.0
		for e in s.near:
			if e.shot <= 0.0 and e.shaken <= 0.0:
				w = minf(w, e.center.distance_to(p))
		w += (3.0 if _screened(p, foe) else 0.0) + 1.5 * maxf(0.0, data.height_at(p) - foe.men[0].y) - float(steps[c]) * 0.7
		if w > here:
			list.append([w, c])
	list.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	for q: Array in list.slice(0, 4):
		if _clean_way(s, q[1]):
			best = q[1]
			break
	if best.x >= 0 and go(s, best):
		s.back_t = 4.5
		if s.cover_post.x < 0:
			s.cover_post = post
			shout(s, "Отходим!")


## Ближники сами встречают врага, который идёт на стрелков, жжёт дом, бьёт соседа или проходит мимо.
## Далеко от места, куда их поставили, не уходят. С подъёма и от рогаток не отлучаются: там они держат проход.
func _guard(s: Squad) -> void:
	if s.fighting or s.back_t > 0.0:
		return
	var post := s.cover_post if s.cover_post.x >= 0 else s.cell
	var plug := data.links.any(func(l: Dictionary) -> bool: return l.low == post or l.high == post) or barriers.any(func(r: Barrier) -> bool: return r.kind == "barricade" and Vector2(r.cell - post).length() < 1.5)
	for a in squads if not plug else []:
		if a.team != 0 or a.shot <= 0.0 or a.shaken > 0.0 or a.shelter != null or a.center.distance_to(s.center) > 6.0:
			continue
		var foe := _threat(a, 6.6)
		if foe and odds(s, foe) > 1.0 and not _screened(a.center, foe) and not squads.any(func(o: Squad) -> bool: return o != s and o.team == 0 and o.shot <= 0.0 and o.mode == Squad.Mode.HOLD and o.shaken <= 0.0 and not o.fighting and o.center.distance_to(a.center) < s.center.distance_to(a.center)):
			if _shield(s, a, foe):
				return
	if not plug and not s.near.is_empty():
		var steps := data._steps(s.cell, 4.2)
		var best: Squad = null
		var at := Vector2i.ZERO
		var low := INF
		for e in s.near:
			if e.ship != null or e.shaken > 0.0 or e.men.is_empty() or odds(s, e) < 1.0:
				continue
			var harm := e.goal != null and e.mode == Squad.Mode.HOLD or e.men.any(func(m: Soldier) -> bool: return m.torch or m.target != null and m.target.squad != s)
			if not harm and s.pikes():
				continue
			var c := data.cell_at(e.center)
			if not steps.has(c) or Vector2(c - post).length() > 3.7:
				continue
			var w := float(steps[c]) - (2.0 if harm else 0.0)
			if w < low:
				low = w
				best = e
				at = c
		if best and at != s.cell:
			var into := at if occupant(at, 0) == null else _beside(s, at)
			if into.x >= 0 and into != s.cell and go(s, into):
				s.back_t = 2.5
				if s.cover_post.x < 0:
					s.cover_post = post
				return
	if s.cover_post.x >= 0 and s.near.all(func(e: Squad) -> bool: return e.shaken > 0.0 or e.center.distance_to(data.cell_center(s.cover_post)) > 7.5):
		if occupant(s.cover_post, 0) == null:
			go(s, s.cover_post)
		s.cover_post = Vector2i(-1, -1)


## Во сколько раз свои сильнее, если отряд s пойдёт на врага e: считаются и соседи с обеих сторон.
func odds(s: Squad, e: Squad) -> float:
	var ours := s.men.size() * s.power
	var theirs := 0.1
	for o in squads:
		if o == s or o.shaken > 0.0 or o.ship != null or o.shelter != null or o.center.distance_to(e.center) > 4.5:
			continue
		if o.team == 1:
			theirs += o.men.size() * o.power * (12.0 if o.boss != "" else 5.0 if o.big() else 1.0)
		elif o.shot <= 0.0 and o.center.distance_to(e.center) < 3.0 or o.shot > 0.0 and s.center.distance_to(o.center) < 6.0:
			ours += o.men.size() * o.power * 0.7
	return ours / theirs


## Загородить: встать между врагом и стрелками.
func _shield(lead: Squad, s: Squad, foe: Squad) -> bool:
	var near_s := foe.center.distance_to(s.center)
	var best := Vector2i(-1, -1)
	var low := INF
	var here := data.cell_at(s.center)
	for x in range(-2, 3):
		for z in range(-2, 3):
			var c := here + Vector2i(x, z)
			if not data.is_free(c) or occupant(c, 0) not in [null, lead] or absf(data.height_at(data.cell_center(c)) - s.men[0].y) > 0.6:
				continue
			var p := data.cell_center(c)
			var on := Geometry2D.get_closest_point_to_segment(p, s.center, foe.center)
			if p.distance_to(s.center) < 1.2 or p.distance_to(foe.center) > near_s:
				continue
			var w := p.distance_to(on) * 2.0 + absf(p.distance_to(s.center) - 2.0) + p.distance_to(lead.center) * 0.3
			if w < low:
				low = w
				best = c
	if best.x < 0 or best == lead.cell:
		return false
	var was := lead.cell
	if not data._steps(was, 4.5).has(best) or not go(lead, best):
		return false
	lead.back_t = 3.0
	if lead.cover_post.x < 0:
		lead.cover_post = was
		shout(lead, "Прикрываем стрелков!")
	return true


## «Прикрывать»: стрелки всюду ходят за этим отрядом и держатся у него за спиной.
func _pair(s: Squad, lead: Squad) -> void:
	var foe: Squad = null
	var d := 8.0
	for e in s.near + lead.near:
		var w := minf(e.center.distance_to(s.center), e.center.distance_to(lead.center) + 1.0)
		if e.team == 1 and e.shot <= 0.0 and e.shaken <= 0.0 and e.ship == null and w < d:
			d = w
			foe = e
	if foe == null:
		s.cover_post = Vector2i(-1, -1)
		if s.cell_far(lead.cell) > 1 and not s.fighting:
			_tuck(s, lead, _danger_side(lead))
		return
	_shy(s)  # врага пехота встречает сама (_guard)


## Откуда отряду ждать врага: ближайший враг или корабль, а если никого нет, куда отряд идёт или смотрит.
func _danger_side(s: Squad) -> Vector2:
	var at := data.cell_center(s.cell)
	var best := Vector2.ZERO
	var d := 30.0
	for e in squads:
		if e.team == 1 and e.alive() and e.center.distance_to(at) < d:
			d = e.center.distance_to(at)
			best = (e.center - at).normalized()
	if best != Vector2.ZERO:
		return best
	return Vector2(sin(s.face), cos(s.face)) if s.mode == Squad.Mode.HOLD or s.path.size() < 2 else (s.path[-1] - s.path[-2]).normalized()


## Встать вплотную за спиной отряда. to - куда он смотрит.
func _tuck(s: Squad, lead: Squad, to: Vector2) -> void:
	var best := Vector2i(-1, -1)
	var low := INF
	var at := data.cell_center(lead.cell)
	for x in range(-1, 2):
		for z in range(-1, 2):
			var c := lead.cell + Vector2i(x, z)
			if c != lead.cell and data.is_free(c) and data.level(c) == data.level(lead.cell) and occupant(c, 0) in [null, s]:
				var w := (data.cell_center(c) - at).dot(to) + 0.05 * data.cell_center(c).distance_to(s.center)
				if w < low:
					low = w
					best = c
	if best.x >= 0 and best != s.cell:
		go(s, best)


## Копейная стена: враг, идущий на копья в лоб, упирается в остриё и не дотягивается до копейщиков.
## Каждый упёршийся расшатывает строй, крупные намного сильнее; прорванная стена собирается несколько секунд.
func _held_off(m: Soldier, v: Vector2) -> Vector2:
	for e in m.squad.near:
		if not e.pikes():
			continue
		var f := Vector2(sin(e.face), cos(e.face))
		var far := e.hold_reach()
		var pushed := false
		for o in e.men:
			var d := m.pos - o.pos
			var l := d.length()
			if l > far or l < 0.05 or d.dot(f) < l * 0.1 or absf(m.y - o.y) > 0.6 or o.down > 0.0 or o.air:
				continue
			var n := d / l
			var into := -v.dot(n)
			if into > 0.0:
				v += n * into
				pushed = true
			v += n * (far - l) * 3.0
		if pushed:
			v *= 0.45  # не скользит вдоль остриёв, а давит
			v += f * maxf(0.0, sin(time * 3.1 + m.id * 2.3)) * 0.55  # то отшатнётся от острия, то снова лезет
			e.held += 1
			var weight := 11.0 if m.squad.boss != "" else 7.0 if m.squad.mass > 5.0 else 1.4 if m.squad.cls == "e_shield" else 1.0
			e.brace -= TICK * PIKE_WEAR * (0.75 if e.cls == "pike" else 1.25) * weight * (0.6 if e.form == 3 else 1.0) * 14.0 / maxf(e.men.size(), 4.0)
	return v


## Стена собирается, когда натиск ослаб.
func _brace(s: Squad) -> void:
	if s.brace <= 0.0 and not s.broken:
		s.broken = true
		_say("pierced", Vector3(s.center.x, s.men[0].y, s.center.y), s)
		# пролом там, где враг ближе всего: строй разлетается от этого места
		var at := s.center
		var low := INF
		for e in s.near:
			for o in e.men:
				if o.pos.distance_squared_to(s.center) < low:
					low = o.pos.distance_squared_to(s.center)
					at = o.pos
		_scatter(at, s.men[0].y, 2.4, 3.2, s.team, (s.center - at).normalized())
	elif s.held == 0 or s.broken:
		s.brace = minf(1.0, s.brace + TICK * 0.14)
		if s.broken and s.brace >= 0.7:
			s.broken = false
	s.held = 0


func _tended(s: Squad) -> House:
	if s.mode == Squad.Mode.HOLD and not s.fighting:
		for h in houses:
			if not h.burnt and h.heat <= 0.0 and h.hp < h.max_hp and s.cell in h.doors:
				return h
	return null


func _nearest_free(p: Vector2, y: float) -> Vector2i:
	var best := Vector2i(-1, -1)
	var d := INF
	var c := data.cell_at(p)
	for x in range(-2, 3):
		for z in range(-2, 3):
			var k := c + Vector2i(x, z)
			if data.is_free(k):
				var q := data.cell_center(k)
				var w := q.distance_to(p) + absf(data.height_at(q) - y) * 4.0
				if w < d:
					d = w
					best = k
	return best


func _fill_grid() -> void:
	_grid.clear()
	for m in _all:
		if m.aboard:
			continue
		var k := Vector2i(floori(m.pos.x * 2.0), floori(m.pos.y * 2.0))
		var a: Variant = _grid.get(k)
		if a == null:
			_grid[k] = [m]
		else:
			a.append(m)


func _separation(m: Soldier) -> Vector2:
	var out := Vector2.ZERO
	var kx := floori(m.pos.x * 2.0 - 0.5)
	var kz := floori(m.pos.y * 2.0 - 0.5)
	var big := 0.32 if m.squad.mounted or m.squad.mass > 5.0 else 0.0
	if big > 0.0 and data.nav(m.pos) >= 10:
		big = 0.08  # на лестнице кони идут гуськом и не выталкивают друг друга в стену
	var need := ((0.37 if lines and m.squad.shot <= 0.0 else 0.29) if m.target else 0.27) + big
	for x in range(kx, kx + 2):
		for z in range(kz, kz + 2):
			var a: Variant = _grid.get(Vector2i(x, z))
			if a == null:
				continue
			for o: Soldier in a:
				if o == m:
					continue
				var d := m.pos - o.pos
				var l := d.length_squared()
				if l < need * need:
					if l < 0.0001:
						d = Vector2.from_angle(m.id * 1.7)
						l = 1.0
					var q := sqrt(l)
					out += d / q * (need - q) * (1.0 if o.squad.mass >= m.squad.mass else 0.4)
	return out


func _man(m: Soldier) -> void:
	var s := m.squad
	if m.aboard and not m.hidden:
		m.amp = 0.0  # на палубе место считает корабль, иначе боец дёргается вслед за ним
		return
	m.prev = m.pos
	m.prev_y = m.y
	m.prev_yaw = m.yaw
	m.prev_walk = m.walk
	m.flash = maxf(0.0, m.flash - TICK * 5.0)
	m.jolt_t += TICK
	m.loose = maxf(0.0, m.loose - TICK)
	m.fear = maxf(0.0, m.fear - TICK * 0.3)
	m.anger = maxf(0.0, m.anger - TICK * 0.22)
	m.rest = maxf(0.0, m.rest - TICK)
	m.guard = maxf(0.0, m.guard - TICK)
	m.cool -= TICK
	m.charged -= TICK
	m.chill -= TICK
	m.torch = false
	if m.aboard:
		m.amp = 0.0
		return
	if m.leap >= 0.0:
		_fly(m)
		return
	if m.air:
		_tumble(m)
		return
	if m.down > 0.0:
		m.down -= TICK
		m.felled += TICK
		m.amp = 0.0
		return
	m.felled = 0.0
	if s.windup > 0.0:  # вожак застыл с поднятым оружием
		m.swing = 0.2
		m.fired = true
		m.amp = 0.0
		return
	m.leap_cool -= TICK
	if s.leaper and m.leap_cool <= 0.0 and (step_no + m.id) % 6 == 0 and _try_leap(m):
		return
	var marching := s.mode == Squad.Mode.MARCH
	# отставшие догоняют по пути и после того, как отряд уже встал
	var late := not marching and m.prog < s.total_len() - 0.3 and m.pos.distance_squared_to(s.anchor) > 1.7
	m.narrow = (s.mounted or s.mass > 5.0) and (marching or late) and (data.nav(m.pos) >= 10 or data.nav(m.home) >= 10)
	m.home = s.march_point(m) if marching or late else s.spots[m.slot] if m.slot < s.spots.size() else s.anchor
	if (marching or late) and m.prog < s.total_len() and (step_no + m.id) % 4 == 0 and m.pos.distance_squared_to(m.home) < 1.0:
		var free := _clear(m.home, m.y, _walled(m))
		if free.distance_squared_to(m.home) > 0.02 or data.nav(m.home) == 0 and data._deck(m.home) > 100.0:  # точка дороги внутри камня или рогатки: целимся дальше
			m.prog = minf(m.prog + 0.4, minf(s.total_len(), maxf(s.gone, m.prog)))
	if s.shelter and not marching:
		m.home = s.shelter.pos
		m.calm = false
		if m.pos.distance_squared_to(m.home) < 2.0 and m.target == null:
			m.hidden = true
			m.aboard = true
			m.target = null
			m.swing = -1.0
			m.pos = m.home
			m.prev = m.home
			return
	# стоящий на месте вдали от врага думает вчетверо реже
	if m.calm and not marching and s.near.is_empty() and (step_no + m.id) % 4 != 0:
		return
	var rage := s.rage_t > 0.0
	if (step_no + m.id) % 5 == 0 or (m.target and m.target.hp <= 0.0):
		var was := m.target
		m.target = _pick(m, marching)
		if m.target != was and s.shot <= 0.0:
			if was:
				was.eyes -= 1
			if m.target:
				m.target.eyes += 1
	var want := m.home
	if s.daze > 0.0:  # без вожака мечутся: крутятся, машут руками
		want = m.pos + Vector2.from_angle(m.id * 2.4 + time * (2.6 if m.id % 2 == 0 else -2.2)) * 0.5
		if m.swing < 0.0 and (step_no + m.id) % 30 == 0:
			m.swing = 0.0
			m.fired = true
	var stop := 0.06
	var speed := s.speed * (1.35 if marching or m.pos.distance_squared_to(m.home) > 1.0 else 1.0) * (1.4 if rage else 1.2 if s.might_t > 0.0 else 1.0) * (2.35 if s.charge else 0.8 if s.form == 3 else 1.0) * (0.45 if m.chill > 0.0 else 1.0) * (1.25 if s.shaken > 0.0 else 1.0)
	if not data.woods.is_empty() and data.woods.has(data.cell_at(m.pos)):  # в лесу медленнее, верхом особенно
		speed *= 0.5 if s.mounted else 0.7
	var look := s.face
	var t := m.target
	if t:
		var d := t.pos - m.pos
		var dist := d.length()
		look = atan2(d.x, d.y)
		if s.shot > 0.0 and dist > 0.9:
			if not marching and m.cool <= 0.0 and m.swing < 0.0:
				m.swing = 0.0
				m.fired = false
		elif s.charge:
			if dist < s.reach + 0.15 and m.charged <= 0.0:
				m.charged = 0.7
				m.swing = 0.25
				m.fired = true
				var u := Vector2(sin(s.face), cos(s.face))
				# сбивает только разогнавшийся; плотный строй щитов гасит удар конницы
				var firm := t.squad.cls == "e_shield" and t.squad.men.size() >= 4 and t.squad.shaken <= 0.0 and t.squad.daze <= 0.0 and u.dot(Vector2(sin(t.yaw), cos(t.yaw))) < 0.0
				if s.gone > 1.2:
					_scatter(t.pos, t.y, 0.8, 1.6 * (0.45 if firm else 1.0), t.team, u)
					_launch(t, (u + d / maxf(dist, 0.1) * 0.5).normalized(), (3.6 if s.mounted else 3.0) * (0.45 if firm else 1.0))
				_hurt(t, s.dmg * 1.5 * _might(s) * (0.45 if firm and s.mounted else 1.0) * (0.4 if t.squad.spears() and t.squad.mode == Squad.Mode.HOLD and s.mounted else 1.0), u * 3.0, m)
		else:
			var r := s.reach + (0.25 if t.squad.mass > 5.0 else 0.0)
			# по приказу отходят и из схватки, подставляя спину; кто на пути, с тем дерутся
			var leaving := (s.team == 0 and not s.eager() or s.evade) and marching and d.dot(m.home - m.pos) < dist * 0.25 and m.pos.distance_squared_to(m.home) > 0.09
			if leaving:
				look = atan2(m.home.x - m.pos.x, m.home.y - m.pos.y)
			elif dist < r:
				want = m.pos
				if m.cool <= 0.0 and m.swing < 0.0:
					m.swing = 0.0
					m.fired = false
			elif not (marching and s.team == 0 and not s.eager()):
				want = t.pos - d / dist * r * 0.85
				if lines and s.mass < 5.0 and not s.pikes() and dist < 1.6 and dist > r + 0.1:
					if t.eyes >= 3:  # к этому врагу уже не протолкнуться: обходят его сбоку, лезут в брешь
						want = t.pos - (d / dist).rotated(1.25 if (m.id % 2 == 0 if absf(_wing(m)) < 0.3 else _wing(m) > 0.0) else -1.25) * r * 0.85
					elif (step_no + m.id) % 5 == 0:
						_shove(s, m, d / dist)
				speed = s.speed * (1.55 if rage else 1.15)
	elif s.volley != Vector2.INF:
		var d := s.volley - m.pos
		look = atan2(d.x, d.y)
		if m.cool <= 0.0 and m.swing < 0.0:
			m.swing = 0.0
			m.fired = false
	elif s.goal and not marching and s.team == 1 and not s.goal.burnt:
		var d := s.goal.pos - m.pos
		if d.length() < 6.0:  # от угловой двери до дома почти четыре шага
			look = atan2(d.x, d.y)
			want = s.goal.pos - d.normalized() * 1.1
			var probe := m.pos + d.normalized() * 0.2
			if d.length() < 1.95 or d.length() < 3.2 and (data.push_out(probe, RADIUS).distance_squared_to(probe) > 0.003 or is_nan(data.step(probe, m.y))):  # упёрся в стену часовни или длинного дома
				m.torch = true
				s.goal.heat = 2.0
				last_action = time
				s.goal.hp -= TICK * (0.55 if weather == "rain" else 1.0) * (4.0 if s.mass > 5.0 else 1.0)
				if m.slot >= 7 and s.mass < 5.0:   # всем у стены делать нечего: остальные прикрывают поджигателей
					look = atan2(m.pos.x - s.goal.pos.x, m.pos.y - s.goal.pos.y) + sin(time * 0.7 + m.id) * 0.5
				elif m.cool <= 0.0:
					m.swing = 0.0
					m.fired = true
					m.cool = 1.6
	var wall: Barrier = null
	if t == null and not barriers.is_empty() and _walled(m):
		for r in barriers:
			if r.kind != "spikes" and absf(r.y - m.y) < 0.6 and r.closest(m.pos).distance_to(m.pos) < 0.62:
				wall = r
	if wall:
		var d := wall.pos - m.pos
		look = atan2(d.x, d.y)
		want = m.pos
		m.torch = true
		last_action = time
		wall.hp -= TICK * (5.0 if s.mass > 5.0 else 0.9)
		if m.cool <= 0.0 and m.swing < 0.0:
			m.swing = 0.0
			m.fired = true
			m.cool = 1.4
	if m.swing >= 0.0:
		m.swing += TICK * (1.6 if rage else 1.25 if moods and m.anger > 0.5 else 1.0)
		var hit := 0.55 if s.shot > 0.0 else 0.32
		if m.swing >= hit and not m.fired:
			m.fired = true
			m.cool = s.cd * rng.randf_range(0.85, 1.15) * (0.55 if rage else 1.0) * (1.6 if m.chill > 0.0 else 1.0)
			if s.shot <= 0.0 and not rage and m.chill <= 0.0:
				m.cool = _in_time(s, s.cd) + rng.randf_range(-0.04, 0.05)
			if s.volley != Vector2.INF and (t == null or m.pos.distance_to(t.pos) > 0.9):
				_shoot(m, s.volley + Vector2.from_angle(rng.randf() * TAU) * rng.randf() * 0.8, 0.0)
				m.cool = 0.75 if not s.pierce else 9.0
				s.volley_n -= 1
				if s.volley_n <= 0:
					s.volley = Vector2.INF
			elif t and t.hp > 0.0:
				if s.shot <= 0.0 and s.mass < 5.0 and not s.pikes():
					m.push += (t.pos - m.pos).normalized() * 0.7  # шаг вперёд вместе с ударом
				if s.shot > 0.0 and m.pos.distance_to(t.pos) > 0.9:
					_shoot(m, t.pos + _lead(t), 1.0)
				elif m.pos.distance_to(t.pos) < s.reach + 0.4:
					_strike(m, t, 0.35 if s.shot > 0.0 else 1.0, 1.0)
					if s.sweep > 1:
						var left := s.sweep - 1
						for e in _enemies_near(t.pos, 0.6, m.team):
							if e != t and left > 0:
								left -= 1
								_strike(m, e, 0.6, 1.2)
		if m.swing >= (0.95 if s.shot > 0.0 else 0.72):
			m.swing = -1.0
			m.move = _next_move(m)
	if moods and s.mass < 5.0 and (not marching or t and (s.team == 1 or s.eager())) and not m.torch and not s.charge and s.wall_t <= 0.0 and not s.pikes():
		if t and s.shot <= 0.0 and m.rest <= 0.0 and m.fear > 0.55:
			# пятится, не сводя глаз с врага; совсем оробевший отбегает за спины своих
			var back := (m.pos - t.pos).normalized()
			want = m.pos + (back if m.fear < 1.1 else (s.center - t.pos).normalized() * 0.6 + back * 0.4) * 0.8
			speed = s.speed * (1.0 if m.fear < 1.1 else 1.5)
			if m.swing >= 0.0 and not m.fired:
				m.swing = -1.0  # опустил оружие и отступает
		elif t == null and m.fear > 0.3 and want == m.home:
			want = m.home.lerp(s.center, 0.4 * minf(m.fear, 1.0))  # сбиваются в кучу
		elif m.anger > 0.5:
			speed *= 1.5
			if t and s.shot <= 0.0 and want == m.pos:
				want = t.pos - (t.pos - m.pos).normalized() * s.reach * 0.55  # лезет вплотную, теснит врага
	if t == null and wall == null and not m.torch and want == m.home and s.daze <= 0.0:
		want = _bypass(m, want)
	else:
		m.trail.clear()
	# движение
	var step := want - m.pos
	var l := step.length()
	var v := Vector2.ZERO
	if l > stop and s.wall_t <= 0.0 or l > 0.5:
		v = step / l * minf(speed, l / TICK * 0.5) * (0.25 if m.loose > 0.0 else 1.0)
	if m.swing >= 0.0 and not s.charge:
		v *= 0.25
	var apart := Vector2.ZERO
	# стоящий в строю на своём месте соседей не расталкивает: места и так не пересекаются
	if step_no % 2 == 0 and (marching or late or m.target or l > 0.3):
		apart = _separation(m) * (12.0 if m.target else 7.0)
	v += m.push
	m.push *= 0.78
	if m.team == 1:
		v = _held_off(m, v)
	v += apart  # после копий: иначе упёршиеся враги слипаются в одну кучу
	m.climb = move_toward(m.climb, 0.0, TICK * 5.0)
	if not barriers.is_empty() and not _walled(m):  # через свою рогатку перелезают: медленнее и чуть выше земли
		for r in barriers:
			if r.kind == "barricade" and absf(r.y - m.y) < 0.6 and r.closest(m.pos).distance_to(m.pos) < 0.3:
				m.climb = minf(1.0, m.climb + TICK * 10.0)
				v *= 0.65
				break
	if v.length_squared() > 0.0004:
		_move(m, v * TICK)
	var moved := m.pos.distance_to(m.prev)
	var real := moved / TICK
	if (marching or late) and l > 0.3 and real < 0.35 and m.target == null:
		m.stuck += TICK
	elif not marching and l > (1.6 if s.goal else 0.42) and real < 0.35 and m.target == null and not m.torch:
		m.stuck += TICK
	else:
		m.stuck = maxf(0.0, m.stuck - TICK * 0.7)
	# толкотня на месте тоже считается: важно, продвинулся ли боец по дороге
	if m.target or m.torch or (l < 1.6 and not marching and not late) or m.prog > m.best + 0.1 or (marching and m.prog > s.gone - 2.2):
		m.best = m.prog
		m.idle = 0.0
	else:
		m.idle += TICK * (1.0 if m.trail.is_empty() or real < 0.35 else 0.5)
	if m.stuck > 7.0 or m.idle > 7.0:  # крайний случай: отбившийся возвращается в строй
		m.stuck = 0.0
		m.idle = 0.0
		rescued += 1
		m.trail.clear()
		m.prog = maxf(s.gone - 1.0, 0.0) if marching else 1e6
		m.best = m.prog
		_place(m, spot(s, m.slot) if not marching else s.sample(m.prog))
	m.calm = moved < 0.002 and m.target == null and m.swing < 0.0 and not m.torch and s.goal == null and not late and s.volley == Vector2.INF and m.amp < 0.02
	m.amp = lerpf(m.amp, clampf(real / 1.2, 0.0, 1.0) if real > 0.18 else 0.0, 0.35)
	m.walk += moved * (6.5 if s.mounted else 11.0) / UnitTypes.T[s.cls].size
	if m.target == null and not m.torch and s.volley == Vector2.INF and real > 0.3 and l > 0.15:
		look = atan2(step.x, step.y)
	m.yaw = rotate_toward(m.yaw, look, TICK * 9.0)


## Задние давят: подпирают плечом того, кто дерётся впереди, и ряд теснит врага.
func _shove(s: Squad, m: Soldier, to: Vector2) -> void:
	for o in s.men:
		if o != m and o.target and o.down <= 0.0 and o.fear < 0.5:
			var d := o.pos - m.pos
			if d.length_squared() < 0.2 and d.dot(to) > 0.12:
				o.push += to * 0.35
				return


## Каким движением ударит в следующий раз: одинаковых ударов подряд почти нет.
func _next_move(m: Soldier) -> int:
	var st: int = UnitTypes.T[m.squad.cls].style
	var k := (m.id * 31 + step_no * 7) % 10
	if m.squad.big():
		return [0, 1, 4, 4, 5, 1, 4, 0, 1, 5][k]
	if st == 3:
		return [0, 1, 4, 1, 0, 4, 1, 0, 4, 1][k]
	if st == 0 and m.squad.block >= 0.18:   # щит не только прикрывает: им толкают, а потом рубят сверху
		return [0, 2, 1, 5, 0, 2, 4, 1, 0, 1][k]
	if st in [0, 5]:
		return [0, 1, 5, 1, 0, 4, 1, 0, 1, 0][k]
	if st == 1 and not m.squad.pikes() and not m.squad.mounted and m.target and m.pos.distance_squared_to(m.target.pos) < 0.36:
		return 5 if k < 5 else 2   # с копьём вплотную: пинок или древком в грудь
	return 0


## Подбросить бойца. Великаны и вожаки стоят.
## Щит, встретивший удар лицом, гасит половину: слабый толчок только сдвигает.
func _launch(m: Soldier, dir: Vector2, power: float) -> void:
	if m.hp <= 0.0 or m.air or m.leap >= 0.0 or m.aboard or m.squad.mass > 4.0 or m.squad.relic == "anchor":
		return
	if m.down <= 0.0 and m.squad.block >= 0.3 and dir.dot(Vector2(sin(m.yaw), cos(m.yaw))) < -0.3:
		power *= 0.65
	if power < 1.9:
		m.push += dir * power
		return
	var k := power / sqrt(maxf(m.squad.mass, 0.8)) * rng.randf_range(0.85, 1.15)
	m.air = true
	m.hop = m.y
	m.vel = Vector3(dir.x * k, 2.0 + k * 0.55, dir.y * k)
	m.swing = -1.0
	m.target = null
	m.push = Vector2.ZERO
	_say("launch", Vector3(m.pos.x, m.y + 0.2, m.pos.y), m)


## Полёт сбитого с ног: может слететь с уступа и даже в море.
func _tumble(m: Soldier) -> void:
	m.vel.y -= G * TICK
	var p := m.pos + Vector2(m.vel.x, m.vel.z) * TICK
	if data.height_at(p) > m.y + 0.3:
		m.vel.x *= -0.25
		m.vel.z *= -0.25
		p = m.pos
	m.pos = p
	m.y += m.vel.y * TICK
	m.hop = maxf(m.hop, m.y)
	m.amp = 0.0
	var floor_y := data.floor_at(m.pos, m.y + 0.3)
	if m.vel.y > 0.0 or m.y > maxf(floor_y, 0.0):
		return
	m.air = false
	if floor_y < 0.02:
		m.y = 0.0
		_say("sink", Vector3(m.pos.x, 0.05, m.pos.y), m)
		_hurt(m, 1e5, Vector2.ZERO, null)
		return
	m.pos = data.nearest_stand(_clear(m.pos, floor_y), floor_y)
	m.y = data.floor_at(m.pos, floor_y + 0.3)
	m.down = rng.randf_range(1.2, 1.7)
	_jolt(m, Vector2(m.vel.x, m.vel.z).limit_length(1.0) * 0.3)
	if m.hop - m.y > 1.5:  # с обрыва не встают
		_hurt(m, 1e5, Vector2.ZERO, null)


## Прыгун бросается на бойца в 1,3-3,6 шага, в том числе с уступа на уступ.
func _try_leap(m: Soldier) -> bool:
	var best: Soldier = null
	var far := 6.0 if m.squad.boss != "" else 3.6
	var d := far
	for e in m.squad.near:
		for o in e.men:
			var q := o.pos.distance_to(m.pos)
			if q > far:
				continue
			if m.squad.boss != "" and e.shot > 0.0:
				q = maxf(1.31, q - 3.5)  # вожак метит через строй в стрелков
			if q < d and q > 1.3 and not o.aboard and o.y - m.y < 0.5 and m.y - o.y < 2.6:  # вниз с уступа можно, вверх через стену нет
				d = q
				best = o
	if best == null:
		return false
	var p := best.pos + (m.pos - best.pos).normalized() * 0.3
	var land := _clear(p, best.y)
	if is_nan(data.step(land, best.y)):
		return false
	m.leap = 0.0
	m.leap_from = Vector3(m.pos.x, m.y, m.pos.y)
	m.leap_to = Vector3(land.x, data.floor_at(land, best.y), land.y)
	m.yaw = atan2(land.x - m.pos.x, land.y - m.pos.y)
	m.swing = -1.0
	m.target = best
	return true


func _fly(m: Soldier) -> void:
	m.leap = minf(1.0, m.leap + TICK / 0.65)
	var p := m.leap_from.lerp(m.leap_to, m.leap)
	m.pos = Vector2(p.x, p.z)
	m.y = p.y + sin(m.leap * PI) * 1.25
	m.swing = m.leap * 0.32  # замах в воздухе, удар при касании
	m.fired = true
	m.amp = 0.6
	if m.leap >= 1.0:
		m.leap = -1.0
		m.y = m.leap_to.y
		m.leap_cool = rng.randf_range(7.0, 10.0) if m.squad.boss == "" else 4.0
		m.push = Vector2.ZERO
		_say("leap", m.leap_to, m)
		_scatter(m.pos, m.y, 0.9 if m.squad.boss == "" else 1.4, 1.8, 1 - m.team)
		var hits := 0
		for e in _enemies_near(m.pos, 0.75, m.team):
			if hits < 3 and absf(e.y - m.y) < 0.6:
				hits += 1
				_strike(m, e, 1.5 if hits == 1 else 0.7, 3.5)
				if m.squad.boss != "":
					_launch(e, (e.pos - m.pos).normalized(), 3.0)


## Занято ли место рогаткой или вышкой.
func _fenced(p: Vector2, y: float) -> bool:
	for r in barriers:
		if r.kind != "spikes" and absf(r.y - y) < 0.6 and r.closest(p).distance_to(p) < r.thick() + RADIUS:
			return true
	return false


## Двое мешают друг другу занять места: меняются ими, и обоим ближе.
func _trade(s: Squad) -> void:
	for m in s.men:
		if m.stuck < 0.2 or m.slot >= s.spots.size():
			continue
		var a := m.pos.distance_squared_to(s.spots[m.slot])
		for o in s.men:
			if o == m or o.slot >= s.spots.size():
				continue
			if m.pos.distance_squared_to(s.spots[o.slot]) + o.pos.distance_squared_to(s.spots[m.slot]) < a + o.pos.distance_squared_to(s.spots[o.slot]) - 0.03:
				var k := m.slot
				m.slot = o.slot
				o.slot = k
				m.stuck = 0.0
				m.trail.clear()
				o.trail.clear()
				break


## Боец упёрся в скалу, камень или рогатку: ищет собственный обход до места в строю.
func _bypass(m: Soldier, home: Vector2) -> Vector2:
	var walls := _walled(m)
	if not m.trail.is_empty():
		var left := m.pos.distance_squared_to(m.trail[0])
		if left < 0.015 or m.trail.size() > 1 and (left < 0.12 or (step_no + m.id) % 8 == 0) and _open_line(m.pos, m.y, m.trail[1], walls):
			m.trail.pop_front()
			m.idle = minf(m.idle, maxf(m.idle - 0.9, 1.2))  # обход долгий, но боец идёт
		if m.trail.is_empty() or (step_no + m.id) % 6 == 0 and _open_line(m.pos, m.y, home, walls):
			m.trail.clear()
			return home
		if m.stuck < 0.6:
			return m.trail[0]
	elif m.stuck < 0.3 and m.idle < 1.2:
		return home
	if m.trail_t > time or _searched == step_no and (_seek <= 0 or m.team == 0) or m.pos.distance_squared_to(home) < 0.12:
		return home if m.trail.is_empty() else m.trail[0]
	# один поиск за шаг боя, в большой толпе врагов до трёх: иначе очередь длиннее терпения
	_seek = mini(2, _grid.size() / 90) if _searched != step_no else _seek - 1
	_searched = step_no
	m.trail_t = time + 1.2
	if not m.trail.is_empty():  # упёрся на самом обходе: ищем, как дойти до его следующей точки
		var part := _around(m.pos, m.y, m.trail[0], walls)
		if not part.is_empty():
			m.trail = part + m.trail
			m.stuck = 0.0
			return m.trail[0]
	var goal := home
	if not data.can_stand(home, m.y) or home.distance_to(m.pos) > 5.0:
		goal = data.nearest_stand(home, data.floor_at(home, m.y))
	goal = _clear(goal, data.floor_at(goal, m.y), walls)
	m.trail = _around(m.pos, m.y, goal, walls)
	if m.trail.is_empty():  # близкого обхода нет: дорога по клеткам
		var a := _nearest_free(m.pos, m.y)
		var b := data.cell_at(goal)
		if not data.is_free(b):  # точка дороги на подъёме или у стены: идём к следующей клетке пути
			var s := m.squad
			b = s.cell
			for i in s.path_cells.size():
				if s.lengths[i] > m.prog - 0.1 and s.path_cells[i].x >= 0 and data.is_free(s.path_cells[i]):
					b = s.path_cells[i]
					m.prog = maxf(m.prog, minf(s.lengths[i], maxf(s.gone, m.prog)))
					break
		if a.x >= 0 and data.is_free(b):
			var cells := data.find_path(a, {b: true})
			if cells.size() < 2:
				m.trail.append(data.cell_center(a))
			for i in cells.size() if cells.size() > 1 else 0:
				if i > 0:
					m.trail.append_array(data.link_between(cells[i - 1], cells[i]))
				var mid := data.cell_center(cells[i])
				m.trail.append(_clear(data.nearest_stand(mid, data.height_at(mid)), data.height_at(mid), walls))
		elif a.x >= 0:
			m.trail.append(data.cell_center(a))
		if not m.trail.is_empty():
			var part := _around(m.pos, m.y, m.trail[0], walls)
			if part.is_empty() and not _open_line(m.pos, m.y, m.trail[0], walls):
				m.slip = time + 1.2  # зажат в щели между камнем и обрывом: протискивается
			m.trail = part + m.trail
	if m.trail.is_empty():
		m.trail_t = time + 4.0
		return home
	m.stuck = 0.0
	return m.trail[0]


## Обход мелкой сеткой: учитывает камушки, рогатки и края подъёмов. Далеко не ищет.
func _around(from: Vector2, y: float, to: Vector2, walls := true) -> Array[Vector2]:
	const G := 0.25
	var out: Array[Vector2] = []
	var end := Vector2i(((to - from) / G).round())
	var floors := {Vector2i.ZERO: y}
	var cost := {Vector2i.ZERO: 0.0}
	var back := {}
	var done := {}
	var open: Array = [[from.distance_to(to) / G, Vector2i.ZERO]]
	var hit := Vector2i(9999, 0)
	while not open.is_empty() and done.size() < 260:
		var bi := 0
		for i in range(1, open.size()):
			if open[i][0] < open[bi][0]:
				bi = i
		var k: Vector2i = open[bi][1]
		open[bi] = open[-1]
		open.pop_back()
		if done.has(k):
			continue
		done[k] = true
		if absi(k.x - end.x) <= 1 and absi(k.y - end.y) <= 1:
			hit = k
			break
		for o: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var n := k + o
			if done.has(n):
				continue
			var c: float = cost[k] + (1.0 if o.x == 0 or o.y == 0 else 1.42)
			if c >= float(cost.get(n, INF)):
				continue
			var p := from + Vector2(n) * G
			var h := data.step(p - Vector2(o) * G * 0.5, floors[k])  # середина шага: у края моста бывает тонкая щель
			if is_nan(h):
				continue
			h = data.step(p, h)
			if is_nan(h) or _clear(p, h, walls).distance_squared_to(p) > 0.0009:
				continue
			cost[n] = c
			floors[n] = h
			back[n] = k
			open.append([c + Vector2(n - end).length(), n])
	if hit.x == 9999:
		return out
	var pts: Array[Vector2i] = [hit]
	while back.has(pts[0]):
		pts.push_front(back[pts[0]])
	# лишние точки убираются: идём к самой дальней видимой
	var i := 0
	while i < pts.size() - 1:
		var j := mini(pts.size() - 1, i + 12)
		while j > i + 1 and not _open_line(from + Vector2(pts[i]) * G, floors[pts[i]], from + Vector2(pts[j]) * G, walls):
			j -= 1
		out.append(from + Vector2(pts[j]) * G)
		i = j
	return out


## Пройдёт ли боец по прямой, ничего не задев.
func _open_line(a: Vector2, ya: float, b: Vector2, walls := true) -> bool:
	var n := ceili(a.distance_to(b) / 0.14)
	var y := ya
	for i in range(1, n + 1):
		var p := a.lerp(b, float(i) / n)
		y = data.step(p, y)
		if is_nan(y) or _clear(p, y, walls).distance_squared_to(p) > 0.0016:
			return false
	return true


## Держат ли бойца рогатки и вышки. Свои перелезают через них, бегущим тоже не до них.
func _walled(m: Soldier) -> bool:
	return m.team == 1 and m.squad.shaken <= 0.0


## Место без камней, стен, стволов и рогаток.
func _clear(p: Vector2, y: float, walls := true) -> Vector2:
	p = data.push_out(p, RADIUS)
	if not walls:
		return p
	for r in barriers:
		if r.kind != "spikes" and absf(r.y - y) < 0.6:
			var c := r.closest(p)
			var l := c.distance_to(p)
			var w := r.thick() + RADIUS
			if l < w:
				p = c + ((p - c) / l if l > 0.001 else Vector2(sin(r.yaw), cos(r.yaw))) * w
	return p


## Шаг с проверкой обрыва: на крутой перепад не ступить, вдоль стены можно скользить.
func _move(m: Soldier, d: Vector2) -> void:
	if m.slip > time:
		for turn: float in [0.0, 0.7, -0.7, 1.4, -1.4]:
			var q := m.pos + d.limit_length(0.3).rotated(turn)
			var h := data.step(q, m.y)
			if not is_nan(h):
				m.pos = q
				m.y = h
				return
	var walls := _walled(m)
	var l := d.length()
	if l > 0.3:
		d *= 0.3 / l
	# упёрлись в ствол или колодец - обходим сбоку, а не толкаемся лбом
	var ahead := _clear(m.pos + d, m.y, walls) - m.pos
	var turn := 0.0
	if m.trail.is_empty() and ahead.dot(d) < d.length_squared() * 0.45:
		# сторону обхода держим секунду, иначе боец топчется туда-сюда у широкого предмета
		if m.bypass_t < time:
			var side := d.cross(ahead)
			m.bypass = signf(side) if absf(side) > 0.00002 else (1.0 if m.id % 2 == 0 else -1.0)
		m.bypass_t = time + 1.0
		turn = 1.25 * m.bypass
		d = d.rotated(turn)
	if is_nan(data.step(m.pos, m.y)):
		# сбили в обрыв или прижали к стене: выбирается на ближайшее ровное место
		var q := data.nearest_stand(m.pos, m.y)
		m.pos = m.pos.move_toward(q, 0.14)
		m.y = move_toward(m.y, data.floor_at(q, m.y + 0.3), 0.25)
		return
	var around := 0.8 if m.id % 2 == 0 else -0.8
	for t: Vector2 in [d, d.rotated(around) * 0.8, d.rotated(-around) * 0.8, Vector2(d.x, 0), Vector2(0, d.y)]:
		if t.length_squared() < 0.0000003:
			continue
		var p := _clear(m.pos + t, m.y, walls)
		var h := data.step(p, m.y)
		if is_nan(h):
			continue
		m.pos = p
		m.y = h
		return


func _pick(m: Soldier, marching: bool) -> Soldier:
	var s := m.squad
	if s.near.is_empty() or s.shaken > 0.0 or s.skirt > 0.0 or s.daze > 0.0 or s.ambush and not marching:
		return null
	var best: Soldier = null
	var best_d := INF
	var low := INF
	var melee := AGGRO if s.shot > 0.0 else SIGHT
	if s.team == 0 and marching and not s.eager():
		melee = s.reach + 0.2
	elif s.wall_t > 0.0 or s.pikes() and not s.mop:  # стена и копья бьют с места, вперёд только по приказу
		melee = s.reach + 0.25
	elif s.team == 1:
		melee = 0.6 if s.evade else 4.0 if s.big() and s.boss == "" and not (s.goal and not marching) else 2.6
	if m.rest > 0.0:
		melee = minf(melee, s.reach + 0.1)  # раненый позади только отбивается
	var wide := (melee + 3.2) * (melee + 3.2)
	var spill := lines and not s.evade and s.shot <= 0.0 and s.fighting and not s.pikes() and s.mass < 5.0
	var flow := Vector2(cos(s.face), -sin(s.face)) * _wing(m) * (0.55 if UnitTypes.T[s.cls].style == 5 else 0.35) if spill else Vector2.ZERO
	for e in s.near:
		if m.pos.distance_squared_to(e.center) > wide or e.hid:
			continue
		for o in e.men:
			if o.hp <= 0.0 or o.hidden:
				continue
			var d := m.pos.distance_squared_to(o.pos)
			# на кого уже бросились трое, тот не так важен: каждый берёт своего, прежнюю цель без нужды не меняют
			var w := d * (0.7 if o == m.target else 1.0 + (0.7 * maxi(0, o.eyes - 1) if spill else 0.3 * maxi(0, o.eyes - 2))) if s.shot <= 0.0 else d
			if spill:
				w *= 1.0 - (o.pos - m.pos).normalized().dot(flow)
			if w >= low:
				continue
			if d < melee * melee and not o.aboard and absf(o.y - m.y) < 0.75:
				var leash := LEASH + (1.0 if spill else 0.0) + (1.3 if o.target and (o.target.squad == s or s.cls == "sword" and o.target.squad.shot > 0.0) else 0.0)  # кто напал сам, того достаём дальше
				if s.team == 0 and not marching and o.pos.distance_squared_to(s.anchor) > leash * leash:
					continue
				best = o
				best_d = d
				low = w
	if best and best_d > 0.6 and best != m.target and not data.clear_line(m.pos, m.y, best.pos) and not _over(m, best, best_d):
		best = null  # между ними стена или дом: не бьёмся лбом, берём следующего
		best_d = INF
		if s.shot <= 0.0:
			for e in s.near:
				if e.hid or m.pos.distance_squared_to(e.center) > wide:
					continue
				for o in e.men:
					var d := m.pos.distance_squared_to(o.pos)
					if d < best_d and d < melee * melee and o.hp > 0.0 and not o.hidden and not o.aboard and absf(o.y - m.y) < 0.75 and (s.team == 1 or marching or o.pos.distance_squared_to(s.anchor) < LEASH * LEASH) and data.clear_line(m.pos, m.y, o.pos):
						best = o
						best_d = d
	if s.shot > 0.0 and best_d > 0.8 and not marching and s.volley == Vector2.INF:
		best = null
		var r2 := INF
		var hi := m.y
		var view := sight(s)
		for e in s.near:
			# каждый стрелок берёт свою цель, чтобы залп не ушёл в одного
			for k in mini(5, e.men.size()) if not e.hid else 0:
				var o := e.men[(m.id * 7 + k * 3 + step_no) % e.men.size()]
				if o.hp <= 0.0 or o.hidden:
					continue
				var r := s.shot * view + clampf((hi - o.y) * 0.7, -1.5, 2.8)
				var d := m.pos.distance_squared_to(o.pos)
				if d >= r * r:
					continue
				if s.escort_id > 0 and o.target and o.target.squad.id == s.escort_id:
					d *= 0.2  # прежде всего помогают тем, кого прикрывают
				if o.target and o.target.squad.team == s.team and o.target.squad.shot <= 0.0:
					d *= 0.55  # бьют по тем, с кем уже сцепилась своя пехота
				if d < r2 and not _screened_by_wall(m, o):
					r2 = d
					best = o
	return best


## Заденет ли стрела дом по дороге к цели. Навесом через дальний дом она перелетает.
func _screened_by_wall(m: Soldier, o: Soldier) -> bool:
	return wall_between(m.pos, m.y, o.pos, o.y, m.squad.pierce)


func wall_between(a: Vector2, ya: float, b: Vector2, yb: float, pierce: bool) -> bool:
	var d := a.distance_to(b)
	var n := ceili(d / 0.45)
	var t := d / (13.0 if pierce else 8.2)
	for i in range(1, n - 1):  # у самой стены врага всё равно видно
		var k := float(i) / n
		var p := a.lerp(b, k)
		if data.near_wall(p) and data.walled(p, lerpf(ya + 0.36, yb + 0.2, k) + 0.5 * G * t * t * k * (1.0 - k) - data.height_at(p)):
			return true
	return false


## Копьём достают и через телегу или бочки, но не через дом.
func _over(m: Soldier, o: Soldier, d2: float) -> bool:
	if m.squad.reach < 0.8 or d2 > m.squad.reach * m.squad.reach or absf(m.y - o.y) > 0.4:
		return false
	var mid := (m.pos + o.pos) * 0.5
	return not houses.any(func(h: House) -> bool: return h.pos.distance_squared_to(mid) < 1.5)


func _enemies_near(p: Vector2, r: float, team: int) -> Array[Soldier]:
	var out: Array[Soldier] = []
	for s in squads:
		if s.team != team and s.center.distance_to(p) < r + 4.0:
			for m in s.men:
				if m.hp > 0.0 and not m.aboard and m.pos.distance_squared_to(p) < r * r:
					out.append(m)
	return out


func _strike(a: Soldier, t: Soldier, k: float, knock: float) -> void:
	var s := a.squad
	var d := t.pos - a.pos
	d = d.normalized() if d.length() > 0.01 else Vector2.RIGHT
	var dmg := s.dmg * k * (1.3 if s.might_t > 0.0 else 1.0)
	if s.mass < 5.0 and t.squad.mass < 5.0:
		dmg *= grit
	if a.y > t.y + 0.35:
		dmg *= 1.3
	elif a.y < t.y - 0.35:
		dmg *= 0.8
	var front := d.dot(Vector2(sin(t.yaw), cos(t.yaw))) < -0.2
	if not front:
		dmg *= 1.8 if t.squad.form == 1 else 1.5
	if s.shaken > 0.0:
		dmg *= 0.6
	if s.spears() and s.form == 3 and s.mode == Squad.Mode.HOLD:
		dmg *= 1.25
	if t.squad.form == 2:
		dmg *= 1.15
	elif t.squad.form == 3:
		dmg *= 0.85
		knock *= 0.4
	if s.cls == "pike" and a.pos.distance_squared_to(t.pos) < 0.36:
		dmg *= 0.35  # вплотную длинным копьём не размахнуться
	if s.spears():
		if t.squad.mounted or t.squad.charge or t.squad.cls == "e_runner":
			dmg *= 1.6
		if s.mode == Squad.Mode.MARCH and not s.charge:
			dmg *= 0.5
	elif t.squad.spears() and s.mounted and not t.squad.fighting:
		dmg *= 0.7
	var blades := [0, 3, 5]
	# оба замахнулись друг на друга: клинки скрещиваются, оба отшатываются и бьют снова
	if front and k >= 1.0 and s.mass < 5.0 and t.squad.mass < 5.0 and t.down <= 0.0 and t.target == a and a.move != 2 and UnitTypes.T[s.cls].style in blades and UnitTypes.T[t.squad.cls].style in blades and rng.randf() < 0.16:
		for m: Soldier in [a, t]:
			m.guard = 0.5
			m.swing = -1.0
			m.cool = rng.randf_range(0.45, 0.7)
		_jolt(a, -d * 0.18)
		_jolt(t, d * 0.18)
		_say("parry", Vector3((a.pos.x + t.pos.x) * 0.5, t.y + 0.42, (a.pos.y + t.pos.y) * 0.5), null)
		return
	if a.move == 2:  # щитом сбивают с шага, ранят слабее
		dmg *= 0.6
		knock *= 2.0
		t.cool = maxf(t.cool, 0.6)
	elif a.move == 5 and s.mass < 5.0:   # пинок почти не ранит, но отбрасывает, лёгкого может и свалить
		dmg *= 0.5
		knock *= 2.4
		t.cool = maxf(t.cool, 0.45)
		if t.squad.mass < 1.5 and t.down <= 0.0 and rng.randf() < 0.14:
			_launch(t, d, 2.1)
	elif a.move == 4 and s.mass < 5.0 and UnitTypes.T[s.cls].style != 3:
		dmg *= 1.15
		knock *= 1.4
	elif s.big() and a.move in [4, 5]:
		_say("stomp", Vector3(t.pos.x, t.y, t.pos.y), null)
	var chance := t.squad.block
	if t.squad.wall_t > 0.0:
		chance = 0.85
	if t.squad.boss == "iron":
		chance = 0.65  # щит Железного Лба: бить сзади или из арбалета
	# лёгкие без щита иногда успевают отскочить
	if front and t.squad.block < 0.3 and t.squad.mass < 1.4 and t.down <= 0.0 and not t.air and t.swing < 0.0 and not t.squad.pikes() and rng.randf() < 0.13:
		t.push += (d + d.orthogonal() * (0.7 if t.id % 2 == 0 else -0.7)).normalized() * 2.4
		t.climb = 0.8
		_jolt(t, d * 0.2)
		return
	if t.down > 0.0 and _covered(t):
		if rng.randf() < 0.5:
			_say("block", Vector3(t.pos.x, t.y + 0.35, t.pos.y), null)
			return
	if front and rng.randf() < chance:
		t.push += d * knock * 0.5 / t.squad.mass
		_jolt(t, d * 0.22)
		if t.swing < 0.0 and t.squad.shot <= 0.0 and t.down <= 0.0:
			t.guard = 0.5
			# принял на щит и сразу отвечает
			if t.squad.block >= 0.3 and t.squad.mass < 5.0 and t.cool > 0.25 and not t.squad.pikes() and a.pos.distance_to(t.pos) < t.squad.reach + 0.35 and rng.randf() < (0.8 if t.squad.elite else 0.4):
				t.target = a
				t.move = 2 if rng.randf() < 0.5 else 1
				t.cool = 0.25
		_say("block", Vector3(t.pos.x, t.y + 0.35, t.pos.y), null)
		return
	t.cut = 2 if s.big() else 1
	if s.fight_t < 1.6 and t.squad.fight_t < 1.6 and s.mass < 5.0:  # сшиблись с разбега: ряды отлетают друг от друга
		knock *= 1.8
		_jolt(t, d * 0.4)
	_hurt(t, dmg, d * knock * 1.5, a)
	if s.big() and s.boss == "":
		_scatter(t.pos, t.y, 0.95, 1.7, t.team, d)
	if s.relic == "hammer" and rng.randf() < 0.15:
		_launch(t, d, 3.0)


## Отряд бьёт дружно, в такт: ряд разом подаётся вперёд, вражеский ряд отшатывается. Сколько ударов в минуту, не меняется.
func _in_time(s: Squad, cool: float) -> float:
	var beat := s.cd + 0.35  # промежуток от замаха до замаха
	var at := time + cool + (s.id * 0.37 if s.shot <= 0.0 or s.team == 1 else 0.0)  # свои стрелки бьют одним общим залпом
	var to := roundf(at / beat) * beat
	return maxf(cool * 0.55, cool + to - at)


## Качнуть бойца, как упругую куклу. Картинку считает BattleView.
func _jolt(m: Soldier, by: Vector2) -> void:
	m.jolt = by / (1.0 if m.squad.mass < 4.0 else 3.0)
	m.jolt_t = 0.0


## Строй разлетается: всех вокруг отбрасывает от места p и в сторону to, на место они возвращаются не сразу.
func _scatter(p: Vector2, y: float, r: float, power: float, team: int, to := Vector2.ZERO) -> void:
	for s in squads:
		if s.team != team or s.mass > 4.0 or s.relic == "anchor" or s.center.distance_to(p) > r + 3.0:
			continue
		for m in s.men:
			var d := m.pos - p
			var l := d.length()
			if l > r or absf(m.y - y) > 0.6 or m.air or m.aboard or m.down > 0.0 or m.leap >= 0.0:
				continue
			if moods:
				m.dread(0.3)
			var way := (d / maxf(l, 0.05) + to * 0.7).normalized().rotated(rng.randf_range(-0.8, 0.8))
			var k := power * rng.randf_range(0.6, 1.4) * (1.0 - 0.5 * l / r) * (0.55 if s.form == 3 or s.wall_t > 0.0 else 1.0) / sqrt(maxf(s.mass, 0.8))
			m.push += way * k
			m.loose = maxf(m.loose, 0.4 * k)
			if k > 2.4 and l < r * 0.6 and rng.randf() < 0.5:
				_launch(m, way, k)  # ближайших к пролому сбивает с ног
				continue
			_jolt(m, way * 0.2 * k)


## Упавшего прикрывает щитом сосед.
func _covered(t: Soldier) -> bool:
	if t.squad.block >= 0.3:
		for o in t.squad.men:
			if o != t and o.down <= 0.0 and not o.air and o.pos.distance_squared_to(t.pos) < 0.3:
				return true
	return false


func _hurt(t: Soldier, dmg: float, push: Vector2, by: Soldier) -> void:
	if t.hp <= 0.0:
		return
	if t.squad.rage_t > 0.0:
		dmg *= 1.15
	if t.squad.hero.get("trait", "") == "tough":
		dmg *= 0.85
	if t.down > 0.0:
		dmg *= 1.25
		if t.felled < 3.0:  # пока бьют, не подняться
			t.down = maxf(t.down, 0.7)
	if t.squad.toll_t > 0.0 and t.squad.toll < 0.5:  # свою цену за отход отряд уже заплатил
		dmg *= 0.35
	if by == null or by.squad.shot > 0.0:
		t.cut = 0
	t.hp -= dmg
	last_action = time
	t.flash = 1.0
	if t.squad.relic != "anchor":
		t.push += push / t.squad.mass
	if push.length_squared() > 0.0001:
		_jolt(t, push.normalized() * clampf(0.2 + dmg * 0.035, 0.26, 0.6))
	if by and t.target == null and t.squad.skirt <= 0.0 and by.squad.shot <= 0.0 and not t.aboard and absf(by.y - t.y) < 0.75:
		t.target = by
	_say("hit", Vector3(t.pos.x, t.y + 0.35, t.pos.y), t)
	if t.hp <= 0.0:
		t.dead = 0.0
		t.target = null
		t.way = rng.randi() % 5
		if by and not t.air and t.leap < 0.0 and not t.aboard and t.squad.mass < 4.0 and push.length_squared() > 0.01 and rng.randf() < (0.75 if by.squad.mass > 2.0 else 0.3):
			var k := rng.randf_range(1.1, 1.7) * (1.35 if by.squad.mass > 2.0 else 1.0)  # удар отбрасывает тело
			var u := push.normalized()
			t.air = true
			t.hop = t.y
			t.vel = Vector3(u.x * k, 1.3 + k * 0.45, u.y * k)
		var sq := t.squad
		if sq.team == 0:
			sq.recent += 1.0
			if sq.recent >= maxf(2.0, sq.full * 0.28):
				sq.lost_t = 4.0
		sq.men.erase(t)
		sq.toll -= 1.0
		sq.take_slots()
		sq.morale -= 1.0 / maxf(sq.full, 6.0) * sq.steady * (1.4 if by and by.squad.mass > 5.0 else 1.0)
		if by:
			_feast(by.squad)
		_phoenix(sq, t)
		if t.team == 1:
			kills += 1
		if moods:
			for o in sq.men:
				var d := o.pos.distance_squared_to(t.pos)
				if d < 2.6:  # на глазах погиб товарищ
					o.dread(0.42 if d < 0.8 else 0.26)
			if by and by.squad.shot <= 0.0:
				by.cheer(0.35)
		corpses.append(t)
		_say("death", Vector3(t.pos.x, t.y, t.pos.y), t)
		if t.squad.men.is_empty():
			_say("squad_lost", Vector3(t.pos.x, t.y, t.pos.y), t.squad)
			if sq.boss != "" or sq.cls == "e_jarl":
				_leaderless(sq, t.pos)
			for o in squads:
				if o.team == t.team and o != sq and o.center.distance_to(t.pos) < 7.0:
					o.morale -= 0.16 * o.steady


## Вожак убит: свита и все рядом бросают строй, кричат и несколько секунд не дерутся.
func _leaderless(lead: Squad, at: Vector2) -> void:
	var first := true
	for o in squads:
		if o.team != 1 or o == lead or not o.alive() or o.ship != null:
			continue
		var own := o.guard_id == lead.id
		if own or o.center.distance_to(at) < 12.0:
			o.daze = rng.randf_range(4.0, 5.5) if own else rng.randf_range(2.5, 4.0)
			o.guard_id = 0
			o.goal = null
			o.think = 0.0
			o.morale -= 0.4 if own else 0.25
			for m in o.men:
				m.target = null
			shout(o, "Вожак убит!" if first else ["Что делать?!", "Спасайся!", "Мы пропали!"][o.id % 3], true)
			first = false


## Волчий клык: за каждых шестерых убитых в отряд возвращается боец.
func _feast(s: Squad) -> void:
	if s.relic != "fang":
		return
	s.fed += 1
	if s.fed >= 6 and s.men.size() < s.full:
		s.fed = 0
		_return(s, s.men[0].pos)


## Перо жар-птицы: один раз за бой поднимает почти погибший отряд.
func _phoenix(s: Squad, t: Soldier) -> void:
	if s.relic == "phoenix" and not s.spent and s.men.size() <= 2:
		s.spent = true
		s.morale = 1.0
		for i in 5:
			_return(s, t.pos)
		_say("phoenix", Vector3(t.pos.x, t.y, t.pos.y), s)


func _return(s: Squad, at: Vector2) -> void:
	var m := _add_man(s)
	m.slot = s.men.size() - 1
	_place(m, at + Vector2.from_angle(rng.randf() * TAU) * 0.3)
	m.home = spot(s, m.slot)
	m.prog = s.gone
	_say("refill", Vector3(m.pos.x, m.y, m.pos.y), s)


# ---------- стрелы ----------
func _lead(t: Soldier) -> Vector2:
	return (t.pos - t.prev) / TICK * 0.6


func _shoot(m: Soldier, to: Vector2, aim: float) -> void:
	var s := m.squad
	var d := m.pos.distance_to(to)
	var spread := 0.05 * d * (0.55 if s.pierce else 1.0) * (0.65 if s.hero.get("trait", "") == "eye" else 1.0)
	if weather == "rain" and s.relic != "lantern":
		spread *= 1.5
	_loose(m.pos, m.y + 0.36, to, spread * (0.6 if aim > 0.0 else 1.0), 13.0 if s.pierce else 8.2, m.team, s.dmg * (1.3 if s.relic == "embers" else 1.0), s.pierce)


func _loose(from: Vector2, y0: float, to: Vector2, spread: float, flat: float, team: int, dmg: float, pierce: bool) -> void:
	to += Vector2(rng.randfn(), rng.randfn()) * spread
	var d := maxf(0.5, from.distance_to(to))
	var t := d / flat
	var y1 := maxf(data.height_at(to), 0.0) + 0.2
	arrows.append({"p": Vector3(from.x, y0, from.y), "q": Vector3(from.x, y0, from.y), "v": Vector3((to.x - from.x) / t, (y1 - y0) / t + G * t * 0.5, (to.y - from.y) / t),
		"team": team, "dmg": dmg, "pierce": pierce, "from_y": y0 - 0.36, "hits": 0})
	_say("shot", Vector3(from.x, y0, from.y), null)


func _arrows() -> void:
	var live: Array[Dictionary] = []
	for a in arrows:
		a.q = a.p
		var v: Vector3 = a.v
		var p: Vector3 = a.p + v * TICK
		v.y -= G * TICK
		a.v = v
		a.p = p
		var flat := Vector2(p.x, p.z)
		var h := maxf(data.height_at(flat), -0.05)
		var hit := false
		if v.y < 0.0 and p.y < h + 1.1 or a.pierce:
			# проверяем отрезок полёта, а не только его конец
			for k: float in [0.33, 0.66, 1.0]:
				var q: Vector3 = (a.q as Vector3).lerp(p, k)
				for s in squads:
					if s.team == a.team or s.center.distance_squared_to(Vector2(q.x, q.z)) > 9.0:
						continue
					for m in s.men:
						var tall := 0.62 * float(UnitTypes.T[s.cls].size) + (0.27 if s.mounted else 0.0)
						if m.hp > 0.0 and absf(m.pos.x - q.x) < 0.17 and absf(m.pos.y - q.z) < 0.17 and q.y > m.y - 0.05 and q.y < m.y + tall:
							_arrow_hit(a, m)
							hit = not a.pierce or a.hits >= 3
							break
					if hit:
						break
				if hit:
					break
		if hit:
			continue
		if p.y < h + 2.7 and data.walled(flat, p.y - h):
			continue  # воткнулась в стену дома: за домом можно укрыться
		if p.y <= h:
			if h > 0.0:
				stuck.append({"p": Vector3(p.x, h + 0.05, p.z), "v": v, "t": time})
				if stuck.size() > 120:
					stuck.pop_front()
			continue
		live.append(a)
	arrows = live
	while not stuck.is_empty() and time - float(stuck[0].t) > 9.0:
		stuck.pop_front()


func _arrow_hit(a: Dictionary, m: Soldier) -> void:
	a.hits += 1
	m.squad.fire_t = 2.5
	var v := Vector2(a.v.x, a.v.z).normalized()
	var front := v.dot(Vector2(sin(m.yaw), cos(m.yaw))) < 0.1
	var chance := m.squad.block_arrow * (0.45 if a.pierce else 1.0)
	if m.squad.wall_t > 0.0:
		chance = 0.97
	elif m.squad.boss == "iron":
		chance = 0.35 if a.pierce else 0.95
	if front and rng.randf() < chance:
		_say("block", Vector3(m.pos.x, m.y + 0.35, m.pos.y), null)
		return
	var dmg: float = a.dmg * 0.8 * (1.0 if front else 1.25) * (0.5 if m.squad.form == 2 else 1.0) * (0.5 if m.squad.relic == "cloak" else 1.0) * (1.5 if m.squad.rage_t > 0.0 and m.squad.cls == "berserk" else 1.0)
	if float(a.from_y) > m.y + 0.8:
		dmg *= 1.25
	_hurt(m, dmg, v * 1.2, null)


# ---------- корабли, волны, дома ----------
func _waves() -> void:
	var men := count(0)
	army = maxi(army, men)
	if wave >= waves.size():
		return
	wave_timer -= TICK
	since += TICK
	# пауза 30-60 с: после тяжёлой волны длиннее, после лёгкой короче
	var lost := float(wave_men - men) / maxf(wave_men, 1.0)
	if wave > 0 and wave_timer <= 0.0 and not eased:
		eased = true
		wave_timer = clampf(lost * 50.0, 0.0, maxf(0.0, 60.0 - since)) * rest
	if wave > 0 and wave_timer > 0.0 and since >= 30.0 * minf(rest, 1.0) and lost < 0.08 and count(1) == 0 and not at_sea():
		wave_timer = 0.0
	if wave_timer <= 0.0 and count(1) < CROWD:
		var w: Dictionary = waves[wave]
		wave += 1
		wave_timer = maxf(3.0, clampf(w.get("pause", 38.0), 30.0, 60.0) * rest)
		wave_men = men
		since = 0.0
		eased = false
		for s: Dictionary in _arrange(w):
			send_ship(s)
		_say("wave", Vector3.ZERO, wave)


## Регулятор числа врагов: отряды больше или меньше, лишние плывут на новых кораблях.
func _swell(ships_in: Array) -> Array:
	if is_equal_approx(swarm, 1.0):
		return ships_in
	var more: Array = []
	for sh: Dictionary in ships_in:
		for q: Array in sh.squads:
			var n := int(q[1])
			if String(q[0]).begins_with("b_") or q[0] == "e_jarl":
				continue
			n = maxi(1, roundi(n * swarm))
			var fit := 20 if int(q[1]) > 4 else 4  # великаны и верзилы ходят по нескольку
			q[1] = mini(n, fit)
			n -= fit
			while n > 0 and ships_in.size() + more.size() < 9:
				var extra: Dictionary = sh.duplicate(true)
				extra.squads = [[q[0], mini(n, fit)]]
				extra.model = "ship_m" if mini(n, fit) > 10 or fit == 4 else "ship_s"
				more.append(extra)
				n -= fit
	return ships_in + more


## Раскладывает волну по берегу согласно замыслу. Если игрок ослаб, враг бьёт с двух сторон.
func _arrange(w: Dictionary) -> Array:
	var out: Array = _swell(w.ships.duplicate(true))
	var plan: String = w.get("plan", "front")
	var all := w.has("invasion")
	if plan == "flank" and out.size() < 2:
		plan = "hunt"
	if wave > 1 and out.size() > 1 and count(0) < army * 0.55:
		plan = "flank"
	var side: int = out[0].get("side", 0)
	var riders := squads.any(func(s: Squad) -> bool: return s.team == 0 and s.mounted)
	for i in out.size():
		var sh: Dictionary = out[i]
		sh.plan = plan
		if not all:
			sh.side = (side + [0, 1, 7, 2, 6][i % 5]) % 8
		if plan == "flank":
			if i % 2 == 0:
				sh.plan = "bait"
			else:  # пока первые шумят, остальные высаживаются с другой стороны
				sh.side = (side + 4) % 8
				sh.delay = 7.0
		if riders and wave > 1 and not w.has("exact"):  # на всадников отвечают щитами
			for q: Array in sh.squads:
				if q[0] == "e_grunt" and q[1] >= 7:
					q[0] = "e_shield"
					q[1] = roundi(q[1] * 0.75)
					riders = false
					break
	return out


func send_ship(info: Dictionary) -> Ship:
	var sh := Ship.new()
	var spot := brain.pick_landing(info.get("side", -1))
	sh.model = info.model
	sh.cell = spot.cell
	sh.land = spot.land
	sh.dir = spot.dir
	sh.dist = Ship.START + rng.randf_range(0, 6) + float(info.get("delay", 0.0)) * Ship.SPEED * sail
	sh.prev_dist = sh.dist
	sh.seen_from = sh.dist  # иначе на миг рисуется не там, где плывёт: на слабом телефоне корабль прыгает
	sh.seen = sh.dist
	for q: Array in info.squads:
		var s := add_squad(1, q[0], q[1], sh.cell, float(info.get("power", 1.0)) * might)
		s.rank = info.get("rank", 0)
		s.wave_no = wave
		s.plan = "hunt" if s.boss == "sigga" else info.get("plan", "front")
		var lead: Squad = sh.squads[0] if not sh.squads.is_empty() else null
		if lead and (lead.boss != "" or lead.cls == "e_jarl"):
			s.guard_id = lead.id
		s.ship = sh
		s.anchor = sh.land
		sh.squads.append(s)
		for m in s.men:
			m.aboard = true
			sh.queue.append(m)
	_deck(sh)
	for m in sh.queue:
		m.prev = m.pos
	ships.append(sh)
	_say("ship", Vector3(sh.land.x, 0, sh.land.y), sh)
	return sh


func _deck(sh: Ship) -> void:
	for i in sh.queue.size():
		var m := sh.queue[i]
		m.prev = m.pos
		m.pos = sh.deck(i, sh.queue.size()) if sh.state == Ship.State.SAIL or sh.taken > 0 else m.pos
		m.y = 0.12
		m.prev_y = 0.12
		m.yaw = sh.yaw()
		m.prev_yaw = m.yaw


func _ship(sh: Ship) -> void:
	sh.prev_dist = sh.dist
	sh.queue = sh.queue.filter(func(m: Soldier) -> bool: return m.hp > 0.0)
	match sh.state:
		Ship.State.SAIL:
			sh.dist = maxf(0.0, sh.dist - Ship.SPEED * sail * clampf(sh.dist / 4.0, 0.18, 1.0) * TICK)
			_deck(sh)
			if sh.dist <= 0.02:
				sh.state = Ship.State.UNLOAD
				_say("landed", Vector3(sh.land.x, 0, sh.land.y), sh)
				for m in _enemies_near(sh.land - sh.dir * 0.5, 1.25, 1):  # нос корабля сбивает тех, кто встал прямо перед ним
					var d := ((m.pos - sh.land).normalized() - sh.dir).normalized()
					_hurt(m, 3.0, Vector2.ZERO, null)
					_launch(m, d, 2.4)
		Ship.State.UNLOAD:
			sh.timer -= TICK
			_deck(sh)
			if not sh.queue.is_empty():
				if sh.timer <= 0.0:
					sh.timer = 0.13
					_jump(sh, sh.queue.pop_front())
				if sh.queue.is_empty():
					_ashore(sh)
			else:
				sh.state = Ship.State.STAY
				var here := ships.filter(func(q: Ship) -> bool: return q.state == Ship.State.STAY)
				here = here.filter(func(q: Ship) -> bool: return q.taken == 0)
				if here.size() > ASHORE:
					here[0].state = Ship.State.LEAVE
		Ship.State.LEAVE:
			sh.dist += Ship.SPEED * 0.8 * clampf((sh.dist + 0.4) / 3.0, 0.1, 1.0) * TICK
			if sh.taken > 0:
				_deck(sh)
				if sh.dist > 16.0:  # отплыли: отряд спасён и в этот бой не вернётся
					for s in sh.squads:
						if s.alive():
							away.append(s.hero.get("id", -1))
							_say("sailed", Vector3(sh.land.x, 0, sh.land.y), s)
						s.men.clear()
					sh.queue.clear()
					sh.taken = 0
			if sh.dist > Ship.START:
				sh.state = Ship.State.GONE


## Пустая лодка у берега, до которой отряд может дойти.
func can_board(s: Squad, sh: Ship) -> bool:
	return s.alive() and s.shaken <= 0.0 and s.ship == null and sh.state == Ship.State.STAY and sh.taken in [0, s.id] and data.is_free(sh.cell)


## Уплыть с острова: отряд идёт к лодке, садится и уходит из боя живым.
func board(s: Squad, sh: Ship) -> bool:
	if not can_board(s, sh) or not order(s, sh.cell):
		return false
	sh.taken = s.id
	return true


## Кто дошёл до своей лодки, запрыгивает по одному; последний отталкивает её от берега.
func _embark(s: Squad) -> void:
	if step_no % 3 != 0 or s.shaken > 0.0:
		return
	for sh in ships:
		if sh.taken != s.id or sh.state != Ship.State.STAY or s.center.distance_to(data.cell_center(sh.cell)) > 2.6 and sh.queue.is_empty():
			continue
		var next: Soldier = null
		var d := INF
		for m in s.men:
			if not m.aboard and not m.air and m.down <= 0.0 and m.pos.distance_squared_to(sh.land) < d:
				d = m.pos.distance_squared_to(sh.land)
				next = m
		if next and d < 16.0:
			next.aboard = true
			next.target = null
			next.swing = -1.0
			next.push = Vector2.ZERO
			sh.queue.append(next)
			if not s in sh.squads:
				sh.squads.assign([s])
			_deck(sh)
			_say("leap", Vector3(sh.land.x, 0.1, sh.land.y), next)
		if s.men.all(func(m: Soldier) -> bool: return m.aboard):
			s.ship = sh
			sh.state = Ship.State.LEAVE
			shout(s, "Уходим морем!", true)
		return


## Новый приказ отменяет посадку: кто уже на борту, спрыгивает. С отплывшей лодки не вернуться.
func _off_boat(s: Squad) -> bool:
	if s.ship != null:
		return false
	for sh in ships:
		if sh.taken == s.id:
			sh.taken = 0
			for m in sh.queue.duplicate():
				_jump(sh, m)
			sh.queue.clear()
			sh.squads.clear()
	return true


## Последний сошёл на берег: дальше отрядом занимается его замысел.
func _ashore(sh: Ship) -> void:
	last_action = time
	for s in sh.squads:
		if s.alive():
			brain.landed(s)


## Половина вражеского отряда отделяется и действует сама.
func split(s: Squad) -> Squad:
	var t := Squad.new()
	t.setup(s.cls, s.power)
	t.id = _next
	_next += 1
	t.team = s.team
	t.title = s.title
	t.rank = s.rank
	t.wave_no = s.wave_no
	t.morale = s.morale
	t.face = s.face
	var half := s.men.size() / 2
	t.men.assign(s.men.slice(half))
	s.men.resize(half)
	t.full = t.men.size()
	s.full = half
	t.anchor = Vector2.ZERO
	for m in t.men:
		m.squad = t
		m.prog = 1e6
		t.anchor += m.pos / t.men.size()
	t.center = t.anchor
	t.cell = _nearest_free(t.center, t.men[0].y)
	t.anchor = data.cell_center(t.cell)
	t.take_slots()
	s.take_slots()
	squads.append(t)
	return t


## Боец спрыгивает на песок и встаёт в строй на клетке высадки.
func _jump(sh: Ship, m: Soldier) -> void:
	m.aboard = false
	var p := sh.land
	while data.height_at(p) < 0.08 and p.distance_to(sh.land) < 2.0:
		p -= sh.dir * 0.08
	# отряд мог уже выступить: последний с корабля идёт по дороге с начала, а не напрямик к цели
	m.prog = 1e6 if m.squad.mode == Squad.Mode.HOLD else 0.0
	m.best = m.prog
	m.pos = p - sh.dir * 0.1 + Vector2(sh.dir.y, -sh.dir.x) * rng.randf_range(-0.35, 0.35)
	m.pos = data.nearest_stand(m.pos, 0.35)
	m.y = maxf(data.height_at(m.pos), 0.02)
	m.squad.ship = null
	if m.squad.mode == Squad.Mode.HOLD:
		m.squad.anchor = data.cell_center(sh.cell)


func _houses() -> void:
	for h in houses:
		if h.burnt:
			continue
		if h.heat > 0.0:
			h.heat -= TICK
			if h.hp <= 0.0:
				h.burnt = true
				h.heat = 14.0
				_say("house_lost", Vector3(h.pos.x, h.y, h.pos.y), h)


func houses_left() -> int:
	var n := 0
	for h in houses:
		if not h.burnt:
			n += 1
	return n


func _check_end() -> void:
	if arena:
		if count(1) == 0 or player_squads().is_empty():
			over = 1 if count(0) > 0 else -1
			_say("over", Vector3.ZERO, over)
		return
	# Волны кончились, а драки давно нет: последние налётчики застряли или струсили и бегут.
	if wave >= waves.size() and not at_sea() and time - last_action > 45.0:
		for s in squads:
			if s.team == 1:
				for m: Soldier in s.men.duplicate():
					_hurt(m, 1e4, Vector2.ZERO, null)
	if houses_left() == 0 or player_squads().is_empty():
		over = -1
		_say("over", Vector3.ZERO, -1)
	elif hold > 0.0 and time >= hold or wave >= waves.size() and not waves.is_empty() and count(1) == 0:
		over = 1
		_say("over", Vector3.ZERO, 1)
