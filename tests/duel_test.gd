extends SceneTree
## Равные ли противники при равном умении: godot --headless --path . --script tests/duel_test.gd [-- show]
## Один на один на ровной площадке. Свой и враг с одинаковым оружием и уровнем должны побеждать примерно поровну,
## а мастер должен бить новичка. show печатает все пары.
const N := 32
const PAIRS := [["militia", "e_grunt"], ["militia", "e_shield"], ["thief", "e_runner"]]
var bad := 0


func _init() -> void:
	var d := IslandData.open(Trial.ISLE)
	var show := "show" in OS.get_cmdline_user_args()
	for p: Array in PAIRS:
		for lv: Array in [[1, 1], [6, 6], [12, 12], [6, 12], [12, 1]]:
			var won := 0
			var sec := 0.0
			for n in N:
				var so := _fight(d, p[0], lv[0], p[1], lv[1], 100 + n)
				won += 1 if so.foes.all(func(f: Body) -> bool: return f.dead) else 0
				sec += so.time / N
			var part := float(won) / N
			if show:
				print("%s %d против %s %d: побед %.0f%%, бой %.0f с" % [p[0], lv[0], p[1], lv[1], part * 100, sec])
			if lv[0] == lv[1]:
				_ok(part > 0.2 and part < 0.88, "%s и %s на %d уровне равны" % [p[0], p[1], lv[0]])
			elif lv[0] > lv[1]:
				_ok(part > 0.8, "мастер %s бьёт новичка %s" % [p[0], p[1]])
			else:
				_ok(part < 0.5, "мастер %s сильнее бывалого %s" % [p[1], p[0]])
	print("Провалено %d" % bad)
	quit(1 if bad else 0)


func _fight(d: IslandData, mine: String, a: int, his: String, b: int, sd: int) -> Sortie:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var h := HeroMaker.make(rng, 1, [] as Array[String], mine)
	h.level = a
	HeroRules.now = HeroRules.clean({"them": {his: 1}})
	var so := Sortie.new()
	so.setup(d, [h], sd, 1.0, Trial.ISLE, b)
	while so.result == 0 and so.time < 90.0:
		so.step(1.0 / 60.0)
	return so


func _ok(yes: bool, what: String) -> void:
	if not yes:
		bad += 1
		print("FAIL ", what)
