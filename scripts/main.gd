extends Node
## Приложение: переходы между меню, картой похода, боем и прогулкой; настройки и звук моря.

const SETTINGS := "user://settings.cfg"

var world: World
var screen: Node
var camp: Campaign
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
	camp = Campaign.load_saved()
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
	m.setup(camp != null and camp.finished == 0, int(settings.record), BattleSave.load_saved().get("info", {}).get("mode", ""))
	m.picked.connect(_on_menu)
	_cover(0.0)


func _on_menu(what: String) -> void:
	match what:
		"new0", "new1", "new2":
			camp = Campaign.start(randi(), int(what.right(1)), Settlement.saved())
			camp.save()
			BattleSave.erase()
			map()
		"continue":
			var d := BattleSave.load_saved("camp")
			if d.is_empty() or d.info.node >= camp.nodes.size() or camp.nodes[d.info.node].state != "open":
				map()
			else:
				fight(camp.nodes[d.info.node], d.info.ids, d.state)
		"endless":
			endless(BattleSave.load_saved("siege"))
		"walk":
			walk()
		"heroes":
			heroes()
		"menu":
			menu()
		_:
			if what.begins_with("arena"):
				arena(int(what.trim_prefix("arena")))


func map() -> void:
	await _cover(1.0)
	_drop()
	var s := CampaignScreen.new()
	_set_screen(s)
	s.setup(camp)
	s.left.connect(menu)
	s.battle_chosen.connect(fight)
	s.settlement.connect(settlement)
	_cover(0.0)


## Поселение на своём острове. После покупки остров собирается заново, уже с новой постройкой.
func settlement(what := "") -> void:
	await _cover(1.0)
	_drop()
	world = World.create("island_01", "sunset" if camp.battles % 3 == 2 else "clear")
	Settlement.prune(world.data, camp.built)
	add_child(world)
	apply_settings()
	var s := SettlementScreen.new()
	_set_screen(s)
	world.camera.view(0.62, deg_to_rad(38), 27.0, Vector3(3, 0, 1))
	s.setup(camp, world, what)
	if what != "":
		s.just_built = true
		s._show()
		s._look()
	s.left.connect(map)
	s.rebuilt.connect(func() -> void: settlement(s.chosen))
	_cover(0.0)


func fight(node: Dictionary, ids: Array, state := {}) -> void:
	await open_world(node.island, node.weather)
	var b := BattleScreen.new()
	b.tutorial = camp.battles == 0
	b.supplies = camp.supplies(node)
	b.lighthouse = camp.level_of("light")
	b.free_tower = b.lighthouse >= 3
	b.hold = node.get("hold", 0.0)
	b.info = {"mode": "camp", "node": node.id, "ids": ids}
	b.state = state
	b.left.connect(menu)
	_set_screen(b)
	b.setup(world, camp.team(ids), camp.waves(node), camp.seed_value + node.id)
	_cover(0.0)
	var r: Dictionary = await b.finished
	var got := camp.settle(node, ids, r)
	camp.save()
	BattleSave.erase()
	var lines: Array = [["house", Ui.INK, "Уцелело домов: %d из %d" % [r.houses, r.total]], ["skull", Ui.INK, "Повержено налётчиков: %d" % r.kills]]
	if got.coins > 0:
		lines.append(["coin", Color("d8a03c"), "Получено монет: %d" % got.coins])
	if got.recruit:
		lines.append(["recruit", Color("d8a03c"), "К походу примыкает %s, %s" % [got.recruit.name, String(UnitTypes.T[got.recruit.cls].title).to_lower()]])
	if got.relic != "":
		lines.append(["relic", Color("d8a03c"), "%s. %s" % Roster.RELICS[got.relic]])
	if not got.saved_by.is_empty():
		lines.append(["recruit", Color("5fae69"), "Пришли добровольцы: %s" % ", ".join(got.saved_by)])
	if not got.saved.is_empty():
		lines.append(["house", Color("5fae69"), "Лечебница выходила: %s" % ", ".join(got.saved)])
	if not got.fallen.is_empty():
		lines.append(["skull", Ui.CORAL, "Погибшие командиры: %s" % ", ".join(got.fallen)])
	var res := ResultScreen.new()
	add_child(res)
	res.setup("Остров спасён" if r.result > 0 else "Остров потерян", lines)
	await res.closed
	res.queue_free()
	if camp.finished != 0:
		await _ending()
	else:
		map()


func _ending() -> void:
	var res := ResultScreen.new()
	add_child(res)
	var won := camp.finished > 0
	res.setup("Вторжение отбито. Прилив отступил" if won else "Поход окончен", [["star" if won else "skull", Color("d8a03c") if won else Ui.CORAL, "Боёв: %d. Погибших командиров: %d" % [camp.battles, camp.fallen.size()]], ["house", Color("5fae69"), "Поселение остаётся с вами и поможет в новом походе"]], "В меню")
	await res.closed
	res.queue_free()
	Campaign.erase()
	camp = null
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
		settings.siege = b.rules.duplicate()
		save_settings())
	b.left.connect(menu)
	_set_screen(b)
	var team: Array = []
	for cls: String in Siege.TEAM.slice(0, b.rules.own):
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


func arena(n: int) -> void:
	await open_world(Arena.ISLAND, "clear")
	var b := BattleScreen.new()
	b.arena = n
	b.left.connect(menu)
	_set_screen(b)
	b.setup(world, [], [], randi())
	_cover(0.0)
	var r: Dictionary = await b.finished
	var res := ResultScreen.new()
	add_child(res)
	res.setup("Победа" if r.result > 0 else "Поражение", [["recruit", Color("5fae69"), "Своих уцелело: %d из %d" % [b.battle.count(0), r.men]], ["skull", Ui.INK, "Врагов повержено: %d" % r.kills], ["sword", Ui.INK, "Бой длился %d с" % r.time]], "К арене")
	await res.closed
	res.queue_free()
	await menu()
	(screen as MenuScreen).arena()


## Лагерь героев: люди, призыв, память.
func heroes(store: HeroStore = null, news := []) -> void:
	if store == null:
		store = HeroStore.load_saved()
		var saved := SortieSave.read()
		if not saved.is_empty():   # игру закрыли посреди вылазки
			sortie(store, [], saved)
			return
	await open_world("shore_01", "tide")
	world.camera.input_enabled = false
	var s := HeroesScreen.new()
	_set_screen(s)
	s.setup(store, world, news)
	s.left.connect(menu)
	s.go.connect(func(team: Array) -> void: sortie(s.store, team))
	_cover(0.0)


## Вылазка пятёрки. Погибшие погибают навсегда, итог пишется сразу.
func sortie(store: HeroStore, team: Array, saved := {}) -> void:
	await open_world("shore_01", "tide")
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
	var got := store.settle(so, "shore_01")
	var news := Camp.new(store).evening(so, "shore_01")
	SortieSave.clear()
	var res := SortieResult.new()
	add_child(res)
	res.setup(so, got)
	await res.closed
	res.queue_free()
	heroes(store, news)


func walk() -> void:
	await open_world("island_01", "clear")
	var w := WalkScreen.new()
	_set_screen(w)
	w.setup(self)
	_cover(0.0)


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
		if screen is SettlementScreen:
			map()
		elif screen is BattleScreen:
			screen.hud.toggle_menu()
		elif screen is CampaignScreen:
			screen.go_back()
		elif screen is SortieScreen:
			screen.toggle_menu()
		elif screen is MenuScreen:
			get_tree().quit()
		else:
			menu()
