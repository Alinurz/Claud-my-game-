extends SceneTree
## Таблицы, призыв и сохранение людей: godot --headless --path . --script tests/hero_test.gd
var bad := 0

func check(ok: bool, what: String) -> void:
	print(("ok " if ok else "FAIL ") + what)
	bad += 0 if ok else 1

func _init() -> void:
	var p := Content.problems()
	check(p.is_empty(), "таблицы assets/content без ошибок %s" % [p])
	_people()
	_saves()
	print("Провалено %d" % bad)
	quit(1 if bad else 0)

func _people() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var stars := [0, 0, 0, 0, 0]
	var odd := 0
	var raw := 0
	var strong := [0.0, 0.0]   # сила помнящих мало и помнящих много
	var many := [0, 0]
	for i in 4000:
		var h := HeroMaker.make(rng)
		stars[h.stars - 1] += 1
		if h.traits[0] == h.traits[1] or Content.traits[h.traits[0]].anti.has(h.traits[1]):
			odd += 1
		if JSON.stringify(h).contains("|") or JSON.stringify(h).contains("{n}"):
			raw += 1
		var k := 1 if h.stars >= 3 else 0
		strong[k] += h.gift
		many[k] += 1
	check(odd == 0, "черты уживаются в одном человеке")
	check(raw == 0, "в текстах нет незакрытых скобок")
	var near := true
	for i in 5:
		near = near and absf(stars[i] / 40.0 - Content.economy.stars[i]) < 2.5
	check(near, "звёзды выпадают как обещано: %s из 4000" % [stars])
	check(absf(strong[0] / many[0] - strong[1] / many[1]) < 0.04, "звёзды не дают силы: средний дар %.2f и %.2f" % [strong[0] / many[0], strong[1] / many[1]])
	var low := false
	for i in 300:
		low = low or HeroMaker.make(rng, 2).stars < 2
	check(not low, "гарантия даёт не меньше двух звёзд")

func _saves() -> void:
	HeroStore.path = "user://hero_test.json"
	for e: String in ["", ".bak", ".v1"]:
		DirAccess.remove_absolute(HeroStore.path + e)
	DirAccess.copy_absolute("res://tests/data/heroes_070.json", HeroStore.path)
	var was: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HeroStore.path))
	var s := HeroStore.load_saved()
	var same: bool = s.list.size() == was.list.size() and s.fallen.size() == was.fallen.size() and s.crystals == int(was.crystals)
	for i in s.list.size() + s.fallen.size():
		var a: Dictionary = (s.list + s.fallen)[i]
		var b: Dictionary = (was.list + was.fallen)[i]
		for k: String in ["id", "name", "age", "level", "exp", "kills", "stars", "story", "trade", "fem"]:
			same = same and a[k] == b[k]
		same = same and a.traits[0] == b.temper and a.traits.size() == 2 and a.look.hash() == b.look.hash()
	check(same, "люди из 0.7.0 целы: живых %d, погибших %d" % [s.list.size(), s.fallen.size()])
	check(FileAccess.file_exists(HeroStore.path + ".v1"), "старое сохранение отложено рядом")
	var camp := Camp.new(s)
	var said := 0
	for h: Dictionary in s.list:
		said += 1 if camp.ready(h.id).text != "" and camp.feeling(h.id) != "" else 0
	camp.pass_days(3)
	camp.keep()
	check(said == s.list.size(), "люди из 0.7.0 живут в новом лагере")
	s.crystals = 77
	s.save()
	var again := HeroStore.load_saved()
	check(again.crystals == 77 and _plain(again.list) == _plain(s.list), "записал и прочитал то же самое")
	s.save()
	FileAccess.open(HeroStore.path, FileAccess.WRITE).store_string("{\"list\": [обрыв")
	check(HeroStore.load_saved().crystals == 77, "испорченный файл заменён запасным")
	for e: String in ["", ".bak", ".v1"]:
		DirAccess.remove_absolute(HeroStore.path + e)


## Как после записи в файл: целые и дробные числа там не различаются.
func _plain(v: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(v)))
