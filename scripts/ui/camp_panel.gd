class_name CampPanel
extends HBoxContainer
## Лагерь: слева отряды и артефакты, справа прокачка. Ничего не покупается, пока не нажата кнопка «Купить».

signal changed

const STATS := [["men", "Бойцов", "%d"], ["hp", "Здоровье бойца", "%.1f"], ["dmg", "Урон", "%.1f"], ["block", "Отбивает ударов", "%d%%"], ["speed", "Скорость", "%.2f"], ["cooldown", "Способность, с", "%.0f"]]
var camp: Campaign
var hero: Dictionary = {}
var plan: Dictionary = {}     ## выбрано к покупке: ветвь -> сколько ступеней
var pick := ""                ## выбранный, но ещё не вручённый артефакт


func setup(c: Campaign) -> void:
	camp = c
	hero = camp.heroes[0]
	add_theme_constant_override("separation", 22)
	show_all()


func _wrap(text: String, size: int, width: float, color := Ui.INK) -> Label:
	var l := Ui.label(text, size, false, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0)
	return l


func show_all() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	if not hero in camp.heroes:
		hero = camp.heroes[0]
		plan = {}
	add_child(_left())
	add_child(_right())
	changed.emit()


func _left() -> Control:
	var v := Ui.column(7)
	v.custom_minimum_size = Vector2(392, 0)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for h: Dictionary in camp.heroes:
		var t := CampaignScreen.HeroTile.new(h, h == hero)
		t.pressed.connect(func() -> void:
			hero = h
			plan = {}
			pick = ""
			show_all())
		grid.add_child(t)
	v.add_child(grid)
	var slot := Ui.row(8)
	slot.add_child(Ui.Icon.new("relic", 26.0, Color("d8a03c") if hero.relic != "" else Color("b9bfc2")))
	slot.add_child(Ui.label("Артефакт: " + (Roster.RELICS[hero.relic][0] if hero.relic != "" else "не вручён"), 21, true))
	v.add_child(slot)
	if hero.relic != "":
		v.add_child(_wrap(Roster.RELICS[hero.relic][1], 17, 390, Ui.SOFT))
	var list := Ui.column(6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var seen := {}
	for k: String in camp.relics:
		if seen.has(k):
			continue
		seen[k] = true
		var r := RelicCard.new(k, camp.relics.count(k), k == pick)
		r.pressed.connect(func() -> void:
			pick = "" if pick == k else k
			show_all())
		list.add_child(r)
	if seen.is_empty():
		list.add_child(_wrap("Свободных артефактов нет. Их дают острова со значком ромба, вожаки и лавка в поселении.", 17, 380, Ui.SOFT))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.add_child(list)
	v.add_child(sc)
	if pick != "":
		v.add_child(Ui.button("Вручить: %s" % hero.name, func() -> void:
			camp.give_relic(hero, pick)
			pick = ""
			camp.save()
			Sfx.play("build", -4.0)
			show_all(), Color("b98a35"), 390.0))
	elif hero.relic != "":
		v.add_child(Ui.button("Снять артефакт", func() -> void:
			camp.take_relic(hero)
			camp.save()
			show_all(), Color("9aa5a8"), 390.0))
	return v


func _right() -> Control:
	var v := Ui.column(6)
	v.custom_minimum_size = Vector2(560, 0)
	var u: Dictionary = UnitTypes.T[hero.cls]
	v.add_child(Ui.label("%s, %s" % [hero.name, String(u.title).to_lower()], 27, true))
	v.add_child(_wrap("%s Способность: %s. %s: %s." % [u.note, String(UnitTypes.ABILITIES[u.ability].title).to_lower(), Roster.TRAITS[hero.trait][0], String(Roster.TRAITS[hero.trait][1]).to_lower()], 17, 560, Ui.SOFT))
	var next := hero.duplicate()
	for t: String in plan:
		next[t] = Roster.step(hero, t) + int(plan[t])
	var a := Roster.stats(hero)
	var b := Roster.stats(next)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 1)
	for s: Array in STATS:
		var row := Ui.row(6)
		row.custom_minimum_size = Vector2(266, 0)
		var n := Ui.label(s[1], 18, false, Ui.SOFT)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(n)
		row.add_child(Ui.label(s[2] % a[s[0]], 19, true))
		if absf(float(a[s[0]]) - float(b[s[0]])) > 0.001:
			row.add_child(Ui.label("→ " + s[2] % b[s[0]], 19, true, Color("3f8f4a")))
		grid.add_child(row)
	v.add_child(grid)
	for t: String in Roster.TRACKS:
		v.add_child(_track(t))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(gap)
	var cost := camp.plan_cost(hero, plan)
	var foot := Ui.row(10)
	var reset := Ui.button("Сбросить", func() -> void:
		plan = {}
		show_all(), Color("9aa5a8"), 150.0)
	reset.disabled = cost <= 0
	foot.add_child(reset)
	var buy := Ui.button("Выберите, что улучшить" if cost <= 0 else ("Купить за %d" % cost if cost <= camp.coins else "Нужно %d, у вас %d" % [cost, camp.coins]), func() -> void:
		if camp.buy_plan(hero, plan):
			plan = {}
			camp.save()
			Sfx.play("coin", -2.0)
		show_all(), Ui.CORAL, 400.0)
	buy.disabled = cost <= 0 or cost > camp.coins
	foot.add_child(buy)
	v.add_child(foot)
	return v


## Строка ветви: название, ступени, что даёт, цена следующей, минус и плюс.
func _track(t: String) -> Control:
	var info: Array = Roster.TRACKS[t]
	var have := Roster.step(hero, t)
	var add := int(plan.get(t, 0))
	var row := Ui.row(10)
	row.add_child(Ui.Icon.new(info[1], 28.0, Ui.TEAL))
	var text := Ui.column(0)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := Ui.row(10)
	head.add_child(Ui.label(info[0], 20, true))
	head.add_child(Pips.new(have, add))
	text.add_child(head)
	text.add_child(Ui.label(info[3], 15, false, Ui.SOFT))
	row.add_child(text)
	var cost := camp.step_cost(hero, t, add)
	row.add_child(Ui.label("высшая" if cost < 0 else str(cost), 20, true, Color("b98a35")))
	for d: int in [-1, 1]:
		var b := Ui.button("−" if d < 0 else "+", func() -> void:
			plan[t] = add + d
			if plan[t] <= 0:
				plan.erase(t)
			show_all(), Ui.TEAL, 52.0)
		b.custom_minimum_size.y = 48
		b.disabled = add == 0 if d < 0 else cost < 0
		row.add_child(b)
	return Ui.framed(row)


class Pips extends Control:
	var have := 0
	var add := 0

	func _init(h: int, a: int) -> void:
		have = h
		add = a
		custom_minimum_size = Vector2(62, 22)

	func _draw() -> void:
		for i in 3:
			var c := Vector2(10 + i * 20, 13)
			if i < have:
				draw_circle(c, 7, Color("d8a03c"), true, -1, true)
			elif i < have + add:
				draw_circle(c, 7, Color("5fae69"), true, -1, true)
			else:
				draw_arc(c, 6.5, 0, TAU, 24, Color(0.29, 0.33, 0.38, 0.35), 2.0, true)


class RelicCard extends Control:
	signal pressed
	var key := ""
	var count := 1
	var on := false
	var _at := Vector2.ZERO

	func _init(k: String, n: int, chosen: bool) -> void:
		key = k
		count = n
		on = chosen
		custom_minimum_size = Vector2(380, 58)
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _gui_input(e: InputEvent) -> void:
		# нажатие считается по отпусканию на месте, чтобы список можно было листать
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_at = e.global_position
			elif e.global_position.distance_to(_at) < 14.0:
				Sfx.play("tap")
				pressed.emit()

	func _draw() -> void:
		var sb := Ui.box(Color("fbeecb") if on else Color("f1efe8"), 12, 0)
		if on:
			sb.set_border_width_all(3)
			sb.border_color = Color("d8a03c")
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		Glyph.draw(self, "relic", Vector2(26, 29), 0.9, Color("d8a03c"))
		draw_string(Ui.BOLD, Vector2(50, 25), Roster.RELICS[key][0] + ("  ×%d" % count if count > 1 else ""), HORIZONTAL_ALIGNMENT_LEFT, size.x - 56, 19, Ui.INK)
		draw_string(Ui.FONT, Vector2(50, 46), Roster.RELICS[key][1], HORIZONTAL_ALIGNMENT_LEFT, size.x - 56, 15, Ui.SOFT)
