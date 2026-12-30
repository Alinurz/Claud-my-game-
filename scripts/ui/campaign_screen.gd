class_name CampaignScreen
extends CanvasLayer
## Карта архипелага, сведения об острове и лагерь отрядов.

signal battle_chosen(node: Dictionary, ids: Array)
signal left
signal settlement

const STEP := 232.0
var camp: Campaign
var _root: MarginContainer
var _map := MapView.new()
var _side := Ui.column(8)
var _panel: PanelContainer
var _coins := Ui.label("", 26, true)
var _chosen: Dictionary = {}
var _team: Array = []
var _camp_mode := false
var _town: Button             ## прячется, пока открыта широкая панель отрядов


func setup(c: Campaign) -> void:
	camp = c
	var back := ColorRect.new()
	back.color = Color("a9cfca")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	_map.screen = self
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	add_child(scroll)
	_map.custom_minimum_size = Vector2(STEP * (c.nodes[-1].col + 1) + 560, 0)
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(_map)
	_root = Ui.root(self)

	var top := Ui.row(12)
	top.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var exit := RoundButton.new("back", 52.0)
	exit.pressed.connect(go_back)
	top.add_child(exit)
	var purse := Ui.row(6)
	purse.add_child(Ui.Icon.new("coin", 30.0, Color("d8a03c")))
	purse.add_child(_coins)
	var pp := Ui.panel(purse)
	pp.add_theme_stylebox_override("panel", Ui.box(Ui.PAPER, 26, 11))
	top.add_child(pp)
	_root.add_child(top)
	var camp_btn := Ui.button("Отряды", func() -> void:
		_camp_mode = not _camp_mode
		_show(), Color("3f6f78"), 170.0)
	var low := Ui.row(10)
	low.size_flags_vertical = Control.SIZE_SHRINK_END
	low.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	low.mouse_filter = Control.MOUSE_FILTER_IGNORE
	low.add_child(camp_btn)
	_town = Ui.button("Поселение", settlement.emit, Color("7a6a3f"), 170.0)
	low.add_child(_town)
	_root.add_child(low)
	_panel = Ui.panel(_side, Color("fffdf6"))
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_panel.custom_minimum_size = Vector2(430, 0)
	var cross := RoundButton.new("close", 46.0)
	cross.size_flags_horizontal = Control.SIZE_SHRINK_END
	cross.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	cross.pressed.connect(close)
	_panel.add_child(cross)
	_root.add_child(_panel)
	var open := camp.open_nodes()
	if not open.is_empty():
		_chosen = open[0]
	_team = camp.lineup(_chosen)
	_show()
	await get_tree().process_frame
	scroll.scroll_horizontal = int(maxf(0.0, (camp.col - 0.3) * STEP))


func choose(n: Dictionary) -> void:
	_chosen = n
	_camp_mode = false
	_team = camp.lineup(n)  # на каждый остров свой размер войска
	Sfx.play("tap", -5.0)
	_show()


## Закрывает открытое окно: сначала отряды, потом сведения об острове.
func close() -> void:
	if _camp_mode:
		_camp_mode = false
	else:
		_chosen = {}
	_show()


## Стрелка назад и системная кнопка: из окна на карту, с карты в меню.
func go_back() -> void:
	if _camp_mode:
		close()
	else:
		left.emit()


func _show() -> void:
	_coins.text = str(camp.coins)
	for c in _side.get_children():
		_side.remove_child(c)
		c.queue_free()
	_town.visible = not _camp_mode
	if _camp_mode:
		_show_camp()
	else:
		_show_island()
	_panel.visible = _camp_mode or not _chosen.is_empty()
	# раньше здесь сбрасывался размер, и белый фон иногда оставался сжатым; теперь размер заново считает сетка
	_panel.update_minimum_size()
	_panel.queue_sort()
	_root.queue_sort()
	_map.queue_redraw()


func _show_island() -> void:
	if _chosen.is_empty():
		return
	var body := Ui.column(8)
	_side.add_child(Ui.scroll(body))
	var d: Dictionary = IslandNames.info(_chosen.island)
	body.add_child(Ui.label(d.name, 30, true))
	var line := Ui.row(6)
	for i in clampi(ceili(_chosen.diff / 2.0), 1, 5):
		line.add_child(Ui.Icon.new("skull", 24.0, Ui.CORAL))
	line.add_child(Ui.label("  %s, %s" % ["домов: %d" % d.houses if d.houses >= 0 else "скрыт туманом", String(Weather.PRESETS[_chosen.weather].title).to_lower()], 19, false, Ui.SOFT))
	body.add_child(line)
	if d.houses < 0:
		body.add_child(Ui.label("Неизведанный остров: такого больше ни у кого нет", 16, false, Ui.SOFT))
	if _chosen.has("boss"):
		var foe := Ui.row(8)
		foe.add_child(Ui.Icon.new("skull", 28.0, Color("c4392f")))
		foe.add_child(Ui.label("Вожак: %s" % UnitTypes.T[_chosen.boss].title, 21, true, Color("c4392f")))
		body.add_child(foe)
	if _chosen.has("invasion"):
		var big := Ui.row(8)
		big.add_child(Ui.Icon.new("ship", 28.0, Color("c4392f")))
		big.add_child(Ui.label("Великое вторжение", 23, true, Color("c4392f")))
		body.add_child(big)
		var l := Ui.label("Все корабли и все три вожака идут к вашему дому. Восемь волн со всех сторон. Запас укреплений больше обычного.", 16, false, Ui.SOFT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(385, 0)
		body.add_child(l)
	var task := "Продержитесь до рассвета, пока цел хотя бы один дом. Сверх награды 6 монет." if _chosen.has("hold") else "Большой остров: можно взять пять отрядов, берегов больше и добыча богаче." if _chosen.has("big") else ""
	if task != "":
		var l := Ui.label(task, 17, true, Color("7a4fa0") if _chosen.has("hold") else Ui.TEAL)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(385, 0)
		body.add_child(l)
	var effect: String = Weather.EFFECT[_chosen.weather]
	if effect != "":
		body.add_child(Ui.label(effect, 16, false, Ui.SOFT))
	var prize := Ui.row(8)
	prize.add_child(Ui.Icon.new({"coins": "coin", "recruit": "recruit", "relic": "relic"}[_chosen.reward], 28.0, Color("d8a03c")))
	var what := ""
	match _chosen.reward:
		"coins": what = "Награда: победа в походе" if _chosen.has("invasion") else "Награда: %s монет сверх домов" % _chosen.prize
		"recruit": what = "Награда: командир, %s" % String(UnitTypes.T[_chosen.prize].title).to_lower()
		"relic": what = "Награда: %s" % Roster.RELICS[_chosen.prize][0]
	prize.add_child(Ui.label(what, 20))
	body.add_child(prize)
	if _chosen.state != "open":
		var why: String = {"won": "Остров спасён", "lost": "Остров потерян", "closed": "Воды сомкнулись, пути туда нет", "ahead": "Сюда ещё нужно доплыть"}[_chosen.state]
		body.add_child(Ui.label(why, 21, true, Ui.SOFT))
		return
	body.add_child(Ui.label("Идут в бой: %d из %d" % [_team.size(), mini(camp.limit(_chosen), camp.heroes.size())], 20, true))
	var tabs := Ui.row(8)
	for i in camp.bands.size():
		var tab := Ui.button("Рота %d" % (i + 1), func() -> void:
			camp.band = i
			_team = camp.lineup(_chosen)
			camp.save()
			_show(), Ui.TEAL if i == camp.band else Color("9fb0b5"), 124.0)
		tabs.add_child(tab)
	body.add_child(tabs)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for h: Dictionary in camp.heroes:
		var t := HeroTile.new(h, h.id in _team)
		t.pressed.connect(func() -> void:
			if h.id in _team:
				if _team.size() > 1:
					_team.erase(h.id)
					camp.remember(_team, h.id)
			elif _team.size() < camp.limit(_chosen):
				_team.append(h.id)
				camp.remember(_team)
			camp.save()
			_show())
		grid.add_child(t)
	body.add_child(grid)
	_side.add_child(Ui.button("В бой", func() -> void:
		camp.remember(_team)
		camp.save()
		battle_chosen.emit(_chosen, _team.duplicate()), Ui.CORAL, 390.0))


func _show_camp() -> void:
	var p := CampPanel.new()
	p.changed.connect(func() -> void: _coins.text = str(camp.coins))
	_side.add_child(p)
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.setup(camp)


class HeroTile extends Control:
	signal pressed
	var hero: Dictionary
	var on := false
	var _down := false

	func _init(h: Dictionary, chosen: bool) -> void:
		hero = h
		on = chosen
		custom_minimum_size = Vector2(70, 70)

	func _gui_input(e: InputEvent) -> void:
		# выбор по отпусканию: панель перерисуется, когда пальца на экране уже нет
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if e.pressed:
				_down = true
			elif _down:
				_down = false
				if Rect2(Vector2.ZERO, size).grow(10).has_point(e.position):
					Sfx.play("tap", -6.0)
					pressed.emit.call_deferred()

	func _draw() -> void:
		var sb := Ui.box(Color("dfeceb") if on else Color(0.9, 0.9, 0.88, 0.7), 14, 0)
		if on:
			sb.set_border_width_all(3)
			sb.border_color = Ui.TEAL
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		Glyph.draw(self, hero.cls, Vector2(35, 30), 1.0, Ui.INK if on else Color("9aa2a7"))
		var steps := 0
		for t: String in Roster.TRACKS:
			steps += Roster.step(hero, t)
		draw_rect(Rect2(11, 57, 48, 4), Color(0.29, 0.33, 0.38, 0.15))
		draw_rect(Rect2(11, 57, 48.0 * steps / 12.0, 4), Color("d8a03c"))
		if hero.relic != "":
			Glyph.draw(self, "relic", Vector2(59, 12), 0.45, Color("d8a03c"))


class MapView extends Control:
	var screen: CampaignScreen
	var _thumbs: Dictionary = {}
	var _press := Vector2.ZERO

	func at(n: Dictionary) -> Vector2:
		return Vector2(190 + n.col * CampaignScreen.STEP, 60 + n.y * (size.y - 130))

	## Неизведанный остров: силуэт в клубах тумана.
	func _mist(p: Vector2, dim: float, id: int) -> void:
		draw_colored_polygon(PackedVector2Array([p + Vector2(-52, 18), p + Vector2(-30, -8), p + Vector2(-12, -4), p + Vector2(4, -34), p + Vector2(24, -12), p + Vector2(50, 18)]), Color(0.36, 0.5, 0.55, 0.75 * dim))
		for i in 7:
			var a := i * 0.9 + id
			draw_circle(p + Vector2(-54 + i * 18, 20 + sin(a) * 7), 17 + cos(a * 2.0) * 5, Color(0.95, 0.98, 0.97, 0.8 * dim), true, -1, true)
		draw_string(Ui.BOLD, p + Vector2(-9, 12), "?", HORIZONTAL_ALIGNMENT_CENTER, -1, 40, Color(1, 1, 1, dim))

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_press = e.global_position
			elif e.global_position.distance_to(_press) < 14.0:
				for n: Dictionary in screen.camp.nodes:
					if at(n).distance_to(e.position) < 78.0:
						screen.choose(n)
						return

	func _draw() -> void:
		var c := screen.camp
		# прилив: пройденные воды темнеют
		var x := 190 + (c.col + 0.35) * CampaignScreen.STEP
		if c.col >= 0:
			for i in 10:
				draw_rect(Rect2(0, 0, x - i * 22, size.y), Color(0.33, 0.5, 0.56, 0.07))
		for i in 60:
			var p := Vector2(fmod(i * 397.0, size.x), fmod(i * 173.0, maxf(size.y, 1.0)))
			draw_line(p, p + Vector2(34 + i % 4 * 12, 0), Color(1, 1, 1, 0.22), 3.0, true)
		for n: Dictionary in c.nodes:
			for id: int in n.next:
				var a := at(n)
				var b := at(c.nodes[id])
				var live: bool = n.state == "won" or n.state == "lost" or n.state == "open" or n.state == "ahead"
				var d := (b - a).normalized()
				var t := 74.0
				while t < a.distance_to(b) - 70.0:
					draw_circle(a + d * t, 3.4, Color(1, 1, 1, 0.75 if live else 0.25), true, -1, true)
					t += 15.0
		for n: Dictionary in c.nodes:
			var p := at(n)
			var fog := IslandMaker.is_new(n.island)
			if not fog and not _thumbs.has(n.island):
				_thumbs[n.island] = load("res://assets/thumbs/%s.png" % n.island)
			var dim: float = {"open": 1.0, "won": 0.8, "lost": 0.4, "closed": 0.18, "ahead": 0.7}[n.state]
			if n == screen._chosen:
				draw_arc(p, 74, 0, TAU, 60, Ui.CORAL, 4.0, true)
			elif n.state == "open":
				draw_arc(p, 74, 0, TAU, 60, Color(1, 1, 1, 0.9), 3.0, true)
			if fog:
				_mist(p, dim, n.id)
			else:
				draw_texture_rect(_thumbs[n.island], Rect2(p - Vector2(92, 69), Vector2(184, 138)), false, Color(1, 1, 1, dim))
			var icon: String = {"won": "star", "lost": "skull"}.get(n.state, {"coins": "coin", "recruit": "recruit", "relic": "relic"}[n.reward])
			if n.has("invasion"):
				draw_arc(p, 84, 0, TAU, 60, Color("c4392f"), 5.0, true)
				for i in 7:
					var q := p + Vector2.from_angle(i * TAU / 7.0 - PI / 2) * 104.0
					Glyph.draw(self, "ship", q, 0.8, Color("c4392f"))
			if n.has("boss") and n.state in ["open", "ahead"]:
				draw_circle(p + Vector2(-50, 46), 20, Color("c4392f"), true, -1, true)
				Glyph.draw(self, "skull", p + Vector2(-50, 46), 0.8, Color.WHITE)
			if n.state != "closed":
				draw_circle(p + Vector2(50, 46), 18, Ui.PAPER, true, -1, true)
				Glyph.draw(self, icon, p + Vector2(50, 46), 0.75, Ui.CORAL if n.state == "lost" else Color("d8a03c"))
