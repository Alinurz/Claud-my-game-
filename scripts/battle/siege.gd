class_name Siege
extends RefCounted
## Регуляторы бесконечной осады: что можно подкрутить под себя, в том числе посреди боя.

const TEAM := ["sword", "spear", "archer", "sword", "heavy", "archer", "pike", "crossbow"]
const SKY := ["any", "clear", "sunset", "fog", "rain", "night", "turn"]
const SKY_TITLE := ["Случайная", "Ясно", "Закат", "Туман", "Дождь", "Ночь", "Меняется"]
## Кто может защищать остров и кто нападать: [класс, шаг, предел, название]. Мелких врагов считают пятёрками, вожак один.
const OWN := ["sword", "spear", "pike", "archer", "crossbow", "heavy", "berserk", "cavalry", "engineer", "veteran"]
const FOES := [
	["e_grunt", 5, 60, "Налётчики"], ["e_shield", 5, 60, "Щитоносцы"], ["e_bow", 5, 40, "Стрелки"], ["e_runner", 5, 60, "Головорезы"],
	["e_leaper", 3, 30, "Прыгуны"], ["e_brute", 1, 10, "Громилы"], ["e_hurler", 1, 8, "Великаны-лучники"], ["e_giant", 1, 6, "Белые исполины"],
	["e_jarl", 1, 3, "Ярлы"], ["b_iron", 1, 1, "Железный Лоб"], ["b_frost", 1, 1, "Матерь Льдов"], ["b_sigga", 1, 1, "Рыжая Сигга"],
]
const MOST_OWN := 8            ## отрядов на острове
const MOST_FOES := 120         ## врагов в одной волне, выбранной вручную
## key, название, от, до, шаг, обычное значение, как подписать
const KNOBS := [
	["sky", "Погода", 0, 6, 1, 0, "sky"],
	["men", "Бойцов в отряде", 4, 24, 1, 14, "n"],
	["foes", "Врагов в волне", 25, 300, 25, 100, "%"],
	["might", "Сила врагов", 50, 200, 10, 100, "%"],
	["sail", "Скорость кораблей", 50, 300, 25, 100, "%"],
	["pause", "Пауза между волнами", 0, 200, 20, 100, "%"],
	["long", "Длительность стычек", 50, 300, 25, 100, "%"],
]


static func fresh() -> Dictionary:
	var out := {}
	for k: Array in KNOBS:
		out[k[0]] = k[5]
	out.mine = count(TEAM.slice(0, 6))   # сколько отрядов каждого вида
	out.them = {}                        # сколько врагов каждого вида в волне; пусто: волны составляет игра
	return out


static func count(list: Array) -> Dictionary:
	var out := {}
	for cls: String in list:
		out[cls] = int(out.get(cls, 0)) + 1
	return out


static func sum(d: Dictionary) -> int:
	return d.values().reduce(func(a: int, x: Variant) -> int: return a + int(x), 0)


## Состав списком, сначала привычный порядок отрядов, потом остальные виды.
static func team(d: Dictionary) -> Array:
	var left: Dictionary = d.mine.duplicate()
	var out: Array = []
	for cls: String in TEAM + OWN + OWN + OWN + OWN + OWN + OWN + OWN + OWN:
		if int(left.get(cls, 0)) > 0:
			left[cls] = int(left[cls]) - 1
			out.append(cls)
	return out


## Из настроек: чего нет или что вышло за пределы, заменяется обычным.
static func clean(d: Dictionary) -> Dictionary:
	var out := fresh()
	for k: Array in KNOBS:
		if d.has(k[0]):
			out[k[0]] = clampi(int(d[k[0]]), k[2], k[3])
	if d.has("own") and not d.has("mine"):   # настройки до 0.9: было только число отрядов
		out.mine = count(TEAM.slice(0, clampi(int(d.own), 1, MOST_OWN)))
	if d.get("mine") is Dictionary:
		var mine := {}
		for cls: String in OWN:
			var n := clampi(int(d.mine.get(cls, 0)), 0, MOST_OWN - sum(mine))
			if n > 0:
				mine[cls] = n
		if not mine.is_empty():
			out.mine = mine
	if d.get("them") is Dictionary:
		for f: Array in FOES:
			var n := mini(clampi(int(d.them.get(f[0], 0)), 0, f[2]), MOST_FOES - sum(out.them))
			if n > 0:
				out.them[f[0]] = n
	return out


## Правила отличаются от обычных: такая осада не идёт в рекорд. Погода не считается.
static func tuned(d: Dictionary) -> bool:
	return not d.them.is_empty() or team(d) != team(fresh()) or KNOBS.any(func(k: Array) -> bool: return k[0] != "sky" and int(d[k[0]]) != k[5])


static func text(k: Array, v: int) -> String:
	return SKY_TITLE[v] if k[6] == "sky" else "%d%%" % v if k[6] == "%" else str(v)


static func apply(b: Battle, d: Dictionary) -> void:
	b.swarm = d.foes / 100.0
	b.might = d.might / 100.0
	b.sail = d.sail / 100.0
	b.rest = d.pause / 100.0
	b.grit = Battle.GRIT * 100.0 / d.long
