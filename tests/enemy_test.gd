extends SceneTree
## Умный враг и новые приказы (0.6): паника без вожака, замах, обход копий, охота, рассвет, план боя, прикрытие.
## godot --headless --path . --script tests/enemy_test.gd

var bad := 0


func check(ok: bool, what: String) -> void:
	print("ok " if ok else "FAIL ", what)
	bad += int(not ok)


func fresh(seed_value := 5) -> Battle:
	return Battle.new(IslandData.open("island_01"), seed_value)


func run(b: Battle, sec: float, until := Callable()) -> void:
	for i in int(sec / Battle.TICK):
		b.tick()
		if until.is_valid() and until.call():
			return


func _initialize() -> void:
	# вожак погиб
	var b := fresh()
	var said: Array = []
	b.event.connect(func(k: String, _p: Vector3, x: Variant) -> void:
		if k == "shout":
			said.append(x[1]))
	var jarl := b.add_squad(1, "e_jarl", 1, Vector2i(10, 12))
	var guard := b.add_squad(1, "e_shield", 8, Vector2i(11, 12))
	guard.guard_id = jarl.id
	b._hurt(jarl.men[0], 1e5, Vector2.ZERO, null)
	check(guard.daze > 3.0 and guard.morale < 0.7 and "Вожак убит!" in said, "свита в панике после гибели вожака: %.1f с, дух %.2f" % [guard.daze, guard.morale])

	# замах: пока он идёт, никто не ранен, потом удар
	b = fresh()
	var us := b.add_squad(0, "sword", 14, Vector2i(10, 12))
	var iron := b.add_squad(1, "b_iron", 1, Vector2i(10, 12))
	iron.boss_cd = 0.0
	run(b, 6.0, func() -> bool: return iron.windup > 0.0)
	var t := b.time
	check(iron.windup > 1.0, "Железный Лоб замахивается заранее")
	run(b, 3.0, func() -> bool: return iron.windup <= 0.0)
	var flown := us.men.filter(func(m: Soldier) -> bool: return m.air).size() + 14 - us.men.size()
	check(b.time - t > 1.2 and flown >= 3, "удар через %.1f с после замаха, сбито %d" % [b.time - t, flown])

	# копья обходят
	var round_ := 0
	for n in 6:
		b = fresh(n)
		var sp := b.add_squad(0, "spear", 14, Vector2i(10, 12))
		b.add_squad(1, "e_grunt", 14, Vector2i(14, 12))
		sp.face = PI / 2
		var seen := [false]
		b.event.connect(func(k: String, _p: Vector3, x: Variant) -> void:
			if k == "shout" and x[1] in ["Обходи копья!", "Держим копья! Обходите сбоку!"]:
				seen[0] = true)
		run(b, 40.0, func() -> bool: return seen[0] or b.count(1) == 0 or b.count(0) == 0)
		round_ += int(seen[0])
	check(round_ >= 2, "копейщиков обходят в %d боях из 6" % round_)

	# охота на стрелков без прикрытия
	b = fresh()
	b.add_squad(0, "heavy", 14, Vector2i(9, 11))
	var bows := b.add_squad(0, "archer", 12, Vector2i(12, 12))
	var wolves := b.add_squad(1, "e_runner", 10, Vector2i(10, 14))
	wolves.plan = "hunt"
	check(b.brain.prey(wolves) == bows, "охотники выбирают лучников")

	# ослабевшего бьют с двух сторон
	b = fresh()
	b.add_squad(0, "sword", 5, Vector2i(10, 12))
	b.army = 40
	b.wave = 2
	var parts := b._arrange({"plan": "front", "ships": [{"model": "ship_s", "squads": [["e_grunt", 8]], "side": 1}, {"model": "ship_s", "squads": [["e_grunt", 8]], "side": 1}]})
	check(parts[1].side == 5 and parts[1].plan == "flank", "слабого бьют с двух сторон")

	# паузы между волнами
	b = fresh()
	b.add_squad(0, "sword", 14, Vector2i(10, 12))
	b.waves = WaveMaker.make(3.0, 4)
	var at: Array = []
	b.event.connect(func(k: String, _p: Vector3, _x: Variant) -> void:
		if k == "wave":
			at.append(b.time))
	for i in 12000:
		b.tick()
		for s in b.squads:
			if s.team == 1 and s.ship == null:
				for m: Soldier in s.men.duplicate():
					b._hurt(m, 1e5, Vector2.ZERO, null)
		if b.over != 0:
			break
	var gaps: Array = []
	for i in range(1, at.size()):
		gaps.append(snappedf(at[i] - at[i - 1], 0.1))
	check(at.size() >= 4 and at.size() <= 6 and gaps.min() >= 29.9 and gaps.max() <= 60.1, "волн %d, паузы %s" % [at.size(), gaps])
	check(b.over == 1 and b.ships.size() > 0 and b.ships.all(func(s: Ship) -> bool: return s.state != Ship.State.SAIL), "победа, корабли стоят у берега: %d" % b.ships.size())

	# до рассвета
	b = fresh()
	b.add_squad(0, "sword", 14, Vector2i(10, 12))
	b.waves = WaveMaker.make(2.0, 4, 9)
	b.hold = 20.0
	run(b, 25.0, func() -> bool: return b.over != 0)
	check(b.over == 1 and absf(b.time - 20.0) < 0.2, "рассвет заканчивает бой победой")

	# план: через точки, потом атака
	b = fresh()
	us = b.add_squad(0, "sword", 14, Vector2i(10, 12))
	var near: Array = b.data.reachable_from(Vector2i(10, 12)).keys()
	near.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return Vector2(p - Vector2i(10, 12)).length() < Vector2(q - Vector2i(10, 12)).length())
	var mid: Vector2i = near[10]
	var end: Vector2i = near[30]
	b.set_plan(us, [mid, end] as Array[Vector2i], "hold")
	var passed := [false]
	run(b, 40.0, func() -> bool:
		passed[0] = passed[0] or us.center.distance_to(b.data.cell_center(mid)) < 1.3
		return us.cell == end and us.mode == Squad.Mode.HOLD)
	check(passed[0] and us.cell == end, "план выполнен через промежуточную точку")

	var foe: Squad
	# прикрытие
	b = fresh()
	us = b.add_squad(0, "sword", 14, near[2])
	bows = b.add_squad(0, "archer", 12, near[5])
	bows.escort_id = us.id
	b.order(us, end)
	run(b, 30.0)
	check(b.data.cell_center(bows.cell).distance_to(b.data.cell_center(us.cell)) <= 3.0, "лучники пришли следом за мечниками")

	# пара: пехота закрывает стрелков от охотников и возвращается на место
	var left := {}
	for mode in ["врозь", "пара"]:
		left[mode] = [0, 0, 0]
		for n in 8:
			b = fresh(n)
			us = b.add_squad(0, ["sword", "spear"][n % 2], 14, Vector2i(9, 12))
			bows = b.add_squad(0, "archer", 12, Vector2i(11, 12))
			if mode == "пара":
				bows.escort_id = us.id
			foe = b.add_squad(1, "e_grunt", 14, Vector2i(14, 12))
			foe.plan = "hunt"
			run(b, 30.0, func() -> bool:
				return foe.men.is_empty() or b.count(0) == 0)
			left[mode][0] += bows.men.size()
			left[mode][1] += us.men.size()
			left[mode][2] += foe.men.size()
	print("  осталось стрелков, пехоты, врагов за 8 боёв: врозь %s, парой %s" % [left["врозь"], left["пара"]])
	check(left["пара"][0] >= left["врозь"][0] - 6, "с «Прикрывать» стрелки целы не хуже, чем без него")

	# сами, без приказа: пехота в стороне, стрелки одни
	for with_guard in [true, false]:
		var sum := {}
		for smart in [false, true]:
			sum[smart] = [0, 0, 0, 0]
			for n in 8:
				b = fresh(n)
				b.wits = smart
				us = b.add_squad(0, ["sword", "spear"][n % 2], 14, Vector2i(9, 14 if n < 4 else 12)) if with_guard else null
				bows = b.add_squad(0, "archer", 12, Vector2i(11, 12))
				foe = b.add_squad(1, "e_grunt", 12, Vector2i(15, 12))
				foe.plan = "hunt"
				run(b, 45.0, func() -> bool: return foe.men.is_empty() or b.count(0) == 0)
				sum[smart][0] += bows.men.size()
				sum[smart][1] += us.men.size() if us else 0
				sum[smart][2] += foe.men.size()
				sum[smart][3] += roundi(b.time)
		print("  %s за 8 боёв осталось стрелков, пехоты, врагов, секунд: без самостоятельности %s, с ней %s" % ["с пехотой" if with_guard else "одни", sum[false], sum[true]])
		check(sum[true][0] > sum[false][0] if with_guard else sum[true][2] < sum[false][2], "стрелки сами берегутся (%s)" % ("с пехотой" if with_guard else "одни"))

	# длинные копья держат дальше коротких
	var gap := {}
	for cls: String in ["spear", "pike"]:
		b = fresh(3)
		var sp := b.add_squad(0, cls, 14, Vector2i(10, 12))
		b.add_squad(1, "e_grunt", 14, Vector2i(12, 12))
		run(b, 14.0)
		gap[cls] = [sp.men.size(), b.count(1)]
	check(gap.pike[0] >= gap.spear[0], "за 14 с (свои, враги): короткие %s, длинные %s" % [gap.spear, gap.pike])
	# засада: отряд в лесу невидим, пока враг не подошёл, и бьёт сильнее
	b = fresh()
	var wood := Vector2i(-1, -1)
	var road := Vector2i(-1, -1)
	for c: Vector2i in b.data.woods:
		if b.data.is_free(c) and wood.x < 0:
			for step_ in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var far: Vector2i = c + step_ * 5
				if b.data.is_free(far) and absf(b.data.height_at(b.data.cell_center(far)) - b.data.height_at(b.data.cell_center(c))) < 0.3 and float(b.data.spread(c, {}).get(far, 99.0)) < 20.0:
					wood = c
					road = far
	check(wood.x >= 0, "на острове есть лес для засады")
	us = b.add_squad(0, "sword", 14, wood)
	b.set_plan(us, [wood] as Array[Vector2i], "ambush")
	run(b, 2.0)
	check(us.hid, "отряд спрятался в лесу")
	foe = b.add_squad(1, "e_grunt", 12, road)
	var far_ok := [true]
	run(b, 1.0, func() -> bool:
		far_ok[0] = far_ok[0] and not foe.men.any(func(m: Soldier) -> bool: return m.target != null and m.target.squad == us)
		return not us.ambush)
	check(far_ok[0], "спрятанных враг не замечает")
	run(b, 25.0, func() -> bool:
		if foe.stage != "test":
			b.go(foe, wood + (road - wood) / 5)
		foe.stage = "test"  # чтобы свой ум не увёл к домам
		return not us.ambush)
	check(not us.ambush and us.might_t > 5.0, "засада ударила, когда враг подошёл (%.1f)" % foe.center.distance_to(us.center))

	# общий сигнал: стоят, потом идут разом
	b = fresh()
	var pair := [b.add_squad(0, "sword", 14, Vector2i(8, 12)), b.add_squad(0, "spear", 14, Vector2i(10, 12))]
	b.set_plan(pair[0], [Vector2i(8, 15)] as Array[Vector2i], "signal")
	b.set_plan(pair[1], [Vector2i(4, 12)] as Array[Vector2i], "signal")
	run(b, 6.0)
	check(pair.all(func(q: Squad) -> bool: return q.wait_signal and q.mode == Squad.Mode.HOLD), "до сигнала оба отряда стоят")
	b.give_signal()
	b.tick()
	check(pair.all(func(q: Squad) -> bool: return not q.wait_signal and q.mode == Squad.Mode.MARCH), "по сигналу оба пошли разом")

	# вожак жжёт дом рядом с лучниками: стоят, где приказано, и стреляют
	for told in [true, false]:
		b = fresh(5)
		b.waves = []
		var h := b.houses[0]
		var boss := b.add_squad(1, "b_iron", 1, h.doors[0])
		boss.goal = h
		h.hp = 1e6
		var stand := Vector2i(-1, -1)
		for c: Vector2i in b.data.reachable_from(h.doors[0]):
			var far := b.data.cell_center(c).distance_to(boss.center)
			if far > 4.0 and far < 6.0 and b.data.is_free(c) and not b.wall_between(b.data.cell_center(c), b.data.height_at(b.data.cell_center(c)), boss.center, boss.men[0].y, false):
				stand = c
		var near_bows := b.add_squad(0, "archer", 14, stand)
		if told:
			b.order(near_bows, stand)
			near_bows.firm = true
		var hp0 := boss.men[0].hp
		var gone_from := [false]
		run(b, 6.0, func() -> bool:
			boss.goal = h
			boss.think = 1e9
			gone_from[0] = gone_from[0] or near_bows.cell != stand
			return false)
		var lost := hp0 - (boss.men[0].hp if boss.alive() else 0.0)
		check(not gone_from[0] and lost > 50.0, "лучники %s стоят у вожака, занятого домом, снято %.0f" % ["по приказу" if told else "сами", lost])
	# враг пробегает в двух клетках к лучникам: ближники бросаются на него сами, даже после приказа и у рогатки
	for cls: String in ["sword", "spear", "heavy"]:
		var early := 0
		var back := 0
		for n in 4:
			b = fresh(n + 1)
			b.waves = [{}]
			b.wave_timer = 1e9
			us = b.add_squad(0, cls, 14, Vector2i(9, 12))
			b.add_squad(0, "archer", 12, Vector2i(13, 12))
			foe = b.add_squad(1, "e_grunt", 14, Vector2i(6, 13))
			foe.stage = "test"
			if n % 2 == 1:
				b._raise("barricade", Vector2i(8, 12), 0.0, 1.0)
			b.order(us, Vector2i(9, 11))
			run(b, 1.0)
			b.go(foe, Vector2i(13, 13))
			foe.evade = true
			run(b, 5.0, func() -> bool: return us.fighting)
			early += int(us.fighting)
			run(b, 25.0)
			back += int(us.cell == Vector2i(9, 11) or us.chase_id > 0 or not us.near.is_empty())
		check(early == 4 and back == 4, "%s бьют пробегающих: %d из 4, потом на месте %d из 4" % [cls, early, back])
	# уйти морем: отряд садится в пустую лодку и остаётся жив, новый приказ отменяет посадку
	b = fresh(3)
	b.waves = [{}]
	b.wave_timer = 1e9
	b.add_squad(0, "archer", 10, Vector2i(10, 12))
	var boat := b.send_ship({"model": "ship_m", "squads": [["e_grunt", 4]], "side": 2})
	run(b, 60.0, func() -> bool: return boat.state == Ship.State.STAY)
	for q in b.squads.duplicate():
		for m: Soldier in q.men.duplicate() if q.team == 1 else []:
			b._hurt(m, 1e5, Vector2.ZERO, null)
	run(b, 1.0)
	us = b.add_squad(0, "sword", 14, boat.cell)
	us.hero = {"id": 7}
	check(b.board(us, boat), "лодка у берега принимает отряд")
	run(b, 8.0, func() -> bool: return boat.queue.size() >= 5)
	check(boat.queue.size() >= 5, "садятся по одному")
	b.order(us, boat.cell)
	run(b, 1.0)
	check(boat.queue.is_empty() and us.men.all(func(m: Soldier) -> bool: return not m.aboard) and us.ship == null, "новый приказ снимает с лодки")
	b.board(us, boat)
	run(b, 10.0, func() -> bool: return us.ship != null)
	var later := Battle.new(IslandData.open("island_01"), 1)
	BattleSave.unpack(later, bytes_to_var(var_to_bytes(BattleSave.pack(b))))
	for q: Battle in [b, later]:
		run(q, 25.0)
		check(q.away == [7] and q.count(0) > 5 and q.over == 0, "отряд уплыл живым: %s, на острове %d, итог %d%s" % [q.away, q.count(0), q.over, " и после перезапуска" if q == later else ""])
	print("Провалено: %d" % bad)
	quit(bad)
