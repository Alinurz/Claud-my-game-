class_name ReportCard
extends CanvasLayer
## «Сообщить»: сохранить рассказ о вылазке или лагере файлом либо скопировать текстом. Сама игра ничего не отправляет.

var _text := ""
var _said: Label


func _init(so: Sortie = null) -> void:
	layer = 8
	_text = Report.make(so)
	var shade := ColorRect.new()
	shade.color = Color(0.2, 0.24, 0.3, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.theme = Ui.theme()
	add_child(shade)
	var v := Ui.column(12)
	v.custom_minimum_size = Vector2(680, 0)
	v.add_child(Ui.label("Сообщить", 32, true))
	v.add_child(_line("Игра запишет людей, регуляторы, ваши знаки и последние секунды вылазки. По этой записи разработчик повторит её у себя. Сама игра ничего не отправляет: пришлите запись в чат и допишите словами, что было не так."))
	_said = _line("")
	_said.add_theme_color_override("font_color", Color("4d9a58"))
	v.add_child(_said)
	var r := Ui.row(12)
	r.add_child(Ui.button("Сохранить файл", _file, Ui.CORAL, 230.0))
	r.add_child(Ui.button("Скопировать", _copy, Ui.TEAL, 210.0))
	r.add_child(Ui.button("Закрыть", queue_free, Color("3f6f78"), 210.0))
	v.add_child(r)
	var mid := CenterContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	mid.add_child(Ui.panel(v))
	shade.add_child(mid)


func _line(t: String) -> Label:
	var l := Ui.label(t, 20)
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
