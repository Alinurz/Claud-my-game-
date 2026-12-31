extends SceneTree
## Опыт с живыми людьми без графики.
## godot --headless --path . --script tests/life_sim.gd -- [ЛЮДЕЙ] [ЗЕРНО] [kind|plain|cruel] [ДНЕЙ]: истории с причинами
## ... -- check: проверки на многих зёрнах.  ... -- scale: 10, 25, 50 и 100 человек, время и память
const STYLES := {
	"kind": {"grant": 0.95, "feast": 6, "crucible": 0, "deaf": 0.0, "danger": 0.24, "tired": false},
	"plain": {"grant": 0.6, "feast": 12, "crucible": 40, "deaf": 0.5, "danger": 0.3, "tired": false},
	"cruel": {"grant": 0.1, "feast": 40, "crucible": 9, "deaf": 1.0, "danger": 0.36, "tired": true},
}
const NEED := ["meet", "friend", "quarrel", "first", "death", "saved", "refuse", "crucible", "memory", "retire"]


## Прожить days дней: вылазка раз в четыре дня, остальное по стилю правления.
static func live(n: int, s: int, style: String, days: int) -> Life:
	var l := Life.new()
	l.setup(n, s)
	var st: Dictionary = STYLES[style]
	for i in days:
		l.pass_day()
		for a: Dictionary in l.asks.duplicate():
			l.answer(a, l.rng.randf() < st.grant)
		if l.day % int(st.feast) == 0:
			l.feast()
		if l.day % 4 == 0:
			var pool := l.fighters().filter(func(p: Person) -> bool: return st.tired or p.hurt == 0 and p.rest == 0)
			for k in pool.size():   # перемешать своим случаем, чтобы зерно повторялось
				var j := l.rng.randi_range(k, pool.size() - 1)
				var t: Person = pool[k]
				pool[k] = pool[j]
				pool[j] = t
			var team: Array[Person] = []
			team.assign(pool.slice(0, 5))
			if not team.is_empty():
				l.expedition(team, st.danger)
		if l.day % 7 == 5 and l.day >= l.ritual_at:
			var calm := l.fighters().filter(func(p: Person) -> bool: return p.hero.stars < 5)
			if not calm.is_empty():
				l.ritual(calm.reduce(func(a: Person, b: Person) -> Person: return a if l.ritual_risk(a, true).ok > l.ritual_risk(b, true).ok else b), true)
		if st.crucible > 0 and l.day % int(st.crucible) == int(st.crucible) / 2:
			var f := l.fighters()
			if f.size() > 3:
				f.sort_custom(func(a: Person, b: Person) -> bool: return a.runs - a.m.hatred * 6.0 < b.runs - b.m.hatred * 6.0)
				l.crucible(f[0], f[-1], l.rng.randf() < st.deaf)
	return l


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if "check" in a:
		_check()
	elif "scale" in a:
		_scale()
	else:
		_tell(int(a[0]) if a.size() > 0 else 10, int(a[1]) if a.size() > 1 else 1, a[2] if a.size() > 2 else "plain", int(a[3]) if a.size() > 3 else 60)
	quit(_bad)


var _bad := 0

func check(ok: bool, what: String) -> void:
	print(("ok " if ok else "FAIL ") + what)
	_bad = _bad if ok else 1


func _tell(n: int, s: int, style: String, days: int) -> void:
	var l := live(n, s, style, days)
	for p in l.people:
		print("\n%s, %s, %d. %s. Память: %d★. %s" % [p.name(), HeroMaker.title(p.hero), p.hero.age, ", ".join(p.hero.traits.map(func(t: String) -> String: return HeroMaker.trait_name(p.hero, t))), p.hero.stars, {"fighter": "Сражается", "retired": "На покое", "dead": "Умер: " + p.how, "left": p.how}[p.state]])
		for e in l.story(p):
			if e.kind in ["meet", "trip", "first"] and l.story(p).size() > 14:
				continue
			print("  день %d. %s%s" % [e.day, e.text, "  [почему: %s]" % "; ".join(e.why) if not e.why.is_empty() else ""])


func _check() -> void:
	const DECIDED := ["refuse", "volunteer", "saved", "failed", "fled", "grief", "retire", "return", "defend", "rise", "leave", "ask"]
	var runs := 24
	var seen := {}
	var mute := 0
	var odd := 0
	var decided := 0
	var grief := {}
	var split := 0
	var many := 0
	var ends := {}
	for style: String in STYLES:
		ends[style] = {"fighter": 0, "retired": 0, "dead": 0, "left": 0, "refuse": 0, "rise": 0, "trust": 0.0, "fear": 0.0, "hatred": 0.0, "here": 0}
		for s in runs:
			var l := live(10, s, style, 60)
			var gone := {}
			var by_death := {}
			for e in l.journal:
				seen[e.kind] = int(seen.get(e.kind, 0)) + 1
				if e.kind in DECIDED:
					decided += 1
					if e.why.is_empty():
						mute += 1
				# мёртвые и ушедшие больше ничего не делают
				if not e.kind in ["death", "crucible"] and not e.who.is_empty() and gone.has(e.who[0]) and gone[e.who[0]] < e.day:
					odd += 1
				if e.kind in ["death", "leave"]:
					gone[e.who[0]] = e.day
				if e.kind == "crucible":
					gone[e.who[0]] = e.day
				if e.kind == "grief":
					var what: String = e.text.get_slice(": ", 1).get_slice(" ", 0)
					grief[what] = int(grief.get(what, 0)) + 1
					var k: String = "%d %s" % [e.day, e.text.get_slice(", ", e.text.get_slice_count(", ") - 1)]
					if not by_death.has(k):
						by_death[k] = {}
					by_death[k][what] = int(by_death[k].get(what, 0)) + 1
			for k: String in by_death:
				var c := 0
				for w: String in by_death[k]:
					c += by_death[k][w]
				if c > 1:
					many += 1
					split += 1 if by_death[k].size() > 1 else 0
			for p in l.people:
				ends[style][p.state] += 1
				if p.here():
					ends[style].here += 1
					for m: String in ["trust", "fear", "hatred"]:
						ends[style][m] += p.m[m]
			for k: String in ["refuse", "rise"]:
				ends[style][k] += l.journal.filter(func(e: Dictionary) -> bool: return e.kind == k).size()
	for k: String in NEED:
		check(seen.get(k, 0) > 0, "событие %s: %d раз" % [k, seen.get(k, 0)])
	check(mute == 0, "у каждого из %d решений есть причина" % decided)
	check(odd == 0, "ушедшие и погибшие больше не действуют")
	check(grief.size() >= 4, "на смерть друга отвечают по-разному: %s" % grief)
	check(many > 0 and split > many * 0.4, "одна смерть, несколько друзей: реакции разные в %d случаях из %d" % [split, many])
	_five()
	var one := JSON.stringify(live(10, 3, "plain", 60).journal)
	check(one == JSON.stringify(live(10, 3, "plain", 60).journal), "одно зерно даёт одну историю")
	for style: String in ends:
		var e: Dictionary = ends[style]
		print("%s: на %d жизней сражается %d, на покое %d, погибло %d, ушло %d, отказов %d, кругов несогласных %d; у оставшихся доверие %.2f, страх %.2f, ненависть %.2f" % [style, runs * 10, e.fighter, e.retired, e.dead, e.left, e.refuse, e.rise, e.trust / maxi(e.here, 1), e.fear / maxi(e.here, 1), e.hatred / maxi(e.here, 1)])
	check(ends.kind.trust > ends.cruel.trust and ends.kind.hatred < ends.cruel.hatred, "стиль правления виден по людям")
	print("всего: %s" % seen)


func _scale() -> void:
	for n: int in [10, 25, 50, 100]:
		var m0 := OS.get_static_memory_usage()
		var l := Life.new()
		l.setup(n, 1)
		var sum := 0
		var worst := 0
		var one := 0
		var days := 365
		for d in days:
			var t := Time.get_ticks_usec()
			l.day_start()
			for p in l.here():
				var t1 := Time.get_ticks_usec()
				l.day_one(p)
				one = maxi(one, Time.get_ticks_usec() - t1)
			var u := Time.get_ticks_usec() - t
			sum += u
			worst = maxi(worst, u)
		l.tidy()
		var ties := 0
		for p in l.people:
			ties += p.ties.size()
		print("%d человек, год без вылазок: день в среднем %.2f мс, худший %.2f мс, один человек не дольше %.2f мс; память после года %.0f КБ, записей в журнале %d, связей %d" % [n, sum / 1000.0 / days, worst / 1000.0, one / 1000.0, (OS.get_static_memory_usage() - m0) / 1024.0, l.journal.size(), ties])
		l = null


## Одна смерть, пять разных людей. Одинаковая дружба, одинаковое начальное настроение.
func _five() -> void:
	var said := {}
	for c: Array in [["вспыльчивый храбрец", ["hot", "brave"]], ["трусливый эгоист", ["coward", "selfish"]], ["добрый и преданный", ["kind", "loyal"]], ["вспыльчивый жадина, не верит Голосу", ["hot", "greedy"]], ["дисциплинированный и самоуверенный", ["strict", "cocky"]]]:
		var count := {}
		for s in 40:
			var l := Life.new()
			l.setup(3, s)
			l.people.clear()
			var rng := RandomNumberGenerator.new()
			rng.seed = s
			for i in 3:
				var h := HeroMaker.make(rng, 1, [])
				h.name = "Имя%d" % i
				if i == 0:
					h.traits = c[1]
				l.add(Person.new(h, rng))
			var p := l.people[0]
			p.bind(l.people[1], 8.0)
			p.bind(l.people[2], 5.0)
			if c[1][1] == "greedy":
				p.m.trust = 0.1
				p.m.hatred = 0.3
			if c[1][0] == "coward":
				p.m.stress = 0.6
			l.people[1].state = "dead"
			l.people[1].how = "погиб"
			l._mourn(l.people[1], "вылазка")
			for e in l.journal:
				if e.kind in ["grief", "retire"]:
					var w: String = "уходит на покой" if e.kind == "retire" else e.text.get_slice(": ", 1).get_slice(".", 0).replace(" Имя2", "")
					count[w] = int(count.get(w, 0)) + 1
		var top: String = count.keys().reduce(func(a: String, b: String) -> String: return a if count[a] >= count[b] else b)
		said[top] = true
		print("  %s: чаще всего %s (%d из 40)" % [c[0], top, count[top]])
	check(said.size() == 5, "пять характеров, одна смерть, разных ответов: %d из 5" % said.size())
