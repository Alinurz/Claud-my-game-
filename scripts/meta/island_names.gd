class_name IslandNames
extends RefCounted
## Краткие сведения об островах без загрузки всей карты.

static var _cache: Dictionary = {}


const FIRST := ["Туманный", "Забытый", "Безымянный", "Дальний", "Соляной", "Медвежий", "Лунный", "Горький", "Ястребиный", "Поющий", "Кривой", "Тёмный", "Золотой", "Седой", "Одинокий", "Рыбачий", "Гулкий", "Тихий", "Вороний", "Китовый"]
const LAST := ["мыс", "берег", "утёс", "остров", "причал", "холм", "камень", "залив", "гребень", "порог", "дол", "предел"]


static func info(id: String) -> Dictionary:
	if IslandMaker.is_new(id):
		var n := absi(hash(id))
		return {"name": "%s %s" % [FIRST[n % FIRST.size()], LAST[n / 32 % LAST.size()]], "biome": IslandPlan.BIOMES[int(id.trim_prefix("new_")) % 4], "houses": -1}
	if _cache.is_empty():
		_cache = JSON.parse_string(FileAccess.get_file_as_string("res://assets/maps/index.json"))
	return _cache[id]
