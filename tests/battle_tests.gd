extends SceneTree
## Бой без графики: godot --headless --path . --script tests/battle_tests.gd [-- quick]

var failed := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failed += 1


func run(b: Battle, sec: float, until := Callable()) -> void:
	for i in int(sec / Battle.TICK):
		b.tick()
		if until.is_valid() and until.call():
			return


func _initialize() -> void:
	var d := IslandData.load_file("res://assets/maps/island_01.json")
	print("Высадки: ", d.landings().size())
	check(d.landings().size() >= 8, "есть где высадиться с разных сторон")
	var only := OS.get_cmdline_user_args()
	if only.is_empty() or "march" in only:
		_march(d)
	if only.is_empty() or "duels" in only:
		_duels(d)
	if only.is_empty() or "ship" in only:
		_ship(d)
	if only.is_empty() or "new" in only:
		_new(d)
	print("Провалено: %d" % failed)
	quit(1 if failed else 0)


func _march(d: IslandData) -> void:
	print("Поход")
	for trip: Array in [["пляж - башня", Vector2i(10, 17), Vector2i(7, 5)], ["мост", Vector2i(11, 5), Vector2i(17, 5)], ["северная бухта", Vector2i(18, 11), Vector2i(16, 2)], ["восточный холм", Vector2i(9, 12), Vector2i(19, 6)]]:
		var b := Battle.new(d)
		var s := b.add_squad(0, "sword", 16, trip[1])
		check(b.order(s, trip[2]), "%s: маршрут найден" % trip[0])
		var spread := 0.0
		var where := ""
		var max_jump := 0.0
		for i in int(60 / Battle.TICK):
			b.tick()
			for m in s.men:
				var far := m.pos.distance_to(s.center)
				if far > spread:
					spread = far
					where = "%s в %s" % [m.slot, m.pos]
				max_jump = maxf(max_jump, absf(m.y - m.prev_y))
			if s.mode == Squad.Mode.HOLD:
				break
		run(b, 4)
		var lost := 0
		for m in s.men:
			if m.pos.distance_to(m.home) > 0.45:
				lost += 1
		check(s.mode == Squad.Mode.HOLD and lost == 0, "%s: дошли за %.0f с, отстало %d" % [trip[0], b.time - 4, lost])
		check(spread < 3.6, "%s: строй не рвётся, разброс %.1f (%s)" % [trip[0], spread, where])
		check(max_jump < 0.42, "%s: без прыжков по высоте, наибольший шаг %.2f" % [trip[0], max_jump])


func duel(d: IslandData, a: String, na: int, c: String, nc: int, n := 20) -> float:
	var win := 0.0
	for i in n:
		var b := Battle.new(d, i + 1)
		b.houses.clear()
		var x := b.add_squad(0, a, na, Vector2i(9, 12))
		var y := b.add_squad(1, c, nc, Vector2i(10, 14) if c != "e_bow" else Vector2i(9, 13))
		x.face = 0.0
		y.face = PI
		run(b, 60, func() -> bool: return not x.alive() or not y.alive())
		win += 1.0 if x.alive() and not y.alive() else 0.0
	return win / n


func _duels(d: IslandData) -> void:
	print("Поединки, доля побед")
	for q: Array in [["sword", 12, "e_grunt", 12, 0.8, 1.0], ["spear", 12, "e_grunt", 12, 0.8, 1.0], ["archer", 12, "e_grunt", 14, 0.0, 0.75], ["heavy", 12, "e_grunt", 18, 0.6, 1.0],
			["berserk", 12, "e_grunt", 14, 0.6, 1.0], ["cavalry", 7, "e_grunt", 10, 0.5, 1.0], ["sword", 12, "e_shield", 14, 0.2, 1.0], ["sword", 12, "e_brute", 1, 0.1, 1.0], ["sword", 12, "e_runner", 14, 0.4, 1.0]]:
		var w := duel(d, q[0], q[1], q[2], q[3])
		check(w >= q[4] and w <= q[5], "%d %s против %d %s: %.0f%%" % [q[1], q[0], q[3], q[2], w * 100])


func _ship(d: IslandData) -> void:
	print("Корабль")
	var b := Battle.new(d, 3)
	b.add_squad(0, "sword", 1, Vector2i(7, 5))
	var sh := b.send_ship({"model": "ship_m", "squads": [["e_grunt", 14]], "side": 2})
	var foe := sh.squads[0]
	run(b, 60, func() -> bool: return sh.queue.is_empty() and sh.state != Ship.State.SAIL)
	check(sh.queue.is_empty() and foe.men.size() == 14, "все сошли на берег за %.0f с" % b.time)
	run(b, 90, func() -> bool: return b.houses_left() < b.houses.size())
	check(b.houses_left() < b.houses.size(), "без защиты дом сгорел на %.0f-й секунде" % b.time)
	var wet := 0
	for m in foe.men:
		if m.y < -0.05:
			wet += 1
	check(wet == 0, "никто не ходит по воде")


## Прыгуны, рогатки, починка дома, великаны.
func _new(d: IslandData) -> void:
	print("Новые бойцы")
	var b := Battle.new(d, 3)
	b.over = 1
	b.add_squad(1, "e_leaper", 5, Vector2i(9, 12))
	b.add_squad(0, "sword", 14, Vector2i(11, 12))
	var seen := {"leaps": 0, "high": 0.0, "low": 9.0}
	b.event.connect(func(k: String, _p: Vector3, _e: Variant) -> void:
		if k == "leap":
			seen.leaps += 1)
	for i in 400:
		b.tick()
		for s in b.squads:
			for m in s.men:
				if m.leap >= 0.0:
					seen.high = maxf(seen.high, m.y - d.height_at(m.pos))
				else:
					seen.low = minf(seen.low, m.y - d.floor_at(m.pos, m.y) + 0.0)
	check(seen.leaps > 0 and seen.high > 0.8, "прыгуны прыгали %d раз, на высоту %.1f" % [seen.leaps, seen.high])
	check(absf(seen.low) < 0.1, "после прыжка стоят на земле")

	b = Battle.new(d, 3)
	b.over = 1
	var eng := b.add_squad(0, "engineer", 12, Vector2i(9, 12))
	check(b.use_ability(eng, d.cell_center(Vector2i(10, 12))) and b.barriers.size() == 1, "рогатка поставлена")
	check(not b.can_build(Vector2i(10, 12)) and not b.can_build(eng.cell), "на занятую клетку не поставить")
	var r := b.barriers[0]
	b.go(eng, Vector2i(9, 9))
	var raid := b.add_squad(1, "e_grunt", 10, Vector2i(12, 12))
	raid.think = 1e9  # цель не меняет
	b.go(raid, Vector2i(9, 12))
	var through := 0
	var held := 0.0
	while b.time < 60.0 and not b.barriers.is_empty():
		b.tick()
		held = b.time
		for m in raid.men:
			if r.hp > 0.0 and r.closest(m.pos).distance_to(m.pos) < Barrier.THICK:
				through += 1
	check(through == 0, "сквозь рогатку никто не прошёл")
	check(held > 5.0 and held < 45.0, "рогатка задержала отряд на %.0f с" % held)

	b = Battle.new(d, 3)
	b.over = 1
	var h := b.houses[0]
	h.hp = 60.0
	b.add_squad(0, "engineer", 12, h.doors[0])
	run(b, 20.0)
	check(h.hp > 100.0, "инженеры чинят дом: %.0f из %.0f" % [h.hp, h.max_hp])
	for pair: Array in [["e_giant", 1, "sword", 14], ["e_giant", 1, "spear", 14], ["e_jarl", 1, "sword", 14], ["e_leaper", 6, "sword", 14], ["e_leaper", 6, "spear", 14], ["e_hurler", 2, "sword", 14]]:
		var wins := 0
		var left := 0
		for k in 8:
			b = Battle.new(d, k)
			b.over = 1
			var foe := b.add_squad(1, pair[0], pair[1], Vector2i(9, 12))
			var us := b.add_squad(0, pair[2], pair[3], Vector2i(10, 12))
			run(b, 90.0, func() -> bool: return not foe.alive() or not us.alive())
			if us.alive():
				wins += 1
				left += us.men.size()
		print("  %s x%d против %s x%d: побед %d из 8, в среднем уцелело %.1f" % [pair[0], pair[1], pair[2], pair[3], wins, left / 8.0])
