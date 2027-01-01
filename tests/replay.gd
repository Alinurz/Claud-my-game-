extends SceneTree
## Повтор вылазки из рассказа игрока: godot --headless --path . --script tests/replay.gd -- ФАЙЛ [С КАКОЙ СЕКУНДЫ]
## Печатает слова, решения и события. Если расчёт разошёлся с телефоном, последние секунды берутся со снимка.


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var got := Report.read(FileAccess.get_file_as_string(a[0]))
	if got.is_empty() or not got.run.has("start") or got.run.start.is_empty():
		print("В файле нет вылазки" if not got.is_empty() else "Файл не читается")
		quit(1)
		return
	print(FileAccess.get_file_as_string(a[0]).get_slice(Report.CUT, 0))
	var from := float(a[1]) if a.size() > 1 else 0.0
	var run: Dictionary = got.run
	var d := IslandData.open(Content.map_of(run.start.place))
	print("Знаки: ", run.tape)
	var so := Report.replay(run, d, 0)
	_listen(so, from)
	var i := 0
	while so.steps < int(run.steps) and so.result == 0:
		while i < run.tape.size() and int(run.tape[i][0]) <= so.steps:
			if int(run.tape[i][0]) > 0:
				so.again(run.tape[i])
			i += 1
		so.step(1.0 / 60.0)
	_state("Повтор", so)
	if not run.snaps.is_empty():
		var s := Sortie.new()
		s.setup(d, run.start.team, run.start.seed, run.start.hard, run.start.place, run.start.level)
		SortieSave.unpack(s, run.snaps[-1])
		_state("На телефоне (снимок)", s)
	quit()


func _listen(so: Sortie, from: float) -> void:
	so.said.connect(func(b: Body, _mood: String, t: String) -> void:
		if so.time >= from: print("%6.1f  %s: %s" % [so.time, b.hero.get("name", b.cls), t]))
	so.event.connect(func(kind: String, _at: Vector3, who: Variant) -> void:
		if so.time >= from and kind in ["tide", "scheme", "death", "down", "left", "fled", "refused", "boat"]:
			print("%6.1f  [%s] %s" % [so.time, kind, who.hero.get("name", who.cls) if who is Body else who]))


func _state(title: String, so: Sortie) -> void:
	print("%s: %.1f с, итог %d" % [title, so.time, so.result])
	for b in so.heroes:
		print("   %s: здоровье %.0f из %.0f, страх %.2f, %s, почему: %s" % [b.hero.name, b.hp, b.max_hp, b.fear, "погиб" if b.dead else "лежит" if b.down else "в лодке" if b.aboard else b.act, b.why])
