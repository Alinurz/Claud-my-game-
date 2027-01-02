class_name TabBuild
extends RefCounted
## Вкладка «Лагерь» и стройка: кладовая, что стоит, что купить и куда поставить. Тратит только кнопка «Купить».
## Состояние экрана лежит в HeroesScreen (s), ход стройки в Site.


## Обычный вид вкладки.
static func show(s: HeroesScreen, all: Control) -> void:
	var v := Ui.column(Look.px("gap"))
	v.add_child(Ui.label("Лагерь, день %d" % (s.camp.life.day + 1), Look.px("text_head"), true))
	v.add_child(Ui.wrap("Еда: %d. Дерево: %d. Еду и дерево добывают люди, строите вы." % [s.store.camp.food, s.store.camp.wood]))
	var body := Ui.column(Look.px("gap_list"))
	var said: Array = s.store.camp.said
	if not said.is_empty():
		body.add_child(Ui.label("Что говорят о новом", Look.px("text"), true))
		for o: Dictionary in said:
			var q := Ui.column(Look.px("gap_hair"))
			var r := Ui.row(Look.px("gap_icon"))
			r.add_child(SpeechBubble.Face.new(o.mood))
			r.add_child(Ui.wrap("%s: «%s»" % [o.name, o.text]))
			q.add_child(r)
			if not o.why.is_empty():
				q.add_child(Ui.wrap("Почему: " + "; ".join(o.why), Ui.SOFT))
			body.add_child(q)
		body.add_child(Ui.label("Постройки", Look.px("text"), true))
	for k: String in Content.camp.builds:
		body.add_child(_card(s, k, false))
	body.add_child(Ui.label("Земли острова", Look.px("text"), true))
	for k: String in Homeland.GROW:
		var q := Ui.column(Look.px("gap_near"))
		q.add_child(Ui.label(Content.isles[k].name, Look.px("text_strong"), true))
		q.add_child(Ui.wrap(Homeland.GROW[k].about if s.store.camp.joined.has(k) else "Прирастёт, когда спасёте", Look.color("good_text") if s.store.camp.joined.has(k) else Ui.SOFT))
		body.add_child(Ui.framed(q))
	v.add_child(Ui.scroll(body))
	var go := Ui.button("Начать стройку", s.begin_build, Ui.CORAL, Look.px("button_full"))
	go.disabled = s.store.list.is_empty()
	v.add_child(go)
	s.side(all, v, false, Look.px("side_camp"))


static func _card(s: HeroesScreen, k: String, pick: bool) -> Control:
	var b := s.camp.builds
	var q := Ui.column(Look.px("gap_near"))
	var at := b.at(k)
	q.add_child(Ui.label("%s, ступень %d из %d" % [Content.camp.builds[k].name, at, Build.MOST] if at > 0 else String(Content.camp.builds[k].name), Look.px("text_strong"), true))
	q.add_child(Ui.wrap(Content.camp.builds[k].about + ".", Ui.SOFT))
	var price := b.price(k)
	var r := Ui.row(Look.px("gap"))
	r.add_child(Ui.wrap("Выше некуда" if price == 0 else "Дерева: %d" % price, Look.color("good_text") if price == 0 else Ui.INK if price <= int(s.store.camp.wood) else Ui.CORAL))
	if pick and price > 0:
		var on: bool = s.want == k
		var c := Ui.button("Выбрано" if on else "Выбрать", s.choose.bind(k), Ui.DEEP if on else Ui.TEAL, Look.px("button_build"))
		c.name = "want_" + k
		r.add_child(c)
	q.add_child(r)
	return Ui.framed(q)


## Фея ведёт людей: сверху подпись, касание ускоряет.
static func walking(s: HeroesScreen, all: Control) -> void:
	var skip := Control.new()
	skip.name = "skip"
	skip.set_anchors_preset(Control.PRESET_FULL_RECT)
	skip.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			s.scene.site.hurry())
	all.add_child(skip)
	var isles := s.scene.site.coming.map(func(k: String) -> String: return "«%s»" % Content.isles[k].name)
	var what: String = {"gather": "Фея ведёт всех в холл", "leave": "Люди выходят"}.get(s.scene.site.stage, "К дому прирастает: %s" % ", ".join(isles))
	var l := Ui.label(what + ". Коснитесь, чтобы не ждать", Look.px("text_line"))
	var plate := Ui.panel(l)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel", Ui.box(Ui.PAPER, Look.px("radius_button"), Look.px("pad_plate")))
	all.add_child(plate)


## Все в холле: выбирают, ставят, покупают.
static func build(s: HeroesScreen, all: Control) -> void:
	var b := s.camp.builds
	var v := Ui.column(Look.px("gap"))
	v.add_child(Ui.label("Стройка. Дерево: %d" % s.store.camp.wood, Look.px("text_head"), true))
	v.add_child(Ui.wrap("Все в холле. Выберите постройку, коснитесь свободного кольца на земле и купите." if s.want == "" or b.at(s.want) == 0 else "Вырастет там, где стоит."))
	var body := Ui.column(Look.px("gap_list"))
	for k: String in Content.camp.builds:
		body.add_child(_card(s, k, true))
	var sc := Ui.scroll(body)
	sc.scroll_vertical = s.keep_build
	sc.get_v_scroll_bar().value_changed.connect(func(x: float) -> void: s.keep_build = int(x))
	v.add_child(sc)
	var price := b.price(s.want) if s.want != "" else 0
	var buy := Ui.button("Купить: %s за %d" % [(Content.camp.builds[s.want].name as String).to_lower(), price] if price > 0 else "Купить", s.buy_build, Ui.CORAL, Look.px("button_full"))
	buy.name = "buy"
	buy.disabled = s.want == "" or not b.can(s.want, s.plot)
	v.add_child(buy)
	v.add_child(Ui.button("Закончить стройку", s.end_build, Ui.TEAL, Look.px("button_full")))
	s.side(all, v, false, Look.px("side_build"))
