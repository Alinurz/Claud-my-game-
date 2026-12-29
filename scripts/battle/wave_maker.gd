class_name WaveMaker
extends RefCounted
## Составляет волны под уровень сложности (1 - первый остров, дальше растёт).

const MODEL := [["ship_s", 10], ["ship_m", 18], ["ship_l", 30]]


static func make(difficulty: float, seed_value: int, count := -1, boss := "") -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var n := count if count > 0 else clampi(3 + int(difficulty / 2.0), 3, 7)
	var out: Array = []
	for i in n:
		out.append(one(difficulty, i, r, i == n - 1 and count < 0))
	if boss != "":
		# вожак приходит последним кораблём со свитой
		var guard := "e_leaper" if boss == "b_sigga" else "e_shield"
		out[-1].ships = out[-1].ships.slice(0, 2)
		out[-1].ships.append({"model": "ship_l", "squads": [[boss, 1], [guard, clampi(3 + int(difficulty * 0.6), 5, 11)]], "side": r.randi_range(0, 7)})
		out[-1].boss = boss
	return out


## Последний бой похода: восемь волн со всех сторон, три вожака, в конце всё сразу.
static func invasion(difficulty: float, seed_value: int) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var k := difficulty / 9.0  # на «Обычном» примерно 1,15
	var men := func(n: int) -> int: return clampi(roundi(n * k), 3, 16)
	var few := func(n: int) -> int: return clampi(roundi(n * k), 1, 4)
	var plan := [
		[["e_grunt", 10], ["e_grunt", 10], ["e_runner", 8]],
		[["e_shield", 9], ["e_grunt", 12], ["e_bow", 8], ["e_leaper", 5]],
		[["b_sigga", 0], ["e_leaper", 6], ["e_runner", 10], ["e_grunt", 10]],
		[["e_giant", -1], ["e_shield", 10], ["e_bow", 9], ["e_brute", -2]],
		[["b_iron", 0], ["e_shield", 12], ["e_grunt", 12], ["e_hurler", -2]],
		[["e_jarl", -2], ["e_runner", 12], ["e_leaper", 7], ["e_grunt", 14], ["e_bow", 8]],
		[["b_frost", 0], ["e_shield", 12], ["e_giant", -1], ["e_bow", 10]],
		[["e_jarl", -2], ["e_giant", -2], ["e_brute", -2], ["e_leaper", 8], ["e_shield", 12], ["e_grunt", 14], ["e_runner", 12]],
	]
	var out: Array = []
	for w: Array in plan:
		var ships: Array = []
		var turn := r.randi_range(0, 7)
		var boss := ""
		for i in w.size():
			var cls: String = w[i][0]
			var n: int = 1 if w[i][1] == 0 else few.call(-w[i][1]) if w[i][1] < 0 else men.call(w[i][1])
			var squads: Array = [[cls, n]]
			if w[i][1] == 0:
				boss = cls
				squads.append(["e_shield", men.call(6)])
			# корабли расходятся по всему берегу
			ships.append({"model": "ship_l" if n > 14 or w[i][1] == 0 else "ship_m" if n > 8 or w[i][1] < 0 else "ship_s", "squads": squads, "side": (turn + i * 8 / w.size()) % 8})
		var wave := {"ships": ships, "pause": 46.0}
		if boss != "":
			wave.boss = boss
		out.append(wave)
	return out


static func one(difficulty: float, i: int, r: RandomNumberGenerator, last := false) -> Dictionary:
	var budget := (9.0 + difficulty * 3.6) * (1.0 + i * 0.22)
	var pool: Array = ["e_grunt", "e_grunt"]
	if difficulty >= 1.5 or i >= 2:
		pool.append("e_runner")
	if difficulty >= 2.0 or i >= 1:
		pool.append("e_bow")
	if difficulty >= 3.0:
		pool.append_array(["e_shield", "e_shield"])
	var ships: Array = []
	var number := clampi(1 + int(budget / 17.0) + (1 if r.randf() < 0.35 and i > 0 else 0), 1, 5)
	if difficulty >= 4.0 and i % 3 == 2:
		ships.append({"model": "ship_m", "squads": [["e_brute", clampi(int(difficulty / 4.0), 1, 4)]], "side": r.randi_range(0, 7)})
		budget -= 13.0
	if difficulty >= 3.0 and last:
		# последнюю волну ведёт ярл со свитой
		ships.append({"model": "ship_l", "squads": [["e_jarl", 1 if difficulty < 9.0 else 2], ["e_shield" if difficulty >= 5.0 else "e_grunt", 8]], "side": r.randi_range(0, 7)})
		budget -= 14.0
	if difficulty >= 4.5 and i > 0 and i % 3 == 0:
		ships.append({"model": "ship_s", "squads": [["e_hurler", clampi(int(difficulty / 3.0), 1, 4)]], "side": r.randi_range(0, 7)})
		budget -= 11.0
	if difficulty >= 2.5 and i % 3 == 1 or difficulty >= 6.0 and i % 2 == 1:
		ships.append({"model": "ship_s", "squads": [["e_leaper", clampi(3 + int(difficulty * 0.5), 4, 9)]], "side": r.randi_range(0, 7)})
		budget -= 13.0
	if difficulty >= 4.0 and i > 0 and i % 4 == 3:
		ships.append({"model": "ship_m", "squads": [["e_giant", clampi(int(difficulty / 5.0), 1, 3)]], "side": r.randi_range(0, 7)})
		budget -= 18.0
	budget = maxf(budget, 10.0)
	for k in number:
		var cls: String = pool[r.randi() % pool.size()]
		var men := clampi(roundi(budget / number / float(UnitTypes.T[cls].cost)), 4, 20)
		var squads: Array = [[cls, men]]
		if men > 14:
			var second: String = pool[r.randi() % pool.size()]
			squads = [[cls, men / 2], [second, men - men / 2]]
		var model := "ship_s" if men <= 10 else ("ship_m" if men <= 16 else "ship_l")
		ships.append({"model": model, "squads": squads, "side": r.randi_range(0, 7)})
	return {"ships": ships, "pause": 34.0 + number * 3.0}
