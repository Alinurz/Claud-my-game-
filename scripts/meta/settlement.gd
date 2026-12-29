class_name Settlement
extends RefCounted
## Своё поселение: постройки, что они дают и какие предметы острова показывают их рост.

const COST := [10, 18, 28]
## Название, значок, три ступени пояснений, предметы: [модель, номер] на каждую ступень.
const B := {
	"hall": ["Дом старейшин", "coin", ["+3 монеты за каждый спасённый остров", "+6 монет за остров", "+9 монет за остров"], [["chapel", 0]], [["banner", 4]], [["banner", 0], ["banner", 1]]],
	"forge": ["Кузница", "sword", ["Оружие и доспех дешевле на 15%", "Дешевле на 30%", "Дешевле на 45%"], [["house_c", 0]], [["barrels", 0]], [["cart", 0]]],
	"barracks": ["Казарма", "recruit", ["Все командиры начинают с первой ступенью рядов", "И с первой ступенью оружия", "И с первой ступенью доспеха"], [["house_b", 0]], [["house_a", 1]], [["barrels", 1], ["hay", 0]]],
	"healer": ["Лечебница", "house", ["Павшего командира выхаживают в одном случае из четырёх", "В двух случаях из четырёх", "В трёх случаях из четырёх"], [["house_a", 0]], [["hay", 2]], [["crops", 2]]],
	"workshop": ["Мастерская", "engineer", ["+1 запас на укрепления", "+2 запаса", "+3 запаса"], [["house_d", 0]], [["crops", 0]], [["crops", 1]]],
	"light": ["Маяк", "tower", ["Перед боем видно, откуда придут первые корабли", "Корабли видно издали в туман и ночью", "Одна вышка на острове бесплатно"], [["tower", 0], ["pennant", 0]], [["windmill", 0]], [["house_b", 1]]],
	"market": ["Торг", "relic", ["В лавке один артефакт", "Два артефакта", "Три артефакта"], [["stall", 0]], [["stall_b", 0]], [["house_d", 1], ["dock", 0], ["boat", 0]]],
}


const PATH := "user://settlement.json"


## Поселение живёт дольше похода: хранится отдельно и достаётся следующему.
static func saved() -> Dictionary:
	var out := {}
	if FileAccess.file_exists(PATH):
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if j is Dictionary:
			for k: String in j:
				if B.has(k):
					out[k] = clampi(int(j[k]), 0, 3)
	return out


static func store(built: Dictionary) -> void:
	var f := FileAccess.open(PATH + ".tmp", FileAccess.WRITE)
	f.store_string(JSON.stringify(built))
	f.close()
	DirAccess.rename_absolute(PATH + ".tmp", PATH)


static func forget() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


## Убирает с острова всё, что ещё не построено.
static func prune(d: IslandData, built: Dictionary) -> void:
	var gone := {}
	for k: String in B:
		for lv in range(int(built.get(k, 0)), 3):
			for it: Array in B[k][3 + lv]:
				if not gone.has(it[0]):
					gone[it[0]] = []
				gone[it[0]].append(int(it[1]))
	for m: String in gone:
		var keep: Array = []
		for i in d.props.get(m, []).size():
			if not i in gone[m]:
				keep.append(d.props[m][i])
		d.props[m] = keep


static func at(d: IslandData, k: String) -> Vector3:
	var it: Array = B[k][3][0]
	var p: Array = d.props[it[0]][it[1]]
	return Vector3(p[0], p[1], p[2])
