class_name UnitTypes
extends RefCounted
## Таблица баланса. Расстояния в игровых единицах (клетка = 2), время в секундах.
## block - шанс отбить удар спереди, block_arrow - стрелу; mass - стойкость к отбрасыванию.

const T := {
	"sword": {title = "Мечники", hp = 12.0, speed = 1.55, dmg = 3.0, reach = 0.5, cd = 1.1, block = 0.4, block_arrow = 0.75, mass = 1.2, range = 0.0, style = 0, size = 1.0,
		ability = "wall", cooldown = 24.0, note = "Держат стрелы и проход. Уступают копьям."},
	"spear": {title = "Копейщики", hp = 10.0, speed = 1.5, dmg = 4.0, reach = 0.95, cd = 1.45, block = 0.12, block_arrow = 0.25, mass = 1.0, range = 0.0, style = 1, size = 1.0,
		ability = "charge", cooldown = 22.0, note = "Бьют первыми, сильны на месте. Боятся стрел."},
	"archer": {title = "Лучники", hp = 7.0, speed = 1.65, dmg = 3.2, reach = 0.42, cd = 2.4, block = 0.0, block_arrow = 0.0, mass = 0.8, range = 7.5, style = 2, size = 1.0,
		ability = "volley", cooldown = 26.0, note = "Стреляют дальше с высоты. Беспомощны вблизи."},
	"heavy": {title = "Латники", hp = 21.0, speed = 1.1, dmg = 5.5, reach = 0.62, cd = 1.75, block = 0.2, block_arrow = 0.5, mass = 2.4, range = 0.0, style = 3, size = 1.08, sweep = 2,
		ability = "slam", cooldown = 26.0, note = "Стена из стали. Медленные."},
	"crossbow": {title = "Арбалетчики", hp = 8.0, speed = 1.5, dmg = 6.5, reach = 0.42, cd = 4.2, block = 0.0, block_arrow = 0.1, mass = 0.9, range = 6.5, style = 4, size = 1.0, pierce = true,
		ability = "volley", cooldown = 28.0, note = "Пробивают щиты. Долго перезаряжают."},
	"berserk": {title = "Берсерки", hp = 11.0, speed = 1.9, dmg = 3.3, reach = 0.46, cd = 0.7, block = 0.0, block_arrow = 0.0, mass = 1.1, range = 0.0, style = 5, size = 1.0,
		ability = "rage", cooldown = 24.0, note = "Рвут строй. Гибнут под стрелами."},
	"cavalry": {title = "Всадники", hp = 17.0, speed = 2.9, dmg = 4.6, reach = 0.8, cd = 1.3, block = 0.15, block_arrow = 0.3, mass = 3.0, range = 0.0, style = 1, size = 1.0, mounted = true,
		ability = "charge", cooldown = 20.0, note = "Быстрый резерв. Боятся копий."},
	"e_grunt": {title = "Налётчики", hp = 8.0, speed = 1.35, dmg = 2.5, reach = 0.48, cd = 1.25, block = 0.18, block_arrow = 0.4, mass = 1.0, range = 0.0, style = 0, size = 1.0, cost = 1.0},
	"e_shield": {title = "Щитоносцы", hp = 12.0, speed = 1.15, dmg = 2.4, reach = 0.46, cd = 1.35, block = 0.45, block_arrow = 0.88, mass = 1.6, range = 0.0, style = 0, size = 1.03, cost = 1.6},
	"e_bow": {title = "Стрелки", hp = 6.0, speed = 1.4, dmg = 2.5, reach = 0.4, cd = 2.9, block = 0.0, block_arrow = 0.0, mass = 0.8, range = 6.3, style = 2, size = 1.0, cost = 1.5},
	"e_runner": {title = "Головорезы", hp = 6.0, speed = 2.25, dmg = 2.3, reach = 0.44, cd = 0.75, block = 0.0, block_arrow = 0.0, mass = 0.8, range = 0.0, style = 5, size = 0.96, cost = 1.3},
	"e_brute": {title = "Громила", hp = 64.0, speed = 0.95, dmg = 9.0, reach = 0.95, cd = 2.2, block = 0.0, block_arrow = 0.35, mass = 7.0, range = 0.0, style = 3, size = 1.45, sweep = 3, cost = 9.0},
}
const ABILITIES := {
	"wall": {title = "Стена щитов", aim = false}, "charge": {title = "Натиск", aim = true, reach = 7.0},
	"volley": {title = "Залп", aim = true, reach = 9.5}, "slam": {title = "Удар оземь", aim = false}, "rage": {title = "Ярость", aim = false},
}
const PLAYER := ["sword", "spear", "archer", "heavy", "crossbow", "berserk", "cavalry"]
## Числа бойцов по уровням отряда.
const SIZES := [12, 14, 16, 20]
const LEVEL_POWER := [1.0, 1.1, 1.22, 1.36]


static func squad_size(cls: String, level: int) -> int:
	var n: int = SIZES[clampi(level, 0, 3)]
	return int(n * 0.6) if T[cls].get("mounted", false) else n
