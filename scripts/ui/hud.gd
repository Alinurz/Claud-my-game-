class_name Hud
extends CanvasLayer
## Интерфейс прогулки. Всё управление - у правого большого пальца.

signal weather_pressed
signal home_pressed
signal exit_pressed
signal setting_changed(key: String, value: bool)
signal benchmark_pressed

const INK := Color("4a5560")
const FONT := preload("res://assets/fonts/Philosopher-Regular.ttf")
const BOLD := preload("res://assets/fonts/Philosopher-Bold.ttf")

var _root := MarginContainer.new()
var _panel := PanelContainer.new()
var _title := Label.new()
var _hint := Label.new()
var _fps := Label.new()
var _report := Label.new()
var _weather := RoundButton.new("clear")
var _switches: Dictionary = {}
var _hint_tween: Tween


func _ready() -> void:
	var theme := Theme.new()
	theme.default_font = FONT
	theme.default_font_size = 22
	_root.theme = theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_root.add_child(left)
	_style(_title, 34, BOLD)
	_style(_fps, 18)
	_style(_report, 18)
	_fps.visible = false
	left.add_child(_title)
	left.add_child(_fps)
	left.add_child(_report)

	_style(_hint, 22)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.size_flags_vertical = Control.SIZE_SHRINK_END
	_root.add_child(_hint)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_SHRINK_END
	col.size_flags_vertical = Control.SIZE_SHRINK_END
	col.add_theme_constant_override("separation", 14)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(col)
	var menu := RoundButton.new("menu")
	var home := RoundButton.new("home")
	var out := RoundButton.new("back")
	out.pressed.connect(exit_pressed.emit)
	for b: RoundButton in [out, menu, home, _weather]:
		col.add_child(b)
	menu.pressed.connect(func() -> void: _panel.visible = not _panel.visible)
	home.pressed.connect(home_pressed.emit)
	_weather.pressed.connect(weather_pressed.emit)
	_build_panel()
	get_viewport().size_changed.connect(_safe_area)
	_safe_area()


func _build_panel() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 0.99, 0.96, 0.93)
	sb.set_corner_radius_all(22)
	sb.set_content_margin_all(20)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_panel.visible = false
	var shift := MarginContainer.new()
	shift.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shift.add_theme_constant_override("margin_right", 78)
	shift.add_child(_panel)
	_root.add_child(shift)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)
	for s: Array in [["sound", "Звук моря"], ["fps60", "60 кадров в секунду"], ["shadows", "Тени"], ["buzz", "Вибрация в бою"], ["own", "Отряды решают сами"], ["fps", "Показывать кадры"]]:
		var c := CheckButton.new()
		c.text = s[1]
		c.custom_minimum_size = Vector2(300, 52)
		c.add_theme_color_override("font_color", INK)
		for st: String in ["font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]:
			c.add_theme_color_override(st, INK)
		c.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		c.add_theme_icon_override("checked", _switch_icon("#6f9fa3", 40))
		c.add_theme_icon_override("unchecked", _switch_icon("#c3c8c9", 16))
		c.toggled.connect(func(on: bool) -> void: _on_switch(s[0], on))
		_switches[s[0]] = c
		v.add_child(c)
	var b := Button.new()
	b.text = "Замерить скорость (1 мин)"
	b.custom_minimum_size = Vector2(300, 54)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var x := StyleBoxFlat.new()
		x.bg_color = Color("6f9fa3") if st != "pressed" else Color("5c878b")
		x.set_corner_radius_all(16)
		b.add_theme_stylebox_override(st, x)
	b.pressed.connect(func() -> void:
		_panel.visible = false
		benchmark_pressed.emit())
	v.add_child(b)


func _switch_icon(track: String, knob_x: int) -> Texture2D:
	var img := Image.new()
	img.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="56" height="32"><rect width="56" height="32" rx="16" fill="%s"/><circle cx="%d" cy="16" r="12" fill="#fffdf7"/></svg>' % [track, knob_x], 2.0)
	var t := ImageTexture.create_from_image(img)
	t.set_size_override(Vector2i(56, 32))
	return t


func _style(l: Label, px: int, font: Font = FONT) -> void:
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", INK)
	l.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.55))
	l.add_theme_constant_override("outline_size", 6)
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


func set_clean(on: bool) -> void:
	_root.visible = not on


func _process(_dt: float) -> void:
	if _fps.visible:
		_fps.text = "%d к/с" % Engine.get_frames_per_second()


## Отступы от выреза камеры и скруглённых углов.
func _safe_area() -> void:
	var win := Vector2(DisplayServer.window_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	var k := get_viewport().get_visible_rect().size.x / maxf(win.x, 1.0)
	var m := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if OS.has_feature("mobile"):
		m = {"left": safe.position.x, "top": safe.position.y, "right": win.x - safe.end.x, "bottom": win.y - safe.end.y}
	for side: String in m:
		_root.add_theme_constant_override("margin_" + side, int(maxf(m[side] * k, 0.0) + (30 if side in ["left", "right"] else 20)))
