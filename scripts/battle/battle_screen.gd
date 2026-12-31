class_name BattleScreen
extends Node3D
## Связывает бой, картинку, камеру и приказы игрока. Здесь же ход времени: замедление и пауза.

signal finished(result: Dictionary)
signal left                  ## игрок ушёл в меню, бой записан

const SLOW := 0.2
const COLORS := ["e8432f", "f7bd1e", "35a24a", "2c7be5", "9a4fd0", "ff7f27", "12b0ad", "ee4f9b"]

const GOOD := Color("ffe27a")   ## надпись о хорошем
const BAD := Color("ff9a86")    ## надпись о плохом
var battle: Battle
var view := BattleView.new()
var hud := BattleHud.new()
var camera: OrbitCamera
var world: World
var paused := false
var selected: Squad
var aiming := false
var covering := false        ## стрелкам выбирают, кого прикрывать
var _men := 0
var endless := false
var rules := Siege.fresh()   ## регуляторы осады
var tuned := false           ## в этой осаде правила меняли: в рекорд не идёт
signal rules_changed
var tutorial := false
var difficulty := 1.0
var prep := true             ## расстановка: время стоит, пока игрок не нажал «К бою»
var supplies := 3
var free_tower := false
var hold := 0.0              ## «Продержаться ночь»: секунд до рассвета
var info: Dictionary = {}    ## какой это бой: нужно, чтобы вернуться в него после закрытия игры
var state: Dictionary = {}   ## снимок прерванного боя
var _saved_at := 0.0
var lighthouse := 0          ## ступень маяка: видно, откуда придут корабли
var fort := ""
var _speed := 1.0
var clock := BattleClock.new()
var _done := false
static var haptics := true
static var self_rule := true     ## настройка «Отряды решают сами»
var _buzz_at := 0
var _boats_told := false       ## подсказка о лодках показывается раз за бой
var planning := false        ## рисуем план боя: время стоит, вид сверху
var plans: Dictionary = {}   ## отряд -> {cells: точки пути, attack}
var _pen: Squad              ## чей путь сейчас рисует палец
var _last_pen: Squad
var _tapped: Squad           ## выбран касанием, ждёт места
var _drawn := false          ## палец ушёл с клетки отряда
var _line: Array[Vector2i] = []
var _view_was: Array = []
var _endless_rng := RandomNumberGenerator.new()


## team: [{cls, level, title, hero}], waves - из WaveMaker.
func setup(w: World, team: Array, waves: Array, seed_value: int) -> void:
	world = w
	camera = w.camera
	battle = Battle.new(w.data, seed_value)
	battle.waves = waves
	battle.wave_timer = 7.0
	battle.hold = hold
	battle.weather = w.weather.current
	battle.self_rule = self_rule
	battle.supplies = supplies
	if not state.is_empty():
		BattleSave.unpack(battle, state.battle)
		team = []
		free_tower = false
		endless = state.endless
		rules = Siege.clean(state.get("rules", {}))
		tuned = state.get("tuned", false)
		difficulty = state.difficulty
	var cells := battle.deploy_cells(team.size())
	for i in team.size():
		var t: Dictionary = team[i]
		var s := battle.add_squad_hero(t, cells[i])
		s.color = Color(COLORS[i % COLORS.size()])
		s.dye = i % COLORS.size() + 1
	if endless:
		tuned = tuned or Siege.tuned(rules)
		Siege.apply(battle, rules)
		if state.is_empty():
			for s in battle.player_squads():
				battle.resize_squad(s, rules.men)
			if not rules.them.is_empty():
				_rewave()
	if free_tower:
		_gift_tower()
	add_child(view)
	view.setup(battle, w.island, w.weather)
	view.shaken = _jar
	add_child(clock)
	clock.setup(battle, view)
	clock.on_tick = _endless_more
	add_child(AutoQuality.new())
	add_child(hud)
	hud.endless = endless
	hud.setup(battle, camera)
	hud.squad_pressed.connect(_on_card)
	hud.pause_pressed.connect(toggle_pause)
	hud.ability_pressed.connect(_on_ability)
	hud.form_pressed.connect(_on_form)
	hud.heal_pressed.connect(_on_heal)
	hud.fort_picked.connect(_on_fort)
	hud.rules_pressed.connect(toggle_rules)
	hud.start_pressed.connect(start)
	hud.clash_pressed.connect(_see_clash)
	view.lighthouse = lighthouse
	hud.cover_pressed.connect(_on_cover)
	hud.own_pressed.connect(_on_own)
	hud.plan_pressed.connect(toggle_plan)
	hud.plan_picked.connect(_on_plan_pick)
	hud.signal_pressed.connect(func() -> void:
		battle.give_signal()
		Sfx.play("horn", -5.0))
	camera.grab = _draw_plan
	hud.leave_pressed.connect(func() -> void:
		save()
		left.emit())
	hud.exit_pressed.connect(func() -> void: _finish(-1))
	camera.instant_taps = true
	camera.tapped.connect(_on_tap)
	battle.event.connect(_on_event)
	view.free_place = true
	hud.show_prep(true)
	_prep_hint()
	if not state.is_empty():
		for h in battle.houses:
			if h.burnt:
				w.island.burn(h.model, h.index)
		if not state.prep:
			prep = false
			view.free_place = false
			hud.show_prep(false)
			hud.hint("")
			toggle_pause()
			hud.note("Бой продолжается с того же места. Нажмите ▶" , 5.0)


## Записывает бой на случай, если телефон закроет игру.
func save() -> void:
	if _done or battle == null or battle.over != 0 or info.is_empty():
		return
	clock._join()
	battle.flush_events()
	if endless:
		info.sky = battle.weather
	BattleSave.store(info, {"battle": BattleSave.pack(battle), "prep": prep, "endless": endless, "difficulty": difficulty, "rules": rules, "tuned": tuned})


func _prep_hint() -> void:
	var sky: String = Weather.EFFECT[battle.weather]
	hud.hint("Расставьте отряды и укрепления, затем «К бою»" + ("\nОтряды сами выйдут навстречу. Прямой приказ держит отряд на месте" if battle.self_rule else "") + ("\n" + sky if sky != "" else ""))


## Маяк третьей ступени: вышка у самой берега ближайшей деревни.
func _gift_tower() -> void:
	for h in battle.houses:
		for c in h.doors:
			if battle.can_build(c):
				battle._raise("tower", c, 0.0, 1.0)
				return


## Конец расстановки: пошло время.
func start() -> void:
	if not prep:
		return
	if planning:
		toggle_plan()
	prep = false
	fort = ""
	view.fort = ""
	view.free_place = false
	select(null)
	hud.show_prep(false)
	hud.hint("Коснитесь отряда, затем клетки. Держите берег, к которому идёт корабль" if tutorial else "")
	Sfx.play("horn", -6.0)


func _on_fort(kind: String) -> void:
	select(null)
	fort = "" if fort == kind else kind
	view.fort = fort
	view.refresh_place()
	hud.fort = fort
	if fort != "":
		hud.hint("%s, запас %d. %s" % [Barrier.TITLE[fort], Barrier.COST[fort], Barrier.NOTE[fort]])
	else:
		_prep_hint()


func _on_form() -> void:
	if selected and selected.shaken <= 0.0:
		battle.set_form(selected, (selected.form + 1) % Squad.FORMS.size())
		hud.note("%s. %s" % [Squad.FORMS[selected.form][0], Squad.FORMS[selected.form][3]], 1.6)


## Кнопка дома: в ближайший дом на отдых, повторное нажатие выводит наружу.
func _on_heal() -> void:
	if selected == null:
		return
	if selected.shelter:
		battle.leave_house(selected)
		select(null)
		return
	var h := battle.nearest_shelter(selected)
	if h == null:
		hud.note("Свободных целых домов нет", 1.6)
	else:
		_send_home(h)


func _send_home(h: House) -> void:
	if battle.enter_house(selected, h):
		hud.note("%s: в дом, на отдых" % selected.title, 1.6)
		Sfx.play("order", -6.0)
		select(null)
	else:
		hud.note("Дом горит" if h.heat > 0.0 else "Дом занят" if battle.guest(h) else "В этот дом не попасть", 1.4)


## Дом под пальцем.
func house_at(p: Vector2) -> House:
	var side := camera.cam.global_basis.x * 0.95
	for h in battle.houses:
		var o := Vector3(h.pos.x, h.y + 0.75, h.pos.y)
		var c := camera.cam.unproject_position(o)
		if not h.burnt and c.distance_to(p) < c.distance_to(camera.cam.unproject_position(o + side)):
			return h
	return null


func _exit_tree() -> void:
	Sfx.melee(0.0)
	if camera:
		camera.instant_taps = false
		camera.grab = Callable()
		if camera.tapped.is_connected(_on_tap):
			camera.tapped.disconnect(_on_tap)


func _process(dt: float) -> void:
	if battle == null:
		return
	if selected and not selected.alive():
		select(null)
	var want := 0.0 if paused else (SLOW if selected else 1.0)
	if prep or planning or _panel:
		want = 0.0
		_speed = 0.0
	_speed = lerpf(_speed, want, 1.0 - exp(-dt * 12.0))
	if want == 0.0 and _speed < 0.01:
		_speed = 0.0
	clock.frame(minf(dt, 0.1) * _speed)
	hud.refresh(selected)
	_listen()
	hud.show_ability(selected, aiming)
	if battle.time - _saved_at > 20.0:
		_saved_at = battle.time
		save()


## Сильный удар: вздрагивает картинка и телефон. Далеко от камеры или при общем виде почти незаметно.
func _jar(k: float) -> void:
	var near := clampf(1.3 - camera.size / 34.0, 0.25, 1.0)
	camera.shake(k * near)
	var now := Time.get_ticks_msec()
	if haptics and now - _buzz_at > 180:
		_buzz_at = now
		Input.vibrate_handheld(int(12.0 + 38.0 * k), clampf(k * near + 0.1, 0.15, 1.0))


## Гул схватки: сколько бойцов дерётся там, куда смотрит камера.
func _listen() -> void:
	Sfx.ear = camera.focus
	Sfx.zoom = camera.size
	var n := 0.0
	for s in battle.squads:
		if s.fighting and s.shot <= 0.0:
			n += s.men.size() * clampf(1.4 - s.center.distance_to(Vector2(camera.focus.x, camera.focus.z)) / maxf(camera.size * 0.7, 6.0), 0.15, 1.0)
	Sfx.melee(clampf(sqrt(n) / 7.0, 0.0, 1.0) * _speed if not _done else 0.0)


## В осаде волны не кончаются: следующая готовится заранее.
func _endless_more() -> void:
	if endless and battle.wave >= battle.waves.size() - 1:
		battle.waves.append(_wave_next())


## Следующая волна: выбранная игроком или составленная игрой.
func _wave_next() -> Dictionary:
	if not rules.them.is_empty():
		return WaveMaker.chosen(rules.them, _endless_rng)
	var n := battle.waves.size()
	return WaveMaker.one(difficulty + n * 0.55, n % 4, _endless_rng, n % 5 == 4)


## Игрок сменил нападающих: те, кто ещё не отплыл, составляются заново.
func _rewave() -> void:
	clock._join()
	battle.waves.resize(mini(battle.wave, battle.waves.size()))
	for i in 3:
		battle.waves.append(_wave_next())


# ---------- регуляторы осады ----------
var _panel: SiegePanel


func toggle_rules() -> void:
	if _panel:
		hud.sheet(null)
		_panel = null
		rules_changed.emit()
		return
	if _done or planning:
		return
	select(null)
	var low := {}
	if not prep:
		low.mine = Siege.count(battle.player_squads().map(func(s: Squad) -> String: return s.cls))
		low.men = clampi(battle.player_squads().map(func(s: Squad) -> int: return s.men.size()).max() if not battle.player_squads().is_empty() else 4, 4, 24)
		rules.mine = low.mine.duplicate()   # погибшие отряды из правил выбыли
	_panel = SiegePanel.new(rules, low)
	_panel.changed.connect(_on_rule)
	_panel.closed.connect(toggle_rules)
	hud.sheet(_panel)


func _on_rule(key: String, v: Variant) -> void:
	rules[key] = v
	tuned = tuned or Siege.tuned(rules)
	if prep:
		tuned = Siege.tuned(rules)
	Siege.apply(battle, rules)
	match key:
		"sky":
			_sky()
		"mine", "men":
			_muster()
		"them":
			_rewave()


## Погода по регулятору. «Случайная» оставляет ту, что есть, «Меняется» переключает её с каждой волной.
func _sky(turn := false) -> void:
	var id: String = Siege.SKY[rules.sky]
	if id == "any":
		return
	if id == "turn":
		if not turn:
			return
		id = Weather.ORDER.filter(func(w: String) -> bool: return w != battle.weather)[_endless_rng.randi() % (Weather.ORDER.size() - 1)]
	if id == battle.weather:
		return
	world.weather.change(id, 2.0)
	battle.weather = id
	if prep:
		_prep_hint()


## Приводит своё войско к регуляторам. Посреди боя только добавляет.
func _muster() -> void:
	clock._join()
	if battle.ready_units() < Battle.UNITS:
		battle.finish()
		battle.commit()
	var own := battle.player_squads()
	var need: Dictionary = rules.mine.duplicate()
	for s: Squad in own.duplicate():
		need[s.cls] = int(need.get(s.cls, 0)) - 1
		if prep and need[s.cls] < 0:
			hud.drop_card(s)
			battle.squads.erase(s)
			own.erase(s)
	for cls: String in Siege.team({"mine": need}):
		var c := battle.muster_cell()
		if c.x < 0:
			hud.note("Для нового отряда нет места", 2.0)
			break
		var dyes := own.map(func(s: Squad) -> int: return s.dye)
		var i := 0
		while i + 1 in dyes and i < COLORS.size() - 1:
			i += 1
		var s := battle.add_squad_hero({"cls": cls, "level": 1, "title": UnitTypes.T[cls].title}, c)
		s.color = Color(COLORS[i])
		s.dye = i + 1
		own.append(s)
		hud.add_card(s)
	for s in own:
		if prep or s.men.size() < int(rules.men) and s.shelter == null and s.ship == null:
			battle.resize_squad(s, rules.men)
	view.refresh_place()


func select(s: Squad) -> void:
	selected = s
	aiming = false
	covering = false
	view.select(s)
	if s:
		Sfx.play("tap", -4.0)
		if not _boats_told and s.recent + s.full - s.men.size() >= s.full * 0.4 and battle.ships.any(func(q: Ship) -> bool: return battle.can_board(s, q)):
			_boats_told = true
			hud.note("Отряд можно увезти: коснитесь пустой лодки у берега", 4.0)


func toggle_pause() -> void:
	if prep:
		return
	paused = not paused
	hud.set_paused(paused)
	hud.note("Пауза. Приказы принимаются" if paused else "", 2.0)


## План боя: ведите пальцем от отряда. При выходе из плана отряды начинают его исполнять.
func toggle_plan() -> void:
	planning = not planning
	select(null)
	_drop_fort()
	hud.set_planning(planning)
	_tapped = null
	if planning:
		plans.clear()
		camera._seat(OrbitCamera.LIFT)
		_view_was = [camera.yaw, camera.pitch, camera.size, camera.focus]
		camera.view(camera.yaw, deg_to_rad(78), 36.0)
		hud.hint("Коснитесь отряда, потом места, или ведите пальцем. Готово: ещё раз кнопка плана")
	else:
		camera.view(_view_was[0], _view_was[1], _view_was[2], _view_was[3])
		hud.hint("")
		for s: Squad in plans:
			if s.alive() and s.shaken <= 0.0:
				battle.set_plan(s, plans[s].cells, plans[s].kind)
		if prep:
			_prep_hint()
		elif not plans.is_empty():
			Sfx.play("order", -4.0)
	view.plans = plans if planning else {}


## Касания в режиме плана. true - камере это касание не нужно.
func _draw_plan(e: InputEvent) -> bool:
	if not planning:
		return false
	if e is InputEventScreenTouch and e.pressed and _pen == null:
		_pen = squad_at(e.position)
		_line.clear()
		_drawn = false
		return _pen != null
	if _pen == null:
		return false
	if e is InputEventScreenDrag:
		var c := cell_under(e.position)
		if c.x >= 0 and (_line.is_empty() or _line[-1] != c):
			_line.append(c)
			_drawn = _drawn or c != _pen.cell
			if _drawn:
				_plot(_pen)
	elif e is InputEventScreenTouch and not e.pressed:
		_last_pen = _pen
		if _drawn and plans.has(_pen):
			hud.plan_choice(true)
			_tapped = null
		else:  # просто коснулись отряда: следующее касание укажет место
			_tapped = _pen
			hud.plan_choice(false)
			hud.note("%s: коснитесь места или ведите пальцем" % _pen.title, 2.0)
		_pen = null
	return true


## Дрожание пальца не важно: отряд идёт кратчайшей дорогой к концу линии.
## Поворотные точки остаются только там, где линия намеренно уходит в сторону от этой дороги.
func _plot(s: Squad) -> void:
	var seen := world.data.reachable_from(s.cell)
	var good: Array[Vector2i] = []
	var bad: Array[Vector2i] = []
	for c in _line:
		(good if c in seen else bad).append(c)
	good = good.filter(func(c: Vector2i) -> bool: return c != s.cell)
	if good.is_empty():
		return
	var turns: Array[int] = [good.size() - 1]
	var skip := {}
	while turns.size() < 4:
		var way := _cells_way(s, good, turns)
		var far := 2.3  # клеток в сторону
		var at := -1
		for i in good.size():
			if skip.has(i) or i in turns:
				continue
			var d := INF
			for c in way:
				d = minf(d, Vector2(c - good[i]).length())
			if d > far:
				far = d
				at = i
		if at < 0:
			break
		var more := turns.duplicate()
		more.append(at)
		more.sort()
		way = _cells_way(s, good, more)
		var twice := {}
		for c in way:
			twice[c] = true
		if twice.size() < way.size():  # тупик: пришлось бы идти туда и обратно
			skip[at] = true
			continue
		turns = more
	var pts: Array[Vector2i] = []
	for i in turns:
		pts.append(good[i])
	var end: Vector2i = pts[-1]
	var road := battle.find_route(s, end, {}, pts.slice(0, -1)).map(func(r: Array) -> Vector2: return r[0])
	plans[s] = {"cells": pts, "kind": "hold", "road": road, "bad": bad}
	view.plans = plans


func _cells_way(s: Squad, good: Array[Vector2i], turns: Array[int]) -> Array[Vector2i]:
	var way: Array[Vector2i] = [s.cell]
	for i in turns:
		way.append_array(world.data.find_path(way[-1], {good[i]: true}).slice(1))
	return way


func _on_plan_pick(kind: String) -> void:
	if plans.has(_last_pen):
		if kind == "clear":
			plans.erase(_last_pen)
		else:
			plans[_last_pen].kind = kind
			hud.note({"hold": "Дойдут и будут стоять", "attack": "Дойдут и нападут сами", "ambush": "Замрут и ударят, когда враг подойдёт. В лесу их не видно", "signal": "Будут ждать кнопку «Сигнал!»"}[kind], 2.4)
	hud.plan_choice(false)


## Камера встаёт сбоку от боя: свои с одной стороны, враги с другой, скалы и дома вид не закрывают.
func _see_clash(s: Squad) -> void:
	if not s.alive():
		return
	var mid := s.center
	var line := Vector2(sin(s.face), cos(s.face))
	var foe: Squad = null
	for e in s.near:
		if e.alive() and e.ship == null and (foe == null or e.center.distance_to(s.center) < foe.center.distance_to(s.center)):
			foe = e
	if foe:
		if foe.center.distance_to(s.center) > 0.3:
			line = (foe.center - s.center).normalized()
		if foe.center.distance_to(s.center) < 5.0:
			mid = (s.center + foe.center) * 0.5
	var side := atan2(line.x, line.y) + PI / 2
	var at := Vector3(mid.x, s.men[0].y + 0.5, mid.y)
	var yaw := side
	var pitch := deg_to_rad(56)
	var best := INF
	for p: float in [32.0, 40.0, 48.0, 56.0]:
		for turn: float in [0.0, 0.4, -0.4]:
			for back: float in [0.0, PI]:
				var y := side + turn + back
				# сначала вид без помех, потом пониже, потом ровнее сбоку и ближе к нынешнему повороту
				var w := _hidden(at, y, deg_to_rad(p)) * 10.0 + p * 0.05 + absf(turn) + absf(angle_difference(camera.yaw, y)) * 0.25
				if w < best:
					best = w
					yaw = y
					pitch = deg_to_rad(p)
	camera.fly_to(at, yaw, pitch, 12.0)


## Сколько точек боя закрыто от камеры землёй или домами.
func _hidden(at: Vector3, yaw: float, pitch: float) -> float:
	var dir := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var across := Vector3(cos(yaw), 0, -sin(yaw))
	var out := 0.0
	for k: float in [-1.6, 0.0, 1.6]:
		var from := at + across * k
		for i in range(2, 30):
			var p := from + dir * i * 0.4
			var q := Vector2(p.x, p.z)
			if p.y > 9.0:
				break
			if world.data.height_at(q) > p.y or battle.houses.any(func(h: House) -> bool: return not h.burnt and h.y + 2.4 > p.y and h.pos.distance_to(q) < 1.6):
				out += 1.0
				break
	return out


## Стрелки будут ходить за выбранным отрядом. Повторное нажатие отменяет.
func _on_cover() -> void:
	if selected == null:
		return
	if selected.escort_id > 0:
		selected.escort_id = 0
		hud.note("%s: больше никого не прикрывают" % selected.title, 1.6)
		return
	covering = not covering
	hud.hint("Кого прикрывать? Коснитесь отряда или его карточки" if covering else "")


## «Сами»: отпустить отряд решать самому или велеть стоять, где стоит.
func _on_own() -> void:
	if selected == null:
		return
	selected.own = not selected.own
	selected.duty = 0
	if selected.own:
		selected.firm = false
		selected.firm_t = 99.0
	hud.note("%s: %s" % [selected.title, "решают сами" if selected.own else "держат место, ждут приказа"], 1.8)
	Sfx.play("order", -6.0)


func _cover(s: Squad) -> void:
	selected.escort_id = s.id
	selected.own = false
	hud.hint("")
	hud.note("Пара: %s впереди, %s за спиной" % [s.title.to_lower(), selected.title.to_lower()], 2.4)
	Sfx.play("order", -6.0)
	select(null)


func _on_card(s: Squad) -> void:
	if covering and selected and s != selected:
		_cover(s)
		return
	_drop_fort()  # выбран отряд, а не рогатка
	select(null if selected == s else s)


## Последнее нажатое главнее: выбор отряда снимает выбранное укрепление.
func _drop_fort() -> void:
	if fort != "":
		fort = ""
		view.fort = ""
		hud.fort = ""
		_prep_hint()


func _on_ability() -> void:
	if selected == null or selected.ability_cd > 0.0:
		return
	if UnitTypes.ABILITIES[selected.ability].aim:
		aiming = not aiming
		view.set_aim(selected.ability if aiming else "")
		if aiming and selected.ability == "charge":
			hud.hint("Натиск бежит только по прямой и ровной земле" if view.has_targets() else "Отсюда негде разогнаться: нужна ровная прямая полоса")
		else:
			hud.hint("Укажите цель" if aiming else "")
	else:
		battle.use_ability(selected)
		select(null)


## Отряд под пальцем: ближайший к касанию воин в пределах 40 точек.
func squad_at(p: Vector2) -> Squad:
	var best: Squad = null
	var d := 40.0
	for s in battle.player_squads():
		for m in s.men:
			var q := camera.cam.unproject_position(Vector3(m.pos.x, m.y + 0.3, m.pos.y))
			if q.distance_to(p) < d:
				d = q.distance_to(p)
				best = s
	return best


## Пустая лодка под пальцем.
func ship_at(p: Vector2) -> Ship:
	for sh in battle.ships:
		if sh.state == Ship.State.STAY and sh.taken in [0, selected.id if selected else 0]:
			var half := Ship.LENGTH[sh.model] * 0.5 as float
			var a := camera.cam.unproject_position(Vector3(sh.land.x, 0.3, sh.land.y))
			var far := sh.land + sh.dir * half * 2.0
			var z := camera.cam.unproject_position(Vector3(far.x, 0.3, far.y))
			if Geometry2D.get_closest_point_to_segment(p, a, z).distance_to(p) < 44.0:
				return sh
	return null


func cell_under(p: Vector2) -> Vector2i:
	var hit := world.data.raycast(camera.cam.project_ray_origin(p), camera.cam.project_ray_normal(p))
	return world.data.cell_at(Vector2(hit.x, hit.z)) if hit != Vector3.INF else Vector2i(-1, -1)


func _on_tap(p: Vector2) -> void:
	if _done:
		return
	var c := cell_under(p)
	if planning:
		if _tapped and c.x >= 0:
			_line.assign([c])
			plans.erase(_tapped)
			_plot(_tapped)
			if plans.has(_tapped):
				_last_pen = _tapped
				hud.plan_choice(true)
				_tapped = null
			else:
				hud.note("Туда не дойти", 1.4)
		return
	if prep:
		_prep_tap(p, c)
		return
	if aiming and selected:
		if view.can_target(c):
			battle.use_ability(selected, world.data.cell_center(c))
			hud.hint("")
			select(null)
		else:
			hud.note("Туда по прямой не пробежать" if selected.ability == "charge" else "Слишком далеко", 1.2)
		return
	var s := squad_at(p)
	if covering and selected:
		if s and s != selected:
			_cover(s)
			return
		covering = false
		hud.hint("")
	if s and s != selected:
		# занятая клетка рядом с выбранным отрядом всё равно означает выбор, а не обмен местами
		select(s)
		return
	if selected == null:
		return
	var home := house_at(p)
	if home and s == null and selected.wounded():
		_send_home(home)
		return
	var boat := ship_at(p) if s == null and not world.data.is_free(c) else null
	if boat:
		if battle.board(selected, boat):
			hud.note("%s уплывают с острова. Новый приказ отменит посадку" % selected.title, 3.0)
			Sfx.play("order", -6.0)
			select(null)
		else:
			hud.note("Отряд дрогнул и пока не слушается" if selected.shaken > 0.0 else "К этой лодке не пройти", 1.4)
		return
	if s == selected or not world.data.is_free(c):
		select(null)
		return
	if battle.order(selected, c):
		Sfx.play("order", -6.0)
		if tutorial:
			hud.hint("")
		select(null)
	else:
		hud.note("Отряд дрогнул и пока не слушается" if selected.shaken > 0.0 else "Туда не пройти", 1.2)


func _prep_tap(p: Vector2, c: Vector2i) -> void:
	var s := squad_at(p)
	if fort != "" and s:
		_drop_fort()
	if fort != "":
		if battle.fortify(fort, c):
			Sfx.play("build", -4.0)
		else:
			hud.note("Не хватает запаса" if battle.supplies < int(Barrier.COST[fort]) else "Здесь не поставить", 1.2)
		view.refresh_place()
		return
	if s and s != selected:
		select(s)
	elif selected and world.data.is_free(c) and s == null:
		battle.station(selected, c)
		Sfx.play("order", -6.0)
		select(null)
	else:
		select(null)


func _on_event(kind: String, _pos: Vector3, extra: Variant) -> void:
	match kind:
		"wave":
			Sfx.play("horn", -3.0)
			if endless:
				_sky(true)
			hud.note("Враг идёт!" if battle.weather in ["clear", "sunset"] else "Слышен рог: враг где-то рядом", 2.6)
		"landed":
			for s in (extra as Ship).squads:
				if s.boss != "":
					hud.note("На берегу %s!" % s.title, 4.0, BAD)
					Sfx.play("boss", 0.0)
		"shout":
			hud.voices.say(extra[0], extra[1])
		"broken":
			var b: Squad = extra
			if b.team == 0:
				hud.note("%s: отряд дрогнул и бежит!" % b.title, 3.0, BAD)
			else:
				hud.note("Враги дрогнули и бегут!", 3.0, GOOD)
		"healed":
			hud.note("%s: отряд восстановлен" % (extra as Squad).title, 2.2)
		"pierced":
			hud.note("%s: копейную стену прорвали" % (extra as Squad).title, 2.6, BAD)
		"driven_out":
			hud.note("%s: дом подожгли, отряд выбежал" % (extra as Squad).title, 2.6, BAD)
		"squad_lost":
			var s: Squad = extra
			if s.team == 0:
				hud.note("Отряд погиб: %s" % s.title, 3.5, BAD)
		"sailed":
			hud.note("%s: отряд спасён, уплыл с острова" % (extra as Squad).title, 3.0, GOOD)
		"house_lost":
			hud.note("Дом сгорел", 2.6, BAD)
		"over":
			_finish(int(extra))


func _finish(result: int) -> void:
	if _done:
		return
	_done = true
	select(null)
	var out := {"result": result, "houses": battle.houses_left(), "total": battle.houses.size(), "kills": battle.kills, "wave": battle.wave, "alive": battle.away.duplicate(), "men": _men, "tuned": tuned, "time": battle.time}
	for s in battle.player_squads():
		out.alive.append(s.hero.get("id", -1))
	Sfx.play("win" if result > 0 else "lose")
	if result > 0:
		Sfx.play("horn", -2.0)
	hud.note(("Рассвет! Враг уходит" if battle.hold > 0.0 else "Море спокойно") if result > 0 else "Войско ушло морем, остров оставлен" if battle.player_squads().is_empty() and not battle.away.is_empty() else "Остров потерян", 3.0)
	await get_tree().create_timer(2.6).timeout
	finished.emit(out)
