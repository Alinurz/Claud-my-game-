class_name MenuScreen
extends CanvasLayer
## Главное меню поверх живого острова.

signal picked(what: String)


func setup(record: int, fight := "") -> void:
	var root := Ui.root(self)
	var v := Ui.column(11)
	v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var t := Ui.outlined("ПРИЛИВ", 76, true)
	v.add_child(t)
	v.add_child(Ui.button("Герои", picked.emit.bind("heroes"), Ui.CORAL, 320.0))
	v.add_child(Ui.button("Продолжить осаду" if fight == "siege" else "Бесконечная осада" + ("" if record <= 0 else ", рекорд %d" % record), picked.emit.bind("endless"), Ui.TEAL, 320.0))
	v.add_child(Ui.button("Мастерская", picked.emit.bind("lab"), Ui.TEAL, 320.0))
	v.add_child(Ui.button("Прогулка по острову", picked.emit.bind("walk"), Ui.TEAL, 320.0))
	root.add_child(v)
