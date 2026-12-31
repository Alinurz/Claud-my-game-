extends SceneTree
## Отпечатки вылазок: одно зерно обязано давать одну и ту же вылазку до мелочей.
## Сравнить: godot --headless --path . --script tests/print_test.gd    Часть: ... -- 0 4. Записать новые: ... -- save (только если поведение менялось нарочно)
const TEAMS := "res://tests/data/teams.json"
const PRINTS := "res://tests/data/prints.json"

func one(team: Array, s: int) -> String:
	var so := Sortie.new()
	for h: Dictionary in team:
		HeroMaker.upgrade(h)
		h.traits = [h.traits[0]]
		h.dream = ""
	so.setup(IslandData.open("shore_01"), team, s)
	var log_ := PackedStringArray()
	so.event.connect(func(k: String, p: Vector3, _w: Variant) -> void: log_.append("%.3f %s %s" % [so.time, k, p]))
	while so.result == 0 and so.time < 400.0:
		so.step(1.0 / 60.0)
	return "%s %d %.1f %d" % ["\n".join(log_).md5_text(), so.result, so.time, so.kills]

func _init() -> void:
	var teams: Array = JSON.parse_string(FileAccess.get_file_as_string(TEAMS))
	var a := OS.get_cmdline_user_args()
	if "save" in a:
		var res: Array = []
		for i in teams.size():
			res.append(one(teams[i], i))
		FileAccess.open(PRINTS, FileAccess.WRITE).store_string(JSON.stringify(res, "\t"))
		print("Отпечатки записаны: %d" % res.size())
		quit()
		return
	var part := int(a[0]) if a.size() > 1 else 0   # часть из скольких: чтобы гонять на всех ядрах
	var parts := int(a[1]) if a.size() > 1 else 1
	var was: Array = JSON.parse_string(FileAccess.get_file_as_string(PRINTS))
	var bad := 0
	var n := 0
	for i in range(part, teams.size(), parts):
		var now := one(teams[i], i)
		n += 1
		if now != was[i]:
			bad += 1
			print("FAIL вылазка %d: было %s, стало %s" % [i, was[i], now])
	print("Отпечатки: совпало %d из %d" % [n - bad, n])
	quit(1 if bad else 0)
