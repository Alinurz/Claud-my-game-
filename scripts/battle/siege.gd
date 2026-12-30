class_name Siege
extends RefCounted
## Регуляторы бесконечной осады: что можно подкрутить под себя, в том числе посреди боя.

const TEAM := ["sword", "spear", "archer", "sword", "heavy", "archer", "pike", "crossbow"]
const SKY := ["any", "clear", "sunset", "fog", "rain", "night", "turn"]
const SKY_TITLE := ["Случайная", "Ясно", "Закат", "Туман", "Дождь", "Ночь", "Меняется"]
## key, название, от, до, шаг, обычное значение, как подписать
const KNOBS := [
	["sky", "Погода", 0, 6, 1, 0, "sky"],
	["own", "Своих отрядов", 1, 8, 1, 6, "n"],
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
	return out


## Из настроек: чего нет или что вышло за пределы, заменяется обычным.
static func clean(d: Dictionary) -> Dictionary:
	var out := fresh()
	for k: Array in KNOBS:
		if d.has(k[0]):
			out[k[0]] = clampi(int(d[k[0]]), k[2], k[3])
	return out


## Правила отличаются от обычных: такая осада не идёт в рекорд. Погода не считается.
static func tuned(d: Dictionary) -> bool:
	return KNOBS.any(func(k: Array) -> bool: return k[0] != "sky" and int(d[k[0]]) != k[5])


static func text(k: Array, v: int) -> String:
	return SKY_TITLE[v] if k[6] == "sky" else "%d%%" % v if k[6] == "%" else str(v)


static func apply(b: Battle, d: Dictionary) -> void:
	b.swarm = d.foes / 100.0
	b.might = d.might / 100.0
	b.sail = d.sail / 100.0
	b.rest = d.pause / 100.0
	b.grit = Battle.GRIT * 100.0 / d.long
