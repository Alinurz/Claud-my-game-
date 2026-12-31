class_name ReportCard
extends CanvasLayer
## «Сообщить»: сохранить рассказ о вылазке или лагере файлом либо скопировать текстом. Сама игра ничего не отправляет.

var _text := ""
var _said: Label


func _init(so: Sortie = null) -> void:
	layer = 8
	_text = Report.make(so)
	var shade := ColorRect.new()
	shade.color = Look.color("shade_report")
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.theme = Ui.theme()
	add_child(shade)
	var v := Ui.column(Look.px("gap_wide"))
	v.custom_minimum_size = Vector2(Look.px("report_width"), 0)
	v.add_child(Ui.label("Сообщить", Look.px("text_window"), true))
	v.add_child(_line("Игра запишет людей, регуляторы, ваши знаки и последние секунды вылазки. По этой записи разработчик повторит её у себя. Сама игра ничего не отправляет: пришлите запись в чат и допишите словами, что было не так."))
	_said = _line("")
	_said.add_theme_color_override("font_color", Look.color("good_text"))
	v.add_child(_said)
	var r := Ui.row(Look.px("gap_wide"))
	r.add_child(Ui.button("Сохранить файл", _file, Ui.CORAL, Look.px("button_file")))
	r.add_child(Ui.button("Скопировать", _copy, Ui.TEAL, Look.px("button_sign")))
	r.add_child(Ui.button("Закрыть", queue_free, Ui.DEEP, Look.px("button_sign")))
	v.add_child(r)
	var mid := CenterContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	mid.add_child(Ui.panel(v))
	shade.add_child(mid)


func _line(t: String) -> Label:
	var l := Ui.label(t, Look.px("text_line"))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _copy() -> void:
	DisplayServer.clipboard_set(_text)
	_said.text = "Скопировано. Вставьте в чат: получится длинный текст, это нормально."


## Системное окно «Сохранить как». Где его нет, файл ложится в папку загрузок.
func _file() -> void:
	var name_ := "priliv-%s.txt" % Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		var err := DisplayServer.file_dialog_show("Сохранить рассказ", OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS), name_, false, DisplayServer.FILE_DIALOG_MODE_SAVE_FILE, PackedStringArray(["*.txt;Текст;text/plain"]),
			func(ok: bool, paths: PackedStringArray, _filter: int) -> void:
				if ok and not paths.is_empty():
					write(paths[0]))
		if err == OK:
			return
	write(OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS).path_join(name_))


## Записать и проверить, что записалось.
func write(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(_text)
		f.close()
	var ok := f != null and FileAccess.get_file_as_string(path).length() == _text.length()
	_said.text = "Файл сохранён%s. Пришлите его в чат." % ("" if path.begins_with("content:") else ": " + path) if ok else "Файл не записался. Нажмите «Скопировать» и вставьте текст в чат."
