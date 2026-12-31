class_name Absence
extends RefCounted
## Сколько игрока не было. Время без него идёт в лагере быстрее (обычно вчетверо, регулятор HeroRules.camp), при нём ничего не ускоряется.
## Момент ухода пишется сразу, поэтому не важно, свернули игру или телефон её закрыл.

static var path := "user://away.json"


static func _read() -> Dictionary:
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return j if j is Dictionary else {}


static func _write(d: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))


static func leave(now := int(Time.get_unix_time_from_system())) -> void:
	var d := _read()
	if int(d.get("at", 0)) == 0:   # телефон закрывает уже свёрнутую игру: важен первый уход
		_write({"at": now, "sum": gone()})


## first: когда уходили в версиях без этого файла.
static func back(now := int(Time.get_unix_time_from_system()), first := 0) -> void:
	var d := _read()
	var at := int(d.get("at", 0)) if not d.is_empty() else first
	_write({"at": 0, "sum": gone() + (maxi(0, now - at) if at > 0 else 0)})   # часы перевели назад: ничего не прошло


## Секунд без игрока, ещё не прожитых лагерем.
static func gone() -> int:
	return int(_read().get("sum", 0))


static func spend(sec: int) -> void:
	var d := _read()
	_write({"at": int(d.get("at", 0)), "sum": maxi(0, gone() - sec)})
