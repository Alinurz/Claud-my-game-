class_name MenuScreen
extends CanvasLayer
## Главное меню поверх живого острова.

signal picked(what: String)


func setup(has_save: bool, record: int) -> void:
	var root := Ui.root(self)
	var v := Ui.column(11)
	v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var t := Ui.outlined("ПРИЛИВ", 76, true)
	v.add_child(t)
	if has_save:
		v.add_child(Ui.button("Продолжить поход", picked.emit.bind("continue"), Ui.CORAL, 320.0))
	v.add_child(Ui.button("Новый поход", picked.emit.bind("new"), Ui.TEAL if has_save else Ui.CORAL, 320.0))
	v.add_child(Ui.button("Бесконечная осада" + ("" if record <= 0 else ", рекорд %d" % record), picked.emit.bind("endless"), Ui.TEAL, 320.0))
	v.add_child(Ui.button("Прогулка по острову", picked.emit.bind("walk"), Ui.TEAL, 320.0))
	root.add_child(v)
