extends Node
## Приложение: переходы между меню, лагерем, вылазкой и прогулкой; настройки и звук моря.

const SETTINGS := "user://settings.cfg"

var world: World
var screen: Node
var settings := {"sound": true, "fps60": true, "quality": Quality.AUTO, "quality_found": "", "full": true, "buzz": true, "closeup": true, "overlook": false, "fps": false}
var quality := Quality.new()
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
	fade.color = Look.color("fade")
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(fade)
	_hint = Ui.label("Из тумана поднимается новый остров", Look.px("text_head"), true, Ui.SOFT)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_hint.visible = false
	top.add_child(_hint)
	add_child(top)
	var f := ConfigFile.new()
	if f.load(SETTINGS) == OK:
		for k: String in settings:
			settings[k] = f.get_value("main", k, settings[k])
	add_child(quality)
	quality.choose(settings.quality, settings.quality_found)
	quality.lowered.connect(func(level: String) -> void:
		settings.quality_found = level
		save_settings()
		_show_settings())
	_full_screen()
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and OS.has_feature("editor"):   # снимки и проверки касаниями, в самой игре их нет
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
	quality.dress(world)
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
	m.setup()
	m.picked.connect(_on_menu)
	m.setting_changed.connect(set_setting)
	_show_settings()
	_cover(0.0)


func _on_menu(what: String) -> void:
	match what:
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
		"measure":
			measure()
		"quit":
			get_tree().quit()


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
	await open_world(Content.camp.home.isle, "clear")
	world.camera.input_enabled = false
	var s := HeroesScreen.new()
	_set_screen(s)
	s.setup(store, world, news)
	s.left.connect(menu)
	s.trial.connect(trial)
	s.go.connect(func(team: Array) -> void: sortie(s.store, team))
	_cover(0.0)


## Небо у каждой земли своё, у остальных островов usual.
func sky_of(id: String, usual: String) -> String:
	return Content.lands.lands[Content.lands.isles[id].land].sky if Content.lands.isles.has(id) else usual


## Вылазка пятёрки. Погибшие погибают навсегда, итог пишется сразу.
func sortie(store: HeroStore, team: Array, saved := {}) -> void:
	var place: String = saved.get("place", store.isle)
	var map := Content.map_of(place)
	await open_world(map, sky_of(map, "tide"))
	var b := SortieScreen.new()
	_set_screen(b)
	b.setting_changed.connect(set_setting)
	b.setup(world, team, randi(), store.threat(), saved, store.level, place)
	b.so.event.connect(func(kind: String, _at: Vector3, who: Variant) -> void:
		if kind == "death" and who.team == 0:
			store.bury(who, place)
			b.keep())
	b.keep()
	_cover(0.0)
	var so: Sortie = await b.finished
	var got := store.settle(so)
	var news := Camp.new(store).evening(so)
	SortieSave.clear()
	var res := SortieResult.new()
	add_child(res)
	res.setup(so, got)
	await res.closed
	res.queue_free()
	heroes(store, news)


## «Проба оружия»: выбор и бой на ровной площадке. Ничего не сохраняет, обратно в мастерскую.
func trial() -> void:
	await open_world(Trial.ISLE, "clear")
	world.camera.view(0.0, deg_to_rad(41), 9.0, Vector3.ZERO)
	world.camera.input_enabled = false
	var s := TrialScreen.new()
	_set_screen(s)
	s.setup()
	s.left.connect(heroes)
	s.go.connect(_trial_fight)
	_cover(0.0)


func _trial_fight() -> void:
	await open_world(Trial.ISLE, "clear")
	HeroRules.now = Trial.rules()
	var b := SortieScreen.new()
	b.demo = true
	_set_screen(b)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	b.setup(world, Trial.team(rng), randi(), 1.0, {}, Trial.foe_level())
	b.setting_changed.connect(set_setting)
	b.again.connect(_trial_fight)
	b.left.connect(trial)
	_cover(0.0)


func walk(told := "", id := "island_01") -> void:
	await open_world(id, sky_of(id, "clear"))
	var w := WalkScreen.new()
	_set_screen(w)
	w.setup(self)
	if told != "":
		w.hud.report(told)
	_cover(0.0)


## Замер скорости в том, во что играют: вылазка и лагерь.
func measure(sec := 8.0) -> void:
	var b := Benchmark.new()
	b.app = self
	b.stage_time = sec
	add_child(b)
	quality.watching = false
	var told := await b.run()
	quality.watching = true
	b.queue_free()
	print(told)
	walk(told)


# ---------- настройки ----------
func set_setting(key: String, value: Variant) -> void:
	if key == "simple":
		Quality.ask_simple(value)
	else:
		settings[key] = value
	if key == "quality":
		settings.quality_found = ""   # «Авто» заново начинает с догадки по видеочипу
		quality.choose(value)
	elif key == "full":
		_full_screen()
	apply_settings()
	save_settings()
	_show_settings()


func _show_settings() -> void:
	if screen is MenuScreen or screen is WalkScreen:
		screen.show_settings(settings, quality.level)


## Окно есть только на ПК, и только у собранной игры: проверкам нужен свой размер.
func _full_screen() -> void:
	if Ui.PC and not OS.has_feature("editor"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if settings.full else DisplayServer.WINDOW_MODE_WINDOWED)


func save_settings() -> void:
	var f := ConfigFile.new()
	for k: String in settings:
		f.set_value("main", k, settings[k])
	f.save(SETTINGS)


func apply_settings() -> void:
	Engine.max_fps = 60 if settings.fps60 else 30
	Sfx.enabled = settings.sound
	SortieScreen.haptics = settings.buzz
	Closeup.on = settings.closeup
	SortieScreen.overlook = settings.overlook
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
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		Absence.back()
		if screen is HeroesScreen:
			screen.returned()
		sound.stream_paused = false
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and fade.color.a < 0.05:
		_back()


## Системная кнопка «назад» и Esc: из боя без вопроса не выходим.
func _back() -> void:
	if screen is SortieScreen:
		screen.toggle_menu()
	elif screen is MenuScreen:
		if not screen.close_settings() and not Ui.PC:   # на ПК для выхода есть кнопка: Esc жмут и по привычке
			get_tree().quit()
	elif screen is HeroesScreen and screen.building():
		screen.step_back()
	else:
		menu()


## Клавиши на ПК: Esc назад, пробел пауза, F11 окно или весь экран.
func _unhandled_key_input(e: InputEvent) -> void:
	if not e is InputEventKey or not e.pressed or e.echo or fade.color.a > 0.05:
		return
	match e.keycode:
		KEY_ESCAPE:
			_back()
		KEY_SPACE:
			if screen is SortieScreen:
				screen.toggle_pause()
		KEY_F11:
			set_setting("full", not settings.full)
