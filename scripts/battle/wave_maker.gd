class_name WaveMaker
extends RefCounted
## Составляет волны под уровень сложности (1 - первый остров, дальше растёт).
## force - доля от полной силы: на остров берут от трёх отрядов до восьми, волны под стать.

const MIGHT := 1.1               ## враги крепче и бьют сильнее на десятую: вместе это пятая часть силы
const RANK := [1.0, 1.12, 1.25]  ## новички, бывалые, ветераны
const MODEL := [["ship_s", 10], ["ship_m", 18], ["ship_l", 30]]


static func make(difficulty: float, seed_value: int, count := -1, boss := "", force := 1.0) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var n := count if count > 0 else clampi(4 + int(difficulty / 4.0), 4, 6)
	var out: Array = []
	var deck: Array = []
	for i in n:
		out.append(one(difficulty, i, r, i == n - 1 and count < 0, force))
		out[-1].plan = "front" if i == 0 else _draw(deck, r)
		if out[-1].plan == "flank" and out[-1].ships.size() < 2:  # для обхода нужны двое
			var sh: Dictionary = out[-1].ships[0]
			var men: int = sh.squads[0][1]
			if men >= 8:
				sh.squads[0][1] = men - men / 2
				out[-1].ships.append({"model": "ship_s", "squads": [[sh.squads[0][0], men / 2]], "side": sh.side})
	if boss != "":
		# вожак приходит последним кораблём со свитой
		var guard := "e_leaper" if boss == "b_sigga" else "e_shield"
		out[-1].ships = out[-1].ships.slice(0, 2)
		out[-1].ships.append({"model": "ship_l", "squads": [[boss, 1], [guard, clampi(roundi((3 + difficulty * 0.6) * force), 4, 11)]], "side": r.randi_range(0, 7)})
		out[-1].boss = boss
	for i in n:
		_season(out[i], difficulty, float(i + 1) / n)
	return out


## Замыслы не повторяются, пока не показаны все.
static func _draw(deck: Array, r: RandomNumberGenerator) -> String:
	if deck.is_empty():
		deck.append_array(["flank", "burn", "hunt", "front"])
	return deck.pop_at(r.randi() % mini(3, deck.size()))


## Опыт врага: к концу боя и похода приходят бывалые и ветераны.
static func _season(w: Dictionary, difficulty: float, part: float) -> void:
	var rank := clampi(int((difficulty - 2.0) / 5.0 + part * 1.2), 0, 2) if difficulty >= 2.5 else 0
	for s: Dictionary in w.ships:
		s.rank = rank
		s.power = MIGHT * float(RANK[rank])
		if w.has("boss") and String(s.squads[0][0]).begins_with("b_"):  # вожак растёт с походом плавно
			s.power = clampf(0.74 + difficulty * 0.06, 0.8, 1.35)


## Волна из того, что выбрал игрок: them[класс] = сколько. Числа точные, корабли и берег подбирает игра.
static func chosen(them: Dictionary, r: RandomNumberGenerator) -> Dictionary:
	var ships: Array = []
	for cls: String in them:
		var n := int(them[cls])
		var big := float(UnitTypes.T[cls].cost) >= 6.0
		var fit := 1 if cls.begins_with("b_") else 4 if big else 20
		while n > 0:
			var men := mini(n, fit)
			n -= men
			ships.append({"model": "ship_l" if men > 16 or cls.begins_with("b_") else "ship_m" if men > 10 or big else "ship_s", "squads": [[cls, men]], "side": r.randi_range(0, 7)})
	# вожаки первыми, их видно сразу
	ships.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return UnitTypes.T[a.squads[0][0]].cost > UnitTypes.T[b.squads[0][0]].cost)
	return {"ships": ships, "exact": true, "plan": ["front", "burn", "hunt", "flank"][r.randi() % 4], "pause": clampf(33.0 + ships.size() * 3.0, 30.0, 60.0)}


static func one(difficulty: float, i: int, r: RandomNumberGenerator, last := false, force := 1.0) -> Dictionary:
	var budget := (9.0 + difficulty * 3.6) * (1.0 + i * 0.22) * force
	var pool: Array = ["e_grunt", "e_grunt"]
	if difficulty >= 1.5 or i >= 2:
		pool.append("e_runner")
	if difficulty >= 2.0 or i >= 1:
		pool.append("e_bow")
	if difficulty >= 3.0:
		pool.append_array(["e_shield", "e_shield"])
	var ships: Array = []
	var number := clampi(1 + int(budget / 17.0) + (1 if r.randf() < 0.35 and i > 0 else 0), 1, 5)
	if difficulty >= 4.0 and i % 3 == 2 and budget > 20.0:
		ships.append({"model": "ship_m", "squads": [["e_brute", clampi(int(difficulty / 4.0), 1, 4)]], "side": r.randi_range(0, 7)})
		budget -= 13.0
	if difficulty >= 3.0 and last:
		# последнюю волну ведёт ярл со свитой
		ships.append({"model": "ship_l", "squads": [["e_jarl", 1 if difficulty < 9.0 else 2], ["e_shield" if difficulty >= 5.0 else "e_grunt", roundi(8 * force)]], "side": r.randi_range(0, 7)})
		budget -= 14.0
	if difficulty >= 4.5 and i > 0 and i % 3 == 0 and budget > 18.0:
		ships.append({"model": "ship_s", "squads": [["e_hurler", clampi(int(difficulty / 3.0), 1, 4)]], "side": r.randi_range(0, 7)})
		budget -= 11.0
	if (difficulty >= 2.5 and i % 3 == 1 or difficulty >= 6.0 and i % 2 == 1) and budget > 18.0:
		ships.append({"model": "ship_s", "squads": [["e_leaper", clampi(3 + int(difficulty * 0.5), 4, 9)]], "side": r.randi_range(0, 7)})
		budget -= 13.0
	if difficulty >= 4.0 and i > 0 and i % 4 == 3 and budget > 26.0:
		ships.append({"model": "ship_m", "squads": [["e_giant", clampi(int(difficulty / 5.0), 1, 3)]], "side": r.randi_range(0, 7)})
		budget -= 18.0
	budget = maxf(budget, 10.0 * force)
	for k in number:
		var cls: String = pool[r.randi() % pool.size()]
		var men := clampi(roundi(budget / number / float(UnitTypes.T[cls].cost)), 4, 20)
		var squads: Array = [[cls, men]]
		if men > 14:
			var second: String = pool[r.randi() % pool.size()]
			squads = [[cls, men / 2], [second, men - men / 2]]
		var model := "ship_s" if men <= 10 else ("ship_m" if men <= 16 else "ship_l")
		ships.append({"model": model, "squads": squads, "side": r.randi_range(0, 7)})
	return {"ships": ships, "pause": clampf(33.0 + number * 3.0, 30.0, 45.0)}
