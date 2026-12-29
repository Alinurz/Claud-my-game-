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
var endless := false
var tutorial := false
var difficulty := 1.0
var prep := true             ## расстановка: время стоит, пока игрок не нажал «К бою»
var supplies := 3
var free_tower := false
var info: Dictionary = {}    ## какой это бой: нужно, чтобы вернуться в него после закрытия игры
var state: Dictionary = {}   ## снимок прерванного боя
var _saved_at := 0.0
var lighthouse := 0          ## ступень маяка: видно, откуда придут корабли
var fort := ""
var _speed := 1.0
var clock := BattleClock.new()
var _done := false
var _endless_rng := RandomNumberGenerator.new()


## team: [{cls, level, title, hero}], waves - из WaveMaker.
func setup(w: World, team: Array, waves: Array, seed_value: int) -> void:
	world = w
	camera = w.camera
	battle = Battle.new(w.data, seed_value)
	battle.waves = waves
	battle.wave_timer = 7.0
	battle.weather = w.weather.current
	battle.supplies = supplies
	if not state.is_empty():
		BattleSave.unpack(battle, state.battle)
		team = []
		free_tower = false
		endless = state.endless
		difficulty = state.difficulty
	var cells := battle.deploy_cells(team.size())
	for i in team.size():
		var t: Dictionary = team[i]
		var s := battle.add_squad_hero(t, cells[i])
		s.color = Color(COLORS[i % COLORS.size()])
		s.dye = i % COLORS.size() + 1
	if free_tower:
		_gift_tower()
	add_child(view)
	view.setup(battle, w.island, w.weather)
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
	hud.start_pressed.connect(start)
	hud.clash_pressed.connect(func(p: Vector2) -> void: camera.look_to(Vector3(p.x, 0, p.y), 13.0))
	hud.lighthouse = lighthouse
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
	BattleSave.store(info, {"battle": BattleSave.pack(battle), "prep": prep, "endless": endless, "difficulty": difficulty})


func _prep_hint() -> void:
	var sky: String = Weather.EFFECT[battle.weather]
	hud.hint("Расставьте отряды и укрепления, затем «К бою»" + ("\n" + sky if sky != "" else ""))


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
		if camera.tapped.is_connected(_on_tap):
			camera.tapped.disconnect(_on_tap)


func _process(dt: float) -> void:
	if battle == null:
		return
	if selected and not selected.alive():
		select(null)
	var want := 0.0 if paused else (SLOW if selected else 1.0)
	if prep:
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
		battle.waves.append(WaveMaker.one(difficulty + battle.waves.size() * 0.55, battle.waves.size() % 4, _endless_rng, battle.waves.size() % 5 == 4))


func select(s: Squad) -> void:
	selected = s
	aiming = false
	view.select(s)
	if s:
		Sfx.play("tap", -4.0)


func toggle_pause() -> void:
	if prep:
		return
	paused = not paused
	hud.set_paused(paused)
	hud.note("Пауза. Приказы принимаются" if paused else "", 2.0)


func _on_card(s: Squad) -> void:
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


func cell_under(p: Vector2) -> Vector2i:
	var hit := world.data.raycast(camera.cam.project_ray_origin(p), camera.cam.project_ray_normal(p))
	return world.data.cell_at(Vector2(hit.x, hit.z)) if hit != Vector3.INF else Vector2i(-1, -1)


func _on_tap(p: Vector2) -> void:
	if _done:
		return
	var c := cell_under(p)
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
			var boss: String = battle.waves[int(extra) - 1].get("boss", "")
			if boss != "":
				hud.note("Идёт %s!" % UnitTypes.T[boss].title, 4.0, BAD)
				Sfx.play("boss", 0.0)
			else:
				hud.note("Волна %d" % int(extra))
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
		"house_lost":
			hud.note("Дом сгорел", 2.6, BAD)
		"over":
			_finish(int(extra))


func _finish(result: int) -> void:
	if _done:
		return
	_done = true
	select(null)
	var out := {"result": result, "houses": battle.houses_left(), "total": battle.houses.size(), "kills": battle.kills, "wave": battle.wave, "alive": []}
	for s in battle.player_squads():
		out.alive.append(s.hero.get("id", -1))
	Sfx.play("win" if result > 0 else "lose")
	hud.note("Остров спасён" if result > 0 else "Остров потерян", 3.0)
	await get_tree().create_timer(2.6).timeout
	finished.emit(out)
