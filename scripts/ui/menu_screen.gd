class_name MenuScreen
extends CanvasLayer
## Главное меню поверх живого острова.

signal picked(what: String)

var _list: VBoxContainer


func setup(has_save: bool, record: int, fight := "") -> void:
	var root := Ui.root(self)
	var v := Ui.column(11)
	v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var t := Ui.outlined("ПРИЛИВ", 76, true)
	v.add_child(t)
	v.add_child(Ui.button("Пробная вылазка", picked.emit.bind("heroes"), Ui.CORAL, 320.0))
	if has_save:
		v.add_child(Ui.button("Продолжить бой" if fight == "camp" else "Продолжить поход", picked.emit.bind("continue"), Ui.TEAL, 320.0))
	v.add_child(Ui.button("Новый поход", _choose.bind(v, has_save), Ui.TEAL, 320.0))
	v.add_child(Ui.button("Продолжить осаду" if fight == "siege" else "Бесконечная осада" + ("" if record <= 0 else ", рекорд %d" % record), picked.emit.bind("endless"), Ui.TEAL, 320.0))
	v.add_child(Ui.button("Арена", arena.bind(v), Ui.TEAL, 320.0))
	v.add_child(Ui.button("Прогулка по острову", picked.emit.bind("walk"), Ui.TEAL, 320.0))
	root.add_child(v)
	_list = v


## Бои для просмотра.
func arena(v := _list) -> void:
	for c in v.get_children():
		c.queue_free()
	v.add_child(Ui.outlined("Арена", 44, true))
	v.add_child(Ui.outlined("Отряды сражаются сами. Приказывать тоже можно", 20))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 10)
	for i in Arena.LIST.size():
		g.add_child(Ui.button(Arena.LIST[i][0], picked.emit.bind("arena%d" % i), Ui.TEAL, 380.0))
	v.add_child(g)
	v.add_child(Ui.button("Назад", picked.emit.bind("menu"), Ui.CORAL, 380.0))


## Выбор сложности вместо кнопок меню.
func _choose(v: VBoxContainer, has_save: bool) -> void:
	for c in v.get_children():
		c.queue_free()
	v.add_child(Ui.outlined("Новый поход", 44, true))
	if has_save:
		v.add_child(Ui.outlined("Начатый поход будет стёрт", 20))
	for i in Campaign.HARD.size():
		v.add_child(Ui.button(Campaign.HARD[i][0], picked.emit.bind("new%d" % i), Ui.CORAL if i == 1 else Ui.TEAL, 320.0))
		v.add_child(Ui.outlined(Campaign.HARD[i][2], 18))
