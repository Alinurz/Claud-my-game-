extends SceneTree
## Жизнь без игрока: никто не гибнет, время идёт вчетверо быстрее, ходят только на пройденное, рассказ правдив.
## godot --headless --path . --script tests/away_test.gd [-- show ЗЕРНО ДНЕЙ ПРОЙДЕНО]
var bad := 0

func check(ok: bool, what: String) -> void:
	print(("ok " if ok else "FAIL ") + what)
	bad += 0 if ok else 1

func _store(s: int, n: int, depth: int) -> HeroStore:
	HeroStore.path = "user://away_test.json"
	HeroStore.wipe()
	var st := HeroStore.load_saved()
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	st.crystals = 1000
	for i in n:
		st.summon(rng)
	st.crystals = 0
	st.depth = depth
	for h: Dictionary in st.list:
		h.level = maxi(1, depth)
	return st

func _gone(sec: int) -> void:
	Absence._write({"at": 0, "sum": sec})

func _init() -> void:
	Absence.path = "user://away_test_clock.json"
	var a := OS.get_cmdline_user_args()
	if "show" in a:
		var st := _store(int(a[1]), 8, int(a[3]))
		var camp := Camp.new(st)
		_gone(int(a[2]) * 21600)
		camp.catch_up()
		for l: Array in Routine.told(st.camp.report, st):
			print("%s%s" % ["" if l[1] == "head" else "   ", l[0]])
		for e: Dictionary in st.camp.evening:
			print("   * %s [%s]" % [e.text, "; ".join(e.why)])
		quit()
		return
	# часы
	DirAccess.remove_absolute(Absence.path)
	Absence.back(5000, 2000)
	check(Absence.gone() == 3000, "первая встреча после обновления берёт старую отметку")
	Absence.leave(6000)
	Absence.leave(9000)   # телефон закрыл свёрнутую игру
	Absence.back(10000)
	check(Absence.gone() == 7000, "считается от первого ухода")
	Absence.leave(20000)
	Absence.back(15000)
	check(Absence.gone() == 7000, "часы назад ничего не прибавляют")
	var st := _store(1, 6, 2)
	var camp := Camp.new(st)
	_gone(21600 + 100)
	var day := camp.life.day
	check(camp.catch_up() == 4 and camp.life.day == day + 1 and Absence.gone() == 100, "6 часов без игрока: один день в лагере, остаток не пропал")
	_gone(30 * 86400)
	check(camp.catch_up() == Camp.MOST and camp.life.day == day + 9 and Absence.gone() == 0, "месяц без игрока: не больше восьми дней")
	# много лагерей
	var sum := {"trips": 0, "won": 0, "hurt": 0, "ups": 0, "food": 0, "wood": 0, "crystals": 0, "built": 0, "feasts": 0, "gone": 0, "over": 0, "late": 0, "deep": 0, "stress": 0.0, "camps": 0}
	var work := {}
	var t0 := Time.get_ticks_msec()
	for s in 24:
		for depth: int in [0, 1, 4]:
			st = _store(s + 1, 5 + s % 5, depth)
			camp = Camp.new(st)
			_gone(2 * 86400)
			camp.catch_up()
			var r: Dictionary = st.camp.report
			sum.camps += 1
			if depth == 0:
				sum.late += r.trips.size()
			sum.trips += r.trips.size()
			for t: Dictionary in r.trips:
				sum.won += 1 if t.won else 0
				sum.hurt += t.hurt.size()
				if "опасность" in t.where and int(String(t.where).get_slice("опасность ", 1)) > depth:
					sum.deep += 1
			sum.ups += r.ups.size()
			for k: String in ["food", "wood", "crystals", "feasts"]:
				sum[k] += int(r[k])
			sum.built += r.built.size()
			for p in camp.life.people:
				sum.gone += 0 if p.state == "fighter" else 1
				sum.over += 1 if int(p.hero.level) > camp.routine.cap() else 0
				sum.stress += p.m.stress / camp.life.people.size()
			for id: String in r.who:
				for k: String in r.who[id]:
					work[k] = int(work.get(k, 0)) + int(r.who[id][k])
			var again := HeroStore.load_saved()
			if again.list.size() != st.list.size() or int(again.camp.food) != int(st.camp.food):
				bad += 1
	print("на лагерь за двое суток: ", sum.keys().filter(func(k: String) -> bool: return k != "camps").map(func(k: String) -> String: return "%s %.2f" % [k, float(sum[k]) / sum.camps]), " дела ", work, " время на лагерь %d мс" % ((Time.get_ticks_msec() - t0) / int(sum.camps)))
	check(sum.gone == 0, "никто не погиб, не ушёл и не вышел на покой")
	check(sum.late == 0 and sum.deep == 0, "сами ходят только туда, где уже победили")
	check(sum.over == 0, "уровни не убегают вперёд пройденного")
	check(sum.won > sum.trips / 2 and sum.won < sum.trips, "бывает удача и неудача: %d из %d" % [sum.won, sum.trips])
	check(work.size() == 8, "все дела бывают: %d" % work.size())
	# вылазка в это время: её людей лагерь не трогает
	st = _store(3, 8, 2)
	camp = Camp.new(st)
	_gone(86400)
	camp.catch_up(st.team)
	check(st.team.all(func(i: int) -> bool: return not st.camp.report.who.has(str(i)) and camp.of(i).state == "fighter"), "ушедшие с игроком в лагере не работают")
	HeroStore.wipe()
	DirAccess.remove_absolute(Absence.path)
	print("Провалено %d" % bad)
	quit(1 if bad else 0)
