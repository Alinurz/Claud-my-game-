class_name UnitTypes
extends RefCounted
## Таблица баланса. Расстояния в игровых единицах (клетка = 2), время в секундах.
## block - шанс отбить удар спереди, block_arrow - стрелу; mass - стойкость к отбрасыванию.

## Во сколько раз нарисованный воин крупнее модели. Великаны и так велики, их растим меньше.
static func body(cls: String) -> float:
	return T[cls].size * (1.15 if T[cls].size < 1.25 else 1.07)


const T := {
	"sword": {title = "Мечники", hp = 12.0, speed = 1.55, dmg = 3.0, reach = 0.5, cd = 1.1, block = 0.4, block_arrow = 0.75, mass = 1.2, range = 0.0, style = 0, size = 1.0,
		ability = "wall", cooldown = 34.0, note = "Держат стрелы и проход. Уступают копьям."},
	"spear": {title = "Копейщики", hp = 11.0, speed = 1.5, dmg = 4.0, reach = 0.95, cd = 1.45, block = 0.12, block_arrow = 0.25, mass = 1.0, range = 0.0, style = 1, size = 1.0,
		ability = "charge", cooldown = 34.0, note = "Короткое копьё: и держат врага, и дерутся вплотную. Толпа прорывает, бока открыты."},
	"pike": {title = "Длинные копья", hp = 10.0, speed = 1.3, dmg = 4.6, reach = 1.3, cd = 1.9, block = 0.05, block_arrow = 0.12, mass = 1.1, range = 0.0, style = 1, size = 1.0,
		ability = "wall", cooldown = 34.0, note = "Держат врага дальше и дольше всех. Вплотную почти не бьют, медленно поворачиваются."},
	"archer": {title = "Лучники", hp = 7.0, speed = 1.65, dmg = 3.2, reach = 0.42, cd = 2.4, block = 0.0, block_arrow = 0.0, mass = 0.8, range = 7.5, style = 2, size = 1.0,
		ability = "volley", cooldown = 34.0, note = "Стреляют дальше с высоты. Беспомощны вблизи."},
	"heavy": {title = "Латники", hp = 21.0, speed = 1.1, dmg = 5.5, reach = 0.62, cd = 1.75, block = 0.2, block_arrow = 0.5, mass = 2.4, range = 0.0, style = 3, size = 1.08, sweep = 2,
		ability = "slam", cooldown = 40.0, note = "Стена из стали. Медленные."},
	"crossbow": {title = "Арбалетчики", hp = 8.0, speed = 1.5, dmg = 6.5, reach = 0.42, cd = 4.2, block = 0.0, block_arrow = 0.1, mass = 0.9, range = 6.5, style = 4, size = 1.0, pierce = true,
		ability = "volley", cooldown = 38.0, note = "Пробивают щиты. Долго перезаряжают."},
	"berserk": {title = "Берсерки", hp = 11.0, speed = 1.9, dmg = 3.3, reach = 0.46, cd = 0.7, block = 0.0, block_arrow = 0.0, mass = 1.1, range = 0.0, style = 5, size = 1.0,
		ability = "rage", cooldown = 38.0, note = "Рвут строй. Гибнут под стрелами."},
	"cavalry": {title = "Всадники", hp = 17.0, speed = 2.9, dmg = 4.6, reach = 0.8, cd = 1.3, block = 0.15, block_arrow = 0.3, mass = 3.0, range = 0.0, style = 1, size = 1.0, mounted = true,
		ability = "charge", cooldown = 36.0, note = "Быстрый резерв. Боятся копий."},
	"engineer": {title = "Инженеры", hp = 9.0, speed = 1.55, dmg = 2.4, reach = 0.46, cd = 1.2, block = 0.1, block_arrow = 0.15, mass = 1.0, range = 0.0, style = 0, size = 1.0,
		ability = "barricade", cooldown = 30.0, note = "Ставят рогатки и чинят дома. В бою слабы."},
	"veteran": {title = "Ветераны", hp = 25.0, speed = 1.55, dmg = 4.8, reach = 0.58, cd = 0.95, block = 0.5, block_arrow = 0.85, mass = 2.0, range = 0.0, style = 0, size = 1.1, sweep = 2, elite = true,
		ability = "wall", cooldown = 34.0, note = "Прошли всё. Не дрогнут, отбивают удар и сразу отвечают."},
	"e_grunt": {title = "Налётчики", hp = 8.0, speed = 1.35, dmg = 2.5, reach = 0.48, cd = 1.25, block = 0.18, block_arrow = 0.4, mass = 1.0, range = 0.0, style = 0, size = 1.0, cost = 1.0},
	"e_shield": {title = "Щитоносцы", hp = 12.0, speed = 1.15, dmg = 2.4, reach = 0.46, cd = 1.35, block = 0.45, block_arrow = 0.88, mass = 1.6, range = 0.0, style = 0, size = 1.03, cost = 1.6},
	"e_bow": {title = "Стрелки", hp = 6.0, speed = 1.4, dmg = 2.5, reach = 0.4, cd = 2.9, block = 0.0, block_arrow = 0.0, mass = 0.8, range = 6.3, style = 2, size = 1.0, cost = 1.5},
	"e_runner": {title = "Головорезы", hp = 6.0, speed = 2.25, dmg = 2.3, reach = 0.44, cd = 0.75, block = 0.0, block_arrow = 0.0, mass = 0.8, range = 0.0, style = 5, size = 0.96, cost = 1.3},
	"e_brute": {title = "Громила", hp = 64.0, speed = 0.95, dmg = 9.0, reach = 0.95, cd = 2.2, block = 0.0, block_arrow = 0.35, mass = 7.0, range = 0.0, style = 3, size = 1.45, sweep = 3, cost = 9.0},
	"e_jarl": {title = "Ярл", hp = 130.0, speed = 1.15, dmg = 11.0, reach = 0.85, cd = 1.3, block = 0.3, block_arrow = 0.6, mass = 5.5, range = 0.0, style = 3, size = 1.36, sweep = 3, cost = 12.0},
	"e_giant": {title = "Белый исполин", hp = 150.0, speed = 0.72, dmg = 11.0, reach = 0.95, cd = 2.6, block = 0.45, block_arrow = 0.8, mass = 9.0, range = 0.0, style = 0, size = 1.62, sweep = 4, cost = 16.0},
	"e_leaper": {title = "Прыгуны", hp = 15.0, speed = 1.6, dmg = 5.0, reach = 0.5, cd = 0.8, block = 0.05, block_arrow = 0.1, mass = 1.3, range = 0.0, style = 5, size = 1.1, leap = true, cost = 2.4},
	"e_hurler": {title = "Великан-лучник", hp = 32.0, speed = 1.05, dmg = 7.5, reach = 0.5, cd = 3.6, block = 0.0, block_arrow = 0.1, mass = 3.0, range = 8.5, style = 2, size = 1.32, pierce = true, cost = 6.0},
	"b_iron": {title = "Хёгни Железный Лоб", hp = 680.0, speed = 0.95, dmg = 16.0, reach = 1.0, cd = 1.7, block = 0.35, block_arrow = 0.75, mass = 12.0, range = 0.0, style = 3, size = 1.85, sweep = 4, boss = "iron", cost = 40.0},
	"b_frost": {title = "Матерь Льдов", hp = 750.0, speed = 0.85, dmg = 15.0, reach = 1.05, cd = 2.1, block = 0.3, block_arrow = 0.7, mass = 12.0, range = 0.0, style = 3, size = 1.95, sweep = 4, boss = "frost", cost = 44.0},
	"b_sigga": {title = "Рыжая Сигга", hp = 600.0, speed = 1.7, dmg = 11.5, reach = 0.75, cd = 0.75, block = 0.25, block_arrow = 0.55, mass = 7.0, range = 0.0, style = 5, size = 1.55, sweep = 2, leap = true, boss = "sigga", cost = 40.0},
}
const ABILITIES := {
	"wall": {title = "Стена щитов", aim = false}, "charge": {title = "Натиск", aim = true, reach = 7.0},
	"volley": {title = "Залп", aim = true, reach = 9.5}, "slam": {title = "Удар оземь", aim = false}, "rage": {title = "Ярость", aim = false},
	"barricade": {title = "Рогатка", aim = true, reach = 4.2},
}
const PLAYER := ["sword", "spear", "pike", "archer", "heavy", "crossbow", "berserk", "cavalry", "engineer"]
## Числа бойцов по уровням отряда.
const SIZES := [12, 14, 16, 20]
const LEVEL_POWER := [1.0, 1.1, 1.22, 1.36]


static func squad_size(cls: String, level: int) -> int:
	var n: int = SIZES[clampi(level, 0, 3)]
	return int(n * 0.6) if T[cls].get("mounted", false) else n
