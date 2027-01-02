extends SceneTree
## Стройка в лагере: фея уводит всех в холл, купить раньше нельзя, внутри постройки никто не остаётся, все выходят и говорят своё.
## godot --headless --path . --script tests/build_test.gd [-- СКОЛЬКО]
const DT := 1.0 / 30.0
var bad := 0


func check(ok: bool, what: String) -> void:
	print(("ok " if ok else "FAIL ") + what)
	bad += 0 if ok else 1


func _init() -> void:
	HeroStore.path = "user://build_test.json"
	var n := int(OS.get_cmdline_user_args()[0]) if not OS.get_cmdline_user_args().is_empty() else 40
	var data := IslandData.load_file("res://assets/maps/%s.json" % Content.camp.home.isle)
	_money()
	_join(data)
	_old_save()
	var sum := {"in": 0.0, "out": 0.0, "carried": 0, "blocked": 0, "stuck": 0, "early": 0, "late": 0, "lost": 0, "back": 0, "kinds": {}, "same": 0, "rounds": 0}
	for i in n:
		_round(data, i, sum)
	check(sum.carried == 0, "все дошли до холла сами: донесла фея %d" % sum.carried)
	check(sum.early == 0, "пока кто-то снаружи, купить нельзя")
	check(sum.blocked == 0, "в постройке никого нет ни разу: нарушений %d" % sum.blocked)
	check(sum.stuck == 0, "после стройки вышли и договорили все: застрявших %d" % sum.stuck)
	check(sum.back == 0, "пятёрка вернулась к костру: не вернулись %d" % sum.back)
	check(sum.kinds.size() >= 6, "отзывы разные: %s" % sum.kinds)
	check(sum.same == 0, "ни разу не сказали все одно и то же")
	print("в холл %.1f с, обратно со словами %.1f с, строек %d" % [sum.in / sum.rounds, sum.out / sum.rounds, sum.rounds])
	print("Провалено %d" % bad)
	HeroStore.wipe()
	quit(mini(bad, 1))


func _people(s: int) -> HeroStore:
	HeroStore.wipe()
	var st := HeroStore.load_saved()
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	st.crystals = 1000
	for i in 12:
		st.summon(rng)
	return st


func _round(data: IslandData, s: int, sum: Dictionary) -> void:
	var st := _people(s)
	var camp := Camp.new(st)
	st.camp.wood = 9999
	st.camp.joined = Homeland.GROW.keys().slice(0, s % 4)   # остров во всех видах: от голого до целого
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	for p in camp.life.people:   # разные судьбы: раненые, уставшие, верящие и нет
		p.hurt = 2 if rng.randf() < 0.2 else 0
		p.m.stress = rng.randf()
		p.m.trust = rng.randf()
		p.m.fear = rng.randf() * 0.5
		p.m.hatred = rng.randf() * 0.4
	var site := Site.new(Homeland.new(data, st), camp.builds, camp.life)
	site.rng.seed = s
	for h: Dictionary in st.list:
		site.add(h.id, st.team.has(h.id), ["train", "rest", "work", ""][rng.randi() % 4])
	var kinds: Array = Content.camp.builds.keys()
	kinds.shuffle()
	while not kinds.is_empty():   # по одной, по две, по три за раз, пока двор не застроен весь
		for i in rng.randi_range(0, 400):   # люди успевают разбрестись
			site.step(DT)
			_inside(site, sum)
		site.call_in()
		var t := 0.0
		while site.stage == "gather" and t < 60.0:
			if site.buy(kinds[0], camp.builds.vacant()[0]):
				sum.early += 1
			site.step(DT)
			_inside(site, sum)
			t += DT
		sum.in += t
		sum.rounds += 1
		for i in rng.randi_range(1, 3):
			if not kinds.is_empty():
				var free := camp.builds.vacant()
				if not site.buy(kinds.pop_back(), free[rng.randi() % free.size()]):
					check(false, "купить не вышло, когда все внутри")
				_inside(site, sum)
		var said := site.open()
		var texts := {}
		for o in said:
			sum.kinds[o.kind] = sum.kinds.get(o.kind, 0) + 1
			texts[o.text] = true
		if said.size() != st.list.size():
			check(false, "высказались не все")
		sum.same += 1 if texts.size() < 2 else 0
		t = 0.0
		while site.stage == "leave" and t < 90.0:
			site.step(DT)
			_inside(site, sum)
			t += DT
		sum.out += t
		if site.stage != "free":
			sum.stuck += site.folk.filter(func(f: Dictionary) -> bool: return not f.way.is_empty() or not f.tell.is_empty()).size()
	sum.stuck += site.folk.filter(func(f: Dictionary) -> bool: return Site.under(f.pos)).size()
	for i in 700:
		site.step(DT)
		_inside(site, sum)
	sum.back += site.folk.filter(func(f: Dictionary) -> bool: return f.still and site.can(f.home) and f.pos.distance_to(f.home) > 0.15).size()
	sum.carried += site.carried


## Никто не должен оказаться внутри того, что построено.
func _inside(site: Site, sum: Dictionary) -> void:
	for f in site.folk:
		for k: String in Content.camp.builds:
			if site.builds.at(k) > 0 and f.pos.distance_to(Content.v2(Build.PLOTS[site.builds.site(k)].at)) < float(Site.W.plot):
				sum.blocked += 1


func _money() -> void:
	var st := _people(1)
	var b := Build.new(st)
	st.camp.wood = Build.C.wood[0]
	check(b.buy("tents", 2) and int(st.camp.wood) == 0 and b.at("tents") == 1 and b.site("tents") == 2, "покупка снимает дерево и ставит на выбранное место")
	check(not b.buy("kitchen", 3) and b.at("kitchen") == 0, "без дерева не купить")
	st.camp.wood = 999
	check(not b.can("kitchen", 2), "на занятом месте не построить")
	while b.can("tents", -1):
		b.buy("tents", -1)
	check(b.at("tents") == Build.MOST and b.price("tents") == 0, "выше последней ступени не купить")
	check(Build.new(HeroStore.load_saved()).at("tents") == Build.MOST, "постройки остались после перезапуска")


## Спасённые острова прирастают: один раз, в любом порядке, до каждого можно дойти, и все снова заняты делом.
func _join(data: IslandData) -> void:
	for isle: String in Homeland.GROW:
		var st := _people(3)
		var camp := Camp.new(st)
		st.done = [isle]
		var land := Homeland.new(data, st)
		var site := Site.new(land, camp.builds, camp.life)
		for h: Dictionary in st.list:
			site.add(h.id, st.team.has(h.id), "rest")
		var at := Content.v2(Homeland.GROW[isle].at)
		var before := site.path(Site.FIRE, at)
		var want := land.waiting()
		st.camp.joined.append_array(want)
		site.greet(want)
		var t := 0.0
		while site.stage == "join" and t < 60.0:
			site.step(DT)
			t += DT
		var way := site.path(Site.FIRE, at)
		check(want == [isle] and land.waiting().is_empty() and land.lands.size() == 2 and site.stage == "free", "«%s» прирос за %.0f с" % [Content.isles[isle].name, t])
		check(not way.is_empty() and way[-1].distance_to(at) < 2.5 and (before.is_empty() or before[-1].distance_to(at) > 2.5), "от костра до него доходят ногами")
		var wood := int(st.camp.wood)
		var food := int(st.camp.food)
		st.camp.part = 0
		for p in camp.life.people:
			p.hurt = 2   # никто не работает, всё утреннее от куска
		camp.routine.quarter(false)
		var g: Dictionary = Homeland.GROW[isle].gift
		check(int(st.camp.wood) - wood >= int(g.get("wood", 0)) and int(st.camp.food) - food >= int(g.get("food", 0)), "утром он даёт обещанное")


## Сохранение 0.9.4: люди строили сами, мест не было.
func _old_save() -> void:
	var st := _people(2)
	st.camp = {"wood": 5, "built": {"tents": 2, "kitchen": 1}, "plan": "kitchen", "paid": true, "labour": 2.0}
	var b := Build.new(st)
	check(b.at("tents") == 2 and b.at("kitchen") == 2 and int(st.camp.wood) == 5, "старое сохранение: начатое достроено, дерево цело")
	check(b.site("tents") >= 0 and b.site("kitchen") >= 0 and b.site("tents") != b.site("kitchen") and not st.camp.has("plan"), "старым постройкам нашлись места")
