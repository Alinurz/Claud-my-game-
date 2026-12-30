class_name ResultScreen
extends CanvasLayer
## Итог боя.

signal closed


func setup(title: String, lines: Array, button := "Дальше") -> void:
	layer = 5
	var shade := ColorRect.new()
	shade.color = Color(0.25, 0.32, 0.36, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var root := Ui.root(self)
	var v := Ui.column(12)
	v.custom_minimum_size = Vector2(480, 0)
	v.add_child(Ui.label(title, 36, true))
	var body := Ui.column(12)
	for l: Array in lines:  # [значок, цвет, текст]
		var r := Ui.row(12)
		r.add_child(Ui.Icon.new(l[0], 32.0, l[1]))
		var t := Ui.label(l[2], 22)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(t)
		body.add_child(r)
	var sc := Ui.scroll(body)
	v.add_child(sc)
	v.add_child(Ui.button(button, closed.emit, Ui.CORAL, 480.0))
	var p := Ui.panel(v)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	root.add_child(p)
	var fit := func() -> void: sc.custom_minimum_size.y = minf(body.get_combined_minimum_size().y, 360.0)
	body.minimum_size_changed.connect(fit)
	fit.call()
