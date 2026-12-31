class_name Report
extends RefCounted
## «Сообщить»: всё, по чему вылазку можно повторить на компьютере разработки. Никуда не отправляется сам:
## игрок сохраняет файл или копирует текст. Внутри люди, регуляторы, зерно, знаки Голоса и снимки последних секунд.
## Повтор: tests/replay.gd -- ФАЙЛ.

const CUT := "=====ДАННЫЕ====="
static var snaps: Array = []      ## последние снимки вылазки: расчёт на телефоне и здесь может разойтись в мелочах


## Снимок раз в 8 секунд; хранятся два последних.
static func snap(so: Sortie) -> void:
	snaps.append(SortieSave.pack(so, Content.place))
	if snaps.size() > 2:
		snaps.pop_front()


## Вылазка кончилась: её ещё можно приложить к рассказу из лагеря.
static func close(so: Sortie) -> void:
	var f := FileAccess.open((HeroStore.path + ".last"), FileAccess.WRITE)
	if f:
		f.store_var(_run(so))
	snaps = []


static func _run(so: Sortie) -> Dictionary:
	return {"tape": so.tape, "start": so.start, "snaps": snaps, "result": so.result, "steps": so.steps}


static func _last() -> Dictionary:
	var f := FileAccess.open((HeroStore.path + ".last"), FileAccess.READ) if FileAccess.file_exists((HeroStore.path + ".last")) else null
	var d: Variant = f.get_var() if f else null
	return d if d is Dictionary else {}


static func make(so: Sortie = null) -> String:
	var store := HeroStore._read(HeroStore.path)
	var run := _last()
	if so:
		snap(so)
		run = _run(so)
	var ver: String = ProjectSettings.get_setting("application/config/version", "")
	var head := ["ПРИЛИВ %s, рассказ игрока" % ver, "Где: %s%s" % ["вылазка, %d с" % so.time if so else "лагерь", ", мастерская" if HeroStore.lab else ""]]
	head.append("Регуляторы: %s" % JSON.stringify(HeroRules.now))
	if so:
		for b in so.heroes:
			head.append("%s, %s, уровень %d: %s" % [b.hero.name, HeroMaker.title(b.hero), b.hero.level, "погиб" if b.dead else "в лодке" if b.aboard else "лежит" if b.down else b.why if b.why != "" else "в деле"])
	var data := {"version": ver, "rules": HeroRules.now, "store": store, "run": run}
	return "\n".join(head) + "\n" + CUT + "\n" + Marshalls.raw_to_base64(var_to_bytes(data).compress(FileAccess.COMPRESSION_GZIP)) + "\n"


static func read(text: String) -> Dictionary:
	if not CUT in text:
		return {}
	var raw := Marshalls.base64_to_raw(text.get_slice(CUT, 1).replace("\n", "").replace(" ", "").strip_edges())
	var d: Variant = bytes_to_var(raw.decompress_dynamic(1 << 26, FileAccess.COMPRESSION_GZIP))
	return d if d is Dictionary else {}


## Повторяет вылазку с начала теми же знаками. until: до какого шага.
static func replay(run: Dictionary, d: IslandData, until := -1) -> Sortie:
	var s: Dictionary = run.start
	HeroRules.now = HeroRules.clean(s.rules)
	var so := Sortie.new()
	so.setup(d, s.team, s.seed, s.hard, s.place, s.level)
	var last := int(run.steps) if until < 0 else until
	var i := 0
	while true:
		while i < run.tape.size() and int(run.tape[i][0]) <= so.steps:
			so.again(run.tape[i])
			i += 1
		if so.steps >= last or so.result != 0:
			break
		so.step(1.0 / 60.0)
	return so
