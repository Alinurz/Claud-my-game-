class_name SiegePanel
extends PanelContainer
## Регуляторы осады: общие правила, кто защищает остров, кто нападает. Открывается перед боем и посреди него, время стоит.

signal changed(key: String, value: Variant)
signal closed

const TABS := [["rules", "Правила"], ["mine", "Защищают"], ["them", "Нападают"]]
var rules: Dictionary
var tab := "rules"
var _low: Dictionary
var _sliders := {}
var _page := Ui.column(10)
var _tabs := Ui.row(10)


## low: нижние пределы, пока идёт бой (своих можно только добавить).
func _init(r: Dictionary, low: Dictionary) -> void:
	rules = r
	_low = low
	add_theme_stylebox_override("panel", Ui.box(Color(Ui.PAPER, 0.92)))
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := Ui.column(10)
	add_child(v)
	v.add_child(_tabs)
	_page.custom_minimum_size = Vector2(900, 372)
	v.add_child(_page)
	var row := Ui.row(12)
	row.add_child(Ui.button("Как обычно", _reset, Color("3f6f78"), 260.0))
	row.add_child(Ui.button("Готово", closed.emit, Ui.CORAL, 260.0))
	row.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(row)
	_show()


func _show() -> void:
	for box: Control in [_tabs, _page]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	_sliders.clear()
	for t: Array in TABS:
		_tabs.add_child(Ui.button(t[1], func() -> void:
			tab = t[0]
			_show(), Ui.CORAL if tab == t[0] else Ui.TEAL, 200.0))
	match tab:
		"rules": _knobs()
		"mine": _own()
		"them": _foes()


func _knobs() -> void:
	var g := _grid(2, 44)
	_sliders = Knobs.sliders(g, Siege.KNOBS, rules, _low, 420.0, func(key: String, v: int) -> void: changed.emit(key, v))
	_note("Число и сила врагов меняются со следующей волны.\nОсада со своими правилами в рекорд не идёт.")


func _own() -> void:
	var n := Siege.sum(rules.mine)
	_page.add_child(Ui.label("Отрядов на острове: %d из %d" % [n, Siege.MOST_OWN], 22, true))
	var g := _grid(2, 40)
	for cls: String in Siege.OWN:
		var have := int(rules.mine.get(cls, 0))
		g.add_child(_step(cls, UnitTypes.T[cls].title, have, have - 1 if have > int(_low.get("mine", {}).get(cls, 0)) and n > 1 else -1, have + 1 if n < Siege.MOST_OWN else -1, "mine", 430.0))
	_note("В отряде бойцов: %d, это на вкладке «Правила»." % rules.men + (" Во время боя отряды можно только добавить." if not _low.is_empty() else ""))


func _foes() -> void:
	var n := Siege.sum(rules.them)
	_page.add_child(Ui.label("Волны составляет игра" if n == 0 else "Врагов в каждой волне: %d из %d" % [n, Siege.MOST_FOES], 22, true))
	var g := _grid(3, 26)
	for f: Array in Siege.FOES:
		var have := int(rules.them.get(f[0], 0))
		var more := mini(int(f[1]), mini(int(f[2]) - have, Siege.MOST_FOES - n))
		g.add_child(_step(f[0], f[3], have, maxi(0, have - int(f[1])) if have > 0 else -1, have + more if more > 0 else -1, "them", 292.0))
	_note(("" if n == 0 or int(rules.foes) == 100 else "Регулятор «Врагов в волне» стоит на %d%%, он умножит эти числа. " % rules.foes) + "Добавьте хоть кого-то, и приходить будут только они, со следующей волны. Всё по нулям: волны снова составляет игра.")


func _step(cls: String, title: String, have: int, less: int, more: int, key: String, width: float) -> Control:
	return Knobs.step(cls, title, str(have), less, more, width, func(n: int) -> void:
		changed.emit(key, Knobs.with(rules[key], cls, n))
		_show(), cls if key == "mine" else "")


func _grid(n: int, gap: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = n
	g.add_theme_constant_override("h_separation", gap)
	g.add_theme_constant_override("v_separation", 8)
	_page.add_child(g)
	return g


func _note(t: String) -> void:
	var l := Ui.label(t, 17, false, Ui.SOFT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_page.add_child(l)


## Возвращает к обычному то, что открыто.
func _reset() -> void:
	if tab == "rules":
		for k: Array in Siege.KNOBS:
			(_sliders[k[0]] as HSlider).value = k[5]
		return
	var d: Dictionary = Siege.fresh()[tab]
	if tab == "mine":   # посреди боя отряды не исчезают
		for cls: String in _low.get("mine", {}):
			d[cls] = maxi(int(d.get(cls, 0)), int(_low.mine[cls]))
		if Siege.sum(d) > Siege.MOST_OWN:
			return
	changed.emit(tab, d)
	_show()
