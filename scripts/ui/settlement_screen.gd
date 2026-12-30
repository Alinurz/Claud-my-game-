class_name SettlementScreen
extends CanvasLayer
## Поселение: живой остров, на котором вырастают купленные постройки, и список слева направо.

signal left
signal rebuilt

var camp: Campaign
var world: World
var chosen := ""              ## выбранная постройка
var just_built := false      ## сразу после покупки кнопка ждёт нового выбора
var ware := -1               ## выбранный товар в лавке
var _side := Ui.column(7)
var _coins := Ui.label("", 26, true)


func setup(c: Campaign, w: World, what := "") -> void:
	camp = c
	world = w
	chosen = what
	var root := Ui.root(self)
	var top := Ui.row(12)
	top.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var exit := RoundButton.new("back", 52.0)
	exit.pressed.connect(left.emit)
	top.add_child(exit)
	var purse := Ui.row(6)
	purse.add_child(Ui.Icon.new("coin", 30.0, Color("d8a03c")))
	purse.add_child(_coins)
	var pp := Ui.panel(purse)
	pp.add_theme_stylebox_override("panel", Ui.box(Ui.PAPER, 26, 11))
	top.add_child(pp)
	top.add_child(Ui.outlined("Поселение", 34, true))
	root.add_child(top)
	var p := Ui.panel(_side, Color("fffdf6"))
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	p.custom_minimum_size = Vector2(470, 0)
	root.add_child(p)
	_show()


func _look() -> void:
	var at := Settlement.at(IslandData.load_file("res://assets/maps/island_01.json"), chosen)
	# камера чуть правее постройки: панель закрывает правую треть экрана
	var right := Vector3(cos(world.camera.yaw), 0, -sin(world.camera.yaw)) * 4.0
	world.camera.look_to(Vector3(at.x, 0, at.z) + right, 15.0)


func _show() -> void:
	_coins.text = str(camp.coins)
	for c in _side.get_children():
		_side.remove_child(c)
		c.queue_free()
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for k: String in Settlement.B:
		var t := BuildTile.new(k, camp.level_of(k), k == chosen)
		t.pressed.connect(func() -> void:
			chosen = k
			ware = -1
			just_built = false
			_show()
			_look())
		grid.add_child(t)
	_side.add_child(grid)
	var body := Ui.column(7)
	_side.add_child(Ui.scroll(body))
	if chosen == "":
		body.add_child(Ui.label("Своё поселение", 28, true))
		var about := Ui.label("Постройки помогают весь поход. Коснитесь любой, чтобы посмотреть, что она даёт. Монеты тратит только кнопка «Купить» внизу.", 18, false, Ui.SOFT)
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		about.custom_minimum_size = Vector2(425, 0)
		body.add_child(about)
		_foot(-1, "Выберите постройку")
		return
	var b: Array = Settlement.B[chosen]
	var n := camp.level_of(chosen)
	body.add_child(Ui.label(b[0], 28, true))
	var goods := chosen == "market" and n > 0  # в лавке важен товар: из ступеней показываем только следующую
	for i in 3:
		if goods and i != n:
			continue
		var row := Ui.row(8)
		row.add_child(Ui.Icon.new("check" if i < n else "lock", 22.0, Color("5fae69") if i < n else Color("b9bfc2")))
		var l := Ui.label(b[2][i], 18, i < n, Ui.INK if i <= n else Ui.SOFT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(395, 0)
		row.add_child(l)
		body.add_child(row)
	if chosen == "market" and n > 0:
		if camp.shop.is_empty():
			body.add_child(Ui.label("Лавка пуста, новый товар после боя", 17, false, Ui.SOFT))
		for i in camp.shop.size():
			var it: Dictionary = camp.shop[i]
			var w := WareCard.new(it.relic, int(it.cost), i == ware)
			w.pressed.connect(func() -> void:
				ware = -1 if ware == i else i
				_show())
			body.add_child(w)
	if ware >= 0:
		_foot(int(camp.shop[ware].cost))
	elif just_built:
		_foot(-1, "Готово")
	else:
		_foot(int(Settlement.COST[n]) if n < 3 else -1, "Построено полностью")


## Низ панели: одна кнопка покупки на всё, что выбрано выше.
func _foot(cost: int, idle := "") -> void:
	if cost >= 0:
		var what: String = Roster.RELICS[camp.shop[ware].relic][0] if ware >= 0 else "%s, ступень %d" % [Settlement.B[chosen][0], camp.level_of(chosen) + 1]
		_side.add_child(Ui.label("Выбрано: " + what, 18, false, Ui.SOFT))
	var buy := BuyButton.new(cost, camp.coins, 430.0, idle)
	buy.bought.connect(func() -> void:
		if ware >= 0:
			if camp.buy_relic(ware):
				camp.save()
				Sfx.play("coin")
			ware = -1
			just_built = true
			_show()
		elif camp.build(chosen):
			camp.save()
			Sfx.play("build")
			rebuilt.emit())
	_side.add_child(buy)


## Товар лавки: касание только выбирает.
class WareCard extends Control:
	signal pressed
	var key := ""
	var cost := 0
	var on := false
	var _down := false

	func _init(k: String, c: int, chosen: bool) -> void:
		key = k
		cost = c
		on = chosen
		custom_minimum_size = Vector2(425, 56)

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
		var sb := Ui.box(Color("fbeecb") if on else Color("f1efe8"), 12, 0)
		if on:
			sb.set_border_width_all(3)
			sb.border_color = Color("d8a03c")
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		Glyph.draw(self, "relic", Vector2(26, 28), 0.85, Color("d8a03c"))
		draw_string(Ui.BOLD, Vector2(50, 24), Roster.RELICS[key][0], HORIZONTAL_ALIGNMENT_LEFT, size.x - 120, 18, Ui.INK)
		draw_string(Ui.FONT, Vector2(50, 45), Roster.RELICS[key][1], HORIZONTAL_ALIGNMENT_LEFT, size.x - 120, 15, Ui.SOFT)
		draw_string(Ui.BOLD, Vector2(size.x - 64, 35), str(cost), HORIZONTAL_ALIGNMENT_RIGHT, 50, 21, Color("b98a35"))


class BuildTile extends Control:
	signal pressed
	var key := ""
	var level := 0
	var on := false
	var _down := false

	func _init(k: String, n: int, chosen: bool) -> void:
		key = k
		level = n
		on = chosen
		custom_minimum_size = Vector2(101, 82)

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
		var sb := Ui.box(Color("dfeceb") if on else Color("f1efe8"), 14, 0)
		if on:
			sb.set_border_width_all(3)
			sb.border_color = Ui.TEAL
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		Glyph.draw(self, Settlement.B[key][1], Vector2(50, 26), 0.95, Ui.INK if level > 0 else Color("a9b0b4"))
		draw_string(Ui.FONT, Vector2(0, 57), String(Settlement.B[key][0]).replace("Дом старейшин", "Старейшины"), HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, Ui.INK)
		for i in 3:
			draw_circle(Vector2(38 + i * 12, 69), 4, Color("d8a03c") if i < level else Color(0.29, 0.33, 0.38, 0.2), true, -1, true)
