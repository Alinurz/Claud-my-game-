extends SceneTree
## Порядок в коде героев, чтобы он не расползался снова:
## расчёт не знает о картинке, названия врагов и ремёсел живут в таблицах, файлы не разрастаются.
## godot --headless --path . --script tests/arch_test.gd

const LOGIC := ["sortie", "camp", "core"]   ## папки scripts/hero, которые обязаны работать без окна
const MOST_LINES := 600


func _init() -> void:
	var bad := Content.problems()
	var view := _files("res://scripts/hero/view")
	var view_names: Array = view.map(func(f: String) -> String: return f.get_file().get_basename().to_pascal_case())
	var words: Array = Content.foes.keys() + Content.trades.keys()
	var drawn := RegEx.create_from_string("\\b(%s|Ui|add_child|get_tree|Node3D|CanvasLayer|Control)\\b" % "|".join(view_names))
	var named := RegEx.create_from_string("\"(%s)\"" % "|".join(words))
	var quoted := RegEx.create_from_string("\"(\\\\.|[^\"\\\\])*\"|#.*")
	for folder: String in LOGIC + ["view"]:
		for file: String in _files("res://scripts/hero/" + folder):
			var lines := FileAccess.get_file_as_string(file).split("\n")
			if lines.size() > MOST_LINES:
				bad.append("%s: %d строк, пора делить" % [file, lines.size()])
			for i in lines.size():
				var line := lines[i]
				var code := line.get_slice("#", 0)
				var hit := named.search(code)
				if hit:
					bad.append("%s:%d: название %s в коде, нужно свойство в таблице" % [file, i + 1, hit.get_string()])
				if folder in LOGIC:
					hit = drawn.search(quoted.sub(line, "", true))
					if hit:
						bad.append("%s:%d: расчёт обращается к картинке (%s)" % [file, i + 1, hit.get_string()])
	for b in bad:
		print("FAIL ", b)
	print("Порядок в коде: нарушений %d" % bad.size())
	quit(1 if bad.size() else 0)


func _files(dir: String) -> Array:
	return Array(DirAccess.get_files_at(dir)).filter(func(f: String) -> bool: return f.ends_with(".gd")).map(func(f: String) -> String: return dir + "/" + f)
