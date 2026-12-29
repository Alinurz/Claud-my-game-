class_name Roster
extends RefCounted
## Командиры: имена, особенности, прокачка, артефакты.

const NAMES := ["Яромир", "Велена", "Бажен", "Мстислава", "Ратибор", "Злата", "Всеволод", "Умила", "Твердята", "Любава", "Горислав", "Рогнеда", "Добрыня", "Млада", "Святогор", "Заряна"]
const TRAITS := {
	"tough": ["Стойкость", "Отряд получает на 15% меньше урона"],
	"fast": ["Смекалка", "Способность готова на четверть раньше"],
	"eye": ["Зоркость", "Стрелы ложатся точнее"],
	"strong": ["Сила", "Урон выше на 12%"],
	"drill": ["Выучка", "В отряде на двух бойцов больше"],
	"healer": ["Забота", "Пополнение в доме вдвое быстрее"],
	"swift": ["Лёгкий шаг", "Отряд быстрее на 12%"],
	"brave": ["Отвага", "Боевой дух падает вдвое медленнее"],
}
const RELICS := {
	"horn": ["Рог бури", "Способность перезаряжается на четверть быстрее"],
	"mail": ["Кольчуга", "Здоровье бойцов выше на 20%"],
	"stone": ["Точило", "Урон выше на 15%"],
	"boots": ["Сапоги гонца", "Скорость выше на 15%"],
	"banner": ["Старое знамя", "Пополнение в доме вдвое быстрее"],
	"shield": ["Щит предков", "Чаще отбивает удары и стрелы"],
	"embers": ["Колчан углей", "Стрелы отряда ранят на 30% сильнее"],
	"fang": ["Волчий клык", "Шестеро убитых: один боец вернулся"],
	"hammer": ["Громовой молот", "Каждый седьмой удар подбрасывает врага"],
	"cloak": ["Плащ тумана", "Стрелы ранят отряд вдвое слабее"],
	"drum": ["Боевой барабан", "Отряд никогда не бежит"],
	"phoenix": ["Перо жар-птицы", "Раз за бой поднимает пятерых павших"],
	"lantern": ["Фонарь смотрителя", "Ночь, туман и дождь не мешают стрелять"],
	"ram": ["Таранный венец", "Способность бьёт на 40% сильнее"],
	"anchor": ["Якорь", "Отряд нельзя отбросить, здоровье выше на 10%"],
}
## Ветви прокачки: название, значок, цены ступеней, что даёт ступень.
const TRACKS := {
	"level": ["Ряды", "recruit", [8, 14, 22], "Больше бойцов, все крепче и сильнее"],
	"weapon": ["Оружие", "sword", [6, 10, 16], "Урон выше на 10%"],
	"armor": ["Доспех", "wall", [6, 10, 16], "Здоровье выше на 10%, чаще отбивают удары"],
	"skill": ["Мастерство", "star", [5, 9, 14], "Способность готова на 12% раньше"],
}


static func hero(id: int, cls: String, rng: RandomNumberGenerator) -> Dictionary:
	var keys := TRAITS.keys()
	if not cls in ["archer", "crossbow"]:
		keys.erase("eye")
	return {"id": id, "name": NAMES[id % NAMES.size()], "cls": cls, "trait": keys[rng.randi() % keys.size()], "level": 0, "weapon": 0, "armor": 0, "skill": 0, "relic": ""}


static func step(h: Dictionary, track: String) -> int:
	return int(h.get(track, 0))


## Боевые числа отряда при такой прокачке: для карточки «было и станет».
static func stats(h: Dictionary) -> Dictionary:
	var s := Squad.new()
	var lv := step(h, "level")
	s.setup(h.cls, UnitTypes.LEVEL_POWER[lv])
	apply(s, h)
	return {"men": UnitTypes.squad_size(h.cls, lv) + (2 if h.get("trait", "") == "drill" else 0), "hp": s.hp, "dmg": s.dmg, "block": s.block * 100.0, "speed": s.speed,
		"cooldown": float(UnitTypes.T[h.cls].cooldown) * s.cool_k}


## Переносит особенность, прокачку и артефакт командира на отряд.
static func apply(s: Squad, h: Dictionary) -> void:
	s.relic = h.get("relic", "")
	s.dmg *= 1.0 + 0.1 * step(h, "weapon")
	s.hp *= 1.0 + 0.1 * step(h, "armor")
	s.block = minf(0.8, s.block + 0.04 * step(h, "armor"))
	# выучка, особенность и рог складываются, но короче 60% способность не перезаряжается
	s.cool_k = maxf(0.7, (1.0 - 0.12 * step(h, "skill")) * (0.75 if h.get("trait", "") == "fast" else 1.0) * (0.75 if s.relic == "horn" else 1.0))
	match h.get("trait", ""):
		"strong": s.dmg *= 1.12
		"healer": s.regen *= 2.0
		"swift": s.speed *= 1.12
		"brave": s.steady = 0.5
	match s.relic:
		"mail": s.hp *= 1.2
		"stone": s.dmg *= 1.15
		"boots": s.speed *= 1.15
		"banner": s.regen *= 2.0
		"anchor": s.hp *= 1.1
		"shield":
			s.block = minf(0.8, s.block + 0.14)
			s.block_arrow = minf(0.92, s.block_arrow + 0.14)
	for m in s.men:
		m.hp = s.hp
