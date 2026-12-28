class_name IslandNames
extends RefCounted
## Краткие сведения об островах без загрузки всей карты.

static var _cache: Dictionary = {}


static func info(id: String) -> Dictionary:
	if _cache.is_empty():
		_cache = JSON.parse_string(FileAccess.get_file_as_string("res://assets/maps/index.json"))
	return _cache[id]
