class_name TabTune
extends RefCounted
## Регуляторы и «Мастерская».
## Состояние экрана лежит в HeroesScreen (s).


## Регуляторы: действуют со следующей вылазки и сразу в лагере. Отсюда же можно рассказать разработчику, что не так.
static func rules(s: HeroesScreen, all: Control) -> void:
	var v := Ui.column(Look.px("gap_list"))
	v.add_child(Ui.label("Регуляторы мастерской" if HeroStore.lab else "Регуляторы", Look.px("text_head"), true))
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", Look.px("gap_rules"))
	g.add_theme_constant_override("v_separation", Look.px("gap_window"))
	v.add_child(g)
	Knobs.sliders(g, HeroRules.KNOBS, s.store.rules, {}, Look.px("button_rule"), func(key: String, x: int) -> void:
		s.store.rules[key] = x
		s.store.set_rules(s.store.rules)
		s.store.save())
	v.add_child(Ui.wrap("Действует со следующей вылазки. Неуклюжесть 0%: все дерутся как мастера. Ум врага: окружает, ждёт своих, ловит на промахе. Что-то идёт не так? Нажмите «Сообщить».", Ui.SOFT))
	var r := Ui.row(Look.px("gap_wide"))
	r.add_child(Ui.button("Как обычно", func() -> void:
		s.store.set_rules({"them": s.store.rules.them})
		s.store.save()
		s.refresh(), Ui.DEEP, Look.px("button_pair")))
	r.add_child(Ui.button("Сообщить", func() -> void: s.add_child(ReportCard.new()), Ui.CORAL, Look.px("button_pair")))
	v.add_child(r)
	var p := Ui.panel(v)
	p.position.y = 82
	all.add_child(p)


## Мастерская: новый человек, время лагеря, враг.
static func lab(s: HeroesScreen, all: Control) -> void:
	var v := Ui.column(Look.px("gap_list"))
	v.add_child(Ui.label("Мастерская", Look.px("text_head"), true))
	var body := Ui.column(Look.px("gap"))
	body.add_child(Ui.wrap("Место для проб. Настоящие люди, кристаллы и память отсюда не меняются. Погибшие здесь тоже не считаются.", Ui.SOFT))
	body.add_child(Ui.button("Проба оружия", func() -> void: s.trial.emit(), Ui.CORAL, Look.px("button_full")))
	var q := Ui.column(Look.px("gap_knob"))
	q.add_child(Ui.label("Новый человек, всего %d из %d" % [s.store.list.size(), Lab.MOST], Look.px("text_strong"), true))
	var trades: Array = Content.trades.keys()
	var at := trades.find(Lab.trade)
	q.add_child(Knobs.step("trade", "Ремесло: " + String(Content.trades[Lab.trade].title).to_lower(), "", (at - 1 + trades.size()) % trades.size(), (at + 1) % trades.size(), Look.px("button_full"), func(n: int) -> void:
		Lab.trade = trades[n]
		s.refresh()))
	q.add_child(Knobs.step("level", "Уровень", str(Lab.level), Lab.level - 1 if Lab.level > 1 else -1, Lab.level + 1 if Lab.level < Lab.MOST_LEVEL else -1, Look.px("button_full"), func(n: int) -> void:
		Lab.level = n
		s.refresh()))
	q.add_child(Knobs.step("stars", "Звёзды, сколько помнит", str(Lab.stars), Lab.stars - 1 if Lab.stars > 1 else -1, Lab.stars + 1 if Lab.stars < Content.economy.stars.size() else -1, Look.px("button_full"), func(n: int) -> void:
		Lab.stars = n
		s.refresh()))
	var make := Ui.button("Создать", func() -> void:
		s.picked = Lab.add(s.store, s.rng, Lab.trade, Lab.level, Lab.stars).id
		TabTune.fresh(s), Ui.CORAL, Look.px("button_full"))
	make.disabled = s.store.list.size() >= Lab.MOST
	q.add_child(make)
	body.add_child(Ui.framed(q))
	q = Ui.column(Look.px("gap_knob"))
	q.add_child(Ui.label("Время лагеря, сейчас день %d" % (s.camp.life.day + 1), Look.px("text_strong"), true))
	var r := Ui.row(Look.px("gap"))
	for d: int in [1, 3, 8]:
		var b := Ui.button("+%d %s" % [d, "день" if d == 1 else "дня" if d == 3 else "дней"], TabTune.pass_days.bind(s, d), Ui.TEAL, Look.px("button_days"))
		b.disabled = s.store.list.is_empty()
		r.add_child(b)
	q.add_child(r)
	body.add_child(Ui.framed(q))
	q = Ui.column(Look.px("gap_knob"))
	var them: Dictionary = s.store.rules.them
	var n := 0
	for k: String in them:
		n += int(them[k])
	q.add_child(Ui.label("Врагов в высадке: как обычно" if n == 0 else "Врагов в каждой высадке: %d из %d" % [n, HeroRules.MOST_FOES], Look.px("text_strong"), true))
	for f: Array in HeroRules.FOES:
		var have := int(them.get(f[0], 0))
		q.add_child(Knobs.step(f[0], f[3], str(have), have - 1, have + 1 if have < int(f[2]) and n < HeroRules.MOST_FOES else -1, Look.px("button_full"), func(x: int) -> void:
			s.store.rules.them = Knobs.with(s.store.rules.them, f[0], x)
			s.store.set_rules(s.store.rules)
			s.store.save()
			s.refresh()))
	q.add_child(Ui.wrap("Опасность выбирается на вкладке «Люди», открыты все ступени. Остров пока один, «%s»." % Content.isles[Content.place].name, Ui.SOFT))
	body.add_child(Ui.framed(q))
	body.add_child(Ui.button("Начать мастерскую заново", func() -> void:
		var old := s.store.rules
		HeroStore.wipe()
		s.store = HeroStore.load_saved()
		s.store.set_rules(old)
		Lab.fill(s.store)
		s.news = []
		TabTune.fresh(s), Ui.DEEP, Look.px("button_full")))
	var sc := Ui.scroll(body)
	sc.name = "lab"
	sc.set_deferred("scroll_vertical", s._keep_lab)
	sc.get_v_scroll_bar().value_changed.connect(func(x: float) -> void:
		if x > 0.0 or sc.get_v_scroll_bar().max_value > sc.size.y: s._keep_lab = int(x))
	v.add_child(sc)
	s.side(all, v, false, Look.px("side_camp"))


## Люди в мастерской изменились: лагерь собирается заново.
static func fresh(s: HeroesScreen) -> void:
	s.camp = Camp.new(s.store)
	s.camp.keep()
	s.settle_team()
	s.mark_doing()
	CampScene.gather(s)
	s.refresh()


static func pass_days(s: HeroesScreen, days: int) -> void:
	s.camp.live(days * Routine.PARTS)
	s.news = s.store.camp.get("evening", [])
	s.tab = "evening"
	TabTune.fresh(s)
