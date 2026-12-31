class_name Knobs
extends RefCounted
## Общие строки для панелей настройки: регулятор и счётчик «− число +».


static func text(kind: String, v: int) -> String:
	return "%d%%" % v if kind == "%" else "×%d" % v if kind == "x" else str(v)


## Регуляторы по таблице [key, название, от, до, шаг, обычное, подпись]. Возвращает ползунки по ключам.
static func sliders(into: Control, table: Array, now: Dictionary, low: Dictionary, width: float, moved: Callable) -> Dictionary:
	var out := {}
	for k: Array in table:
		var c := Ui.column(Look.px("gap_none"))
		var top := Ui.row(Look.px("gap_icon"))
		var t := Ui.label(k[1], Look.px("text_line"))
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(t)
		var val := Ui.label("", Look.px("text"), true, Ui.CORAL)
		top.add_child(val)
		c.add_child(top)
		var from := int(low.get(k[0], k[2]))
		var s := Ui.slider(from, k[3], k[4], maxi(int(now[k[0]]), from), width)
		val.text = text(k[6], int(s.value))
		s.value_changed.connect(func(x: float) -> void:
			val.text = text(k[6], int(x))
			moved.call(k[0], int(x)))
		c.add_child(s)
		into.add_child(c)
		out[k[0]] = s
	return out


## less и more: какое число станет, -1 если нельзя. Кнопки зовутся less_ИМЯ и more_ИМЯ.
static func step(id: String, title: String, shown: String, less: int, more: int, width: float, moved: Callable, icon := "") -> Control:
	var r := Ui.row(Look.px("gap_step"))
	r.custom_minimum_size.x = width
	if icon != "":
		r.add_child(Ui.Icon.new(icon, Look.px("icon")))
	var t := Ui.label(title, Look.px("text_note"))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.add_child(t)
	for x: Array in [["−", less, "less_"], ["+", more, "more_"]]:
		if x[0] == "+":
			var l := Ui.label(shown, Look.px("text_strong"), true, Ui.SOFT if shown == "0" else Ui.CORAL)
			l.custom_minimum_size.x = Look.px("knob_number")
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			r.add_child(l)
		var b := Ui.button(x[0], func() -> void: moved.call(x[1]), Ui.TEAL, Look.px("button_step"))
		b.name = x[2] + id
		b.disabled = x[1] < 0
		r.add_child(b)
	return r


## Счётчик, который меняет число в словаре: ноль убирает запись.
static func with(d: Dictionary, key: String, n: int) -> Dictionary:
	var out := d.duplicate()
	if n > 0:
		out[key] = n
	else:
		out.erase(key)
	return out
