extends Node
## Снимки для визуальной проверки: godot --path . -- shots ПАПКА [имя ...] | bench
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
		await main.measure(2.0)
		await _until(func() -> bool: return main.screen is WalkScreen and main.fade.color.a < 0.05, "итог замера")
		await _snap("/tmp/shots/bench.png")
		get_tree().quit()
		return
	if args[0] == "flow":
		await _flow()
	elif args[0] == "away":
		await _away()
	elif args[0] == "heroes":
		await _heroes()
	elif args[0] == "build":
		await _build()
	elif args[0] == "quest":
		await _quest()
	elif args[0] == "lab":
		await _lab()
	elif args[0] == "trial":
		main.menu()
		await _trial()
	elif args[0] == "fits":
		await _fits()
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
		if not c.is_visible_in_tree() or not (c is BaseButton or c is RoundButton):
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
	await main.menu()
	await _check_fit("меню")
	(main.screen as MenuScreen)._panel.visible = true
	await _check_fit("настройки в меню")
	await _snap("/tmp/shots/fit_menu.png")
	await main.walk()
	await _check_fit("прогулка")
	(main.screen as WalkScreen).hud._panel.visible = true
	await _check_fit("настройки")
	await _snap("/tmp/shots/fit_settings.png")
	(main.screen as WalkScreen).hud._panel.visible = false
	(main.screen as WalkScreen).hud._isles.visible = true
	await _check_fit("список островов")
	await _snap("/tmp/shots/fit_isles.png")


func _menu() -> void:
	await main.menu()
	await _frames(30)


## Касание настоящим событием, как от пальца.
func _tap(p: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = get_viewport().get_screen_transform() * p
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
	await _frames(3)  # без кадра между нажатием и отпусканием: в облаке кадр длиннее самого касания


## Палец ведёт по экрану, как на телефоне.
func _drag(from: Vector2, to: Vector2) -> void:
	var k := get_viewport().get_screen_transform()
	for i in 10:
		var e: InputEvent
		if i in [0, 9]:
			e = InputEventScreenTouch.new()
			e.pressed = i == 0
			e.position = k * (from if i == 0 else to)
		else:
			e = InputEventScreenDrag.new()
			e.position = k * from.lerp(to, i / 8.0)
			e.relative = k.basis_xform((to - from) / 8.0)
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await _frames(1)
	await _frames(3)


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


## Сквозная проверка меню и прогулки: куда ведут кнопки и что осады больше нет.
func _flow() -> void:
	main.menu()
	await _until(func() -> bool: return main.screen is MenuScreen and main.fade.color.a < 0.05, "меню")
	var said := main.find_children("*", "Button", true, false).filter(func(x: Button) -> bool: return x.is_visible_in_tree()).map(func(x: Button) -> String: return x.text)
	var due := ["Герои", "Мастерская", "Прогулка по острову", "Настройки"] + (["Выйти"] if Ui.PC else [])
	print("ok кнопки меню: %s" % [said] if said == due else "FAIL меню: %s" % [said])
	await _press("Настройки")
	for l: Array in [["Низкое", "low", false], ["Высокое", "high", true]]:
		await _press(l[0])
		var right: bool = main.quality.level == l[1] and main.world.weather.sun.shadow_enabled == l[2] and main.settings.quality == l[1]
		print("%s качество «%s» сразу на экране, чёткость %.2f" % ["ok" if right else "FAIL", l[0], get_viewport().scaling_3d_scale])
	await _press("Авто")
	await _press("Настройки")
	await _press("Прогулка по острову")
	await _until(func() -> bool: return main.screen is WalkScreen and main.fade.color.a < 0.05, "прогулка")
	var walk := main.screen as WalkScreen
	main.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	main.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	main.set_setting("buzz", false)
	print("ok вибрация выключается" if not SortieScreen.haptics else "FAIL вибрация")
	main.set_setting("buzz", true)
	for id: String in ["ember_s", "falls_l"]:
		walk.hud._isles.visible = true
		await _frames(3)
		var from: int = walk.get_instance_id()
		var there: String = Content.lands.isles[id].name
		var at := Vector2.ZERO
		for b: Button in walk.hud._isles.find_children("*", "Button", true, false):
			if b.text.begins_with(there + "\n"):
				at = b.get_global_rect().get_center()
		walk = null
		await _tap(at)
		await _until(func() -> bool: return main.screen is WalkScreen and main.screen.get_instance_id() != from and main.world.data.id == id and main.fade.color.a < 0.05, "остров «%s» из списка" % there)
		walk = main.screen
	walk.hud.exit_pressed.emit()
	await _until(func() -> bool: return main.screen is MenuScreen and main.fade.color.a < 0.05, "назад в меню")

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
	st.crystals = 400
	for i in 18:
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
	await _press("Лагерь")
	await _frames(3)
	await _check_fit("постройки")
	await _snap("/tmp/shots/a_camp.png")
	var roll := s._root.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
	await _drag(Vector2(roll.global_position.x + 90, 420), Vector2(roll.global_position.x + 90, 250))
	print("ok постройки прокручиваются: %d" % roll.scroll_vertical if is_instance_valid(roll) and roll.scroll_vertical > 60 else "FAIL прокрутка построек")
	await _drag(Vector2(roll.get_global_rect().end.x - 8, 300), Vector2(roll.get_global_rect().end.x - 8, 150))
	print("ok полоска справа тоже тянется" if roll.scroll_vertical < 60 else "FAIL полоска: %d" % roll.scroll_vertical)
	await _press("Люди")
	await _frames(2)
	roll = s._root.find_children("*", "ScrollContainer", true, false)[0]
	var was_picked := s.picked
	await _drag(Vector2(160, 330), Vector2(160, 210))
	print("ok люди прокручиваются за лица: %d" % roll.scroll_vertical if is_instance_valid(roll) and roll.scroll_vertical > 60 and s.picked == was_picked else "FAIL прокрутка людей")
	s.picked = s.store.list[6].id
	s.refresh()
	await _frames(3)
	await _check_fit("занятие человека")
	await _snap("/tmp/shots/a_people.png")
	print("ok рассказ прочитан" if not s.store.camp.get("unread", true) else "FAIL рассказ остался непрочитанным")
	HeroStore.wipe()
	DirAccess.remove_absolute(Absence.path)


## Стройка касаниями: фея уводит людей в холл, игрок выбирает, касается места, покупает, люди выходят и говорят.
func _build() -> void:
	HeroStore.path = "user://test_heroes.json"
	SortieSave.path = "user://test_sortie.dat"
	Absence.path = "user://test_away.json"
	SortieSave.clear()
	HeroStore.wipe()
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	var st := HeroStore.load_saved()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	st.crystals = 400
	for i in 12:
		st.summon(rng)
	st.camp.wood = 300
	st.done.assign(["shore_01", "falls_s_night"])
	st.save()
	Absence._write({"at": 0, "sum": 0})
	main.heroes()
	await _until(func() -> bool: return main.screen is HeroesScreen and main.fade.color.a < 0.05, "родной остров")
	var s: HeroesScreen = main.screen
	print("ok спасённые острова подплывают при входе" if s.scene.site.stage == "join" else "FAIL острова не плывут")
	await get_tree().create_timer(2.0).timeout
	await _check_fit("куски плывут")
	await _snap("/tmp/shots/b_join.png")
	await _tap(Vector2(900, 400))
	await _frames(3)
	print("ok касание не заставляет ждать, вкладка на месте" if s.scene.site.stage == "free" and s.tab == "people" else "FAIL пропуск: %s, %s" % [s.scene.site.stage, s.tab])
	var first := s.get_instance_id()
	main.heroes()
	await _until(func() -> bool: return main.screen is HeroesScreen and main.screen.get_instance_id() != first and main.fade.color.a < 0.05, "второй вход")
	s = main.screen
	print("ok прирастают один раз и остаются" if s.scene.site.stage == "free" and s.scene.land.lands.size() == 3 else "FAIL второй вход")
	await get_tree().create_timer(1.5).timeout
	await _snap("/tmp/shots/b_home.png")
	await _press("Лагерь")
	await _frames(3)
	await _check_fit("лагерь до стройки")
	await get_tree().create_timer(1.0).timeout
	await _snap("/tmp/shots/b_tab.png")
	await _press("Начать стройку")
	await get_tree().create_timer(2.5).timeout
	await _check_fit("фея ведёт")
	await _snap("/tmp/shots/b_call.png")
	await _until(func() -> bool: return s.scene.site.stage == "build", "все дошли до холла сами")
	await get_tree().create_timer(1.5).timeout
	await _check_fit("стройка")
	var wood := int(s.store.camp.wood)
	var at := 0
	for k: String in ["tents", "yard", "kitchen"]:
		(s._root.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer).ensure_control_visible(s._root.find_child("want_" + k, true, false))
		await _frames(2)
		await _tap((s._root.find_child("want_" + k, true, false) as Control).get_global_rect().get_center())
		await _frames(3)
		await _tap(world_cam().cam.unproject_position(s.scene._ground(Content.v2(Build.PLOTS[[0, 1, 4][at]].at), 0.1)))
		await _frames(3)
		if at == 0:
			await _snap("/tmp/shots/b_pick.png")
			print("ok выбор ничего не тратит" if int(s.store.camp.wood) == wood and s.camp.builds.at(k) == 0 else "FAIL выбор потратил дерево")
		await _tap((s._root.find_child("buy", true, false) as Control).get_global_rect().get_center())
		await get_tree().create_timer(0.9).timeout
		print("ok построено сразу и там, где выбрано: %s" % k if s.camp.builds.at(k) == 1 and s.camp.builds.site(k) == [0, 1, 4][at] else "FAIL покупка %s: ступень %d, место %d" % [k, s.camp.builds.at(k), s.camp.builds.site(k)])
		at += 1
	await _snap("/tmp/shots/b_built.png")
	await _press("Закончить стройку")
	for i in 4:
		await get_tree().create_timer(2.6).timeout
		await _snap("/tmp/shots/b_out_%d.png" % i)
	await _frames(2)
	main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	print("ok кнопка «назад» посреди стройки не выбрасывает в меню" if main.screen == s else "FAIL кнопка «назад»")
	await _until(func() -> bool: return s.scene.site.stage == "free", "все вышли и договорили")
	await get_tree().create_timer(1.0).timeout
	await _check_fit("отзывы")
	await _snap("/tmp/shots/b_said.png")
	for k: String in Content.camp.builds:   # все постройки на последней ступени
		while s.camp.builds.price(k) > 0:
			s.store.camp.wood = 999
			s.camp.builds.buy(k, s.camp.builds.vacant()[0] if not s.camp.builds.vacant().is_empty() else -1)
	s.scene.gather()
	s.set_roam(true)
	world_cam()._size_t = 14.0
	await get_tree().create_timer(2.0).timeout
	await _snap("/tmp/shots/b_full.png")
	HeroStore.wipe()
	DirAccess.remove_absolute(Absence.path)


## Мастерская касаниями: человек, лагерь, враг, регуляторы, вылазка и «Сообщить».
## «Проба оружия» касаниями: выбор, бой, ещё раз, обратно.
func _trial() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	HeroStore.use("lab")
	HeroStore.wipe()
	SortieSave.clear()
	HeroStore.use("")
	await _until(func() -> bool: return main.screen is MenuScreen and main.fade.color.a < 0.05, "меню")
	await _press("Мастерская")
	await _until(func() -> bool: return main.screen is HeroesScreen and main.fade.color.a < 0.05, "мастерская")
	var before := FileAccess.get_file_as_string(HeroStore.path)
	await _press("Проба оружия")
	await _until(func() -> bool: return main.screen is TrialScreen and main.fade.color.a < 0.05, "проба оружия")
	for n: String in ["more_bow", "more_e_grunt", "more_e_bow"]:
		await _tap((main.screen._root.find_child(n, true, false) as Control).get_global_rect().get_center())
		await _frames(3)
	print("ok состав выбран" if Trial.count(Trial.ours) == 3 and Trial.count(Trial.them) == 4 else "FAIL состав: %s %s" % [Trial.ours, Trial.them])
	await _check_fit("выбор для пробы")
	await _snap("/tmp/shots/t_pick.png")
	await _press("Бой")
	await _until(func() -> bool: return main.screen is SortieScreen and main.fade.color.a < 0.05, "бой")
	var b: SortieScreen = main.screen
	b.set_process(false)
	while b.so.foes.is_empty():
		b.so.step(1.0 / 60.0)
	print("ok только выбранные" if b.so.heroes.all(func(o: Body) -> bool: return o.style in ["shield", "great", "bow"]) and b.so.foes.size() == 4 else "FAIL бойцы: %s, врагов %d" % [b.so.heroes.map(func(o: Body) -> String: return o.style), b.so.foes.size()])
	var v := b.view   # «Медленно»: один ровный ход, сама камера не приближается и не замедляет ещё сильнее
	var near: float = main.world.camera.size
	for slow: bool in [false, true]:
		if slow:
			b._change_pace()
		v.linger(1.0)
		b.closeup._left = 0.0
		b.closeup._gap = 0.0
		b.so.heroes[0].craft = 1.0
		main.world.camera.view(0.4, 0.8, near, b.so.heroes[0].v3())
		b.closeup._show(b.so.heroes[0], null)
		for i in 20:
			v.present(1.0 / 60.0)
		print("ok " if (v.slow > 0.95 and b.closeup._left <= 0.0) == slow else "FAIL ", "«Медленно» ровное" if slow else "на обычном ходу приём виден крупно", " ход %.2f" % v.slow)
	b._change_pace()
	b.closeup.stop()
	var shot := 0
	var cut := {"who": null, "at": -99}   # потеря руки или головы: снимаем вместо обычных ударов
	b.so.event.connect(func(k: String, _p: Vector3, w: Variant) -> void:
		if k == "sever":
			cut.who = w[1]
			cut.at = b.so.steps)
	RenderingServer.render_loop_enabled = false   # между снимками рисовать незачем
	while b.so.result == 0 and b.so.time < 90.0:
		b._process(1.0 / 60.0)
		main.world.camera._process(1.0 / 60.0)
		var hot := b.so.heroes.filter(func(o: Body) -> bool: return Duel.MOVES.has(o.act) and o.foe != null and o.foe.pos.distance_to(o.pos) < 1.6)
		var since: int = b.so.steps - int(cut.at)
		if shot < 4 and b.so.steps % 8 == 0 and not hot.is_empty() or shot < 12 and since in [6, 16, 40, 80]:
			var at: Vector3 = (cut.who if since < 90 else hot[0]).v3(0.35)
			main.world.camera.view(0.4, 0.5, 3.0, Vector3(at.x, 0, at.z) + Vector3(sin(0.4), 0, cos(0.4)) * ((2.2 - at.y) / tan(0.5)))
			RenderingServer.render_loop_enabled = true
			await _snap("/tmp/shots/t_%d.png" % shot)
			RenderingServer.render_loop_enabled = false
			shot += 1
	RenderingServer.render_loop_enabled = true
	b.set_process(true)
	await _frames(3)
	print("ok бой кончился за %d с" % b.so.time if b.so.result != 0 else "FAIL бой не кончился")
	await _check_fit("конец пробы")
	await _snap("/tmp/shots/t_end.png")
	var old := b.get_instance_id()
	await _press("Заново")
	await _until(func() -> bool: return main.screen is SortieScreen and main.screen.get_instance_id() != old and main.fade.color.a < 0.05, "ещё раз")
	print("ok тот же бой заново" if main.screen.so.heroes.size() == 3 else "FAIL заново")
	await _press("Настроить")
	await _until(func() -> bool: return main.screen is TrialScreen and main.fade.color.a < 0.05, "снова выбор")
	await _press("Назад")
	await _until(func() -> bool: return main.screen is HeroesScreen and main.fade.color.a < 0.05, "обратно в мастерскую")
	print("ok мастерская не тронута" if FileAccess.get_file_as_string(HeroStore.path) == before and HeroRules.now.them.is_empty() else "FAIL мастерская изменилась")
	HeroStore.wipe()
	HeroStore.use("")


func _lab() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	HeroStore.use("lab")
	HeroStore.wipe()
	SortieSave.clear()
	HeroStore.use("")
	main.menu()
	await _until(func() -> bool: return main.screen is MenuScreen and main.fade.color.a < 0.05, "меню")
	await _snap("/tmp/shots/l_menu.png")
	await _press("Мастерская")
	await _until(func() -> bool: return main.screen is HeroesScreen and main.fade.color.a < 0.05, "мастерская")
	var s: HeroesScreen = main.screen
	print("ok пятеро готовы" if HeroStore.lab and s.tab == "lab" and s.store.team.size() == 5 else "FAIL люди мастерской")
	await _check_fit("мастерская")
	await _snap("/tmp/shots/l_lab.png")
	for n: String in ["more_level", "more_stars", "more_trade"]:
		await _tap((s._root.find_child(n, true, false) as Control).get_global_rect().get_center())
		await _frames(3)
	await _press("Создать")
	await _frames(3)
	print("ok создан: %s" % s.store.list[-1].trade if s.store.list.size() == 6 and s.store.list[-1].level == 2 and s.store.list[-1].stars == 2 else "FAIL создать")
	var sc := s._root.find_child("lab", true, false) as ScrollContainer
	sc.scroll_vertical = 5000
	await _frames(4)
	await _tap((s._root.find_child("more_e_brute", true, false) as Control).get_global_rect().get_center())
	await _frames(4)
	print("ok враг выбран" if s.store.rules.them == {"e_brute": 1} else "FAIL враг: %s" % s.store.rules.them)
	print("ok список остался на месте" if (s._root.find_child("lab", true, false) as ScrollContainer).scroll_vertical > 100 else "FAIL список прыгнул")
	await _check_fit("мастерская, низ")
	await _snap("/tmp/shots/l_foes.png")
	(s._root.find_child("lab", true, false) as ScrollContainer).scroll_vertical = 200
	await _frames(3)
	await _press("+8 дней")
	await _frames(4)
	print("ok восемь дней прошли" if s.tab == "evening" and s.store.camp.report.days > 7.9 else "FAIL прокрутка лагеря")
	await _tap((s._root.find_child("tune", true, false) as Control).get_global_rect().get_center())
	await _frames(4)
	await _check_fit("регуляторы героев")
	await _snap("/tmp/shots/l_rules.png")
	await _press("Сообщить")
	await _frames(4)
	await _check_fit("сообщить")
	await _press("Скопировать")
	await _frames(2)
	await _snap("/tmp/shots/l_report.png")
	await _press("Закрыть")
	await _press("Люди")
	await _frames(3)
	await _press("На «Пустой берег»")
	await _until(func() -> bool: return main.screen is SortieScreen and main.fade.color.a < 0.05, "вылазка мастерской")
	var b: SortieScreen = main.screen
	for i in 1500:
		b.so.step(1.0 / 60.0)
	b.so.sign_to(b.so.heroes, "go", b.so.camp)
	print("ok приплыли выбранные" if not b.so.foes.is_empty() and b.so.foes.all(func(f: Body) -> bool: return f.cls == "e_brute" or f.party > 0) else "FAIL враги мастерской")
	b.toggle_menu()
	await _frames(3)
	await _check_fit("меню вылазки")
	await _snap("/tmp/shots/l_menu2.png")
	await _press("Сообщить")
	await _frames(3)
	var card: ReportCard = b.get_children().filter(func(c: Node) -> bool: return c is ReportCard)[0]
	card.write("/tmp/shots/report.txt")
	print("ok файл записан" if FileAccess.file_exists("/tmp/shots/report.txt") and card._said.text.begins_with("Файл сохранён") else "FAIL файл")
	await _press("Закрыть")
	await _frames(2)
	b.toggle_menu()
	await _frames(3)
	await _press("Бросить их")
	await _until(func() -> bool: return main.get_children().any(func(n: Node) -> bool: return n is SortieResult), "итог мастерской")
	print("ok последняя вылазка запомнена" if Report._last().get("result", 0) == -1 else "FAIL последняя вылазка")
	HeroStore.wipe()
	HeroStore.use("")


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
	var faces := main.find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return c is TabPeople.Face)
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
	var last: Dictionary = s.scene.site.folk[-1]
	await _tap(world_cam().cam.unproject_position((s.scene.rigs[last.id] as HeroRig).position + Vector3(0, 0.35, 0)))
	for i in 30:
		if not s.roam: break
		await _frames(2)
	print("ok касание человека открыло карточку" if not s.roam and s.picked == last.id else "FAIL касание в лагере")
	s.picked = s.store.team[0]   # считать пятёрку по числу нельзя: кто-то вправе отказаться плыть
	s.refresh()
	await _frames(3)
	await _press("Убрать из пятёрки")
	await _frames(3)
	print("ok убран" if not s.store.team.has(s.picked) else "FAIL убрать")
	await _press("Взять в пятёрку")
	await _frames(3)
	print("ok взят обратно" if s.store.team.has(s.picked) else "FAIL взять")
	await _press("На «Пустой берег»")
	await _until(func() -> bool: return main.screen is SortieScreen and main.fade.color.a < 0.05, "вылазка")
	var b: SortieScreen = main.screen
	await _check_fit("вылазка")
	Mind.K.heed.range = [1.0, 1.0]   # по правилам изредка отказывается и самый послушный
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
	print("ok опасное место отмечено" if b.so.zones.size() == 1 and b.mark == "" else "FAIL опасное место")
	await _press("Засада")
	await _tap(Vector2(700, 430))
	print("ok засада принята" if b.so.heroes.any(func(o: Body) -> bool: return o.ordered == "hide") and b.mark == "" else "FAIL засада")
	await _press("Пусть решают сами")
	await _frames(20)
	await _snap("/tmp/shots/h_sign.png")
	var stub := b.so.heroes[3]
	stub.soul.obey = -2.0
	Mind.K.heed.range = [0.0, 0.0]   # а здесь проверке нужен отказ, хотя изредка соглашается и упрямец
	b.so.sign_to([stub], "go", stub.pos)
	b._words()
	await _frames(12)
	print("ok отказ виден: %s" % stub.no_t if stub.no_t > 0.0 and stub.ordered == "" else "FAIL отказ")
	await _snap("/tmp/shots/h_refuse.png")
	Mind.K.heed.range = [1.0, 1.0]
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
	while b.so.result == 0 and (not b.so.foes.any(func(f: Body) -> bool: return not f.dead and f.pos.distance_to(b.so.heroes[0].pos) < 6.0)):
		b.so.step(1.0 / 60.0)
	b.set_process(true)
	await _press("Выбрать всех")
	await _frames(2)
	var foe: Body = b.so.foes.filter(func(f: Body) -> bool: return not f.dead)[0]
	b.so.rng.seed = 5
	main.world.camera.view(0.0, 0.7, 6.0, foe.v3())
	await _frames(1)
	b.set_process(false)   # на медленной машине враг успевает уйти из-под пальца, пока касание дойдёт
	await _tap(cam.unproject_position(foe.v3(0.35 * foe.size)))
	b.set_process(true)
	await _frames(2)   # надписи на кнопках обновляются в кадре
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
	var won := b.so.won()
	var place: String = b.so.start.place
	var kept := HeroStore.load_saved()
	print("ok сохранено: людей %d, погибших %d, кристаллов %d" % [kept.list.size(), kept.fallen.size(), kept.crystals] if kept.list.size() == 6 - dead and kept.fallen.size() == dead else "FAIL сохранение")
	await _press("К людям")
	await _until(func() -> bool: return main.screen is HeroesScreen and main.fade.color.a < 0.05, "снова лагерь")
	print("ok снимок вылазки стёрт" if SortieSave.read().is_empty() else "FAIL снимок остался")
	s = main.screen
	if won:
		print("ok спасённый остров плывёт домой" if s.scene.site.stage == "join" else "FAIL остров не плывёт")
		await _until(func() -> bool: return s.scene.site.stage == "free" and s.store.camp.joined == [place], "прирос сам")
		await _frames(3)
	await _check_fit("вечер")
	await _snap("/tmp/shots/h_evening.png")
	print("ok вечер открыт: записей %d" % s.news.size() if s.tab == "evening" or s.news.is_empty() else "FAIL вечер")
	if not s.store.list.is_empty():
		var who: Dictionary = s.store.list[0]
		s.store.camp.ask = {"id": who.id, "why": ["рана ещё не зажила", "силы кончились"]}
		s.refresh()
		await _frames(4)
		await _check_fit("просьба")
		await _snap("/tmp/shots/h_ask.png")
		await _press("Пусть отдохнёт")
		await _frames(3)
		print("ok просьба выполнена" if s.store.camp.ask.is_empty() and s.camp.of(who.id).rest > 0 else "FAIL просьба")
	await _press("Люди")
	await _frames(3)
	faces = main.find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return c is TabPeople.Face)
	if not faces.is_empty():
		await _tap(faces[0].get_global_rect().get_center())
		await _frames(4)
		await _check_fit("человек после вылазки")
		await _snap("/tmp/shots/h_after.png")
	await _press("Память")
	await _check_fit("память")
	await _snap("/tmp/shots/h_memory.png")
	HeroStore.wipe()


## Задание касаниями: выбрать остров, дойти, разобрать завал, закрыть игру посреди дела, увидеть воду, уплыть, прочитать итог.
func _quest() -> void:
	HeroStore.path = "user://test_heroes.json"
	SortieSave.path = "user://test_sortie.dat"
	SortieSave.clear()
	HeroStore.wipe()
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	seed(7)
	var st := HeroStore.load_saved()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 5:
		st.summon(rng)
	for h: Dictionary in st.list:   # крепкие, чтобы дошли до конца
		h.level = 5
	st.save()
	main.heroes()
	await _until(func() -> bool: return main.screen is HeroesScreen and main.fade.color.a < 0.05, "лагерь")
	await _press("Люди")
	await _frames(3)
	await _press(Content.isles.falls_s.name)
	await _frames(3)
	await _check_fit("выбор острова")
	await _snap("/tmp/shots/q_pick.png")
	await _press("На «%s»" % Content.isles.falls_s.name)
	await _until(func() -> bool: return main.screen is SortieScreen and main.fade.color.a < 0.05, "вылазка с заданием")
	await _check_fit("задание")
	await _snap("/tmp/shots/q_start.png")
	await _press("Уйти с острова")
	await _frames(3)
	await _check_fit("уйти с острова")
	await _snap("/tmp/shots/q_leave.png")
	await _press("Остаться")
	await _run_quest(func(so: Sortie) -> bool: return so.time > 5.5)
	await _snap("/tmp/shots/q_council.png")
	await _press("В обход")
	print("ok совет услышал подсказку" if b_hint() == 1 else "FAIL подсказка не дошла")
	await _run_quest(func(so: Sortie) -> bool: return so.quest.look > 1.9)
	await _snap("/tmp/shots/q_walk.png")
	await _run_quest(func(so: Sortie) -> bool: return Quest.part(so) > 0.3)
	await _snap("/tmp/shots/q_work.png")
	var b: SortieScreen = main.screen
	b.keep()
	main.menu()
	await _until(func() -> bool: return main.screen is MenuScreen and main.fade.color.a < 0.05, "меню посреди задания")
	main.heroes()
	await _until(func() -> bool: return main.screen is SortieScreen and main.fade.color.a < 0.05, "задание продолжилось")
	b = main.screen
	print("ok работа не пропала: %.2f" % Quest.part(b.so) if Quest.part(b.so) > 0.3 and b.world.data.id == "falls_s" else "FAIL работа пропала")
	b.toggle_pause()
	await _run_quest(func(so: Sortie) -> bool: return so.quest.flow)
	await get_tree().create_timer(3.0).timeout
	await _snap("/tmp/shots/q_water.png")
	await _run_quest(func(so: Sortie) -> bool: return so.foes.any(func(f: Body) -> bool: return f.role == "raze" and f.climb <= 0.0))
	await _snap("/tmp/shots/q_hold.png")
	await _run_quest(func(so: Sortie) -> bool: return so.quest.won)
	await _run_quest(func(so: Sortie) -> bool: return so.heroes.any(func(o: Body) -> bool: return o.aboard))
	await _snap("/tmp/shots/q_boat.png")
	await _run_quest(func(so: Sortie) -> bool: return so.result != 0)
	print("ok задание сделано" if b.so.won() else "FAIL задание не сделано")
	await _until(func() -> bool: return main.get_children().any(func(n: Node) -> bool: return n is SortieResult), "итог задания")
	await _check_fit("итог задания")
	await _snap("/tmp/shots/q_result.png")
	print("ok остров спасён" if HeroStore.load_saved().done == ["falls_s"] else "FAIL остров не записан")
	await _press("К людям")
	await _until(func() -> bool: return main.screen is HeroesScreen and main.fade.color.a < 0.05, "снова лагерь")
	await _frames(3)
	await _snap("/tmp/shots/q_join.png")
	await _tap(Vector2(900, 400))   # кусок «Родника» приплыл, не ждём
	await _frames(3)
	await _night()


## Второе задание того же острова: закат, ночь с огнями лодок, рассвет.
func _night() -> void:
	await _press("Люди")
	await _frames(3)
	await _press(Content.isles.falls_s_night.name)
	await _frames(3)
	await _press("На «%s»" % Content.isles.falls_s_night.name)
	await _until(func() -> bool: return main.screen is SortieScreen and main.fade.color.a < 0.05, "ночное задание")
	await _run_quest(func(so: Sortie) -> bool: return so.time > 3.0)
	await _check_fit("ночь: совет")
	await _snap("/tmp/shots/n_council.png")
	await _run_quest(func(so: Sortie) -> bool: return Quest.step(so).do == "hold" and so.quest.t > 9.0)
	await get_tree().create_timer(4.0).timeout
	var b: SortieScreen = main.screen
	b.world.camera.fly_to(Vector3(13, 1, -2), b.world.camera.yaw, b.world.camera._pitch_t, 12.0)
	await get_tree().create_timer(1.5).timeout
	await _snap("/tmp/shots/n_lights.png")
	await _run_quest(func(so: Sortie) -> bool: return so.quest.t > 81.0)
	await _snap("/tmp/shots/n_fight.png")
	b.so.quest.harm = maxf(b.so.quest.harm, 0.5)
	await get_tree().create_timer(1.5).timeout
	await _check_fit("ночь: мельницу ломают")
	await _snap("/tmp/shots/n_fire.png")
	await _run_quest(func(so: Sortie) -> bool: return so.result != 0)
	await _until(func() -> bool: return main.get_children().any(func(n: Node) -> bool: return n is SortieResult), "итог ночи")
	await _snap("/tmp/shots/n_result.png")


func b_hint() -> int:
	return (main.screen as SortieScreen).so.quest.council.get("hint", -1)


## Прокручивает вылазку без картинки до нужного мига и даёт камере догнать людей.
func _run_quest(ok: Callable) -> void:
	var b: SortieScreen = main.screen
	b.set_process(false)
	while b.so.result == 0 and not ok.call(b.so):
		b.so.step(1.0 / 60.0)
	b.set_process(true)
	await get_tree().create_timer(1.5).timeout
