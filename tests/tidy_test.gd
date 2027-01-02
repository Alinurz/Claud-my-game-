extends SceneTree
## Чтобы мусор не копился: в коде, таблицах и документах нет того, чем никто не пользуется.
## Функции, переменные и события без дела; числа в таблицах, которых не читает код; проверки, которых нет в tools/check.sh; команды в документах без файла.
## godot --headless --path . --script tests/tidy_test.gd

## Ждёт своей версии или нужно только проверкам. Причина обязательна, лишняя строка здесь тоже ошибка.
const KEEP := {
	"ritual": "Зал воспоминаний, версия «Память» (docs/CONCEPT_REVIEW.md); опыт life_sim.gd",
	"mound": "подъёмы острова, props_test.gd",
	"problems": "ошибки в таблицах, arch_test.gd",
	"replay": "повтор вылазки из рассказа игрока, replay.gd",
	"scheme": "замысел врага, flex_test.gd и replay.gd",
}
const TABLES := ["mind", "combat", "sight", "quest", "foes", "trades", "economy"]   ## таблицы с настройками: каждое имя в них должен читать код
const THINGS := ["combat.tools", "combat.finds", "combat.moves", "foes", "trades"]   ## здесь имена вещей, а не настроек: их находят перебором
const DOCS := ["CLAUDE.md", "docs/MAP.md", "docs/LANDS.md", "docs/ENVIRONMENT.md"]   ## живые документы; остальные рассказывают и о прошлом

var bad: Array[String] = []
var kept := {}


func _init() -> void:
	var code := ""
	var files := _all("res://scripts", ".gd")
	var view := ""
	for f in files:
		var text := _bare(FileAccess.get_file_as_string(f))
		code += text
		if "/view/" in f:
			view += text
	var words := {}   # слово -> сколько раз встречается
	for m: RegExMatch in RegEx.create_from_string("\\w+").search_all(code):
		words[m.get_string()] = int(words.get(m.get_string(), 0)) + 1
	var scenes := ""
	for f in _all("res://scenes", ".tscn") + ["res://project.godot"]:
		scenes += FileAccess.get_file_as_string(f)
	var named := RegEx.create_from_string("(?m)^(?:static )?(?:func|var|const|signal) (\\w+)")
	for f in files:
		for m: RegExMatch in named.search_all(FileAccess.get_file_as_string(f)):
			var n := m.get_string(1)
			if words.get(n, 0) < 2 and not ClassDB.class_has_method("Control", n, false) and not n in scenes and not _engine(n) and not _kept(n):
				bad.append("%s: %s никто не зовёт" % [f, n])
	for m: RegExMatch in RegEx.create_from_string("event\\.emit\\(\"(\\w+)\"[,)]").search_all(code):
		if not "\"%s\"" % m.get_string(1) in view and not _kept(m.get_string(1)):
			bad.append("событие %s никто не слушает" % m.get_string(1))
	for t: String in TABLES:
		_keys(Content._read(t), t, words)
	var calls := code + JSON.stringify(Content.combat.arms) + JSON.stringify(Content.combat.tie)
	for m: Dictionary in Content.combat.moves.values():
		calls += "\"%s\"" % m.get("next", "")
	for t: Dictionary in Content.combat.tools.values():
		calls += "\"%s\"" % t.get("throw", "")
	for m: String in Content.combat.moves:
		if not "\"%s\"" % m in calls:
			bad.append("удар %s никто не наносит" % m)
	for n: String in KEEP:
		if not kept.has(n):
			bad.append("%s уже не исключение, убрать из KEEP" % n)
	_files()
	for b in bad:
		print("FAIL ", b)
	print("Лишнего в проекте: %d" % bad.size())
	quit(1 if bad.size() else 0)


func _kept(n: String) -> bool:
	kept[n] = true
	return KEEP.has(n)


## Такие функции зовёт сам движок.
func _engine(n: String) -> bool:
	return n in ["_init", "_ready", "_process", "_physics_process", "_input", "_unhandled_input", "_unhandled_key_input", "_gui_input", "_draw", "_notification", "_enter_tree", "_exit_tree"]


func _bare(text: String) -> String:
	var out := PackedStringArray()
	for line in text.split("\n"):
		out.append("" if line.strip_edges().begins_with("#") else line.get_slice(" #", 0))
	return "\n".join(out) + "\n"


func _keys(d: Dictionary, path: String, words: Dictionary) -> void:
	for k: String in d:
		if not words.has(k) and path not in THINGS and not Content.combat.moves.has(k):
			bad.append("%s.%s: код этого не читает" % [path, k])
		if d[k] is Dictionary:
			_keys(d[k], path + "." + k, words)


func _files() -> void:
	var check := FileAccess.get_file_as_string("res://tools/check.sh")
	for f in DirAccess.get_files_at("res://tests"):
		if f.ends_with("_test.gd") and not f in check:
			bad.append("tests/%s нет в tools/check.sh" % f)
	var told := ""
	for d: String in DOCS:
		var text := FileAccess.get_file_as_string("res://" + d)
		told += text
		for m: RegExMatch in RegEx.create_from_string("\\b(\\w+\\.(?:gd|sh|py))\\b").search_all(text):
			if not _there(m.get_string(1)):
				bad.append("%s: нет файла %s" % [d, m.get_string(1)])
	for f in DirAccess.get_files_at("res://tests"):
		if f.ends_with(".gd") and not f in told:
			bad.append("tests/%s не описан в документах" % f)


var _names := {}

func _there(n: String) -> bool:
	if _names.is_empty():
		for d: String in ["res://scripts", "res://tests", "res://tools"]:
			for e: String in [".gd", ".sh", ".py"]:
				for f in _all(d, e):
					_names[f.get_file()] = true
	return _names.has(n)


func _all(dir: String, end: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(end):
			out.append(dir + "/" + f)
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_all(dir + "/" + sub, end))
	return out
