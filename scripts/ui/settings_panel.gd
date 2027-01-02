class_name SettingsPanel
extends PanelContainer
## Настройки: качество картинки и переключатели. Открывается из главного меню и с прогулки.

signal changed(key: String, value: Variant)
signal benchmark_pressed

const SWITCHES := [["sound", "Звук моря"], ["fps60", "60 кадров в секунду"], ["buzz", "Вибрация в бою"], ["closeup", "Приближать камеру"], ["overlook", "Отъезжать на совете"], ["fps", "Показывать кадры"], ["full", "Во весь экран"]]
var _switches: Dictionary = {}
var _levels: Dictionary = {}
var _note := Ui.label("", Look.px("text_tiny"))


func _init() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Look.color("settings_panel")
	sb.set_corner_radius_all(Look.px("radius_settings"))
	sb.set_content_margin_all(Look.px("pad_settings"))
	add_theme_stylebox_override("panel", sb)
	visible = false
	var sides := Ui.row(Look.px("gap_wide"))
	add_child(sides)
	var left := Ui.column(Look.px("gap_step"))
	sides.add_child(left)
	for s: Array in SWITCHES:
		if s[0] != ("buzz" if Ui.PC else "full"):   # на ПК нечему вибрировать, телефон и так во весь экран
			_switch(left, s[0], s[1])
	var right := Ui.column(Look.px("gap_step"))
	sides.add_child(right)
	right.add_child(Ui.label("Качество картинки", Look.px("text_strong"), true))
	for id: String in [Quality.AUTO] + Content.quality.order:
		var b := Ui.button("", func() -> void: changed.emit("quality", id), Ui.TEAL, Look.px("settings_width"))
		_levels[id] = b
		right.add_child(b)
	_switch(right, "simple", "Простой рендер")
	_note.custom_minimum_size.x = Look.px("settings_width")
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_note)
	right.add_child(Ui.button("Замерить скорость (45 с)", func() -> void:
		visible = false
		benchmark_pressed.emit(), Ui.DEEP, Look.px("settings_width")))


## Показывает нынешние настройки. level: до какого уровня дошло «Авто».
func show_now(settings: Dictionary, level: String) -> void:
	for k: String in _switches:
		(_switches[k] as CheckButton).set_pressed_no_signal(Quality.asked_simple() if k == "simple" else settings[k])
	var names: Dictionary = Content.quality.levels
	for id: String in _levels:
		var b: Button = _levels[id]
		b.text = names[id].name if id != Quality.AUTO else "Авто (%s)" % (names[level].name as String).to_lower() if settings.quality == id else "Авто"
		Ui.style_button(b, Ui.CORAL if settings.quality == id else Ui.TEAL, Look.px("settings_width"))
	_note.text = "Сменится, когда закроете и откроете игру" if Quality.asked_simple() != Quality.simple() else "Включите, если картинка портится или игра вылетает"


func _switch(at: Container, key: String, text: String) -> void:
	var c := CheckButton.new()
	c.text = text
	c.custom_minimum_size = Vector2(Look.px("settings_width"), Look.px("switch_height"))
	for st: String in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]:
		c.add_theme_color_override(st, Ui.INK)
	c.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	c.add_theme_icon_override("checked", _icon(Ui.TEAL, 40))
	c.add_theme_icon_override("unchecked", _icon(Look.color("off"), 16))
	c.toggled.connect(func(on: bool) -> void: changed.emit(key, on))
	_switches[key] = c
	at.add_child(c)


func _icon(track: Color, knob_x: int) -> Texture2D:
	var img := Image.new()
	img.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="56" height="32"><rect width="56" height="32" rx="16" fill="%s"/><circle cx="%d" cy="16" r="12" fill="#%s"/></svg>' % ["#" + track.to_html(false), knob_x, Look.color("on_button").to_html(false)], 2.0)
	var t := ImageTexture.create_from_image(img)
	t.set_size_override(Vector2i(56, 32))
	return t
