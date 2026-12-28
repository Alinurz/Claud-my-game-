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
