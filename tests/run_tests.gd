extends SceneTree
## Автотесты: godot --headless --path . --script tests/run_tests.gd

var failed := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failed += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_map()
	_islands()
	_made()
	await _gestures()
	_campaign()
	_bands()
	print("Провалено: %d" % failed)
	quit(1 if failed else 0)


func _map() -> void:
	print("Карта")
	var d := IslandData.load_file("res://assets/maps/island_01.json")
	var free: Array[Vector2i] = []
	for r in d.rows:
		for c in d.cols:
			if d.is_free(Vector2i(c, r)):
				free.append(Vector2i(c, r))
	check(free.size() >= 150, "свободных клеток: %d" % free.size())
	var seen := d.reachable_from(Vector2i(10, 16))
	var lost := free.filter(func(c: Vector2i) -> bool: return not seen.has(c))
	check(lost.is_empty(), "с южного пляжа доступна вся суша, недоступно: %s" % [lost])
	var feet := {}
	for l: Dictionary in d.links:
		feet[l.low] = true  # на нижней клетке лежит начало подъёма
		var bridge: bool = d.level(l.low) == 3 and d.level(l.high) == 3
		check(bridge or d.level(l.high) == d.level(l.low) + 1, "проход %s - %s ведёт на ярус выше" % [l.low, l.high])
		check(d.is_free(l.low) and d.is_free(l.high), "проход %s - %s свободен" % [l.low, l.high])
		check(seen.has(l.low) and seen.has(l.high), "проход %s - %s доступен" % [l.low, l.high])
	var bad := 0
	for c in free:
		if feet.has(c):
			continue
		var want := [0.0, 0.5, 1.65, 3.45, 5.45][d.level(c)] as float
		if absf(d.height_at(d.cell_center(c)) - want) > 0.75:
			bad += 1
			print("    высота ", c, " ", d.height_at(d.cell_center(c)), " ожидалась ", want)
	check(bad == 0, "высота центров клеток соответствует ярусу")
	for i in d.sheep.size():
		check(d.level(d.cell_at(Vector2(d.sheep[i][0], d.sheep[i][1]))) == 3, "овца %d на своём лугу" % i)
	# луч сверху попадает в рельеф, мимо острова - в море
	check(d.raycast(Vector3(-4, 40, 4), Vector3.DOWN) != Vector3.INF, "касание попадает в остров")
	check(d.raycast(Vector3(35, 40, 0), Vector3.DOWN) == Vector3.INF, "касание по морю не выбирает клетку")


## Созданные на месте острова: один номер даёт один и тот же остров, все части связаны, есть что защищать.
func _made() -> void:
	print("Новые острова")
	var worst := 0
	var bad := 0
	for n in 40:
		var t := Time.get_ticks_msec()
		var d := IslandData.open("new_%d" % (n * 101 + 7))
		worst = maxi(worst, Time.get_ticks_msec() - t)
		var b := Battle.new(d, 1)
		var seen := d.reachable_from(b.landing_cells[0].cell)
		var lost := 0
		for r in d.rows:
			for c in d.cols:
				lost += int(d.is_free(Vector2i(c, r)) and not seen.has(Vector2i(c, r)))
		var doors: int = b.houses.map(func(h: House) -> int: return h.doors.size()).min()
		if lost > 0 or doors == 0 or b.houses.size() < 3 or b.landing_cells.size() < 8 or b.deploy_cells(8).size() < 8:
			bad += 1
			print("    new_%d: отрезано %d, подходов %d, домов %d, причалов %d" % [n * 101 + 7, lost, doors, b.houses.size(), b.landing_cells.size()])
	check(bad == 0, "40 островов подряд годятся для боя, дольше всего %d мс" % worst)
	var a := IslandData.open("new_5")
	var again := IslandData.open("new_5")
	check(a.levels == again.levels and a.props == again.props and a.terrain[0] == again.terrain[0], "один номер всегда даёт один остров")


## Все острова: ни одного отрезанного места, у каждого дома есть подход, есть куда причалить с разных сторон.
func _islands() -> void:
	print("Острова")
	for id: String in JSON.parse_string(FileAccess.get_file_as_string("res://assets/maps/index.json")):
		var d := IslandData.load_file("res://assets/maps/%s.json" % id)
		var b := Battle.new(d, 1)
		var seen := d.reachable_from(b.landing_cells[0].cell)
		var lost := 0
		for r in d.rows:
			for c in d.cols:
				if d.is_free(Vector2i(c, r)) and not seen.has(Vector2i(c, r)):
					lost += 1
		var doors: int = b.houses.map(func(h: House) -> int: return h.doors.size()).min()
		check(lost == 0 and doors > 0 and b.landing_cells.size() >= 8, "%s: отрезано клеток %d, подходов к дому от %d, причалов %d" % [id, lost, doors, b.landing_cells.size()])


func _touch(cam: OrbitCamera, i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = down
	cam._unhandled_input(e)


func _drag(cam: OrbitCamera, i: int, a: Vector2, b: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = b
	e.relative = b - a
	cam._unhandled_input(e)


func _wait(cam: OrbitCamera, sec: float) -> void:
	for i in int(sec * 60):
		cam._process(1.0 / 60)


func _gestures() -> void:
	print("Жесты")
	var cam := OrbitCamera.new()
	root.add_child(cam)
	await process_frame
	cam.set_process(false)
	var taps: Array[Vector2] = []
	cam.tapped.connect(func(p: Vector2) -> void: taps.append(p))
	var c := root.get_visible_rect().size / 2
	var yaw := cam.yaw
	_touch(cam, 0, c, true)
	_drag(cam, 0, c, c + Vector2(4, 0))
	_wait(cam, 0.05)
	_touch(cam, 0, c + Vector2(4, 0), false)
	_wait(cam, 0.6)
	check(taps.size() == 1 and is_equal_approx(cam.yaw, yaw), "дрожание пальца считается касанием, остров не вращается")
	_touch(cam, 0, c, true)
	var p := c
	for i in 20:
		_drag(cam, 0, p, p + Vector2(12, 0))
		p += Vector2(12, 0)
		_wait(cam, 0.02)
	_touch(cam, 0, p, false)
	_wait(cam, 1.0)
	check(absf(cam.yaw - yaw) > 0.3 and taps.size() == 1, "один палец вращает: %.2f рад" % (cam.yaw - yaw))
	yaw = cam.yaw
	var size := cam.size
	_touch(cam, 0, c - Vector2(60, 0), true)
	_touch(cam, 1, c + Vector2(60, 0), true)
	for i in 20:
		_drag(cam, 0, c - Vector2(60 + i * 6, 0), c - Vector2(66 + i * 6, 0))
		_drag(cam, 1, c + Vector2(60 + i * 6, 0), c + Vector2(66 + i * 6, 0))
		_wait(cam, 0.02)
	_touch(cam, 0, c, false)
	_drag(cam, 1, c, c + Vector2(90, 0))
	_touch(cam, 1, c, false)
	_wait(cam, 1.0)
	check(cam.size < size * 0.5, "два пальца приближают: %.1f -> %.1f" % [size, cam.size])
	check(absf(cam.yaw - yaw) < 0.01 and taps.size() == 1, "после щипка нет рывка поворота и ложного касания")
	for i in 60:
		_drag_two(cam, c, Vector2(80, 0))
	_wait(cam, 1.0)
	check(cam.focus.length() < 21.0, "остров нельзя потерять из вида: сдвиг %.1f" % cam.focus.length())
	_touch(cam, 0, Vector2(3, c.y), true)
	_touch(cam, 0, Vector2(3, c.y), false)
	_wait(cam, 0.6)
	check(taps.size() == 1, "касание у кромки экрана игнорируется")
	for k in 2:
		_touch(cam, 0, c, true)
		_wait(cam, 0.05)
		_touch(cam, 0, c, false)
		_wait(cam, 0.1)
	_wait(cam, 1.5)
	check(taps.size() == 1 and absf(cam.size - OrbitCamera.HOME_SIZE) < 0.5, "двойное касание возвращает общий вид")
	cam.free()


func _drag_two(cam: OrbitCamera, c: Vector2, d: Vector2) -> void:
	_touch(cam, 0, c - Vector2(60, 0), true)
	_touch(cam, 1, c + Vector2(60, 0), true)
	_drag(cam, 0, c - Vector2(60, 0), c - Vector2(60, 0) + d)
	_drag(cam, 1, c + Vector2(60, 0), c + Vector2(60, 0) + d)
	_touch(cam, 0, c, false)
	_touch(cam, 1, c, false)


## Поход: карта связна, потери и награды верны, сохранение возвращает то же самое.
func _campaign() -> void:
	var bad := 0
	for s in 60:
		var c := Campaign.start(s)
		var seen := {0: true}
		for n: Dictionary in c.nodes:
			if seen.has(n.id):
				for id: int in n.next:
					seen[id] = true
			if n.next.is_empty() and not n.has("invasion"):
				bad += 1
		if seen.size() != c.nodes.size():
			bad += 1
		var used := {}
		for n: Dictionary in c.nodes:
			used[n.island] = true
		if used.size() != c.nodes.size() - 1:  # первый и последний бой дома
			bad += 1
	check(bad == 0, "60 карт похода: все острова достижимы и не повторяются")
	Campaign.erase()
	Settlement.forget()
	var c := Campaign.start(5)
	var first: Dictionary = c.nodes[0]
	var got := c.settle(first, [0, 1, 2, 3, 4, 5], {"result": 1, "houses": 5, "alive": [0, 2, 3, 4, 5]})
	check(c.heroes.size() == 6 and got.fallen.size() == 1 and got.recruit != null, "погибший командир выбыл, новый пришёл")
	check(c.coins == 6 + got.coins and first.state == "won", "монеты начислены: %d" % got.coins)
	c.coins = 8
	check(c.buy_plan(c.heroes[0], {"level": 1}) and c.coins == 0 and not c.buy_plan(c.heroes[0], {"weapon": 1}), "ступень прокачки стоит монет")
	c.coins = 100
	var plan := {"weapon": 2, "skill": 1}
	var price := c.plan_cost(c.heroes[1], plan)
	var before := Roster.stats(c.heroes[1])
	check(price == 21 and c.coins == 100, "план прокачки ничего не тратит до покупки")
	check(c.buy_plan(c.heroes[1], plan) and c.coins == 79 and Roster.stats(c.heroes[1]).dmg > before.dmg * 1.15, "купленное усиливает отряд")
	check(c.build("forge") and c.coins == 69 and c.step_cost(c.heroes[2], "weapon") == 5, "кузница удешевляет оружие")
	check(c.build("market") and c.shop.size() == 1, "в лавке появился товар")
	c.relics = ["mail", "horn"]
	c.give_relic(c.heroes[0], "mail")
	c.give_relic(c.heroes[0], "horn")
	check(c.relics == ["mail"] and c.heroes[0].relic == "horn", "снаряжение меняется без потерь")
	c.save()
	var l := Campaign.load_saved()
	check(JSON.stringify(l.nodes) == JSON.stringify(c.nodes) and JSON.stringify(l.heroes) == JSON.stringify(c.heroes) and l.coins == c.coins and l.col == c.col, "сохранение читается без потерь")
	var again := Campaign.start(6, 1, Settlement.saved())
	check(again.built == c.built and again.shop.size() == 1 and again.coins == 6, "поселение остаётся для нового похода")
	again.built.barracks = 1
	check(again.recruit("sword", RandomNumberGenerator.new()).level == 1, "казарма учит всех командиров")
	var f := FileAccess.open(Campaign.PATH, FileAccess.WRITE)
	f.store_string("{обрыв")
	f.close()
	check(Campaign.load_saved() == null, "испорченное сохранение не роняет игру")
	Campaign.erase()


## Роты: выбранный состав переживает малый остров, гибель командира, другую роту и перезапуск.
func _bands() -> void:
	Campaign.erase()
	var c := Campaign.start(5)
	var small: Dictionary = c.nodes[0]
	var large: Dictionary = c.nodes.filter(func(n: Dictionary) -> bool: return n.has("big"))[0]
	c.remember([5, 3, 1, 4, 2])
	c.remember(c.lineup(small))
	check(c.lineup(small) == [5, 3, 1] and c.lineup(large) == [5, 3, 1, 4, 2], "рота помнит состав после острова поменьше")
	c.remember([5, 1], 3)
	check(c.bands[0] == [5, 1, 4, 2], "убранный игроком отряд уходит из роты")
	c.band = 1
	check(c.lineup(small)[0] in [0, 3], "новая рота начинает с тех, кто не занят в первой")
	c.remember([2, 0, 3])
	c.heroes[0].weapon = 2
	c.save()
	c = Campaign.load_saved()
	check(c.band == 1 and c.lineup(small) == [2, 0, 3], "роты сохраняются вместе с походом")
	c.heroes = c.heroes.filter(func(h: Dictionary) -> bool: return h.id != 2)
	c.remember(c.lineup(small))
	check(c.lineup(small).size() == 3 and not 2 in c.bands[1], "место погибшего занимает другой")
	c.band = 2
	c.bands = [[], [], []]
	check(c.lineup(small)[0] == 0, "без роты первыми идут самые сильные")
	Campaign.erase()
