class_name TabNews
extends RefCounted
## Вкладки «Вечер», «Лагерь» и «Память»: что было без игрока, стройка и погибшие.
## Состояние экрана лежит в HeroesScreen (s).


## Что было в лагере после вылазки и почему. Просьба, если кто-то просит.
static func evening(s: HeroesScreen, all: Control) -> void:
	var v := Ui.column(Look.px("gap"))
	var told: bool = not s.store.camp.get("report", {}).is_empty()
	v.add_child(Ui.label("Пока Голос молчал" if told else "Вечер в лагере", Look.px("text_head"), true, Look.color("feeling") if told else Ui.INK))
	var a: Dictionary = s.store.camp.get("ask", {})
	var h := s.store.by_id(int(a.get("id", 0)))
	if not h.is_empty():
		var q := Ui.column(Look.px("gap_icon"))
		var r := Ui.row(Look.px("gap_wide"))
		r.add_child(Portrait.of(h, Look.px("portrait_news")))
		r.add_child(Ui.wrap("%s просит несколько дней отдыха. Причина: %s." % [h.name, "; ".join(a.why)]))
		q.add_child(r)
		var two := Ui.row(Look.px("gap"))
		for x: Array in [["Пусть отдохнёт", true, Ui.TEAL], ["Нет, ты нужен" if not h.fem else "Нет, ты нужна", false, Ui.CORAL]]:
			two.add_child(Ui.button(x[0], func() -> void:
				s.camp.answer(x[1])
				CampScene.gather(s)
				s.refresh(), x[2], Look.px("button_choice")))
		q.add_child(two)
		v.add_child(Ui.framed(q))
	var body := Ui.column(Look.px("gap_list"))
	if told:
		if s.store.camp.get("unread", false):
			s.store.camp.unread = false
			s.store.save()
		for t: Array in Routine.told(s.store.camp.report, s.store):
			body.add_child(Ui.label(t[0], Look.px("text"), true) if t[1] == "head" else Ui.wrap(t[0], {"good": Look.color("good_text"), "bad": Ui.CORAL, "soft": Ui.SOFT}.get(t[1], Ui.INK)))
		if not s.news.is_empty():
			body.add_child(Ui.label("О чём говорят", Look.px("text"), true))
	for e: Dictionary in s.news:
		var c := Ui.column(Look.px("gap_hair"))
		c.add_child(Ui.wrap(e.text))
		if not e.why.is_empty():
			c.add_child(Ui.wrap("Почему: " + "; ".join(e.why), Ui.SOFT))
		body.add_child(c)
	if s.news.is_empty():
		body.add_child(Ui.wrap("Пока тихо. Люди только присматриваются друг к другу."))
	v.add_child(Ui.scroll(body))
	s.side(all, v, false, Look.px("side_camp"))


## Кладовая и постройки. Игрок советует, что строить, а строят люди сами.
static func builds(s: HeroesScreen, all: Control) -> void:
	var c := Content.camp
	var v := Ui.column(Look.px("gap"))
	v.add_child(Ui.label("Лагерь, день %d" % (s.camp.life.day + 1), Look.px("text_head"), true))
	v.add_child(Ui.wrap("Еда: %d. Дерево: %d. Люди сами работают, строят и пируют, а без вас ходят за добычей туда, где вы уже победили." % [s.store.camp.food, s.store.camp.wood]))
	var body := Ui.column(Look.px("gap_list"))
	var on := s.camp.routine.project()
	for k: String in c.builds:
		var at := s.camp.routine.built(k)
		var q := Ui.column(Look.px("gap_near"))
		q.add_child(Ui.label("%s, ступень %d из %d" % [c.builds[k].name, at, Routine.BUILD_MAX], Look.px("text_strong"), true))
		q.add_child(Ui.wrap(c.builds[k].about + ".", Ui.SOFT))
		if at < Routine.BUILD_MAX:
			var paid: bool = s.store.camp.get("paid", false) and s.store.camp.plan == k
			var r := Ui.row(Look.px("gap"))
			r.add_child(Ui.wrap("Строят: %d%%" % int(100.0 * float(s.store.camp.labour) / float(c.labour[at])) if paid else "Нужно дерева: %d" % c.wood[at], Look.color("good_text") if paid else Ui.INK))
			if not s.store.camp.get("paid", false):
				var chosen: bool = s.store.camp.plan == k
				var b := Ui.button("Начнут с этого" if chosen else "Строить это", func() -> void:
					s.store.camp.plan = "" if chosen else k
					s.store.save()
					s.mark_doing()
					s.refresh(), Ui.CORAL if chosen else Ui.TEAL, Look.px("button_build"))
				b.name = "plan_" + k
				r.add_child(b)
			q.add_child(r)
		body.add_child(Ui.framed(q))
	if on == "":
		body.add_child(Ui.wrap("Сейчас стройка стоит: не хватает дерева.", Ui.SOFT))
	v.add_child(Ui.scroll(body))
	s.side(all, v, false, Look.px("side_camp"))


static func memory(s: HeroesScreen, all: Control) -> void:
	var v := Ui.column(Look.px("gap"))
	v.add_child(Ui.label("Память", Look.px("text_big"), true))
	var body := Ui.column(Look.px("gap"))
	if s.store.fallen.is_empty():
		body.add_child(Ui.wrap("Пока все живы."))
	var list := s.store.fallen.duplicate()
	list.reverse()
	for h: Dictionary in list:
		var r := Ui.row(Look.px("gap_wide"))
		var p := Portrait.of(h, Look.px("portrait_memory"))
		p.modulate = Look.color("face_fallen")
		r.add_child(p)
		var n := Ui.column(Look.px("gap_tight"))
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.add_child(Ui.label("%s, %s %s" % [h.name, HeroMaker.title(h).to_lower(), "★".repeat(h.stars)], Look.px("text"), true))
		n.add_child(Ui.wrap(h.get("end", ""), Ui.INK))
		n.add_child(Ui.wrap(h.story, Ui.SOFT))
		r.add_child(n)
		body.add_child(Ui.framed(r))
	v.add_child(Ui.scroll(body))
	s.side(all, v, false, Look.px("side_memory"))
