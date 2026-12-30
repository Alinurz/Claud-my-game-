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
	if only.is_empty() or "four" in only:
		_four(d)
	if only.is_empty() or "homes" in only:
		_homes(d)
	if only.is_empty() or "pikes" in only:
		_pikes(d)
	if only.is_empty() or "saves" in only:
		_saves(d)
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
	var slip := 0.0
	for i in 60:
		b.tick()
		for m in sh.queue:  # боец едет вместе с палубой, а не догоняет её рывком
			slip = maxf(slip, absf((m.pos - m.prev).length() - absf(sh.prev_dist - sh.dist)))
	check(slip < 0.001, "бойцы на палубе не дёргаются, расхождение %.3f" % slip)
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
	b.wits = false  # инженеры не мешают ломать
	var raid := b.add_squad(1, "e_grunt", 10, Vector2i(12, 12))
	raid.think = 1e9  # цель не меняет
	b.go(raid, Vector2i(9, 12))
	var through := 0
	var held := 0.0
	while b.time < 60.0 and not b.barriers.is_empty():
		b.tick()
		held = b.time
		for m in raid.men:
			if r.hp > 0.0 and r.closest(m.pos).distance_to(m.pos) < r.thick():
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


## Отдых в доме: отряд заходит, недосягаем, пополняется и выходит; из горящего дома выбегает.
func _homes(d: IslandData) -> void:
	print("Отдых в доме")
	var b := Battle.new(d, 4)
	b.over = 1
	var h := b.houses[0]
	var s := b.add_squad(0, "sword", 14, b.houses[2].doors[0])
	check(not b.enter_house(s, h), "целый отряд в дом не прячется")
	for i in 9:
		b._hurt(s.men[0], 1e4, Vector2.ZERO, null)
	check(b.enter_house(s, h) and b.guest(h) == s, "раненый отряд идёт в дом")
	run(b, 60.0, func() -> bool: return s.inside())
	check(s.inside(), "все зашли внутрь за %.0f с" % b.time)
	var foe := b.add_squad(1, "e_bow", 8, h.doors[-1])
	foe.think = 99.0  # иначе сразу подожгут
	var n := s.men.size()
	run(b, 1.0)
	check(foe.near.is_empty() and s.men.size() >= n, "внутри отряд недосягаем")
	foe.men.clear()
	var t := b.time
	run(b, 90.0, func() -> bool: return s.shelter == null)
	check(s.men.size() == s.full and s.men.all(func(m: Soldier) -> bool: return not m.hidden and not m.aboard), "вышли полным составом за %.0f с" % (b.time - t))
	run(b, 4.0)
	check(s.men.all(func(m: Soldier) -> bool: return m.pos.distance_to(d.cell_center(s.cell)) < 1.6), "после выхода стоят строем у двери")
	for i in 9:
		b._hurt(s.men[0], 1e4, Vector2.ZERO, null)
	b.enter_house(s, h)
	run(b, 10.0, func() -> bool: return s.inside())
	h.heat = 2.0
	run(b, 0.2)
	check(s.shelter == null and not s.men[0].hidden, "из подожжённого дома отряд выбегает")
	h.heat = 0.0
	b.enter_house(s, h)
	run(b, 10.0, func() -> bool: return s.inside())
	check(b.order(s, b.houses[2].doors[0]) and s.shelter == null, "по приказу выходит раньше времени")
	run(b, 40.0)
	check(s.men.all(func(m: Soldier) -> bool: return m.pos.distance_to(d.cell_center(s.cell)) < 2.0), "и доходит до места")


## Копья не подпускают врага спереди; сбоку, толпой и великаном строй прорывается.
func _pikes(d: IslandData) -> void:
	print("Копейная стена")
	for t: Array in [["e_grunt", 8, 1], ["e_grunt", 12, 1], ["e_shield", 10, 1], ["e_grunt", 12, 2], ["e_grunt", 12, 3], ["e_brute", 1, 1], ["e_giant", 1, 1], ["e_leaper", 6, 1]]:
		var wins := 0
		var left := 0.0
		var calm := 0.0
		var through := 0
		var hold := 0.0
		for k in 8:
			var b := Battle.new(d, k)
			b.over = 1
			for h in b.houses:
				h.burnt = true  # жечь нечего, враг идёт на копья
			var us := b.add_squad(0, "spear", 14, Vector2i(10, 12))
			for i in int(t[2]):
				b.add_squad(1, t[0], t[1], [Vector2i(8, 12), Vector2i(8, 11), Vector2i(8, 13)][i])
			var first := 99.0
			var pierced := [0.0]
			b.event.connect(func(e: String, _p: Vector3, _x: Variant) -> void:
				if e == "pierced" and pierced[0] == 0.0:
					pierced[0] = b.time)
			while b.time < 60.0 and us.alive() and b.squads.any(func(q: Squad) -> bool: return q.team == 1):
				b.tick()
				if us.men.size() < 14:
					first = minf(first, b.time)
			wins += int(us.alive() and b.time < 60.0)
			left += us.men.size() / 8.0
			calm += minf(first, 60.0) / 8.0
			if pierced[0] > 0.0:
				through += 1
				hold += pierced[0]
		print("  %d отр. %s x%d против 14 копейщиков: побед %d из 8, уцелело %.1f, первая потеря на %.0f с, стену прорвали %d раз, в среднем на %.0f с" % [t[2], t[0], t[1], wins, left, calm, through, hold / maxi(through, 1)])


## Версия 0.4: натиск, отлёт, дух, укрепления, артефакты, построения, вожаки.
func _four(d: IslandData) -> void:
	print("Натиск и дух")
	var ok_all := true
	var some := 0
	for r in d.rows:
		for c in d.cols:
			var at := Vector2i(c, r)
			if not d.is_free(at) or (c + r) % 3 != 0:
				continue
			var b := Battle.new(d)
			var s := b.add_squad(0, "spear", 12, at)
			for x in range(-4, 5):
				for z in range(-4, 5):
					var to := at + Vector2i(x, z)
					if b.can_charge(s, to):
						some += 1
						if d.level(to) != d.level(at) or not d.straight(s.center, d.cell_center(to)):
							ok_all = false
	check(ok_all and some > 100, "натиск только по прямой и по своему ярусу (%d целей)" % some)
	var b := Battle.new(d, 3)
	b.over = 1
	var from := Vector2i(-1, -1)
	var target := Vector2i(-1, -1)
	for r in d.rows:
		for c in d.cols:
			for z in [Vector2i(3, 0), Vector2i(0, 3)]:
				var k := Vector2i(c, r)
				if target.x < 0 and d.is_free(k) and d.is_free(k + z) and d.level(k) == 2 and d.level(k + z) == 2 and d.straight(d.cell_center(k), d.cell_center(k + z)):
					from = k
					target = k + z
	var s := b.add_squad(0, "spear", 14, from)
	var foe := b.add_squad(1, "e_grunt", 12, from + (target - from) / 3 * 2)
	var n := [0, 0]
	b.event.connect(func(k: String, _p: Vector3, _e: Variant) -> void:
		if k == "launch":
			n[0] += 1
		elif k == "sink":
			n[1] += 1)
	check(target.x >= 0 and b.use_ability(s, d.cell_center(target)), "натиск начат")
	var spread := 0.0
	for i in 70:
		b.tick()
		for m in foe.men + s.men:
			spread = maxf(spread, m.hop - d.height_at(m.pos) if m.air else 0.0)
	check(n[0] >= 4 and spread > 0.3, "враги отлетают от удара: %d, высота %.1f" % [n[0], spread])
	run(b, 8.0)
	var bad := 0
	for q in b.squads:
		for m in q.men:
			if m.air or absf(m.y - d.floor_at(m.pos, m.y)) > 0.05:
				bad += 1
	check(bad == 0, "после падения все стоят на земле")

	b = Battle.new(d, 5)
	b.over = 1
	s = b.add_squad(0, "archer", 12, Vector2i(9, 12))
	s.morale = 0.1
	b.tick()
	check(s.shaken > 0.0 and not b.order(s, Vector2i(9, 9)), "сломленный отряд бежит и не слушается")
	run(b, 15.0)
	check(s.shaken <= 0.0 and s.alive() and b.order(s, Vector2i(9, 9)), "отряд пришёл в себя")
	for foes: int in [6, 14, 28]:
		var lost := 0.0
		var away := 0
		for z in 4:
			var duel := Battle.new(d, 5 + z)
			duel.over = 1
			var mine := duel.add_squad(0, "sword", 14, Vector2i(9, 12))
			duel.add_squad(1, "e_shield", mini(foes, 14), Vector2i(10, 12))
			if foes > 14:
				duel.add_squad(1, "e_shield", 14, Vector2i(10, 13))
			run(duel, 10.0, func() -> bool: return mine.men.filter(func(m: Soldier) -> bool: return m.target != null and m.target.pos.distance_to(m.pos) < 1.2).size() > 6)
			var was := mine.men.size()
			var ordered := duel.order(mine, Vector2i(9, 9))
			run(duel, 5.0)
			lost += float(was - mine.men.size()) / was / 4.0
			away += int(ordered and mine.alive() and mine.center.distance_to(d.cell_center(Vector2i(9, 12))) > 2.5)
		check(away == 4 and (lost < 0.3 if foes == 6 else lost > 0.25 and lost < 0.6 if foes == 14 else lost > 0.5 and lost < 0.95), "отход из схватки 14 против %d: вышли %d из 4, потеряно %.0f%%" % [foes, away, lost * 100.0])
	var pal := Battle.new(d, 9)
	pal.over = 1
	var scared := pal.add_squad(0, "archer", 12, Vector2i(9, 12))
	var guard := pal.add_squad(0, "sword", 14, Vector2i(9, 8))
	scared.morale = 0.1
	run(pal, 12.0)
	check(scared.center.distance_to(guard.center) < 4.0, "дрогнувший прибежал к своим: до них %.1f м" % scared.center.distance_to(guard.center))
	pal = Battle.new(d, 9)
	pal.over = 1
	scared = pal.add_squad(0, "archer", 12, pal.houses[0].doors[0] + Vector2i(1, 0) if d.is_free(pal.houses[0].doors[0] + Vector2i(1, 0)) else pal.houses[0].doors[-1])
	scared.morale = 0.1
	run(pal, 14.0, func() -> bool: return scared.inside())
	check(scared.inside(), "без своих рядом дрогнувший прячется в доме")
	foe = b.add_squad(1, "e_grunt", 10, Vector2i(12, 12))
	foe.morale = 0.1
	run(b, 20.0)
	check(not foe.alive() and b.count(1) == 0, "сломленные враги уходят с острова")

	b = Battle.new(d, 5)
	b.over = 1
	b.supplies = 5
	check(b.fortify("tower", Vector2i(9, 12)) and b.supplies == 2 and not b.fortify("tower", Vector2i(9, 9)), "вышка стоит запаса")
	check(b.fortify("tower", Vector2i(9, 12)) and b.supplies == 5, "повторное касание возвращает запас")
	b.fortify("tower", Vector2i(9, 12))
	b.fortify("spikes", Vector2i(10, 12))
	foe = b.add_squad(1, "e_grunt", 12, Vector2i(12, 12))
	foe.think = 1e9
	b.go(foe, Vector2i(10, 12))
	run(b, 14.0)
	var hurt := 12 - foe.men.size() + foe.men.filter(func(m: Soldier) -> bool: return m.hp < foe.hp).size()
	check(hurt >= 10 and foe.men.size() < 12, "вышка и шипы ранят врага: осталось %d из 12, задето %d" % [foe.men.size(), hurt])

	for f in 4:
		b = Battle.new(d, 2)
		s = b.add_squad(0, "sword", 16, Vector2i(9, 12))
		b.set_form(s, f)
		run(b, 4.0)
		var far := 0.0
		for m in s.men:
			far = maxf(far, m.pos.distance_to(s.anchor))
		print("  %s: ширина строя до %.1f" % [Squad.FORMS[f][0], far])
	for r: String in Roster.RELICS:
		var h := {"cls": "sword", "level": 0, "trait": "strong", "relic": r}
		b = Battle.new(d, 9)
		b.over = 1
		var hs := b.add_squad_hero({"cls": "sword", "level": 0, "hero": h}, Vector2i(9, 12))
		b.add_squad(1, "e_grunt", 16, Vector2i(10, 12))
		b.add_squad(1, "e_bow", 8, Vector2i(12, 12))
		run(b, 40.0)
		print("  артефакт %s: уцелело %d из 12, враги %d" % [Roster.RELICS[r][0], hs.men.size(), b.count(1)])
	for boss: String in ["b_sigga", "b_iron", "b_frost"]:
		var wins := 0
		var left := 0
		for k in 4:
			b = Battle.new(d, k)
			b.over = 1
			var bs := b.add_squad(1, boss, 1, Vector2i(9, 12))
			for q: Array in [["sword", Vector2i(10, 12)], ["spear", Vector2i(9, 11)], ["archer", Vector2i(12, 12)]]:
				b.add_squad(0, q[0], 14, q[1])
			run(b, 90.0, func() -> bool: return not bs.alive() or b.count(0) == 0)
			wins += 0 if bs.alive() else 1
			left += b.count(0)
		print("  %s против трёх отрядов: побед %d из 4, уцелело в среднем %d из 42" % [UnitTypes.T[boss].title, wins, left / 4])


## Бой закрыли посередине и открыли снова: всё на месте и идёт дальше.
func _saves(d: IslandData) -> void:
	print("Сохранение посреди боя")
	for sec: float in [3.0, 24.0, 45.0, 80.0]:
		var b := Battle.new(d, 9)
		b.waves = WaveMaker.make(4.0, 5)
		b.supplies = 6
		b.fortify("tower", b.houses[0].doors[1])
		for i in 4:
			b.add_squad(0, ["sword", "spear", "archer", "cavalry"][i], 12, b.houses[i].doors[0])
		b.order(b.squads[0], b.houses[3].doors[-1])
		run(b, sec)
		var raw := var_to_bytes(BattleSave.pack(b))
		var c := Battle.new(d, 1)
		BattleSave.unpack(c, bytes_to_var(raw))
		var same := var_to_bytes(BattleSave.pack(c)) == raw
		var aboard := b.squads.filter(func(s: Squad) -> bool: return s.ship != null).size()
		check(same and c.squads.size() == b.squads.size(), "на %.0f с: снимок совпал, %d КБ, отрядов %d, на кораблях %d" % [sec, raw.size() / 1024, b.squads.size(), aboard])
		run(b, 150.0, func() -> bool: return b.over != 0)
		run(c, 150.0, func() -> bool: return c.over != 0)
		check(c.wave >= b.wave - 1 and absi(c.count(0) - b.count(0)) < 26, "  дальше идёт так же: волна %d и %d, своих %d и %d, врагов %d и %d" % [b.wave, c.wave, b.count(0), c.count(0), b.count(1), c.count(1)])
