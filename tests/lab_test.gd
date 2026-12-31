extends SceneTree
## Регуляторы, мастерская и «Сообщить»: пути файлов раздельные, запись вылазки повторяется шаг в шаг.
var bad := 0


func ok(yes: bool, what: String) -> void:
	bad += 0 if yes else 1
	print("ok " if yes else "FAIL ", what)


func _initialize() -> void:
	HeroStore.path = "user://t_heroes.json"
	SortieSave.path = "user://t_sortie.dat"
	Absence.path = "user://t_away.json"
	HeroStore.wipe()
	var real := HeroStore.load_saved()
	Lab.fill(real, 6, 3)
	real.depth = 2
	real.save()
	var was := FileAccess.get_file_as_string(HeroStore.path)
	HeroStore.use("lab")
	HeroStore.wipe()
	var st := HeroStore.load_saved()
	Lab.fill(st, 6, 4)
	Camp.new(st).live(8 * Routine.PARTS)
	ok(st.camp.report.days > 7.9 and st.list.size() == 6, "лагерь мастерской прожил 8 дней, все живы")
	st.set_rules({"fear": 0, "clumsy": 900, "them": {"e_brute": 9, "e_bow": 3, "нет": 5}})
	st.save()
	ok(HeroRules.now.clumsy == 200 and HeroRules.now.them == {"e_brute": 4, "e_bow": 3}, "регуляторы в пределах: %s" % HeroRules.now)
	st = HeroStore.load_saved()
	ok(st.rules.fear == 0 and st.rules.them.size() == 2, "регуляторы сохраняются")
	var d := IslandData.open("shore_01")
	var so := _play(d, st, 9000)
	ok(so.heroes.all(func(b: Body) -> bool: return b.craft <= 1.0), "умение в пределах")
	ok(so.start.rules.them.size() == 2 and so.tape.size() > 3, "запись ведётся, знаков %d" % so.tape.size())
	# рассказ, чтение, повтор
	var text := Report.make(so)
	var back := Report.read(text)
	ok(not back.is_empty() and back.run.steps == so.steps, "рассказ читается, %d КБ" % (text.length() / 1024))
	var again := Report.replay(back.run, d)
	ok(_same(so, again), "повтор совпал шаг в шаг: шаг %d, итог %d" % [again.steps, again.result])
	var cut := Sortie.new()
	cut.setup(d, back.run.start.team, back.run.start.seed, back.run.start.hard, back.run.start.place, back.run.start.level)
	SortieSave.unpack(cut, back.run.snaps[-1])
	ok(_same(so, cut) and cut.tape.size() == so.tape.size(), "снимок из рассказа тот же")
	HeroStore.wipe()
	HeroStore.use("")
	ok(HeroStore.path == "user://t_heroes.json" and FileAccess.get_file_as_string(HeroStore.path) == was, "настоящие люди не тронуты")
	real = HeroStore.load_saved()
	ok(HeroRules.now == HeroRules.fresh() and real.depth == 2, "у настоящих людей свои регуляторы")
	HeroStore.wipe()
	print("Провалено %d" % bad)
	quit(1 if bad else 0)


func _play(d: IslandData, st: HeroStore, most: int) -> Sortie:
	var so := Sortie.new()
	so.setup(d, st.crew(), 77, st.threat(), "shore_01", 3)
	for i in most:
		if so.result != 0:
			break
		if i % 700 == 300:
			so.sign_to([so.heroes[i / 700 % 5]], "go", so.camp + Vector2(i % 3, 1.0))
		if i % 1500 == 900:
			so.order_free(so.heroes)
		if i == 1200 and not so.foes.is_empty():
			so.sign_to(so.heroes, "kill", so.foes[0].pos, so.foes[0])
		so.step(1.0 / 60.0)
	return so


func _same(a: Sortie, b: Sortie) -> bool:
	return a.steps == b.steps and a.result == b.result and a.rng.state == b.rng.state and a.heroes.map(func(x: Body) -> Array: return [x.pos, x.hp, x.dead]) == b.heroes.map(func(x: Body) -> Array: return [x.pos, x.hp, x.dead])
