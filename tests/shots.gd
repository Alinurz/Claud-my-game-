extends Node
## Снимки для визуальной проверки: godot --path . -- shots ПАПКА [имя ...] | thumbs | bench
## Вид: [остров, погода, поворот, наклон, масштаб, точка] либо имя экрана.

const VIEWS := {
	"home": ["island_01", "clear", 0.62, 37.0, 33.0, Vector3.ZERO], "back": ["island_01", "clear", 3.6, 37.0, 33.0, Vector3.ZERO],
	"village": ["island_01", "clear", 0.5, 33.0, 13.0, Vector3(-4, 0, 5)], "bridge": ["island_01", "clear", 0.35, 32.0, 13.0, Vector3(3, 0, -6)],
	"sunset": ["island_01", "sunset", 0.62, 35.0, 30.0, Vector3.ZERO], "fog": ["island_01", "fog", 0.62, 37.0, 30.0, Vector3.ZERO], "rain": ["island_01", "rain", 0.62, 35.0, 22.0, Vector3(0, 0, 3)],
}
var main: Node
var args: PackedStringArray


func _init(m: Node, a: PackedStringArray) -> void:
	main = m
	args = a


func _ready() -> void:
	main.fade.color.a = 0.0
	Engine.max_fps = 0
	if args[0] == "bench":
		await _world("island_01", "clear")
		var b := Benchmark.new()
		b.stage_time = 3.0
		b.world = main.world
		add_child(b)
		b.finished.connect(func(t: String) -> void:
			print(t)
			get_tree().quit())
		b.run()
		return
	if args[0] == "flow":
		await _flow()
	elif args[0] == "thumbs":
		await _thumbs(args.slice(1))
	else:
		for n in args.slice(2) if args.size() > 2 else PackedStringArray(VIEWS.keys()):
			if VIEWS.has(n):
				var v: Array = VIEWS[n]
				await _world(v[0], v[1])
				main.world.camera.view(v[2], deg_to_rad(v[3]), v[4], v[5])
			elif n.begins_with("isle"):
				await _world(n, "clear")
				main.world.camera.view(0.5, deg_to_rad(40), 34.0)
			else:
				await call("_" + n)
			await _snap(args[1].path_join(n + ".png"))
	get_tree().quit()


func _world(id: String, sky: String) -> void:
	main._drop()
	main.world = World.create(id, sky)
	main.add_child(main.world)
	await get_tree().process_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _snap(path: String) -> void:
	await _frames(5)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)


## Миниатюры для карты похода: круг острова, растворяющийся в прозрачность.
func _thumbs(ids: PackedStringArray) -> void:
	DirAccess.make_dir_recursive_absolute("res://assets/thumbs")
	for id in ids:
		await _world(id, "clear")
		RenderingServer.global_shader_parameter_set("tide_cloud", 0.0)
		main.world.camera.view(0.45, deg_to_rad(46), 47.0)
		await _frames(4)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var h := img.get_height()
		var w := h * 4 / 3
		img = img.get_region(Rect2i((img.get_width() - w) / 2, 0, w, h))
		img.resize(320, 240, Image.INTERPOLATE_LANCZOS)
		img.convert(Image.FORMAT_RGBA8)
		for y in 240:
			for x in 320:
				var c := img.get_pixel(x, y)
				c.a = smoothstep(1.0, 0.74, Vector2((x - 160) / 160.0, (y - 120) / 120.0).length())
				img.set_pixel(x, y, c)
		img.save_png("res://assets/thumbs/%s.png" % id)


## Идущий бой: ботом доводим до нужной секунды без отрисовки.
func _battle_at(id: String, sky: String, diff: float, sec: float, size: float) -> BattleScreen:
	await _world(id, sky)
	var b := BattleScreen.new()
	main._set_screen(b)
	var team: Array = []
	for cls: String in ["sword", "archer", "spear", "heavy", "engineer", "cavalry"]:
		team.append({"cls": cls, "level": 1, "title": UnitTypes.T[cls].title})
	b.setup(main.world, team, WaveMaker.make(diff, 4), 5)
	var bot := BattleBot.new(b.battle)
	var best := Vector2.ZERO
	while b.battle.time < sec or (b.battle.time < sec + 90 and not _clash(b.battle)):
		b.battle.tick()
		bot.think(Battle.TICK)
	for s in b.battle.squads:
		if s.team == 0 and b.battle.squads.any(func(e: Squad) -> bool: return e.team == 1 and e.center.distance_to(s.center) < 1.3):
			best = s.center
	b.toggle_pause()
	main.world.camera.view(0.5, deg_to_rad(36), size, Vector3(best.x, 0, best.y).limit_length(12))
	return b


## Сошлись ли отряды вплотную.
func _clash(b: Battle) -> bool:
	return b.squads.any(func(s: Squad) -> bool: return s.team == 0 and s.men.size() > 6 and b.squads.any(func(e: Squad) -> bool: return e.team == 1 and e.men.size() > 4 and e.center.distance_to(s.center) < 1.3))


func _fight() -> void:
	await _battle_at("island_01", "clear", 4.0, 26, 9.0)


func _war() -> void:
	await _battle_at("isle_03", "clear", 6.0, 90, 24.0)


func _orders() -> void:
	var b := await _battle_at("island_01", "clear", 3.0, 24, 24.0)
	var s := b.battle.player_squads()[2]
	for i in 2:
		b.battle.order(b.battle.player_squads()[i], Vector2i(17 - i * 2, 11))
	main.world.camera.view(0.5, deg_to_rad(42), 20.0, Vector3(2, 0, 2))
	b.select(s)


func _menu() -> void:
	await main.menu()
	await _frames(30)


func _map() -> void:
	main.camp = Campaign.start(11)
	var c: Campaign = main.camp
	for i in 2:
		var n: Dictionary = c.open_nodes()[0]
		c.settle(n, [], {"result": 1, "houses": 6, "alive": []})
	await main.map()
	await _frames(30)


func _camp() -> void:
	await _map()
	main.screen._camp_mode = true
	main.screen._show()


func _result() -> void:
	await _battle_at("isle_02", "sunset", 2.0, 30, 28.0)
	var r := ResultScreen.new()
	main.add_child(r)
	r.setup("Остров спасён", [["house", Ui.INK, "Уцелело домов: 6 из 7"], ["coin", Color("d8a03c"), "Получено монет: 14"], ["skull", Ui.CORAL, "Погибшие командиры: Бажен"]])


## Сквозная проверка настоящими касаниями: меню, карта, бой, итог, снова карта, продолжение после перезапуска.
func _tap(p: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = get_viewport().get_screen_transform() * p
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
	await _frames(3)  # без кадра между нажатием и отпусканием: в облаке кадр длиннее самого касания


func _press(text: String) -> void:
	for b: Button in main.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text.begins_with(text):
			await _tap(b.get_global_rect().get_center())
			return
	print("FAIL нет кнопки ", text)


func _until(ok: Callable, what: String) -> void:
	var t := Time.get_ticks_msec()
	while not ok.call():
		if Time.get_ticks_msec() - t > 25000:
			print("FAIL не дождались: ", what)
			get_tree().quit(1)
			return
		await get_tree().process_frame
	print("ok ", what)


func _flow() -> void:
	Campaign.erase()
	main.camp = null
	main.menu()
	await _until(func() -> bool: return main.screen is MenuScreen and main.fade.color.a < 0.05, "меню")
	await _press("Новый поход")
	await _frames(3)
	await _press("Обычный")
	await _until(func() -> bool: return main.screen is CampaignScreen and main.fade.color.a < 0.05, "карта")
	await _press("В бой")
	await _until(func() -> bool: return main.screen is BattleScreen and main.fade.color.a < 0.05, "бой")
	var b: BattleScreen = main.screen
	var s := b.battle.player_squads()[0]
	var cam: Camera3D = main.world.camera.cam
	await _tap(cam.unproject_position(Vector3(s.men[0].pos.x, s.men[0].y + 0.3, s.men[0].pos.y)))
	print("ok отряд выбран касанием" if b.selected != null else "FAIL отряд не выбран")
	await _frames(12)
	print("ok время замедлено" if b._speed < 0.5 else "FAIL нет замедления")
	var d: IslandData = main.world.data
	var chosen := b.selected
	for c: Vector2i in b.view._reach:
		var p := d.cell_center(c)
		var q := cam.unproject_position(Vector3(p.x, d.height_at(p), p.y))
		if q.x > 500 and q.x < 1000 and q.y > 200 and q.y < 420 and b.cell_under(q) == c and b.squad_at(q) == null and c != chosen.cell:
			await _tap(q)
			print("ok приказ принят" if chosen.cell == c and b.selected == null else "FAIL приказ не принят")
			break
	await _tap(b.hud._cards.get_child(1).get_global_rect().get_center())
	print("ok карточка выбирает отряд" if b.selected == b.battle.player_squads()[1] else "FAIL карточка")
	await _tap(b.hud._pause.get_global_rect().get_center())
	print("ok пауза" if b.paused else "FAIL пауза")
	b.toggle_pause()
	b.select(null)
	var bot := BattleBot.new(b.battle)
	while b.battle.over == 0:
		b.battle.tick()
		bot.think(Battle.TICK)
	await _until(func() -> bool: return main.find_children("*", "ResultScreen", true, false).size() > 0 or main.get_children().any(func(n: Node) -> bool: return n is ResultScreen), "итог боя: %d" % b.battle.over)
	await _press("Дальше")
	await _until(func() -> bool: return main.screen is CampaignScreen and main.fade.color.a < 0.05, "снова карта")
	var l := Campaign.load_saved()
	print("ok поход сохранён: столбец %d, отрядов %d, монет %d" % [l.col, l.heroes.size(), l.coins] if l and l.col == 0 else "FAIL сохранение")
	main.endless()
	await _until(func() -> bool: return main.screen is BattleScreen and main.fade.color.a < 0.05, "осада")
	b = main.screen
	bot = BattleBot.new(b.battle)
	for i in 20000:
		if b.battle.over != 0:
			break
		b.battle.tick()
		bot.think(Battle.TICK)
		if i % 20 == 0:
			b._endless_more()
	print("осада: волна %d, время %.0f" % [b.battle.wave, b.battle.time])
	main.walk()
	await _until(func() -> bool: return main.screen is WalkScreen and main.fade.color.a < 0.05, "прогулка")


## Вблизи: рукопашная, стрелы и горящий дом.
func _melee() -> void:
	var b := await _battle_at("island_01", "clear", 6.0, 20, 9.0)
	var e := b.battle.add_squad(1, "e_grunt", 12, Vector2i(9, 11))
	var brute := b.battle.add_squad(1, "e_giant", 1, Vector2i(10, 11))
	b.battle.add_squad(1, "e_leaper", 5, Vector2i(11, 10))
	var s := b.battle.add_squad(0, "sword", 14, Vector2i(9, 12))
	b.battle.add_squad(0, "archer", 12, Vector2i(11, 12))
	var h := b.battle.houses[0]
	for i in 70:
		h.heat = 2.0
		b.battle.tick()
		b.view.sync(1.0)
		if i % 8 == 0:
			await _frames(1)
	h.hp = h.max_hp * 0.3
	var p := (e.center + s.center + brute.center) / 3.0
	main.world.camera.view(0.4, deg_to_rad(34), 7.5, Vector3(p.x, 0, p.y))
	await _frames(25)
