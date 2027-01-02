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
	_fights()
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


## Тридцать боёв «Пробы оружия» подряд: оружие выбивают, поднимают и меняют, а у новых бойцов оно всё равно в руке,
## и одежда своего цвета. Модели деталей общие на всю игру, поэтому портиться могут только от боя к бою.
func _fights() -> void:
	HeroLook._load()
	var was := HeroLook._parts.duplicate(true)
	var size := {}   # длина каждого оружия от кисти, пока им никто не дрался
	for t: String in Scramble.TOOLS:
		if t != "":
			size[t] = _span(HeroLook._parts["w_" + t])
	var data := IslandData.open(Trial.ISLE)
	for a: Array in Trial.ARMS:   # всех видов оружия понемногу, новички теряют его чаще
		Trial.ours[a[0]] = 1
	Trial.them = {"e_grunt": 2, "e_shield": 2, "e_runner": 1}
	Trial.our_skill = 0
	HeroRules.now = Trial.rules()
	var lost := [0]
	var astray := 0
	for n in 30:
		var rng := RandomNumberGenerator.new()
		rng.seed = n
		var so := Sortie.new()
		so.setup(data, Trial.team(rng), n, 1.0, Trial.ISLE, Trial.foe_level())
		so.event.connect(func(k: String, _p: Vector3, who: Variant) -> void:
			if k == "disarm":
				lost[0] += 1
				HeroLook.arm(who[1])
			elif k == "grabbed":
				_look(who))
		so.step(1.0 / 60.0)
		for b: Body in so.heroes + so.foes:
			astray += int(not _in_hand(_look(b), b.tool, size))
		while so.result == 0 and so.time < 60.0:
			so.step(1.0 / 60.0)
	HeroRules.now = HeroRules.clean({})
	check(lost[0] > 10, "за 30 боёв подряд выбивали оружие: %d" % lost[0])
	check(astray == 0, "у новых бойцов оружие в руке, не на месте у %d" % astray)
	check(was.hash() == HeroLook._parts.hash(), "общие детали моделей не испорчены")


func _look(b: Body) -> ArrayMesh:
	var l: Dictionary = b.hero.look.duplicate() if b.team == 0 else HeroLook.foe(b.cls, b.id)
	l.weapon = b.tool
	return HeroLook.build(l)


## Тянется ли от кисти оружие нужной длины: кисть и клинок движет одна и та же кость.
func _in_hand(m: ArrayMesh, tool: String, size: Dictionary) -> bool:
	return tool == "" or absf(_span(m.surface_get_arrays(0)) - float(size[tool])) < 0.01 or float(size[tool]) < 0.05


func _span(a: Array) -> float:
	var far := 0.0
	for i in a[Mesh.ARRAY_VERTEX].size():
		if int(a[Mesh.ARRAY_TEX_UV][i].y + 0.5) & 15 in [12, 14]:
			far = maxf(far, HeroRig.P_HA[1].distance_to(a[Mesh.ARRAY_VERTEX][i]))
	return far
