extends SceneTree
## Ум героев: меняют ли черты поведение, слушают ли Голос, точно ли продолжается сохранённая вылазка.
## godot --headless --path . --script tests/mind_test.gd -- [heed | save | fear | care]
var bad := 0

func check(ok: bool, what: String) -> void:
	print(("ok " if ok else "FAIL ") + what)
	bad += 0 if ok else 1

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	for part: String in ["heed", "save", "fear", "care"]:
		if a.is_empty() or part in a:
			call("_" + part)
	quit(1 if bad else 0)

func _team(s: int, traits: Array = [], mind := {}) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = s * 77 + 3
	var team: Array = []
	var taken: Array[String] = []
	for i in 5:
		var h := HeroMaker.make(rng, 1, taken)
		taken.append(h.name)
		if not traits.is_empty():
			h.traits = traits
			h.known = traits.duplicate()
			h.dream = "home"
		if not mind.is_empty():
			h.mind = {"m": mind}
		team.append(h)
	return team

func _start(s: int, team: Array) -> Sortie:
	var so := Sortie.new()
	so.setup(IslandData.open("shore_01"), team, s)
	return so

## Слышат ли Голос: новичок почти всегда, недоверие и страх меняют шанс, повтор помогает.
func _heed() -> void:
	var sum := 0.0
	var low := 1.0
	for s in 40:
		var so := _start(s, _team(s))
		for b in so.heroes:
			var p: float = Mind.heed(so, b, "go", b.pos).p
			sum += p
			low = minf(low, p)
	check(sum / 200.0 > 0.86, "новички слушают почти всегда: в среднем %.0f%%, худший %.0f%%" % [sum / 2.0, low * 100.0])
	var pick := func(tr: Array, mind: Dictionary, kind: String) -> float:
		var so := _start(1, _team(1, tr, mind))
		var b := so.heroes[0]
		var foe := Body.new()
		foe.cls = "e_brute"
		foe.pos = b.pos + Vector2(2, 0)
		return Mind.heed(so, b, kind, b.pos, foe if kind == "kill" else null).p
	check(pick.call(["calm", "kind"], {"trust": 0.9}, "go") > pick.call(["calm", "kind"], {"trust": 0.1}, "go") + 0.2, "доверие заметно меняет послушание")
	check(pick.call(["calm", "kind"], {"trust": 0.1, "fear": 0.9}, "go") > pick.call(["calm", "kind"], {"trust": 0.1, "fear": 0.0}, "go") + 0.1, "страх заставляет слушаться и без доверия")
	check(pick.call(["strict", "calm"], {"trust": 0.3}, "go") > pick.call(["hot", "loner"], {"trust": 0.3}, "go") + 0.2, "дисциплинированный слушает чаще вспыльчивого одиночки")
	check(pick.call(["coward", "selfish"], {}, "kill") < pick.call(["brave", "loyal"], {}, "kill") - 0.25, "на громилу труса послать труднее")
	var so := _start(2, _team(2, ["hot", "loner"], {"trust": 0.1, "fear": 0.0}))
	var no := 0
	for i in 200:
		var b := so.heroes[i % 5]
		b.last_sign = ""
		if so.sign_to([b], "go", b.pos).is_empty():
			no += 1
	var again := 0
	for i in 200:
		var b := so.heroes[i % 5]
		b.last_sign = "go"
		b.sign_t = so.time
		if so.sign_to([b], "go", b.pos).is_empty():
			again += 1
	check(no > 60 and again < no * 0.5, "упрямые отказывают (%d из 200), на повтор реже (%d)" % [no, again])

## Вылазка, прерванная на любой секунде, продолжается точно так же.
func _save() -> void:
	for s: int in [1, 4]:
		var logs: Array = []
		for cut: float in [0.0, 37.3, 121.0, 233.7]:
			var so := _start(s, _team(s))
			var out := PackedStringArray()
			var hear := func(k: String, p: Vector3, _w: Variant) -> void: out.append("%s %s" % [k, p])
			so.event.connect(hear)
			while so.result == 0 and so.time < 400.0:
				if cut > 0.0 and so.time >= cut:
					cut = 0.0
					SortieSave.path = "user://test_sortie.dat"
					SortieSave.write(so, "shore_01")
					so = _start(99, _team(99))
					SortieSave.unpack(so, SortieSave.read())
					SortieSave.clear()
					so.event.connect(hear)
				so.step(1.0 / 60.0)
			logs.append("\n".join(out).md5_text())
		check(logs.all(func(l: String) -> bool: return l == logs[0]), "зерно %d: прервали трижды, продолжение совпало %s" % [s, logs.map(func(l: String) -> String: return l.left(6))])

func _runs(traits: Array, n: int) -> Dictionary:
	var sum := {"fled": 0, "saved": 0, "rest": 0, "save": 0, "steps": 0}
	for s in n:
		var so := _start(s, _team(s, traits))
		while so.result == 0 and so.time < 400.0:
			so.step(1.0 / 60.0)
			if Engine.get_process_frames() >= 0 and fmod(so.time, 0.5) < 0.0167:
				for b in so.heroes:
					if b.up():
						sum.steps += 1
						for k: String in ["rest", "save"]:
							sum[k] += 1 if b.wish == k else 0
		for d in so.deeds:
			if sum.has(d.kind):
				sum[d.kind] += 1
	return sum

func _fear() -> void:
	var a := _runs(["coward", "selfish"], 6)
	var b := _runs(["brave", "cocky"], 6)
	check(a.fled > b.fled + 3, "трусы бегут (%d), смельчаки нет (%d)" % [a.fled, b.fled])
	check(float(a.rest) / a.steps > 2.0 * b.rest / b.steps, "трусы чаще отходят: %.1f%% против %.1f%% времени" % [100.0 * a.rest / a.steps, 100.0 * b.rest / b.steps])

func _care() -> void:
	var a := _runs(["kind", "loyal"], 6)
	var b := _runs(["selfish", "greedy"], 6)
	check(a.saved > b.saved * 1.5, "добрые вытащили %d раненых, эгоисты %d" % [a.saved, b.saved])
