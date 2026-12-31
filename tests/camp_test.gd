extends SceneTree
## Прохождение ботом: призыв, выбор готовых плыть, настоящая вылазка, вечер в лагере. Без знаков Голоса.
## godot --headless --path . --script tests/camp_test.gd -- ЗЕРНО ВЫЛАЗОК [trace]
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var s := int(a[0]) if a.size() > 0 else 1
	var n := int(a[1]) if a.size() > 1 else 8
	var talk := "trace" in a
	var bad := 0
	HeroStore.path = "user://camp_test_%d.json" % s
	for e: String in ["", ".bak"]:
		DirAccess.remove_absolute(HeroStore.path + e)
	var st := HeroStore.load_saved()
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	for i in 5:
		st.summon(rng)
	st.summon(rng, true)
	var map := IslandData.open("shore_01")
	var sum := {"won": 0, "dead": 0, "refuse": 0, "retired": 0, "empty": 0, "ask": 0, "wiped": 0}
	for r in n:
		if st.list.is_empty():
			sum.wiped += 1
		while st.fit() < 5 and not st.summon(rng, true).is_empty():
			pass
		var camp := Camp.new(st)
		var ready: Array = []
		for h: Dictionary in st.list:
			var w := camp.ready(h.id)
			if w.go:
				ready.append(h)
			elif String(w.text).begins_with("Отказал"):
				sum.refuse += 1
				if talk: print("   %s: %s" % [h.name, w.text])
		if ready.is_empty():
			bad += 1
			print("FAIL плыть некому: людей %d" % st.list.size())
			break
		ready.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.level > y.level)
		st.team = ready.slice(0, 5).map(func(h: Dictionary) -> int: return h.id)
		var so := Sortie.new()
		so.setup(map, st.crew(), s * 100 + r, st.threat(), "shore_01", st.level)
		while so.result == 0 and so.time < 400.0:
			so.step(1.0 / 60.0)
		var got := st.settle(so, "shore_01")
		if so.result < 0 or got.dead.size() >= 3:   # тяжело: бот спускается на ступень ниже
			st.level = maxi(1, so.level - 1)
		else:   # выше идёт, когда пятёрка окрепла
			var mean: float = so.heroes.reduce(func(x: float, b: Body) -> float: return x + int(b.hero.level), 0.0) / so.heroes.size()
			st.level = clampi(int(mean + 0.7), 1, st.depth + 1)
		camp = Camp.new(st)
		var eve := camp.evening(so, "shore_01")
		sum.won += 1 if so.result > 0 else 0
		sum.dead += got.dead.size()
		sum.empty += 1 if eve.is_empty() else 0
		if not st.camp.ask.is_empty():
			sum.ask += 1
			camp.answer(true)
		if talk:
			print("Вылазка %d: %s, погибло %d, людей %d, кристаллов %d" % [r + 1, "удача" if so.result > 0 else "провал", got.dead.size(), st.list.size(), st.crystals])
			for e: Dictionary in eve:
				print("   %s%s" % [e.text, " [%s]" % "; ".join(e.why) if not e.why.is_empty() else ""])
		# записал, прочитал: то же самое
		var again := HeroStore.load_saved()
		if JSON.stringify(again.list) != JSON.stringify(JSON.parse_string(JSON.stringify(st.list))) and JSON.stringify(JSON.parse_string(JSON.stringify(again.list))) != JSON.stringify(JSON.parse_string(JSON.stringify(st.list))):
			bad += 1
			print("FAIL сохранение лагеря разошлось")
		st = again
		while st.crystals >= HeroStore.PRICE:
			st.summon(rng)
		if r % 2 == 1:   # бесплатный призыв раз в несколько вылазок
			st.free_at = 0
			st.summon(rng, true)
	var camp := Camp.new(st)
	for h: Dictionary in st.list:
		sum.retired += 1 if camp.of(h.id).state == "retired" else 0
	if talk:
		for h: Dictionary in st.list:
			print("%s, %s. %s %s | %s" % [h.name, " и ".join(h.traits.map(func(t: String) -> String: return HeroMaker.trait_name(h, t))), camp.feeling(h.id), camp.aim(h.id), camp.ready(h.id).text])
			for l: Dictionary in h.log:
				print("     день %d. %s" % [l.day, l.text])
	print("%s зерно %d: вылазок %d, побед %d, погибло %d, отказов %d, просьб %d, на покое %d, людей в конце %d, вечеров без событий %d, гибель всех %d, средний уровень %.1f, пройдена опасность %d" % ["ok" if bad == 0 else "FAIL", s, n, sum.won, sum.dead, sum.refuse, sum.ask, sum.retired, st.list.size(), sum.empty, sum.wiped, st.list.reduce(func(a: float, h: Dictionary) -> float: return a + h.level, 0.0) / maxi(st.list.size(), 1), st.depth])
	for e: String in ["", ".bak"]:
		DirAccess.remove_absolute(HeroStore.path + e)
	quit(1 if bad else 0)
