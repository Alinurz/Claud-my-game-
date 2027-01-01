class_name Hud
extends CanvasLayer
## Интерфейс прогулки. Всё управление - у правого большого пальца.

signal weather_pressed
signal home_pressed
signal exit_pressed
signal setting_changed(key: String, value: bool)
signal benchmark_pressed
signal isle_picked(id: String)

var _root := MarginContainer.new()
var _panel := PanelContainer.new()
var _isles: PanelContainer      ## список островов
var _title := Label.new()
var _hint := Label.new()
var _fps := Label.new()
var _report: Label
var _report_card: PanelContainer
var _weather := RoundButton.new("clear")
var _switches: Dictionary = {}
var _hint_tween: Tween


func _ready() -> void:
	var theme := Theme.new()
	theme.default_font = Ui.FONT
	theme.default_font_size = Look.px("text_strong")
	_root.theme = theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_root.add_child(left)
	_style(_title, Look.px("text_place"), Ui.BOLD)
	_style(_fps, Look.px("text_small"))
	_report = Ui.label("", Look.px("text_small"))
	_report_card = Ui.panel(_report)
	_report_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_report_card.visible = false
	_fps.visible = false
	left.add_child(_title)
	left.add_child(_fps)
	left.add_child(_report_card)
	var pick := Ui.button("Выбрать остров", func() -> void:
		_panel.visible = false
		_isles.visible = not _isles.visible, Ui.TEAL, Look.px("button_side_walk"))
	pick.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(pick)

	_style(_hint, Look.px("text_strong"))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.size_flags_vertical = Control.SIZE_SHRINK_END
	_root.add_child(_hint)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_SHRINK_END
	col.size_flags_vertical = Control.SIZE_SHRINK_END
	col.add_theme_constant_override("separation", Look.px("gap_window"))
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(col)
	var menu := RoundButton.new("menu")
	var home := RoundButton.new("home")
	var out := RoundButton.new("back")
	out.pressed.connect(exit_pressed.emit)
	for b: RoundButton in [out, menu, home, _weather]:
		col.add_child(b)
	menu.pressed.connect(func() -> void:
		_isles.visible = false
		_panel.visible = not _panel.visible)
	home.pressed.connect(home_pressed.emit)
	_weather.pressed.connect(weather_pressed.emit)
	_build_panel()
	get_viewport().size_changed.connect(_fit)
	_fit()


func _build_panel() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Look.color("settings_panel")
	sb.set_corner_radius_all(Look.px("radius_settings"))
	sb.set_content_margin_all(Look.px("pad_settings"))
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.visible = false
	_beside_tools(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", Look.px("gap_step"))
	_panel.add_child(v)
	for s: Array in [["sound", "Звук моря"], ["fps60", "60 кадров в секунду"], ["shadows", "Тени"], ["buzz", "Вибрация в бою"], ["closeup", "Приближать камеру"], ["overlook", "Отъезжать на совете"], ["fps", "Показывать кадры"]]:
		var c := CheckButton.new()
		c.text = s[1]
		c.custom_minimum_size = Vector2(Look.px("settings_width"), Look.px("switch_height"))
		c.add_theme_color_override("font_color", Ui.INK)
		for st: String in ["font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]:
			c.add_theme_color_override(st, Ui.INK)
		c.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		c.add_theme_icon_override("checked", _switch_icon(Ui.TEAL, 40))
		c.add_theme_icon_override("unchecked", _switch_icon(Look.color("off"), 16))
		c.toggled.connect(func(on: bool) -> void: _on_switch(s[0], on))
		_switches[s[0]] = c
		v.add_child(c)
	var b := Button.new()
	b.text = "Замерить скорость (45 секунд)"
	b.custom_minimum_size = Vector2(Look.px("settings_width"), Look.px("button_settings_height"))
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var x := StyleBoxFlat.new()
		x.bg_color = Ui.TEAL if st != "pressed" else Look.color("teal_pressed")
		x.set_corner_radius_all(Look.px("radius_button"))
		b.add_theme_stylebox_override(st, x)
	b.pressed.connect(func() -> void:
		_panel.visible = false
		benchmark_pressed.emit())
	v.add_child(b)


## Окошко слева от круглых кнопок.
func _beside_tools(p: PanelContainer) -> void:
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var shift := MarginContainer.new()
	shift.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shift.add_theme_constant_override("margin_right", Look.px("margin_tools"))
	shift.add_child(p)
	_root.add_child(shift)


## Список островов: строка на землю, в ней малый, средний и большой.
func show_isles(now: String) -> void:
	var v := Ui.column()
	var table: Dictionary = Content.lands
	for land: String in table.lands:
		var line := Ui.row(Look.px("gap_near"))
		var name := Ui.label(table.lands[land].name, Look.px("text_small"), true)
		name.custom_minimum_size.x = Look.px("isle_land")
		line.add_child(name)
		for id: String in table.isles:
			if table.isles[id].land == land:
				line.add_child(_isle(id, "%s\n%s" % [table.isles[id].name, table.sizes[table.isles[id].size]], now))
		v.add_child(line)
	var old := Ui.row(Look.px("gap_near"))
	var lead := Ui.label("Прежние", Look.px("text_small"), true)
	lead.custom_minimum_size.x = Look.px("isle_land")
	old.add_child(lead)
	for id: String in table.before:
		old.add_child(_isle(id, "%s\n%s" % [table.before[id], table.sizes.s], now))
	v.add_child(old)
	_isles = Ui.panel(v)
	_isles.visible = false
	_beside_tools(_isles)


func _isle(id: String, text: String, now: String) -> Button:
	var b := Ui.button(text, func() -> void:
		_isles.visible = false
		isle_picked.emit(id), Ui.CORAL if id == now else Ui.TEAL, Look.px("isle_button"))
	b.add_theme_font_size_override("font_size", Look.px("text_tiny"))
	return b


func _switch_icon(track: Color, knob_x: int) -> Texture2D:
	var img := Image.new()
	img.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="56" height="32"><rect width="56" height="32" rx="16" fill="%s"/><circle cx="%d" cy="16" r="12" fill="#%s"/></svg>' % ["#" + track.to_html(false), knob_x, Look.color("on_button").to_html(false)], 2.0)
	var t := ImageTexture.create_from_image(img)
	t.set_size_override(Vector2i(56, 32))
	return t


func _style(l: Label, px: int, font: Font = Ui.FONT) -> void:
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", Ui.INK)
	l.add_theme_color_override("font_outline_color", Look.color("halo_walk"))
	l.add_theme_constant_override("outline_size", Look.px("outline"))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _on_switch(key: String, on: bool) -> void:
	if key == "fps":
		_fps.visible = on
	setting_changed.emit(key, on)


func set_switch(key: String, on: bool) -> void:
	(_switches[key] as CheckButton).set_pressed_no_signal(on)
	if key == "fps":
		_fps.visible = on


func set_title(t: String) -> void:
	_title.text = t


func set_weather_icon(id: String) -> void:
	_weather.icon = id


func hint(t: String, sec := 2.2) -> void:
	_hint.text = t
	_hint.modulate.a = 1.0
	if _hint_tween:
		_hint_tween.kill()
	_hint_tween = create_tween()
	_hint_tween.tween_interval(sec)
	_hint_tween.tween_property(_hint, "modulate:a", 0.0, 0.8)


func report(t: String) -> void:
	_report.text = t
	_report_card.visible = t != ""


func _process(_dt: float) -> void:
	if _fps.visible:
		_fps.text = "%d к/с" % Engine.get_frames_per_second()


func _fit() -> void:
	Ui.safe_area(_root, Vector2(Look.px("edge_side"), Look.px("edge_walk")))
