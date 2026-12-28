class_name BattleScreen
extends Node3D
## Связывает бой, картинку, камеру и приказы игрока. Здесь же ход времени: замедление и пауза.

signal finished(result: Dictionary)

const SLOW := 0.2
const COLORS := ["cf6f5e", "e2b45f", "7fa06c", "7e95ad", "a784b0", "d99a63", "5f9ea0", "b86b86"]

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
var _speed := 1.0
var _acc := 0.0
var _done := false
var _endless_rng := RandomNumberGenerator.new()


## team: [{cls, level, title, hero}], waves - из WaveMaker.
func setup(w: World, team: Array, waves: Array, seed_value: int) -> void:
	world = w
	camera = w.camera
	battle = Battle.new(w.data, seed_value)
	battle.waves = waves
	battle.wave_timer = 16.0
	var cells := battle.deploy_cells(team.size())
	for i in team.size():
		var t: Dictionary = team[i]
		var s := battle.add_squad_hero(t, cells[i])
		s.color = Color(COLORS[i % COLORS.size()])
		Roster.apply(s, s.hero)
	add_child(view)
	view.setup(battle, w.island, w.weather)
	add_child(hud)
	hud.endless = endless
	hud.setup(battle, camera)
	hud.squad_pressed.connect(_on_card)
	hud.pause_pressed.connect(toggle_pause)
	hud.ability_pressed.connect(_on_ability)
	hud.exit_pressed.connect(func() -> void: _finish(-1))
	camera.instant_taps = true
	camera.tapped.connect(_on_tap)
	battle.event.connect(_on_event)
	if tutorial:
		hud.hint("Коснитесь отряда, затем клетки. Держите берег, к которому идёт корабль")


func _exit_tree() -> void:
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
	_speed = lerpf(_speed, want, 1.0 - exp(-dt * 12.0))
	if want == 0.0 and _speed < 0.01:
		_speed = 0.0
	_acc += minf(dt, 0.1) * _speed
	var n := 0
	while _acc >= Battle.TICK and n < 4:
		battle.tick()
		_acc -= Battle.TICK
		n += 1
		_endless_more()
	view.sync(clampf(_acc / Battle.TICK, 0.0, 1.0))
	hud.refresh(selected)
	hud.show_ability(selected, aiming)


## В осаде волны не кончаются: следующая готовится заранее.
func _endless_more() -> void:
	if endless and battle.wave >= battle.waves.size() - 1:
		battle.waves.append(WaveMaker.one(difficulty + battle.waves.size() * 0.55, battle.waves.size() % 4, _endless_rng))


func select(s: Squad) -> void:
	selected = s
	aiming = false
	view.select(s)
	if s:
		Sfx.play("tap", -4.0)


func toggle_pause() -> void:
	paused = not paused
	hud.set_paused(paused)
	hud.note("Пауза. Приказы принимаются" if paused else "", 2.0)


func _on_card(s: Squad) -> void:
	if selected == s:
		camera.look_to(Vector3(s.center.x, 0, s.center.y), 15.0)
	else:
		select(s)


func _on_ability() -> void:
	if selected == null or selected.ability_cd > 0.0:
		return
	if UnitTypes.ABILITIES[selected.ability].aim:
		aiming = not aiming
		view.set_aim(selected.ability if aiming else "")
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
	if aiming and selected:
		if view.can_target(c):
			battle.use_ability(selected, world.data.cell_center(c))
			hud.hint("")
			select(null)
		else:
			hud.note("Слишком далеко", 1.2)
		return
	var s := squad_at(p)
	if s and s != selected:
		# занятая клетка рядом с выбранным отрядом всё равно означает выбор, а не обмен местами
		select(s)
		return
	if selected == null:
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
		hud.note("Туда не пройти", 1.2)


func _on_event(kind: String, _pos: Vector3, extra: Variant) -> void:
	match kind:
		"wave":
			Sfx.play("horn", -3.0)
			hud.note("Волна %d" % int(extra))
		"squad_lost":
			var s: Squad = extra
			if s.team == 0:
				hud.note("Отряд погиб: %s" % s.title, 3.0)
		"house_lost":
			hud.note("Дом сгорел", 2.0)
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
