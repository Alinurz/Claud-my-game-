extends SceneTree
## Порядок в коде героев, чтобы он не расползался снова:
## расчёт не знает о картинке, цвета, размеры и звуки берутся из таблиц, названия врагов и ремёсел живут в таблицах, файлы не разрастаются.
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
	_looks(bad)
	for b in bad:
		print("FAIL ", b)
	print("Порядок в коде: нарушений %d" % bad.size())
	quit(1 if bad.size() else 0)


## Цвета, размеры и звуки живут в look.json и sounds.json. Каждое имя в коде есть в таблице, и лишних в ней нет.
func _looks(bad: Array) -> void:
	var paint := RegEx.create_from_string("\\bColor8?\\(\\s*[\"\\d.]|\"#[0-9a-fA-F]{6}\"")
	var size := RegEx.create_from_string("\\b(Ui\\.(label|button|column|row|framed|box)|RoundButton\\.new|Portrait\\.of|side)\\((.*)|(font_size|separation)\",\\s*\\d|set_(corner_radius|border_width)_all\\(\\d")
	var number := RegEx.create_from_string("(^|, )([1-9]\\d+|[2-9])(\\.\\d+)?(?=[,)])")
	var quoted := RegEx.create_from_string("\"(\\\\.|[^\"\\\\])*\"")
	var early := RegEx.create_from_string("^static var .*=.*\\b(?!Content|Look|Color|Vector2|Vector3|RegEx|StringName|Callable)([A-Z][a-z]\\w*)\\.")
	var tables := {"color": Content.look.colors, "px": Content.look.px, "puff": Content.look.puffs, "ground": Content.look.ground, "cue": Content.sounds.cues}
	var all := FileAccess.get_file_as_string("res://assets/content/look.json").get_slice("\"moods\"", 1).get_slice("}", 0)
	for file: String in _all("res://scripts"):
		var text := FileAccess.get_file_as_string(file)
		all += text
		var lines := text.split("\n")
		for i in lines.size():
			var line := lines[i].get_slice(" ##", 0)
			if line.strip_edges().begins_with("#"):
				continue
			var at := "%s:%d: " % [file, i + 1]
			if paint.search(line) and not file.ends_with("/look.gd"):
				bad.append(at + "цвет в коде, место ему в look.json")
			var bare := quoted.sub(line, "''", true)
			var hit := size.search(bare)
			if hit and (hit.get_string(3) == "" or number.search(hit.get_string(3))):
				bad.append(at + "размер в коде, место ему в look.json")
			hit = early.search(bare)
			if hit:
				bad.append(at + "таблица при запуске зависит от %s, порядок загрузки не обещан: только Content и Look" % hit.get_string(1))
	for kind: String in tables:
		for name: String in tables[kind]:
			if not "\"%s\"" % name in all:
				bad.append("%s «%s» никому не нужен, убрать из таблицы" % [kind, name])
	var direct := RegEx.create_from_string("Look\\.(color|px|puff|ground)\\(\"(\\w+)\"|(Sfx)\\.(?:play|at)\\(\"(\\w+)\"")
	for m: RegExMatch in direct.search_all(all):
		var kind := "cue" if m.get_string(3) else m.get_string(1)
		var name := m.get_string(4) if m.get_string(3) else m.get_string(2)
		if not tables[kind].has(name):
			bad.append("%s «%s» нет в таблице" % [kind, name])
	var cloud := RegEx.create_from_string("fx\\.puff\\([^\n]*?\"(\\w+)\"(?: if .* else \"(\\w+)\")?")
	for m: RegExMatch in cloud.search_all(all):
		for name in [m.get_string(1), m.get_string(2)]:
			if name != "" and not tables.puff.has(name):
				bad.append("облако «%s» нет в таблице" % name)
	for cue: String in Content.sounds.cues:
		if not Content.sounds.files.has(Content.sounds.cues[cue][0]):
			bad.append("случай «%s» зовёт звук, которого нет" % cue)


func _all(dir: String) -> Array:
	var out := _files(dir)
	for sub in DirAccess.get_directories_at(dir):
		out += _all(dir + "/" + sub)
	return out


func _files(dir: String) -> Array:
	return Array(DirAccess.get_files_at(dir)).filter(func(f: String) -> bool: return f.ends_with(".gd")).map(func(f: String) -> String: return dir + "/" + f)
