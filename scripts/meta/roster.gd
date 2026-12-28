class_name Roster
extends RefCounted
## Командиры: имена, особенности, снаряжение.

const NAMES := ["Яромир", "Велена", "Бажен", "Мстислава", "Ратибор", "Злата", "Всеволод", "Умила", "Твердята", "Любава", "Горислав", "Рогнеда", "Добрыня", "Млада", "Святогор", "Заряна"]
const TRAITS := {
	"tough": ["Стойкость", "Отряд получает на 15% меньше урона"],
	"fast": ["Смекалка", "Способность готова на четверть раньше"],
	"eye": ["Зоркость", "Стрелы ложатся точнее"],
	"strong": ["Сила", "Урон выше на 12%"],
	"drill": ["Выучка", "В отряде на двух бойцов больше"],
	"healer": ["Забота", "Пополнение у домов вдвое быстрее"],
	"swift": ["Лёгкий шаг", "Отряд быстрее на 12%"],
}
const RELICS := {
	"horn": ["Рог бури", "Способность перезаряжается быстрее"],
	"mail": ["Кольчуга", "Здоровье бойцов выше на 20%"],
	"stone": ["Точило", "Урон выше на 15%"],
	"boots": ["Сапоги гонца", "Скорость выше на 15%"],
	"banner": ["Старое знамя", "Пополнение вдвое быстрее"],
	"shield": ["Щит предков", "Чаще отбивает удары"],
}
const LEVEL_COST := [8, 14, 22]


static func hero(id: int, cls: String, rng: RandomNumberGenerator) -> Dictionary:
	var keys := TRAITS.keys()
	if not cls in ["archer", "crossbow"]:
		keys.erase("eye")
	return {"id": id, "name": NAMES[id % NAMES.size()], "cls": cls, "trait": keys[rng.randi() % keys.size()], "level": 0, "relic": ""}


## Переносит особенность и снаряжение командира на отряд.
static func apply(s: Squad, h: Dictionary) -> void:
	match h.get("trait", ""):
		"strong": s.dmg *= 1.12
		"healer": s.regen *= 2.0
		"swift": s.speed *= 1.12
	match h.get("relic", ""):
		"mail": s.hp *= 1.2
		"stone": s.dmg *= 1.15
		"boots": s.speed *= 1.15
		"banner": s.regen *= 2.0
		"shield":
			s.block = minf(0.8, s.block + 0.14)
			s.block_arrow = minf(0.92, s.block_arrow + 0.14)
	for m in s.men:
		m.hp = s.hp
