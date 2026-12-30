class_name SiegePanel
extends PanelContainer
## Регуляторы осады. Открывается перед боем и посреди него, время при этом стоит.

signal changed(key: String, value: int)
signal closed

var rules: Dictionary
var _sliders := {}


## low: нижние пределы, пока идёт бой (своих можно только добавить).
func _init(r: Dictionary, low: Dictionary) -> void:
	rules = r
	add_theme_stylebox_override("panel", Ui.box(Color(Ui.PAPER, 0.88)))
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := Ui.column(10)
	add_child(v)
	v.add_child(Ui.label("Регуляторы осады", 26, true))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 44)
	g.add_theme_constant_override("v_separation", 8)
	v.add_child(g)
	for k: Array in Siege.KNOBS:
		var c := Ui.column(0)
		var top := Ui.row(8)
		var t := Ui.label(k[1], 20)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(t)
		var val := Ui.label("", 21, true, Ui.CORAL)
		top.add_child(val)
		c.add_child(top)
		var s := Ui.slider(low.get(k[0], k[2]), k[3], k[4], maxi(int(rules[k[0]]), int(low.get(k[0], k[2]))), 380.0)
		val.text = Siege.text(k, int(s.value))
		s.value_changed.connect(func(x: float) -> void:
			val.text = Siege.text(k, int(x))
			changed.emit(k[0], int(x)))
		c.add_child(s)
		g.add_child(c)
		_sliders[k[0]] = s
	v.add_child(Ui.label("Число и сила врагов меняются со следующей волны." + (" Своих в бою можно только добавить." if not low.is_empty() else "") + "\nОсада со своими правилами в рекорд не идёт.", 17, false, Ui.SOFT))
	var row := Ui.row(12)
	row.add_child(Ui.button("Как обычно", _reset, Color("3f6f78"), 260.0))
	var done := Ui.button("Готово", closed.emit, Ui.CORAL, 260.0)
	row.add_child(done)
	row.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(row)


func _reset() -> void:
	for k: Array in Siege.KNOBS:
		(_sliders[k[0]] as HSlider).value = k[5]
