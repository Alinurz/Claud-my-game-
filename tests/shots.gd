extends Node
## Снимки для визуальной проверки: godot --path . -- shots ПАПКА [имя ...] | thumbs | bench
## Вид: [остров, погода, поворот, наклон, масштаб, точка] либо имя экрана.

const VIEWS := {
	"home": ["island_01", "clear", 0.62, 37.0, 33.0, Vector3.ZERO], "back": ["island_01", "clear", 3.6, 37.0, 33.0, Vector3.ZERO],
	"village": ["island_01", "clear", 0.5, 33.0, 13.0, Vector3(-4, 0, 5)], "bridge": ["island_01", "clear", 0.35, 32.0, 13.0, Vector3(3, 0, -6)],
	"low": ["island_01", "clear", 0.62, 10.0, 30.0, Vector3.ZERO], "low2": ["isle_07", "sunset", 0.9, 14.0, 15.0, Vector3(0, 0, 3)], "low3": ["isle_18", "clear", 2.2, 10.0, 12.0, Vector3(0, 0, 3)],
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
	elif args[0] == "away":
		await _away()
	elif args[0] == "heroes":
		await _heroes()
	elif args[0] == "near":
		await _near()
	elif args[0] == "fits":
		await _fits()
	elif args[0] == "thumbs":
		await _thumbs(args.slice(1))
	else:
		for n in args.slice(2) if args.size() > 2 else PackedStringArray(VIEWS.keys()):
			if VIEWS.has(n):
				var v: Array = VIEWS[n]
				await _world(v[0], v[1])
				main.world.camera.view(v[2], deg_to_rad(v[3]), v[4], v[5])
			elif n.begins_with("isle") or n.begins_with("new_"):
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


## Все кнопки на всех экранах должны целиком помещаться на экране телефона.
func _check_fit(what: String) -> void:
	await _frames(3)
	var view := get_viewport().get_visible_rect()
	var out: Array = []
	for n: Node in main.find_children("*", "Control", true, false):
		var c := n as Control
		if not c.is_visible_in_tree() or not (c is BaseButton or c is BuyButton or c is RoundButton or c is BattleHud.SquadCard):
			continue
		var p := c.get_parent()
		while p and not p is ScrollContainer:
			p = p.get_parent()
		if p == null and not view.grow(1.0).encloses(c.get_global_rect()):
			out.append([c.get("text"), c.get_global_rect()])
	var long: Array = []
	for n: Node in main.find_children("*", "ScrollContainer", true, false):
		var sc := n as ScrollContainer
		if sc.is_visible_in_tree() and sc.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED and sc.get_child(0).size.y > sc.size.y + 1.0:
			long.append(roundi(sc.get_child(0).size.y - sc.size.y))
	print("%s %s%s%s" % ["ok" if out.is_empty() else "FAIL", what, "" if out.is_empty() else ": за краем %s" % str(out), "" if long.is_empty() else " (прокрутка на %s)" % str(long)])


func _fits() -> void:
	for lv in [0, 1, 3]:
		main.camp = Campaign.start(4)
		main.camp.coins = 60
		for k: String in Settlement.B:
			main.camp.built[k] = lv
		main.camp.stock()
		for k: String in [""] + Settlement.B.keys():
			await main.settlement(k)
			await _check_fit("поселение %s, ступень %d" % [k, lv])
			if k == "market" and lv > 0:
				for i in main.camp.shop.size():
					main.screen.ware = i
					main.screen._show()
					await _check_fit("лавка, товар %d из %d" % [i + 1, main.camp.shop.size()])
				if lv == 3:
					await _snap("/tmp/shots/fit_market.png")
	await main.menu()
	main.screen.arena()
	await _check_fit("список арены")
	await _snap("/tmp/shots/fit_arena.png")
	await _map()
	while main.camp.heroes.size() < 12:
		main.camp.heroes.append(main.camp.heroes[main.camp.heroes.size() % 3].duplicate())
	for n: Dictionary in main.camp.nodes:
		n.state = "open"
		if n.has("boss") or n.has("invasion") or n.has("hold") or n.has("big") or n.id % 5 == 0:
			main.screen.choose(n)
			await _check_fit("остров %d %s" % [n.id, "вторжение" if n.has("invasion") else ""])
			if n.has("invasion"):
				await _snap("/tmp/shots/fit_invasion.png")
	main.camp.relics = Roster.RELICS.keys()
	main.screen._camp_mode = true
	main.screen._show()
	var p: CampPanel = main.screen._side.get_child(0)
	for h: Dictionary in main.camp.heroes.slice(0, 5):
		p.hero = h
		p.pick = "phoenix"
		p.plan = {"weapon": 1, "level": 1}
		p.show_all()
		await _check_fit("отряд %s" % h.cls)
	await _snap("/tmp/shots/fit_camp.png")
	await _result()
	await _check_fit("итог боя")
	await _snap("/tmp/shots/fit_result.png")
	await _start_battle("island_01", "clear", 4.0, "")
	var b: BattleScreen = main.screen
	await _check_fit("расстановка")
	b.start()
	b.battle.player_squads()[0].wait_signal = true
	for s in b.battle.player_squads():
		b.select(s)
		await _check_fit("бой, выбран %s" % s.cls)
	await _snap("/tmp/shots/fit_battle.png")
	b.toggle_rules()
	await _check_fit("регуляторы осады в бою")
	b.toggle_rules()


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
	b.start()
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


## Отряд отдыхает в доме, второй держит копьями врага, выбран раненый.
func _home_rest() -> void:
	await _start_battle("island_01", "clear", 2.0, "")
	var b: BattleScreen = main.screen
	b.start()
	b.battle.waves.clear()
	var q := b.battle.player_squads()
	b.battle.station(q[2], Vector2i(10, 12))
	b.battle.over = 1
	for i in 8:
		b.battle._hurt(q[0].men[0], 1e4, Vector2.ZERO, null)
		b.battle._hurt(q[1].men[0], 1e4, Vector2.ZERO, null)
	b.battle.enter_house(q[0], b.battle.nearest_shelter(q[0]))
	while not q[0].inside() and b.battle.time < 20.0:
		b.battle.tick()
	var foe := b.battle.add_squad(1, "e_grunt", 14, Vector2i(9, 12))
	b.battle.go(foe, Vector2i(10, 12))
	for i in 50:
		b.battle.tick()
	b.select(q[1])
	b.toggle_pause()
	main.world.camera.view(0.5, deg_to_rad(38), 17.0, Vector3(q[2].center.x, 0, q[2].center.y))


## Карта в конце похода: великое вторжение.
func _finale() -> void:
	main.camp = Campaign.start(4, 1, {"hall": 1})
	var last: Dictionary = main.camp.nodes[-1]
	for n: Dictionary in main.camp.nodes:
		n.state = "open" if n == last else "closed" if n.col < last.col and n.y > 0.4 else "won"
	main.camp.col = last.col - 1
	main._drop()
	var sc := CampaignScreen.new()
	main._set_screen(sc)
	sc.setup(main.camp)
	await _frames(4)


func _invasion() -> void:
	await _start_battle("island_01", "sunset", 2.0, "")
	var b: BattleScreen = main.screen
	b.start()
	b.battle.waves = WaveMaker.invasion(9.0, 3).slice(6)
	var bot := BattleBot.new(b.battle)
	while b.battle.time < 75.0:
		b.battle.tick()
		bot.think(Battle.TICK)
	b.toggle_pause()
	main.world.camera.view(0.5, deg_to_rad(38), 27.0)


## Расстановка перед боем.
func _prep() -> void:
	await _start_battle("isle_05", "clear", 4.0, "")
	var b: BattleScreen = main.screen
	var n := 0
	for h in b.battle.houses:
		for c in h.doors:
			if n < 5 and b.battle.fortify(["tower", "spikes", "barricade"][n % 3], c):
				n += 1
				break
	b._on_fort("spikes")
	main.world.camera.view(0.5, deg_to_rad(38), 20.0)
	await _frames(4)


func _start_battle(id: String, sky: String, diff: float, boss: String) -> void:
	await _world(id, sky)
	var b := BattleScreen.new()
	b.supplies = 9
	main._set_screen(b)
	var team: Array = []
	for cls: String in ["sword", "archer", "spear", "heavy", "engineer", "cavalry", "berserk", "crossbow"]:
		team.append({"cls": cls, "level": 1, "title": UnitTypes.T[cls].title, "hero": {"cls": cls, "trait": "strong", "relic": "horn" if cls == "sword" else ""}})
	b.setup(main.world, team, WaveMaker.make(diff, 4, 3, boss), 5)


## Ночная высадка с факелами.
func _night() -> void:
	await _start_battle("island_01", "night", 6.0, "")
	var b: BattleScreen = main.screen
	b.start()
	var bot := BattleBot.new(b.battle)
	while b.battle.time < 90 and not _clash(b.battle):
		b.battle.tick()
		bot.think(Battle.TICK)
	for i in 40:
		b.battle.tick()
	var p := Vector2.ZERO
	for s in b.battle.squads:
		if s.team == 1 and s.ship == null:
			p = s.center
	main.world.camera.view(0.5, deg_to_rad(36), 13.0, Vector3(p.x, 0, p.y))
	await _frames(6)


## Вожак, натиск, отлёт врагов, могила и плашки стычек.
func _boss() -> void:
	await _start_battle("island_01", "clear", 5.0, "b_iron")
	var b: BattleScreen = main.screen
	b.start()
	var lost := b.battle.add_squad(0, "spear", 2, Vector2i(8, 13))
	lost.color = Color(BattleScreen.COLORS[2])
	for m in lost.men.duplicate():
		b.battle._hurt(m, 1e4, Vector2.ZERO, null)
	b.battle.add_squad(1, "b_iron", 1, Vector2i(9, 12))
	b.battle.add_squad(1, "b_frost", 1, Vector2i(11, 13))
	b.battle.add_squad(1, "b_sigga", 1, Vector2i(11, 11))
	b.battle.add_squad(1, "e_grunt", 12, Vector2i(10, 12))
	for q: Array in [[0, Vector2i(9, 13)], [2, Vector2i(9, 11)], [3, Vector2i(10, 13)], [6, Vector2i(10, 11)]]:
		b.battle.station(b.battle.player_squads()[q[0]], q[1])
	for i in 60:
		b.battle.tick()
	main.world.camera.view(0.45, deg_to_rad(36), 10.0, Vector3(-3.5, 0, 6.5))
	await _frames(8)


func _settle() -> void:
	main.camp = Campaign.start(4)
	main.camp.coins = 60
	main.camp.built = {"hall": 2, "forge": 1, "barracks": 1, "market": 2, "light": 1}
	main.camp.stock()
	await main.settlement("market")
	await _frames(60)


func _fight() -> void:
	await _battle_at("island_01", "clear", 4.0, 26, 9.0)


## Спрятанный интерфейс.
func _clean() -> void:
	var b := await _battle_at("island_01", "clear", 4.0, 26, 9.0)
	b.hud.set_clean(true)


func _broken() -> void:
	var b := await _battle_at("island_01", "clear", 4.0, 26, 9.0)
	await _frames(3)
	b._on_event("broken", Vector3.ZERO, b.battle.squads.filter(func(s: Squad) -> bool: return s.team == 1)[0])


func _coward() -> void:
	var b := await _battle_at("isle_03", "clear", 4.0, 26, 9.0)
	await _frames(3)
	b._on_event("broken", Vector3.ZERO, b.battle.player_squads()[0])


## Отряд отходит вниз по подъёму через свои рогатки.
func _hurdle() -> void:
	await _start_battle("isle_03", "clear", 6.0, "")
	var b: BattleScreen = main.screen
	b.start()
	var d := b.battle.data
	var l: Dictionary = d.links.filter(func(x: Dictionary) -> bool: return d.is_free(x.low) and d.is_free(x.high))[0]
	var s := b.battle.player_squads()[0]
	b.battle.station(s, l.high)
	b.battle._raise("barricade", l.low, 0.0, 1.0)
	b.battle.order(s, l.low)
	for i in 70:
		b.battle.tick()
	b.toggle_pause()
	var p := d.cell_center(l.low)
	main.world.camera.view(0.5, deg_to_rad(30), 7.0, Vector3(p.x, d.height_at(p), p.y))


## Отряды в лесу: деревья просвечивают.
func _woods() -> void:
	await _start_battle("isle_19", "clear", 6.0, "")
	var b: BattleScreen = main.screen
	b.start()
	var d := b.battle.data
	var list := d.woods.keys().filter(func(c: Vector2i) -> bool: return d.is_free(c))
	var deep := func(c: Vector2i) -> int: return d.woods.keys().filter(func(k: Vector2i) -> bool: return absi(k.x - c.x) < 3 and absi(k.y - c.y) < 3).size()
	list.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return deep.call(p) > deep.call(q))
	for i in 2:
		b.battle.station(b.battle.player_squads()[i], list[i * 2])
	for i in 40:
		b.battle.tick()
	b.toggle_pause()
	var p := d.cell_center(list[0])
	main.world.camera.view(0.5, deg_to_rad(36), 11.0, Vector3(p.x, d.height_at(p), p.y))


## Корабль с бойцами на палубе.
func _crew() -> void:
	await _start_battle("island_01", "clear", 6.0, "")
	var b: BattleScreen = main.screen
	b.start()
	while b.battle.ships.is_empty() or b.battle.ships[0].dist > 9.0:
		b.battle.tick()
	b.toggle_pause()
	var p := b.battle.ships[0].bow()
	main.world.camera.view(0.5, deg_to_rad(24), 7.0, Vector3(p.x, 0, p.y))


func _war() -> void:
	await _battle_at("isle_03", "clear", 6.0, 90, 24.0)


## Арена: снимки посреди боя. Номер боя в переменной ARENA.
func _arena() -> void:
	await _world(Arena.ISLAND, "clear")
	var b := BattleScreen.new()
	b.arena = int(OS.get_environment("ARENA"))
	main._set_screen(b)
	b.setup(main.world, [], [], 3)
	b.toggle_pause()
	while not _clash(b.battle) and b.battle.time < 40.0:
		b.battle.tick()
	for k in 4:
		var p := Vector2.ZERO
		var n := 0
		for s in b.battle.squads:
			if s.fighting:
				p += s.center
				n += 1
		p /= maxi(n, 1)
		main.world.camera.view(0.4, deg_to_rad(38), 5.5 if OS.has_environment("NEAR") else 11.0, Vector3(p.x, 0, p.y))
		for i in 12:
			b.battle.tick()
			b.view.sync(1.0)
		await _snap("/tmp/shots/arena_%d.png" % k)
		for i in 36:
			b.battle.tick()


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
	main.camp.coins = 40
	main.camp.relics = ["phoenix", "drum", "embers", "drum"]
	main.camp.heroes[1].relic = "mail"
	main.camp.heroes[1].weapon = 1
	main.screen._camp_mode = true
	main.screen._show()
	var p: CampPanel = main.screen._side.get_child(0)
	p.hero = main.camp.heroes[1]
	p.plan = {"weapon": 1, "level": 1}
	p.pick = "phoenix"
	p.show_all()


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


func world_cam() -> OrbitCamera:
	return main.world.camera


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
	Settlement.forget()  # иначе остаются постройки прошлых прогонов
	main.camp = null
	main.menu()
	await _until(func() -> bool: return main.screen is MenuScreen and main.fade.color.a < 0.05, "меню")
	await _press("Новый поход")
	await _frames(3)
	await _press("Обычный")
	await _until(func() -> bool: return main.screen is CampaignScreen and main.fade.color.a < 0.05, "карта")
	main.camp.coins = 30
	await _press("Отряды")
	await _frames(3)
	var hero: Dictionary = main.camp.heroes[0]
	await _press("+")
	await _frames(3)
	print("ok выбор ступени ещё не покупка" if main.camp.coins == 30 and hero.level == 0 else "FAIL купилось само")
	await get_tree().create_timer(0.5).timeout
	await _press("Купить за 8")
	await _frames(3)
	print("ok куплено кнопкой" if main.camp.coins == 22 and hero.level == 1 else "FAIL покупка")
	await _press("Отряды")
	await _frames(3)
	var side: CampaignScreen = main.screen
	await _press("Отряды")
	await _frames(3)
	side._panel.get_child(1).pressed.emit()
	await _frames(3)
	print("ok крестик закрыл отряды" if not side._camp_mode and side._panel.visible else "FAIL крестик отрядов")
	await _press("Отряды")
	await _frames(3)
	await _tap(side._root.find_children("*", "RoundButton", true, false)[0].get_global_rect().get_center())
	await _frames(3)
	print("ok стрелка вернула к островам" if main.screen == side and not side._camp_mode else "FAIL стрелка увела с карты")
	await _tap(side._panel.get_child(1).get_global_rect().get_center())
	await _frames(3)
	print("ok крестик закрыл остров" if not side._panel.visible else "FAIL крестик острова")
	side.choose(side.camp.open_nodes()[0])
	await _frames(3)
	print("ok фон панели на весь рост: %s" % side._panel.size if side._panel.visible and side._panel.size.y > side._root.size.y - 80 else "FAIL фон панели %s" % side._panel.size)
	await _press("Поселение")
	await _until(func() -> bool: return main.screen is SettlementScreen and main.fade.color.a < 0.05, "поселение")
	var tiles: Array = main.screen.find_children("*", "Control", true, false).filter(func(c: Control) -> bool: return c is SettlementScreen.BuildTile)
	var spots: Array = tiles.map(func(c: Control) -> Vector2: return c.get_global_rect().get_center())
	main.camp.coins = 200
	for p: Vector2 in spots + [spots[0]]:
		await _tap(p)
		await _tap(p)
	print("ok двойные касания плиток ничего не купили" if main.camp.coins == 200 and main.camp.built.is_empty() else "FAIL касание плитки купило: %s" % main.camp.built)
	await get_tree().create_timer(0.5).timeout
	var buy: Vector2 = main.screen.find_children("*", "BuyButton", true, false)[0].get_global_rect().get_center()
	for i in 3:
		await _tap(buy)
	print("ok три касания «Купить» купили одну ступень" if main.camp.coins == 190 and main.camp.level_of("hall") == 1 else "FAIL куплено лишнее: %s" % main.camp.built)
	await _until(func() -> bool: return main.screen is SettlementScreen and main.fade.color.a < 0.05 and main.camp.level_of("hall") == 1, "постройка стоит")
	main.map()
	await _until(func() -> bool: return main.screen is CampaignScreen and main.fade.color.a < 0.05, "карта из поселения")
	await _press("В бой")
	await _until(func() -> bool: return main.screen is BattleScreen and main.fade.color.a < 0.05, "бой")
	var b: BattleScreen = main.screen
	b._on_fort("spikes")
	var spot := b.view._reach[0]
	b.battle.fortify("spikes", spot)
	b._on_fort("spikes")
	await _frames(5)
	print("ok до боя время стоит, укрепление поставлено" if b.battle.time == 0.0 and b.battle.barriers.size() == 1 and b.battle.supplies == 2 else "FAIL расстановка: время %.2f, рогаток %d, припасов %d" % [b.battle.time, b.battle.barriers.size(), b.battle.supplies])
	b._on_fort("barricade")
	var first := b.battle.player_squads()[0]
	await _tap(b.camera.cam.unproject_position(Vector3(first.men[0].pos.x, first.men[0].y + 0.3, first.men[0].pos.y)))
	print("ok отряд важнее рогатки" if b.selected == first and b.fort == "" else "FAIL рогатка не отпускает выбор")
	b._on_fort("barricade")
	print("ok рогатка важнее отряда" if b.selected == null and b.fort == "barricade" else "FAIL выбор рогатки")
	b._on_fort("barricade")
	await _press("К бою")
	await _frames(5)
	print("ok бой пошёл" if b.battle.time > 0.0 else "FAIL бой стоит")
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
			print("ok после приказа отряд держит место, остальные решают сами" if not chosen.own and b.battle.player_squads().any(func(o: Squad) -> bool: return o.own) else "FAIL кто решает сам")
			b.select(chosen)
			await _frames(3)
			await _tap(b.hud._own.get_global_rect().get_center())
			print("ok «Сами» отпускает отряд" if chosen.own else "FAIL кнопка «Сами»")
			b.select(null)
			print("ok приказ принят" if chosen.cell == c and b.selected == null else "FAIL приказ не принят")
			break
	await _tap(b.hud._cards.get_child(1).get_global_rect().get_center())
	print("ok карточка выбирает отряд" if b.selected == b.battle.player_squads()[1] else "FAIL карточка")
	await _tap(b.hud._cards.get_child(1).get_global_rect().get_center())
	print("ok вторая плашка сняла выбор" if b.selected == null else "FAIL плашка не снимает выбор")
	for i in 700:
		b.battle.tick()
	b.hud.toggle_menu()
	await _frames(4)
	b.set_process(false)  # в эти мгновения могла начаться волна
	var was := [b.battle.wave, b.battle.count(0), b.battle.count(1), snappedf(b.battle.time, 1.0)]
	await _press("В меню, бой")
	await _until(func() -> bool: return main.screen is MenuScreen and main.fade.color.a < 0.05, "вышли из боя в меню")
	main.camp = Campaign.load_saved()  # как после закрытия игры
	await _press("Продолжить бой")
	await _until(func() -> bool: return main.screen is BattleScreen and main.fade.color.a < 0.05, "вернулись в бой")
	b = main.screen
	var now := [b.battle.wave, b.battle.count(0), b.battle.count(1), snappedf(b.battle.time, 1.0)]
	print("ok бой с того же места: %s, пауза %s" % [now, b.paused] if now == was and b.paused else "FAIL бой другой: %s и %s" % [was, now])
	b.toggle_pause()
	b.toggle_plan()  # план: ведём пальцем от отряда
	await _frames(4)
	var pen := b.battle.player_squads()[0]
	for q in b.battle.player_squads():
		if q.mode == Squad.Mode.HOLD and q.shelter == null and q.shaken <= 0.0:
			pen = q
	var goal := pen.cell
	var ink: Array[Vector2] = [b.camera.cam.unproject_position(Vector3(pen.men[0].pos.x, pen.men[0].y + 0.3, pen.men[0].pos.y))]
	for c: Vector2i in b.battle.data.reachable_from(pen.cell):
		if Vector2(c - pen.cell).length() > Vector2(goal - pen.cell).length() and Vector2(c - pen.cell).length() < 5.0 and b.battle.occupant(c, 0) == null:
			goal = c
	for c in b.battle.data.find_path(pen.cell, {goal: true}):
		var p := b.battle.data.cell_center(c)
		ink.append(b.camera.cam.unproject_position(Vector3(p.x, b.battle.data.height_at(p), p.y)))
	for i in ink.size() + 1:
		var e: InputEvent
		if i == 0 or i == ink.size():
			e = InputEventScreenTouch.new()
			e.pressed = i == 0
		else:
			e = InputEventScreenDrag.new()
		e.position = get_viewport().get_screen_transform() * ink[mini(i, ink.size() - 1)]
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await _frames(2)
	print("ok путь нарисован пальцем" if b.plans.size() == 1 and b.hud._choice != null else "FAIL путь не нарисован: %s" % b.plans.size())
	var drawn: Squad = b.plans.keys()[0] if not b.plans.is_empty() else pen
	await _press("Ждать сигнала")
	await _frames(3)
	b.toggle_plan()
	await _frames(20)
	print("ok отряд ждёт сигнала" if drawn.wait_signal and drawn.mode != Squad.Mode.MARCH and b.hud._signal.visible else "FAIL отряд не ждёт сигнала")
	await _press("Сигнал!")
	await _frames(3)
	print("ok отряд пошёл по сигналу" if drawn.mode == Squad.Mode.MARCH and drawn.assault else "FAIL отряд не идёт по сигналу")
	b.toggle_plan()  # то же двумя касаниями
	await _frames(4)
	pen = drawn
	await _tap(b.camera.cam.unproject_position(Vector3(pen.men[0].pos.x, pen.men[0].y + 0.3, pen.men[0].pos.y)))
	print("ok отряд выбран для плана" if b._tapped != null else "FAIL касание отряда в плане")
	var picked := b._tapped
	for c: Vector2i in b.battle.data.reachable_from(pen.cell):
		var p := b.battle.data.cell_center(c)
		var at := b.camera.cam.unproject_position(Vector3(p.x, b.battle.data.height_at(p), p.y))
		if Vector2(c - pen.cell).length() > 3.0 and b.squad_at(at) == null and b.cell_under(at) == c and at.y > 120.0 and at.y < 480.0 and at.x > 200.0 and at.x < 1300.0:
			await _tap(at)
			print("ok путь двумя касаниями" if picked and b.plans.has(picked) and b.plans[picked].cells == [c] else "FAIL путь двумя касаниями")
			break
	await _press("Держать")
	b.toggle_plan()
	await _frames(3)
	for i in 9:  # глаз много раз подряд, меню, выбор отряда: лишнего на экране нет
		await _tap(b.hud._eye.get_global_rect().get_center())
	b.hud.toggle_menu()
	await _frames(2)
	b.hud.toggle_menu()
	await _frames(2)
	print("ok пустой экран держится" if b.hud.clean and b.hud._hideable.all(func(n: Variant) -> bool: return not is_instance_valid(n) or not n.visible) else "FAIL на пустом экране что-то появилось")
	b.hud.set_clean(false)
	await _frames(4)
	await _tap(b.hud._pause.get_global_rect().get_center())
	print("ok пауза" if b.paused else "FAIL пауза")
	b.toggle_pause()
	b.select(null)
	var bot := BattleBot.new(b.battle)
	while b.battle.over == 0:
		b.battle.tick()
		bot.think(Battle.TICK)
	await _until(func() -> bool: return main.find_children("*", "ResultScreen", true, false).size() > 0 or main.get_children().any(func(n: Node) -> bool: return n is ResultScreen), "итог боя: %d" % b.battle.over)
	await _frames(4)
	await _press("Дальше")
	await _until(func() -> bool: return main.screen is CampaignScreen and main.fade.color.a < 0.05, "снова карта")
	var l := Campaign.load_saved()
	print("ok поход сохранён: столбец %d, отрядов %d, монет %d" % [l.col, l.heroes.size(), l.coins] if l and l.col == 0 else "FAIL сохранение")
	main.settings.siege = {}
	main.endless()
	await _until(func() -> bool: return main.screen is BattleScreen and main.fade.color.a < 0.05, "осада")
	b = main.screen
	await _rules(b, true)
	b.start()
	for i in 200:
		b.battle.tick()
	await _rules(b, false)
	b.rules = Siege.fresh()
	Siege.apply(b.battle, b.rules)
	main.settings.siege = {}
	main.save_settings()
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
	main.menu()
	await _until(func() -> bool: return main.screen is MenuScreen and main.fade.color.a < 0.05, "меню перед ареной")
	await _press("Арена")
	await _frames(3)
	await _press("20 на 20")
	await _until(func() -> bool: return main.screen is BattleScreen and main.fade.color.a < 0.05, "арена открылась")
	await _until(func() -> bool: return main.screen.battle.squads.any(func(q: Squad) -> bool: return q.fighting), "на арене дерутся")
	main.screen._finish(1)
	await _until(func() -> bool: return main.get_children().any(func(q: Node) -> bool: return q is ResultScreen), "итог арены")
	await _frames(4)
	await _press("К арене")
	await _until(func() -> bool: return main.screen is MenuScreen and main.fade.color.a < 0.05 and not main.screen.find_children("*", "GridContainer", true, false).is_empty(), "снова список боёв")


## Регуляторы осады касаниями: открыть, сдвинуть, закрыть, проверить, что бой их услышал.
func _rules(b: BattleScreen, before: bool) -> void:
	await _tap(b.hud._rules.get_global_rect().get_center())
	await _until(func() -> bool: return b._panel != null, "регуляторы открыты")
	await _frames(4)
	var at := b.battle.time
	var want := {"foes": 200, "sail": 200, "own": 8, "men": 20, "sky": 4} if before else {"men": 24, "sky": 3, "pause": 40}
	for k: String in want:
		var s: HSlider = b._panel._sliders[k]
		var r := s.get_global_rect()
		var part := (float(want[k]) - s.min_value) / (s.max_value - s.min_value)
		await _tap(Vector2(r.position.x + 20.0 + (r.size.x - 40.0) * part, r.get_center().y))
		await _frames(2)
		print(("ok " if int(b.rules[k]) == int(want[k]) else "FAIL ") + "регулятор %s: %d, ждали %d" % [k, b.rules[k], want[k]])
	await _snap("/tmp/shots/rules_%s.png" % ("before" if before else "fight"))
	await _press("Готово")
	await _until(func() -> bool: return b._panel == null, "регуляторы закрыты")
	var own := b.battle.player_squads()
	print(("ok " if own.size() == 8 and own.all(func(s: Squad) -> bool: return s.men.size() == int(want.men)) else "FAIL ") + "своих отрядов %d по %s" % [own.size(), own.map(func(s: Squad) -> int: return s.men.size())])
	print(("ok " if b.battle.weather == Siege.SKY[want.sky] and b.battle.time - at < 0.6 and b.tuned else "FAIL ") + "погода %s, время стояло" % b.battle.weather)


## Самое близкое приближение: щипком к бойцу, он должен остаться под пальцами.
func _near() -> void:
	var b := await _battle_at("isle_08", "clear", 6.0, 2, 14.0)
	b.hud.set_clean(true)
	await _frames(20)
	var cam: OrbitCamera = main.world.camera
	var s: Squad = b.battle.player_squads().filter(func(q: Squad) -> bool: return q.fighting)[0]
	var m := s.men[0]
	var at := Vector3(m.pos.x, m.y, m.pos.y)
	var p := cam.cam.unproject_position(at)
	for i in 60:
		cam._zoom_at(0.95, p)
		await _frames(1)
		if i in [22, 34]:
			await _snap("/tmp/shots/near_%d.png" % i)
	await _frames(20)
	print("размер %.1f, боец уехал из-под пальца на %.0f точек" % [cam.size, cam.cam.unproject_position(at).distance_to(p)])
	await _snap("/tmp/shots/near_max.png")
	cam._pan(get_viewport().get_visible_rect().size * 0.5 - cam.cam.unproject_position(at))
	await _frames(20)
	var mid := get_viewport().get_visible_rect().size * 0.5
	var was := cam.cam.unproject_position(at)
	var e := InputEventScreenTouch.new()
	e.position = mid
	e.pressed = true
	cam._on_touch(e)
	await _frames(3)
	print("опора пересела: картинка сдвинулась на %.1f точек" % cam.cam.unproject_position(at).distance_to(was))
	cam._yaw_t += 1.2
	cam._pitch_t = OrbitCamera.PITCH_MIN
	await _frames(40)
	print("повернули и опустили: боец в %.0f точках от середины" % cam.cam.unproject_position(at).distance_to(mid))
	await _snap("/tmp/shots/near_low.png")


## Вблизи: рукопашная, стрелы и горящий дом.
## Удары по кадрам: 8 снимков через 0,1 с. Копейщики держат налётчиков, потом в строй врезаются всадники.
func _blows() -> void:
	var b := await _battle_at("island_01", "clear", 6.0, 2, 9.0)
	b.clock.set_process(false)
	b.set_process(false)
	b.battle.squads.clear()
	b.battle.waves.clear()
	var s := b.battle.add_squad(0, "spear", 16, Vector2i(9, 12))
	s.color = Color("3d74e0")
	s.dye = 1
	var e := b.battle.add_squad(1, "e_grunt", 14, Vector2i(9, 13))
	var p := b.battle.data.cell_center(Vector2i(9, 12)) + Vector2(0, 0.7)
	b.hud.set_clean(true)
	main.world.camera.view(2.3, deg_to_rad(38), 4.6, Vector3(p.x, 0, p.y))
	for i in 30:
		b.battle.tick()
	for i in 8:
		for k in 2:
			b.battle.tick()
		b.view.sync(1.0)
		await _frames(6)
		await _snap("/tmp/shots/blow_%d.png" % i)
	# прорыв: стена копий ломается
	s.brace = 0.0
	b.battle.squads.erase(e)
	b.battle.add_squad(1, "e_brute", 2, Vector2i(9, 13))
	for i in 8:
		for k in 2 if i > 0 else 1:
			b.battle.tick()
		b.view.sync(1.0)
		await _frames(6)
		await _snap("/tmp/shots/break_%d.png" % i)


## Лодка у берега: касанием сажаем отряд.
func _boat() -> void:
	var b := await _battle_at("island_01", "clear", 6.0, 2, 14.0)
	b.set_process(false)
	b.battle.waves.clear()
	b.battle.squads.clear()
	b.battle.add_squad(0, "archer", 12, Vector2i(9, 9))
	var sh := b.battle.send_ship({"model": "ship_m", "squads": [["e_grunt", 1]], "side": 2})
	while sh.state != Ship.State.STAY:
		b.battle.tick()
	b.battle.squads = b.battle.squads.filter(func(q: Squad) -> bool: return q.team == 0)
	var s := b.battle.add_squad(0, "sword", 14, sh.cell)
	s.color = Color("e8432f")
	s.dye = 1
	b.battle.tick()
	main.world.camera.view(atan2(sh.dir.x, sh.dir.y) + 0.5, deg_to_rad(40), 15.0, Vector3(sh.land.x, 0, sh.land.y))
	b.select(s)
	b.view.sync(1.0)
	await _frames(10)
	await _snap("/tmp/shots/boat_ring.png")
	var at := sh.land + sh.dir * 2.0
	b._on_tap(main.world.camera.cam.unproject_position(Vector3(at.x, 0.3, at.y)))
	print("лодка занята отрядом: ", sh.taken == s.id)
	for i in 260:
		b.battle.tick()
		if sh.queue.size() >= 9 and sh.dist > 1.5:
			break
	b.view.sync(1.0)
	await _frames(10)


## Засохшая кровь после долгой драки.
func _gore() -> void:
	var b := await _battle_at("island_01", "clear", 6.0, 2, 9.0)
	b.set_process(false)
	b.hud.set_clean(true)
	b.battle.waves.clear()
	b.battle.squads.clear()
	b.battle.add_squad(0, "sword", 16, Vector2i(9, 12))
	b.battle.add_squad(0, "heavy", 12, Vector2i(10, 12))
	for w in 4:
		b.battle.add_squad(1, "e_grunt", 14, Vector2i(9, 13))
		b.battle.add_squad(1, "e_runner", 10, Vector2i(11, 12))
		for i in 260:
			b.battle.tick()
			b.view.sync(1.0)
	print("пятен ", b.battle.gore.size())
	var p := b.battle.data.cell_center(Vector2i(9, 12))
	main.world.camera.view(2.3, deg_to_rad(42), 9.0, Vector3(p.x, 0, p.y + 1.0))
	await _frames(10)
	await _snap("/tmp/shots/gore_far.png")
	main.world.camera.view(2.3, deg_to_rad(38), 4.6, Vector3(p.x, 0, p.y - 0.8))
	await _frames(10)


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


## Две стычки: одна в кадре, другая за краем. Потом нажатие на дальнюю: камера встаёт сбоку.
func _clashes() -> void:
	var b := await _battle_at("island_01", "clear", 6.0, 20, 13.0)
	var free: Array = b.battle.data.reachable_from(Vector2i(9, 12)).keys()
	free.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return Vector2(p - Vector2i(9, 12)).length() > Vector2(q - Vector2i(9, 12)).length())
	var spots: Array = [Vector2i(9, 12), free[4]]
	for c: Vector2i in spots:
		b.battle.add_squad(0, "sword", 14, c)
		b.battle.add_squad(1, "e_grunt", 12, c)
	for i in 60:
		b.battle.tick()
	var p := b.battle.data.cell_center(spots[0])
	main.world.camera.view(0.4, deg_to_rad(40), 13.0, Vector3(p.x, 0, p.y))
	await _frames(20)
	await _snap("/tmp/shots/clash_far.png")
	var far: Squad = null
	for s: Squad in b.hud._clash_for:
		if b.hud._clash_for[s].away:
			far = s
	print("ok плашка у края" if far else "FAIL плашки у края нет")
	if far:
		await _tap(b.hud._clash_for[far].get_global_rect().get_center())
		await _frames(40)
		var at := b.camera.cam.unproject_position(Vector3(far.center.x, far.men[0].y, far.center.y))
		print("%s камера у боя, точка %s" % ["ok" if Rect2(300, 150, 700, 330).has_point(at) else "FAIL", at])


## Смотр: все виды врагов рядом, чтобы сравнить силуэты и цвета. Вторая версия с обычной боевой дальности.
func _foes() -> void:
	await _line_up(7.5)


func _foes_far() -> void:
	await _line_up(27.0)


func _line_up(size: float) -> void:
	var b := await _battle_at("island_01", "clear", 1.0, 0, 9.0)
	for s in b.battle.squads:
		s.men.clear()
	b.battle.squads.clear()
	b.battle.ships.clear()
	b.battle.over = 1
	var at := [Vector2(-5.2, 0.6), Vector2(-3.4, 0.6), Vector2(-1.6, 0.6), Vector2(0.2, 0.6), Vector2(2.0, 0.6), Vector2(-5.2, 2.6), Vector2(-3.4, 2.6), Vector2(-1.6, 2.6), Vector2(0.2, 2.6), Vector2(2.0, 2.6)]
	var kinds := ["e_grunt", "e_shield", "e_bow", "e_runner", "e_leaper", "e_brute", "e_hurler", "e_giant", "e_jarl", "sword"]
	for i in 10:
		var s: Squad = b.battle.add_squad(0 if kinds[i] == "sword" else 1, kinds[i], 1 if UnitTypes.T[kinds[i]].size > 1.3 else 6, Vector2i(9, 9))
		s.anchor = at[i] + Vector2(1.0, 4.4)
		s.color = Color(BattleScreen.COLORS[0])
		s.dye = 1 if s.team == 0 else 0
		s.think = 1e9
		s.face = 0.5
		s.near.clear()
		for m in s.men:
			m.pos = s.hold_slot(m.slot)
			m.prev = m.pos
			m.y = 0.55 if b.battle.data.height_at(m.pos) < 1.0 else 1.72
			m.prev_y = m.y
			m.yaw = 0.5
			m.prev_yaw = 0.5
	b.set_process(false)
	b.hud.visible = false
	b.view.sync(1.0)
	main.world.camera.view(0.5, deg_to_rad(30), size, Vector3(-0.6, 0, 6))
	await _frames(20)


## Как падают убитые: пять видов падения, ряды от начала к концу.
func _fall() -> void:
	await _start_battle("island_01", "clear", 4.0, "")
	var b: BattleScreen = main.screen
	b.start()
	b.set_process(false)
	b.clock.battle = null
	b.battle.squads.clear()
	var at := b.battle.data.cell_center(Vector2i(10, 12))
	for r in 5:
		for w in 5:
			var s := b.battle.add_squad(w % 2, ["sword", "e_grunt", "spear", "e_shield", "archer"][w], 1, Vector2i(10, 12))
			var m := s.men[0]
			s.men.clear()
			m.way = w
			m.dead = [0.12, 0.35, 0.5, 0.62, 1.2][r]
			m.pos = at + Vector2(w - 2, r - 2) * 0.75
			m.prev = m.pos
			m.y = b.battle.data.height_at(at)
			m.prev_y = m.y
			m.yaw = 0.4
			m.prev_yaw = 0.4
			b.battle.corpses.append(m)
	b.view.sync(0.0)
	main.world.camera.view(0.0, deg_to_rad(32), 5.0, Vector3(at.x, 0, at.y))
	await _frames(3)
	b.view.sync(0.0)
	b.hud.visible = false
	await _frames(2)


func _plan() -> void:
	await _start_battle("island_01", "clear", 4.0, "")
	var b: BattleScreen = main.screen
	b.start()
	b.toggle_plan()
	await _frames(4)
	var list := b.battle.player_squads()
	for k in 2:
		var s := list[k]
		var far: Array = b.battle.data.reachable_from(s.cell).keys()
		far.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return p.x - p.y * (k * 2 - 1) > q.x - q.y * (k * 2 - 1))
		b._line.assign(b.battle.data.find_path(s.cell, {far[4]: true}))
		for i in range(1, b._line.size() - 1):  # палец дрожит
			b._line[i] += Vector2i(0, [0, 1, 0, -1][i % 4])
		if k == 0:
			b._line.append(b._line[-1] + Vector2i(1, 0))
			b._line.append(b._line[-1] + Vector2i(1, 0))
		b._plot(s)
		var straight: Array = b.battle.find_route(s, far[4])
		var l := [0.0, 0.0]
		for i in range(1, straight.size()):
			l[0] += (straight[i][0] as Vector2).distance_to(straight[i - 1][0])
		for i in range(1, b.plans[s].road.size()):
			l[1] += (b.plans[s].road[i] as Vector2).distance_to(b.plans[s].road[i - 1])
		print("дрожащая линия: точек %d, путь %.1f, кратчайший %.1f" % [b.plans[s].cells.size(), l[1], l[0]])
		b.plans[s].kind = ["hold", "ambush"][k]
	# намеренный крюк остаётся
	var one := list[0]
	var was: Dictionary = b.plans[one]
	var d := b.battle.data
	var end := Vector2i(-1, -1)
	var side := Vector2i(-1, -1)
	for c: Vector2i in d.reachable_from(one.cell):
		var short := d.find_path(one.cell, {c: true})
		if short.size() < 6:
			continue
		for q: Vector2i in d.reachable_from(one.cell):
			var there := d.find_path(one.cell, {q: true}) + d.find_path(q, {c: true}).slice(1)
			var uniq := {}
			for k in there:
				uniq[k] = true
			if uniq.size() == there.size() and there.size() < short.size() + 8 and short.all(func(k: Vector2i) -> bool: return Vector2(k - q).length() >= 3.0):
				end = c
				side = q
				b._line.assign(there)
				break
		if side.x >= 0:
			break
	b._plot(one)
	var near := INF
	for p: Vector2 in b.plans[one].road:
		near = minf(near, p.distance_to(d.cell_center(side)))
	print("крюк: точек %d, до нарисованного поворота %.1f, конец верный %s" % [b.plans[one].cells.size(), near, b.plans[one].cells[-1] == end])
	b.plans[one] = was
	b._last_pen = list[1]
	b.hud.plan_choice(true)
	await _frames(6)


## Замах вожака и возгласы.
func _blow() -> void:
	await _start_battle("island_01", "clear", 4.0, "")
	var b: BattleScreen = main.screen
	b.start()
	var boss := b.battle.add_squad(1, "b_iron", 1, Vector2i(9, 12))
	b.battle.add_squad(1, "e_shield", 8, Vector2i(9, 11))
	b.battle.station(b.battle.player_squads()[0], Vector2i(10, 12))
	var p := b.battle.add_squad(0, "pike", 14, Vector2i(8, 13))
	p.color = Color(BattleScreen.COLORS[4])
	p.dye = 5
	boss.boss_cd = 0.3
	for i in 120:
		b.battle.tick()
		if boss.windup > 0.0 and boss.windup < 0.5:
			break
	b.battle._shout_t = 0.0
	b.battle.shout(boss, "Обходи копья!", true)
	main.world.camera.view(0.4, deg_to_rad(36), 9.0, Vector3(boss.center.x, 0, boss.center.y))
	b.battle.squads[0].lost_t = 4.0
	b.paused = true
	await _frames(8)


## Весь путь пятёрки касаниями: призыв, выбор, вылазка с приказами, лодка, итог, память.
## Жизнь без игрока касаниями: свернул игру, прошли сутки, вернулся, прочитал, выбрал стройку.
func _away() -> void:
	HeroStore.path = "user://test_heroes.json"
	SortieSave.path = "user://test_sortie.dat"
	Absence.path = "user://test_away.json"
	SortieSave.clear()
	HeroStore.wipe()
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	var st := HeroStore.load_saved()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	st.crystals = 180
	for i in 9:
		st.summon(rng)
	st.depth = 3
	st.save()
	Camp.new(st).keep()
	Absence._write({"at": 0, "sum": 0})
	main.heroes()
	await _until(func() -> bool: return main.screen is HeroesScreen and main.fade.color.a < 0.05, "лагерь")
	var s: HeroesScreen = main.screen
	print("ok без ухода рассказа нет" if s.tab == "people" and not s.store.camp.get("unread", false) else "FAIL рассказ без ухода")
	main.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var d := Absence._read()
	print("ok уход записан" if d.at > 0 else "FAIL уход не записан")
	Absence._write({"at": int(d.at) - 86400, "sum": 0})
	main.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await _frames(4)
	print("ok вернулся через сутки: дней в лагере %.1f" % s.store.camp.report.days if s.tab == "evening" and absf(s.store.camp.report.days - 4.0) < 0.1 else "FAIL рассказ после суток")
	await _check_fit("пока Голос молчал")
	await get_tree().create_timer(1.6).timeout
	await _snap("/tmp/shots/a_told.png")
	s.store.camp.merge({"paid": false, "plan": "", "labour": 0.0}, true)
	await _press("Лагерь")
	await _frames(3)
	await _check_fit("постройки")
	await _snap("/tmp/shots/a_camp.png")
	var plan := s._root.find_children("plan_*", "Button", true, false)
	if not plan.is_empty():
		await _tap((plan[0] as Control).get_global_rect().get_center())
		await _frames(3)
		print("ok стройку выбирает игрок: %s" % s.store.camp.plan if s.store.camp.plan != "" else "FAIL выбор стройки")
	await _press("Люди")
	await _frames(2)
	s.picked = s.store.list[6].id
	s._show()
	await _frames(3)
	await _check_fit("занятие человека")
	await _snap("/tmp/shots/a_people.png")
	for k: String in Content.camp.builds:
		s.store.camp.built[k] = 1 + k.length() % 3
	s._ring()
	s._roam(true)
	world_cam()._size_t = 10.0
	await get_tree().create_timer(1.5).timeout
	await _snap("/tmp/shots/a_roam.png")
	print("ok рассказ прочитан" if not s.store.camp.get("unread", true) else "FAIL рассказ остался непрочитанным")
	HeroStore.wipe()
	DirAccess.remove_absolute(Absence.path)


func _heroes() -> void:
	HeroStore.path = "user://test_heroes.json"
	SortieSave.path = "user://test_sortie.dat"
	SortieSave.clear()
	HeroStore.wipe()
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	main.menu()
	await _until(func() -> bool: return main.screen is MenuScreen and main.fade.color.a < 0.05, "меню")
	await _check_fit("меню")
	await _press("Герои")
	await _until(func() -> bool: return main.screen is HeroesScreen and main.fade.color.a < 0.05, "лагерь")
	var s: HeroesScreen = main.screen
	await _check_fit("призыв")
	await _snap("/tmp/shots/h_summon.png")
	await _press("Призвать пятерых")
	for i in 5:
		await _until(func() -> bool: return s._newcomer != null and is_instance_valid(s._newcomer) and s._queue.size() == 4 - i, "вышел человек %d" % (i + 1))
		await _check_fit("новый человек")
		if i == 0:
			await get_tree().create_timer(2.0).timeout
			await _snap("/tmp/shots/h_new.png")
		await _press("Следующий" if i < 4 else "Дальше")
		await _frames(3)
	print("ok пятёрка собрана за 100 кристаллов" if s.store.list.size() == 5 and s.store.team.size() == 5 and s.store.crystals == 0 else "FAIL призыв")
	await _press("Призвать бесплатно")
	await _until(func() -> bool: return s._newcomer != null and is_instance_valid(s._newcomer), "бесплатный человек")
	await _frames(4)
	await _press("Дальше")
	await _frames(3)
	print("ok бесплатный один раз" if s.store.list.size() == 6 and s.store.free_in() > 0 else "FAIL бесплатный призыв")
	await _press("Люди")
	await _frames(3)
	var faces := main.find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return c is HeroesScreen.Face)
	await _tap(faces[0].get_global_rect().get_center())
	await _frames(3)
	await _check_fit("карточка человека")
	await _snap("/tmp/shots/h_people.png")
	await _tap((s._root.find_child("roam", true, false) as Control).get_global_rect().get_center())
	await _frames(3)
	print("ok камера свободна" if s.roam and world_cam().input_enabled else "FAIL свободная камера")
	var was := world_cam().yaw
	var e := InputEventScreenDrag.new()
	for down in [true, false]:
		var t := InputEventScreenTouch.new()
		t.position = Vector2(800, 500) if down else Vector2(560, 500)
		t.pressed = down
		if not down:
			for i in 6:
				e.position = Vector2(760 - i * 40, 500)
				e.relative = Vector2(-40, 0)
				Input.parse_input_event(e.duplicate())
				Input.flush_buffered_events()
				await _frames(1)
		Input.parse_input_event(t)
		Input.flush_buffered_events()
	await _frames(12)
	print("ok лагерь повернулся" if absf(world_cam().yaw - was) > 0.2 else "FAIL поворот лагеря")
	world_cam()._size_t = 9.0
	await _frames(20)
	await _snap("/tmp/shots/h_roam.png")
	var last: Dictionary = s._folk[-1]
	await _tap(world_cam().cam.unproject_position((last.rig as HeroRig).position + Vector3(0, 0.35, 0)))
	for i in 30:
		if not s.roam: break
		await _frames(2)
	print("ok касание человека открыло карточку" if not s.roam and s.picked == last.h.id else "FAIL касание в лагере")
	s.picked = faces[0].h.id if is_instance_valid(faces[0]) else s.store.team[0]
	s._show()
	await _frames(3)
	await _press("Убрать из пятёрки")
	await _frames(3)
	print("ok убран" if s.store.team.size() == 4 else "FAIL убрать")
	await _press("Взять в пятёрку")
	await _frames(3)
	print("ok взят обратно" if s.store.team.size() == 5 else "FAIL взять")
	await _press("На «Пустой берег»")
	await _until(func() -> bool: return main.screen is SortieScreen and main.fade.color.a < 0.05, "вылазка")
	var b: SortieScreen = main.screen
	await _check_fit("вылазка")
	for o in b.so.heroes:   # для проверки касаний все слушаются
		o.trust = 1.0
		o.soul.obey = 1.0
	var cards: Array = b._cards.values()
	await _tap(cards[1].get_global_rect().get_center())
	print("ok карточка выбирает" if b.chosen == [b.so.heroes[1]] else "FAIL карточка")
	await _frames(4)
	await _snap("/tmp/shots/h_pick.png")
	var h: Body = b.so.heroes[1]
	var cam := main.world.camera.cam as Camera3D
	for q: Vector2 in [Vector2(780, 300), Vector2(900, 420), Vector2(620, 380), Vector2(1000, 330)]:
		if b.chosen.is_empty():
			break
		if b.so.heroes.all(func(o: Body) -> bool: return cam.unproject_position(o.v3(0.35)).distance_to(q) > 60.0):
			await _tap(q)
	print("ok знак идти принят" if h.ordered == "go" and b.chosen.is_empty() else "FAIL знак идти: %s" % h.ordered)
	await _tap(cam.unproject_position(b.so.heroes[2].v3(0.35)))
	print("ok боец выбран касанием" if b.chosen.size() == 1 else "FAIL касание бойца")
	await _press("Снять выбор")
	await _press("Пусть решают сами")
	await _frames(2)
	print("ok снова сами" if h.ordered == "" else "FAIL сами")
	await _press("Опасное место")
	await _tap(Vector2(900, 330))
	print("ok опасное место отмечено" if b.so.zones.size() == 1 and not b.danger else "FAIL опасное место")
	await _frames(20)
	await _snap("/tmp/shots/h_sign.png")
	var stub := b.so.heroes[3]
	stub.soul.obey = -2.0
	b.so.sign_to([stub], "go", stub.pos)
	b._words()
	await _frames(12)
	print("ok отказ виден: %s" % stub.no_t if stub.no_t > 0.0 and stub.ordered == "" else "FAIL отказ")
	await _snap("/tmp/shots/h_refuse.png")
	# игру закрыли посреди вылазки: она продолжается
	var when := b.so.time
	var t0 := Time.get_ticks_usec()
	b.keep()
	print("запись вылазки %.1f мс" % ((Time.get_ticks_usec() - t0) / 1000.0))
	main.menu()
	await _until(func() -> bool: return main.screen is MenuScreen and main.fade.color.a < 0.05, "меню посреди вылазки")
	main.heroes()
	await _until(func() -> bool: return main.screen is SortieScreen and main.fade.color.a < 0.05, "вылазка продолжилась")
	b = main.screen
	cam = main.world.camera.cam
	h = b.so.heroes[1]
	print("ok время то же, пауза" if absf(b.so.time - when) < 1.0 and b.paused else "FAIL продолжение: %.1f и %.1f" % [when, b.so.time])
	b.toggle_pause()
	await _frames(2)
	await _tap(b._pause.get_global_rect().get_center())
	print("ok пауза" if b.paused else "FAIL пауза")
	await _tap(b._pause.get_global_rect().get_center())
	b.toggle_menu()
	await _check_fit("меню вылазки")
	await _snap("/tmp/shots/h_menu.png")
	await _press("Продолжить")
	print("ok продолжили" if not b.paused and b._menu == null else "FAIL меню вылазки")
	b.set_process(false)
	while b.so.result == 0 and (b.so.foes.is_empty() or b.so.foes[0].pos.distance_to(b.so.heroes[0].pos) > 6.0):
		b.so.step(1.0 / 60.0)
	b.set_process(true)
	await _press("Выбрать всех")
	await _frames(2)
	var foe: Body = b.so.foes[0]
	main.world.camera.view(0.0, 0.7, 6.0, foe.v3())
	await _frames(1)
	await _tap(cam.unproject_position(foe.v3(0.35 * foe.size)))
	print("ok знак бить принят" if b.so.heroes.any(func(o: Body) -> bool: return o.ordered == "kill") else "FAIL знак бить")
	b.set_process(false)
	while b.so.result == 0 and not b.so.boat_in:
		b.so.step(1.0 / 60.0)
	b.set_process(true)
	print("ok лодка пришла, живых %d" % b.so.heroes.filter(func(o: Body) -> bool: return not o.dead).size() if b.so.boat_in else "ok бой проигран")
	if b.so.boat_in:
		await _press("Все к лодке")
		await _frames(2)
		b.set_process(false)
		while b.so.result == 0 and not b.so.heroes.any(func(o: Body) -> bool: return o.aboard):
			b.so.step(1.0 / 60.0)
		b.set_process(true)
		await _frames(2)
		await _check_fit("лодка")
		await _snap("/tmp/shots/h_boat.png")
		if b._off.visible:
			await _press("Отчаливать")
			await _frames(3)
			if b._menu:
				await _check_fit("отчалить без них")
				await _snap("/tmp/shots/h_leave.png")
				await _press("Отчалить")
	await _until(func() -> bool: return main.get_children().any(func(n: Node) -> bool: return n is SortieResult), "итог")
	await _check_fit("итог вылазки")
	await _snap("/tmp/shots/h_result.png")
	var dead := b.so.heroes.filter(func(o: Body) -> bool: return not o.aboard).size()
	var kept := HeroStore.load_saved()
	print("ok сохранено: людей %d, погибших %d, кристаллов %d" % [kept.list.size(), kept.fallen.size(), kept.crystals] if kept.list.size() == 6 - dead and kept.fallen.size() == dead else "FAIL сохранение")
	await _press("К людям")
	await _until(func() -> bool: return main.screen is HeroesScreen and main.fade.color.a < 0.05, "снова лагерь")
	print("ok снимок вылазки стёрт" if SortieSave.read().is_empty() else "FAIL снимок остался")
	await _check_fit("вечер")
	await _snap("/tmp/shots/h_evening.png")
	s = main.screen
	print("ok вечер открыт: записей %d" % s.news.size() if s.tab == "evening" or s.news.is_empty() else "FAIL вечер")
	if not s.store.list.is_empty():
		var who: Dictionary = s.store.list[0]
		s.store.camp.ask = {"id": who.id, "why": ["рана ещё не зажила", "силы кончились"]}
		s._show()
		await _frames(4)
		await _check_fit("просьба")
		await _snap("/tmp/shots/h_ask.png")
		await _press("Пусть отдохнёт")
		await _frames(3)
		print("ok просьба выполнена" if s.store.camp.ask.is_empty() and s.camp.of(who.id).rest > 0 else "FAIL просьба")
	await _press("Люди")
	await _frames(3)
	faces = main.find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return c is HeroesScreen.Face)
	if not faces.is_empty():
		await _tap(faces[0].get_global_rect().get_center())
		await _frames(4)
		await _check_fit("человек после вылазки")
		await _snap("/tmp/shots/h_after.png")
	await _press("Память")
	await _check_fit("память")
	await _snap("/tmp/shots/h_memory.png")
	HeroStore.wipe()
