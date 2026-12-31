class_name MenuScreen
extends CanvasLayer
## Главное меню поверх живого острова.

signal picked(what: String)


func setup() -> void:
	var root := Ui.root(self)
	var v := Ui.column(Look.px("gap_menu"))
	v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var t := Ui.outlined("ПРИЛИВ", Look.px("text_logo"), true)
	v.add_child(t)
	v.add_child(Ui.button("Герои", picked.emit.bind("heroes"), Ui.CORAL, Look.px("button_menu")))
	v.add_child(Ui.button("Мастерская", picked.emit.bind("lab"), Ui.TEAL, Look.px("button_menu")))
	v.add_child(Ui.button("Прогулка по острову", picked.emit.bind("walk"), Ui.TEAL, Look.px("button_menu")))
	root.add_child(v)
