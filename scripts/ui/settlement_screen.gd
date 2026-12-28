class_name SettlementScreen
extends CanvasLayer
## Поселение: живой остров, на котором вырастают купленные постройки, и список слева направо.

signal left
signal rebuilt

var camp: Campaign
var world: World
var chosen := "hall"
var _side := Ui.column(7)
var _coins := Ui.label("", 26, true)


func setup(c: Campaign, w: World, what := "hall") -> void:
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
			_show()
			_look())
		grid.add_child(t)
	_side.add_child(grid)
	var b: Array = Settlement.B[chosen]
	var n := camp.level_of(chosen)
	_side.add_child(Ui.label(b[0], 28, true))
	for i in 3:
		var row := Ui.row(8)
		row.add_child(Ui.Icon.new("check" if i < n else "lock", 22.0, Color("5fae69") if i < n else Color("b9bfc2")))
		var l := Ui.label(b[2][i], 18, i < n, Ui.INK if i <= n else Ui.SOFT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(395, 0)
		row.add_child(l)
		_side.add_child(row)
	if chosen == "market" and n > 0:
		if camp.shop.is_empty():
			_side.add_child(Ui.label("Лавка пуста, новый товар после боя", 17, false, Ui.SOFT))
		for i in camp.shop.size():
			var it: Dictionary = camp.shop[i]
			var row := Ui.row(8)
			var text := Ui.column(0)
			text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			text.add_child(Ui.label(Roster.RELICS[it.relic][0], 18, true))
			var note := Ui.label(Roster.RELICS[it.relic][1], 15, false, Ui.SOFT)
			note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			text.add_child(note)
			row.add_child(text)
			var buy := Ui.button("Купить за %d" % int(it.cost), func() -> void:
				if camp.buy_relic(i):
					camp.save()
					Sfx.play("coin")
				_show(), Color("b98a35"), 150.0)
			buy.add_theme_font_size_override("font_size", 18)
			buy.disabled = camp.coins < int(it.cost)
			row.add_child(buy)
			_side.add_child(Ui.framed(row, 6))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_side.add_child(gap)
	var cost: int = Settlement.COST[n] if n < 3 else -1
	var go := Ui.button("Построено полностью" if cost < 0 else ("%s за %d" % ["Построить" if n == 0 else "Расширить", cost] if camp.coins >= cost else "Нужно %d монет" % cost), func() -> void:
		if camp.build(chosen):
			camp.save()
			Sfx.play("build")
			rebuilt.emit(), Ui.CORAL, 430.0)
	go.disabled = cost < 0 or camp.coins < cost
	_side.add_child(go)


class BuildTile extends Control:
	signal pressed
	var key := ""
	var level := 0
	var on := false

	func _init(k: String, n: int, chosen: bool) -> void:
		key = k
		level = n
		on = chosen
		custom_minimum_size = Vector2(101, 82)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			accept_event()
			Sfx.play("tap", -6.0)
			pressed.emit()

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
