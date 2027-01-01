class_name TabPeople
extends RefCounted
## Вкладка «Люди»: пятёрка, опасность вылазки и карточка человека.
## Состояние экрана лежит в HeroesScreen (s).


static func show(s: HeroesScreen, all: Control) -> void:
	var v := Ui.column(Look.px("gap"))
	v.add_child(Ui.label("Пятёрка: %d из %d. Всего людей: %d" % [s.store.team.size(), HeroStore.TEAM, s.store.list.size()], Look.px("text"), true))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", Look.px("gap_icon"))
	g.add_theme_constant_override("v_separation", Look.px("gap_icon"))
	var list := s.store.list.duplicate()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta := s.store.team.has(a.id)
		var tb := s.store.team.has(b.id)
		return ta if ta != tb else a.stars * 100 + a.level > b.stars * 100 + b.level)
	for h: Dictionary in list:
		var f := Face.new(h, s.store.team.has(h.id), h.id == s.picked, s.camp.ready(h.id).go)
		f.pressed.connect(func() -> void:
			s.picked = h.id
			s.refresh())
		g.add_child(f)
	var sc := Ui.scroll(g)
	sc.scroll_vertical = s._keep
	sc.get_v_scroll_bar().value_changed.connect(func(x: float) -> void: s._keep = int(x))
	v.add_child(sc)
	if s.store.list.is_empty():
		v.add_child(Ui.label("Здесь пока никого. Призовите первых людей", Look.px("text_line")))
	var b := Ui.button("На «%s»%s" % [Content.isles[s.store.isle].name, " ещё раз" if s.store.done.has(s.store.isle) else ": %s" % Content.isles[s.store.isle].task], func() -> void: s.go.emit(s.store.crew()), Ui.CORAL, Look.px("button_go"))
	b.disabled = s.store.team.is_empty()
	v.add_child(TabPeople.where(s))
	v.add_child(TabPeople.danger(s))
	v.add_child(b)
	s.side(all, v)
	var h := s.store.by_id(s.picked)
	if h.is_empty():
		return
	var d := Ui.column(Look.px("gap_list"))
	d.add_child(TabPeople.about(s, h))
	var inside := s.store.team.has(h.id)
	var act := Ui.button("Убрать из пятёрки" if inside else "Взять в пятёрку" if s.store.team.size() < HeroStore.TEAM else "Пятёрка полна", func() -> void:
		s.store.toggle(h.id)
		s.settle_team()
		CampScene.gather(s)
		s.refresh(), Ui.TEAL, Look.px("button_side"))
	act.disabled = not inside and s.store.team.size() >= HeroStore.TEAM
	if not inside and not s.camp.ready(h.id).go:
		act.disabled = true
		act.text = "Не поплывёт"
	d.add_child(act)
	if HeroStore.lab:
		d.add_child(Ui.button("Отпустить насовсем", func() -> void:
			Lab.drop(s.store, h.id)
			TabTune.fresh(s), Ui.DEEP, Look.px("button_side")))
	s.side(all, d, true, Look.px("side_people"))


## Куда плыть: острова, где есть чем заняться.
static func where(s: HeroesScreen) -> Control:
	var r := Ui.row(Look.px("gap_icon"))
	for id: String in Content.isles:
		if Content.isles[id].has("trial"):
			continue
		var b := Ui.button(Content.isles[id].name, func() -> void:
			s.store.isle = id
			s.store.save()
			s.refresh(), Ui.CORAL if id == s.store.isle else Ui.TEAL, Look.px("button_isle"))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(b)
	return r


## Опасность вылазки: слабые ступени, чтобы окрепнуть, следующая открывается после удачной.
static func danger(s: HeroesScreen) -> Control:
	var r := Ui.row(Look.px("gap"))
	var most := mini(s.store.depth + 1, int(Content.economy.levels))
	s.store.level = clampi(s.store.level, 1, most)
	for d: int in [-1, 1]:
		var b := Ui.button("−" if d < 0 else "+", func() -> void:
			s.store.level = clampi(s.store.level + d, 1, most)
			s.store.save()
			s.refresh(), Ui.TEAL, Look.px("button_danger"))
		b.disabled = s.store.level + d < 1 or s.store.level + d > most
		if d > 0:
			var l := Ui.label("Опасность %d из %d" % [s.store.level, most], Look.px("text"), true)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			r.add_child(l)
		r.add_child(b)
	return r


static func about(s: HeroesScreen, h: Dictionary) -> Control:
	var v := Ui.column(Look.px("gap_icon"))
	var r := Ui.row(Look.px("gap_wide"))
	r.add_child(Portrait.of(h, Look.px("portrait_card")))
	var n := Ui.column(Look.px("gap_near"))
	n.add_child(Ui.label(h.name, Look.px("text_big"), true))
	n.add_child(Ui.label("%s, %d" % [HeroMaker.title(h), h.age], Look.px("text_line")))
	n.add_child(Ui.label("★".repeat(h.stars), Look.px("text_sub"), true, Ui.GOLD))
	r.add_child(n)
	v.add_child(r)
	for t: Array in TabPeople.facts(s, h):
		v.add_child(Ui.wrap(t[0], t[1]))
	var bits := "Уровень %d, опыт %d из %d" % [h.level, h.exp, HeroStore.need(h.level)]
	if h.runs > 0:
		bits += "\nВылазок: %d. Врагов: %d. Спас%s своих: %d" % [h.runs, h.kills, "ла" if h.fem else "", h.saved]
	v.add_child(Ui.wrap(bits, Ui.INK))
	var best := ""
	var most := 3.9
	for o: Dictionary in s.store.list:
		var k := float(h.bonds.get(str(o.id), 0))
		if k > most:
			most = k
			best = o.name
	if best != "":
		v.add_child(Ui.wrap("Ближе всех: %s" % best, Ui.GOOD))
	for i in range(h.log.size() - 1, maxi(-1, h.log.size() - 13), -1):
		if i == h.log.size() - 1:
			v.add_child(Ui.label("Летопись", Look.px("text_line"), true))
		v.add_child(Ui.wrap(h.log[i].text, Ui.SOFT))
	return Ui.scroll(v)


## Что известно о человеке. Черты и слабость открываются в деле, прошлое помогает вспомнить память (звёзды).
static func facts(s: HeroesScreen, h: Dictionary) -> Array:
	var out: Array = []
	if s.camp.of(h.id):
		out.append([s.camp.ready(h.id).text + ".", Ui.GOOD if s.camp.ready(h.id).go else Ui.CORAL])
		out.append([(s.camp.feeling(h.id) + " " + s.camp.aim(h.id)).strip_edges(), Look.color("feeling")])
		var now := s.camp.routine.now(s.camp.of(h.id))
		if now != "" and not s.store.team.has(h.id):   # пятёрка собралась у костра и ждёт
			out.append([now + ".", Look.color("doing")])
	for t: String in h.known:
		out.append(["%s. %s" % [HeroMaker.trait_name(h, t), HeroMaker.trait_about(h, t)], Ui.INK])
	if h.known.size() < h.traits.size():
		out.append(["Вторая черта покажет себя в деле.", Ui.SOFT])
	if h.get("weak_known", false):
		out.append(["Слабость: %s" % Content.people.weak[h.weak].about, Ui.CORAL])
	out.append(["Мечта: " + Content.say(Content.people.dreams[h.dream].text, h.fem), Look.color("dream")])
	out.append([Content.trades[h.trade].skill + ".", Look.color("doing")])
	out.append([h.story, Ui.SOFT])
	if h.stars < 2:
		out.append([Content.people.memory[0][1], Ui.SOFT])
	if h.stars >= 2:
		out.append(["Дом: %s. %s" % [h.home[1], h.kin], Ui.SOFT])
	if h.stars >= 3:
		out.append([h.witness, Ui.SOFT])
	if h.stars >= 4:
		out.append([h.secret, Ui.SOFT])
	return out



## Лицо в списке людей.
class Face extends Control:
	signal pressed
	var h: Dictionary
	var inside := false
	var lit := false
	var _down := Vector2.INF

	func _init(who: Dictionary, team: bool, on: bool, ready := true) -> void:
		h = who
		if not ready:
			modulate = Look.color("face_away")
		inside = team
		lit = on
		custom_minimum_size = Vector2(Look.px("face_width"), Look.px("face_height"))
		var p := Portrait.of(h, Look.px("face_portrait"))
		p.position = Vector2(11, 4)
		p.size = Vector2(Look.px("face_portrait"), Look.px("face_portrait"))
		add_child(p)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_down = e.global_position
			elif _down.distance_to(e.global_position) < 16.0:
				Sfx.play("tap")
				pressed.emit()

	func _draw() -> void:
		var s := StyleBoxFlat.new()
		s.bg_color = Look.color("face_in_team") if inside else Look.color("face_plain")
		s.set_corner_radius_all(Look.px("radius_face"))
		if lit:
			s.border_color = Ui.CORAL
			s.set_border_width_all(Look.px("border_chosen"))
		draw_style_box(s, Rect2(Vector2.ZERO, size))
		draw_string(Ui.BOLD, Vector2(2, 100), h.name, HORIZONTAL_ALIGNMENT_CENTER, Look.px("face_text"), Look.px("text_face"), Ui.INK)
		draw_string(Ui.BOLD, Vector2(2, 121), "★".repeat(h.stars), HORIZONTAL_ALIGNMENT_CENTER, Look.px("face_text"), Look.px("text_tiny"), Ui.GOLD)
		if inside:
			draw_circle(Vector2(86, 14), 10, Ui.GOOD, true, -1, true)
			Glyph.draw(self, "check", Vector2(86, 14), 0.5, Color.WHITE)
