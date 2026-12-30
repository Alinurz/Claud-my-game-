class_name Arena
extends RefCounted
## Бои для просмотра: два войска на одном острове, без кораблей и волн. Отряды решают сами.

const ISLAND := "isle_26"
## название, свои [класс, число], враги, опыт своих (0-3), узкий проход, сила врагов (подобрана так, чтобы исход был не решён)
const LIST := [
	["10 на 10", [["sword", 10]], [["e_grunt", 10]], 0, false, 1.53],
	["20 на 20", [["sword", 12], ["archer", 8]], [["e_grunt", 13], ["e_bow", 7]], 1, false, 1.68],
	["50 на 50", [["sword", 14], ["spear", 12], ["heavy", 12], ["archer", 12]], [["e_grunt", 13], ["e_grunt", 13], ["e_shield", 12], ["e_bow", 12]], 1, false, 2.03],
	["100 на 100", [["sword", 16], ["sword", 16], ["spear", 16], ["heavy", 16], ["archer", 16], ["archer", 14], ["crossbow", 6]], [["e_grunt", 16], ["e_grunt", 16], ["e_grunt", 16], ["e_shield", 14], ["e_shield", 14], ["e_runner", 12], ["e_bow", 12]], 1, false, 1.7],
	["15 ветеранов против 60", [["veteran", 15]], [["e_grunt", 15], ["e_grunt", 15], ["e_grunt", 15], ["e_grunt", 15]], 3, false, 1.56],
	["50 против 150", [["sword", 14], ["heavy", 14], ["spear", 12], ["archer", 10]], [["e_grunt", 16], ["e_grunt", 16], ["e_grunt", 16], ["e_grunt", 16], ["e_grunt", 16], ["e_shield", 14], ["e_shield", 14], ["e_runner", 14], ["e_bow", 14], ["e_bow", 14]], 2, false, 1.07],
	["Пехота против копий", [["spear", 14], ["pike", 14]], [["e_grunt", 16], ["e_grunt", 16], ["e_shield", 14]], 1, false, 1.23],
	["Всадники против щитов", [["cavalry", 10], ["cavalry", 10]], [["e_shield", 14], ["e_shield", 14]], 1, false, 1.16],
	["Великаны против строя", [["spear", 14], ["heavy", 14], ["archer", 14]], [["e_brute", 1], ["e_brute", 1], ["e_brute", 1], ["e_giant", 1]], 1, false, 1.72],
	["Узкий проход: 14 против 60", [["spear", 14], ["archer", 12]], [["e_grunt", 15], ["e_grunt", 15], ["e_grunt", 15], ["e_grunt", 15]], 2, true, 1.02],
]


static var tune := 0.0  ## сила врагов для подбора равных боёв (tests/arena_tune.gd)


## Самая большая ровная площадка острова.
static func field(d: IslandData) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	var seen := {}
	for r in d.rows:
		for c in d.cols:
			var k := Vector2i(c, r)
			if seen.has(k) or not d.is_free(k):
				continue
			seen[k] = true
			var part: Array[Vector2i] = [k]
			var i := 0
			while i < part.size():
				for n: Vector2i in d.neighbours(part[i]):
					if not seen.has(n) and d.level(n) == d.level(k):
						seen[n] = true
						part.append(n)
				i += 1
			if part.size() > best.size():
				best = part
	return best


## Ставит войска по краям площадки. Свои ближе к домам.
static func fill(b: Battle, n: int) -> void:
	var kind: Array = LIST[n]
	var cells := field(b.data)
	var a := cells[0]
	var z := cells[0]
	var far := -1.0
	for p in cells:
		for q in cells:
			var w := minf(b.data.cell_center(p).distance_to(b.data.cell_center(q)), 13.0)
			if w > far:
				far = w
				a = p
				z = q
	if _homes(b, a) > _homes(b, z):
		var t := a
		a = z
		z = t
	if kind[4]:  # свои стоят на верху подъёма, враг идёт снизу
		for l: Dictionary in b.data.links:
			if l.low in cells and b.data.is_free(l.high):
				a = l.high
				z = l.low
				for q in cells:
					if absf(b.data.cell_center(q).distance_to(b.data.cell_center(l.low)) - 9.0) < absf(b.data.cell_center(z).distance_to(b.data.cell_center(l.low)) - 9.0):
						z = q
				break
		cells.append_array(b.data._steps(a, 2.5).keys().filter(func(c: Vector2i) -> bool: return b.data.level(c) == b.data.level(a)))
	b.self_rule = true
	b.arena = true
	for team in 2:
		var at := b.data.cell_center(a if team == 0 else z)
		var foe := b.data.cell_center(z if team == 0 else a)
		var free := cells.filter(func(c: Vector2i) -> bool: return not kind[4] or team == 1 or b.data.level(c) == b.data.level(a))
		free.sort_custom(func(x: Vector2i, y: Vector2i) -> bool: return b.data.cell_center(x).distance_to(at) < b.data.cell_center(y).distance_to(at))
		for q: Array in kind[1 + team]:
			var s := b.add_squad(team, q[0], q[1], free.pop_front(), UnitTypes.LEVEL_POWER[kind[3]] if team == 0 else (tune if tune > 0.0 else float(kind[5])))
			s.steady = 0.45  # бьются до последнего, а не бегут после первых потерь
			s.face = atan2(foe.x - s.anchor.x, foe.y - s.anchor.y)
			for m in s.men:
				m.yaw = s.face
			s.wave_no = 1


static func _homes(b: Battle, c: Vector2i) -> float:
	var d := INF
	for h in b.houses:
		d = minf(d, h.pos.distance_to(b.data.cell_center(c)))
	return d
