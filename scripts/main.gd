extends Node
## Приложение: переходы между меню, картой похода, боем и прогулкой; настройки и звук моря.

const SETTINGS := "user://settings.cfg"

var world: World
var screen: Node
var settings := {"sound": true, "fps60": true, "shadows": true, "buzz": true, "own": true, "fps": false, "record": 0, "siege": {}}
var sound := AudioStreamPlayer.new()
var fade := ColorRect.new()
var _hint: Label


func _ready() -> void:
	Absence.back(int(Time.get_unix_time_from_system()), HeroStore.seen())
	add_child(Sfx.new())
	sound.stream = preload("res://assets/audio/sea.ogg")
	(sound.stream as AudioStreamOggVorbis).loop = true
	sound.volume_db = -11.0
	add_child(sound)
	var top := CanvasLayer.new()
	top.layer = 20
	fade.color = Color("dfeae6")
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(fade)
	_hint = Ui.label("Из тумана поднимается новый остров", 28, true, Ui.SOFT)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_hint.visible = false
	top.add_child(_hint)
	add_child(top)
	var f := ConfigFile.new()
	if f.load(SETTINGS) == OK:
		for k: String in settings:
			settings[k] = f.get_value("main", k, settings[k])
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and OS.has_feature("pc"):
		add_child(load("res://tests/shots.gd").new(self, args))
		return
	menu()


# ---------- переходы ----------
func _cover(to: float) -> void:
	fade.mouse_filter = Control.MOUSE_FILTER_STOP if to > 0.5 else Control.MOUSE_FILTER_IGNORE  # пока экран меняется, касания не проходят
	var t := create_tween()
	t.tween_property(fade, "color:a", to, 0.35)
	await t.finished


func open_world(id: String, sky: String) -> void:
	await _cover(1.0)
	_drop()
	var made: IslandData = null
	if IslandMaker.is_new(id):
		# остров создаётся в фоне, чтобы экран не замирал
		_hint.visible = true
		var box := [null]
		var job := WorkerThreadPool.add_task(func() -> void: box[0] = IslandMaker.make(id), true)
		while not WorkerThreadPool.is_task_completed(job):
			await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(job)
		made = box[0]
		_hint.visible = false
	world = World.create(id, sky, made)
	add_child(world)
	apply_settings()


func _drop() -> void:
	for n: Node in [screen, world]:
		if n:
			remove_child(n)
			n.queue_free()
	screen = null
	world = null


func _set_screen(s: Node) -> void:
	screen = s
	add_child(s)


func menu() -> void:
	await open_world("island_01", "clear")
	world.camera.view(0.62, deg_to_rad(33), 25.0, Vector3(-7, 0, 1).rotated(Vector3.UP, 0.62))
	world.camera.input_enabled = false
	var m := MenuScreen.new()
	_set_screen(m)
	m.setup(int(settings.record), BattleSave.load_saved().get("info", {}).get("mode", ""))
	m.picked.connect(_on_menu)
	_cover(0.0)


func _on_menu(what: String) -> void:
	match what:
		"endless":
			endless(BattleSave.load_saved("siege"))
		"walk":
			walk()
		"heroes":
			HeroStore.use("")
			heroes()
		"lab":
			HeroStore.use("lab")
			heroes()
		"menu":
			menu()


func endless(saved := {}) -> void:
	var info: Dictionary = saved.get("info", {"mode": "siege", "island": "new_%d" % (randi() % 1000000), "sky": _siege_sky()})  # каждая осада на новом острове
	await open_world(info.island, info.sky)
	var b := BattleScreen.new()
	b.endless = true
	b.difficulty = 1.5
	b.supplies = 6
	b.info = info
	b.state = saved.get("state", {})
	b.rules = Siege.clean(settings.siege)
	b.rules_changed.connect(func() -> void:
		settings.siege = b.rules.duplicate(true)
		save_settings())
	b.left.connect(menu)
	_set_screen(b)
	var team: Array = []
	for cls: String in Siege.team(b.rules):
		team.append({"cls": cls, "level": 1, "title": UnitTypes.T[cls].title})
	b.setup(world, team, WaveMaker.make(1.5, randi(), 3), randi())
	_cover(0.0)
	var r: Dictionary = await b.finished
	BattleSave.erase()
	var best: bool = not r.tuned and r.wave > int(settings.record)
	if best:
		settings.record = r.wave
		save_settings()
	var res := ResultScreen.new()
	add_child(res)
	res.setup("Новый рекорд" if best else "Осада окончена", [["ship", Ui.INK, "Волн отбито: %d. %s" % [r.wave - 1, "Свои правила, в рекорд не идёт" if r.tuned else "Лучший результат: %d" % int(settings.record)]], ["skull", Ui.INK, "Повержено налётчиков: %d" % r.kills]], "В меню")
	await res.closed
	res.queue_free()
	menu()


func _siege_sky() -> String:
	var id: String = Siege.SKY[Siege.clean(settings.siege).sky]
	return id if Weather.PRESETS.has(id) else ["clear", "sunset"].pick_random()


## Лагерь героев: люди, призыв, память.
func heroes(store: HeroStore = null, news := []) -> void:
	if store == null:
		store = HeroStore.load_saved()
		if HeroStore.lab and store.list.is_empty() and store.fallen.is_empty():
			Lab.fill(store)
		var saved := SortieSave.read()
		if not saved.is_empty():   # игру закрыли посреди вылазки
			sortie(store, [], saved)
			return
	await open_world(Sortie.PLACE, "tide")
	world.camera.input_enabled = false
	var s := HeroesScreen.new()
	_set_screen(s)
	s.setup(store, world, news)
	s.left.connect(menu)
	s.go.connect(func(team: Array) -> void: sortie(s.store, team))
	_cover(0.0)


## Вылазка пятёрки. Погибшие погибают навсегда, итог пишется сразу.
func sortie(store: HeroStore, team: Array, saved := {}) -> void:
	await open_world(Sortie.PLACE, "tide")
	var b := SortieScreen.new()
	_set_screen(b)
	b.setup(world, team, randi(), store.threat(), saved, store.level)
	b.so.event.connect(func(kind: String, _at: Vector3, who: Variant) -> void:
		if kind == "death" and who.team == 0:
			store.bury(who)
			b.keep())
	b.keep()
	_cover(0.0)
	var so: Sortie = await b.finished
	var got := store.settle(so, Sortie.PLACE)
	var news := Camp.new(store).evening(so, Sortie.PLACE)
	SortieSave.clear()
	var res := SortieResult.new()
	add_child(res)
	res.setup(so, got)
	await res.closed
	res.queue_free()
	heroes(store, news)


func walk(told := "") -> void:
	await open_world("island_01", "clear")
	var w := WalkScreen.new()
	_set_screen(w)
	w.setup(self)
	if told != "":
		w.hud.report(told)
	_cover(0.0)


## Замер скорости в том, во что играют: вылазка, лагерь, осада.
func measure(sec := 8.0) -> void:
	var b := Benchmark.new()
	b.app = self
	b.stage_time = sec
	add_child(b)
	var told := await b.run()
	b.queue_free()
	print(told)
	walk(told)


# ---------- настройки ----------
func set_setting(key: String, value: Variant) -> void:
	settings[key] = value
	apply_settings()
	save_settings()


func save_settings() -> void:
	var f := ConfigFile.new()
	for k: String in settings:
		f.set_value("main", k, settings[k])
	f.save(SETTINGS)


func apply_settings() -> void:
	Engine.max_fps = 60 if settings.fps60 else 30
	Sfx.enabled = settings.sound
	BattleScreen.haptics = settings.buzz
	BattleScreen.self_rule = settings.own
	if world:
		world.weather.sun.shadow_enabled = settings.shadows
	if settings.sound and not sound.playing:
		sound.play()
	elif not settings.sound:
		sound.stop()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_EXIT_TREE]:
		Absence.leave()
	if what == NOTIFICATION_APPLICATION_PAUSED:
		sound.stream_paused = true
		if screen is SortieScreen:
			if not screen.paused:
				screen.toggle_pause()
			screen.keep()
		if screen is BattleScreen and not screen.paused:
			screen.toggle_pause()  # звонок не должен стоить острова
		if screen is BattleScreen:
			screen.save()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		Absence.back()
		if screen is HeroesScreen:
			screen.returned()
		sound.stream_paused = false
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and fade.color.a < 0.05:
		# системная кнопка «назад»: из боя без вопроса не выходим
		if screen is BattleScreen:
			screen.hud.toggle_menu()
		elif screen is SortieScreen:
			screen.toggle_menu()
		elif screen is MenuScreen:
			get_tree().quit()
		else:
			menu()
