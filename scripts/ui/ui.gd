class_name Ui
extends RefCounted
## Общие кирпичики интерфейса.

static var INK := Look.color("ink")
static var SOFT := Look.color("soft")
static var TEAL := Look.color("teal")
static var CORAL := Look.color("coral")
static var GOOD := Look.color("good")     ## удача, здоровье, готовность
static var DEEP := Look.color("deep")     ## второстепенная кнопка
static var GOLD := Look.color("gold")     ## звёзды и награды
static var PAPER := Look.color("paper")
static var PC := OS.has_feature("pc")     ## мышь и клавиши вместо касаний
const FONT := preload("res://assets/fonts/Philosopher-Regular.ttf")
const BOLD := preload("res://assets/fonts/Philosopher-Bold.ttf")


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = Look.px("text")
	t.set_color("font_color", "Label", INK)
	return t


static func box(color := PAPER, radius := Look.px("radius_panel"), pad := Look.px("pad_panel")) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	return s


static func label(text: String, size := Look.px("text"), bold := false, color := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", BOLD if bold else FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Подпись в несколько строк, по ширине места.
static func wrap(text: String, color := INK) -> Label:
	var l := label(text, Look.px("text_note"), false, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## Подпись поверх игрового поля: со светлой обводкой.
static func outlined(text: String, size := Look.px("text"), bold := false) -> Label:
	var l := label(text, size, bold)
	l.add_theme_color_override("font_outline_color", Look.color("halo"))
	l.add_theme_constant_override("outline_size", Look.px("outline"))
	return l


static func button(text: String, action: Callable, color := TEAL, width: float = Look.px("button_width")) -> Button:
	var b := Button.new()
	b.text = text
	style_button(b, color, width)
	# палец должен опуститься на уже стоящую кнопку: сразу после перерисовки панели она ещё не на своём месте
	var born := Engine.get_process_frames()
	var fair := [false]
	b.button_down.connect(func() -> void: fair[0] = Engine.get_process_frames() - born >= 2)
	b.pressed.connect(func() -> void:
		if fair[0] and not (Roll.pulled and _rolled(b)):
			Sfx.play("press")
			action.call())
	return b


static func _rolled(c: Node) -> bool:
	while c and not c is Roll:
		c = c.get_parent()
	return c != null


static func style_button(b: Button, color: Color, width: float) -> void:
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(width, Look.px("button_height"))
	b.add_theme_font_override("font", BOLD)
	b.add_theme_font_size_override("font_size", Look.px("text_strong"))
	for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var c := color
		if st == "pressed":
			c = color.darkened(0.15)
		elif st == "disabled":
			c = Look.color("off")
		b.add_theme_stylebox_override(st, box(c, Look.px("radius_button"), Look.px("pad_button")))
	for st: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(st, Look.color("on_button"))


## Ползунок под палец: толстая дорожка и крупная круглая ручка.
static func slider(low: float, high: float, step: float, value: float, width: float = Look.px("button_side")) -> HSlider:
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = step
	s.value = value
	s.scrollable = false
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size = Vector2(width, Look.px("slider_height"))
	var line := box(Look.color("track"), 5, 0)
	line.content_margin_top = 5
	line.content_margin_bottom = 5
	s.add_theme_stylebox_override("slider", line)
	for st: String in ["grabber_area", "grabber_area_highlight"]:
		var full := box(TEAL, 5, 0)
		full.content_margin_top = 5
		full.content_margin_bottom = 5
		s.add_theme_stylebox_override(st, full)
	for st: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		s.add_theme_icon_override(st, _knob())
	return s


static var _knob_tex: ImageTexture


static func _knob() -> ImageTexture:
	if _knob_tex == null:
		var im := Image.create_empty(40, 40, false, Image.FORMAT_RGBA8)
		for y in 40:
			for x in 40:
				var d := Vector2(x - 19.5, y - 19.5).length()
				var c := CORAL.lerp(Look.color("on_button"), clampf(12.5 - d, 0.0, 1.0))
				c.a = clampf(19.0 - d, 0.0, 1.0)
				im.set_pixel(x, y, c)
		_knob_tex = ImageTexture.create_from_image(im)
	return _knob_tex


static func panel(child: Control, color := PAPER) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(color))
	p.add_child(child)
	return p


## Светлая рамка вокруг строки списка.
static func framed(child: Control, pad := Look.px("pad_frame")) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(Look.color("frame"), Look.px("radius_frame"), pad))
	p.add_child(child)
	return p


static func column(gap := Look.px("gap")) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	return v


static func row(gap := Look.px("gap")) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	return h


## Отступы от выреза камеры и скруглённых углов.
static func safe_area(m: MarginContainer, pad := Vector2(Look.px("edge_side"), Look.px("edge"))) -> void:
	var win := Vector2(DisplayServer.window_get_size())
	var k := m.get_viewport().get_visible_rect().size.x / maxf(win.x, 1.0)
	var side := [0.0, 0.0, 0.0, 0.0]
	if OS.has_feature("mobile"):
		var safe := Rect2(DisplayServer.get_display_safe_area())
		side = [safe.position.x, safe.position.y, win.x - safe.end.x, win.y - safe.end.y]
	var names := ["left", "top", "right", "bottom"]
	for i in 4:
		m.add_theme_constant_override("margin_" + names[i], int(maxf(side[i] * k, 0.0) + (pad.x if i % 2 == 0 else pad.y)))


static func root(layer: CanvasLayer) -> MarginContainer:
	var m := MarginContainer.new()
	m.theme = theme()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(m)
	var fit := func() -> void: Ui.safe_area(m)
	m.get_viewport().size_changed.connect(fit)
	m.tree_exiting.connect(func() -> void:
		if m.get_viewport().size_changed.is_connected(fit):
			m.get_viewport().size_changed.disconnect(fit))
	fit.call()
	return m


## Содержимое, которое может не поместиться, прокручивается; кнопка под ним всегда на экране.
static func scroll(body: Control) -> ScrollContainer:
	return Roll.new(body)


## Список, который тянут пальцем за любое место: за лица, кнопки, рамки и за саму полоску справа.
## Встроенная прокрутка на телефоне не работала: рамки и кнопки забирали касание себе.
class Roll extends ScrollContainer:
	const DEAD := 14.0            ## меньше этого считается касанием, а не протяжкой
	static var pulled := false    ## последнее касание тянуло список: кнопка под пальцем не нажимается
	var _from := Vector2.INF
	var _was := 0.0
	var _pull := false
	var _bar := false
	var _speed := 0.0
	var _rest := 0.0

	func _init(body: Control) -> void:
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(body)
		var v := get_v_scroll_bar()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.custom_minimum_size.x = 14
		for k: Array in [["scroll", Look.color("scroll_track")], ["grabber", Ui.TEAL], ["grabber_highlight", Ui.TEAL], ["grabber_pressed", Look.color("teal_pressed")]]:
			var st := StyleBoxFlat.new()
			st.bg_color = k[1]
			st.set_corner_radius_all(Look.px("radius_track"))
			st.content_margin_left = Look.px("radius_track")
			st.content_margin_right = Look.px("radius_track")
			v.add_theme_stylebox_override(k[0], st)

	func _input(e: InputEvent) -> void:
		if e is InputEventScreenTouch and e.index == 0:
			if e.pressed:
				pulled = false
				_pull = false
				_speed = 0.0
				_from = e.position if is_visible_in_tree() and get_global_rect().has_point(e.position) else Vector2.INF
				_bar = _from != Vector2.INF and _from.x > get_global_rect().end.x - 34.0
				_was = scroll_vertical
			else:
				_from = Vector2.INF
				if not _pull:
					_speed = 0.0
				_pull = false
		elif e is InputEventScreenDrag and e.index == 0 and _from != Vector2.INF:
			var d: float = e.position.y - _from.y
			if not _pull and (absf(d) > DEAD or _bar and absf(d) > 3.0):
				_pull = true
				pulled = true
			if _pull:
				var k := -get_v_scroll_bar().max_value / maxf(size.y, 1.0) if _bar else 1.0
				scroll_vertical = int(_was - d * k)
				_speed = 0.0 if _bar else lerpf(_speed, -e.velocity.y, 0.5)
		elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and get_global_rect().has_point(e.position):
			scroll_vertical += 60 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -60

	## Отпустили на ходу: список докатывается сам.
	func _process(dt: float) -> void:
		if _from != Vector2.INF or absf(_speed) < 20.0:
			return
		_speed *= exp(-dt * 4.0)
		_rest += _speed * dt
		var n := int(_rest)
		_rest -= n
		scroll_vertical += n


class Icon extends Control:
	var kind := ""
	var color := Ui.INK

	func _init(k: String, px := float(Look.px("icon")), c := Ui.INK) -> void:
		kind = k
		color = c
		custom_minimum_size = Vector2(px, px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		Glyph.draw(self, kind, size / 2, minf(size.x, size.y) / 32.0, color)
