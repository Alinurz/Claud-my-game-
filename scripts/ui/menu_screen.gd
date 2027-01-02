class_name MenuScreen
extends CanvasLayer
## Главное меню поверх живого острова.

signal picked(what: String)
signal setting_changed(key: String, value: Variant)

var _panel := SettingsPanel.new()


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
	v.add_child(Ui.button("Настройки", func() -> void: _panel.visible = not _panel.visible, Ui.TEAL, Look.px("button_menu")))
	if Ui.PC:
		v.add_child(Ui.button("Выйти", picked.emit.bind("quit"), Ui.DEEP, Look.px("button_menu")))
	root.add_child(v)
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_panel.changed.connect(setting_changed.emit)
	_panel.benchmark_pressed.connect(picked.emit.bind("measure"))
	root.add_child(_panel)


func show_settings(settings: Dictionary, level: String) -> void:
	_panel.show_now(settings, level)


## Закрывает настройки. Ложь, если они и так закрыты.
func close_settings() -> bool:
	var was := _panel.visible
	_panel.visible = false
	return was
