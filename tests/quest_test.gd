extends SceneTree
## Задание острова ботом, без знаков игрока: godot --headless --path . --script tests/quest_test.gd -- СКОЛЬКО [from=ЗЕРНО] [level=СТУПЕНЬ] [grow=УРОВЕНЬ] [isle=ОСТРОВ] [trace]
## Задание проходимо, никто не застревает, после «Уйти к лодке» все уплывают.
const LONGEST := 600.0


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var o := {"from": "0", "level": "1", "grow": "1", "isle": "falls_s"}
	for x in a:
		if "=" in x:
			o[x.get_slice("=", 0)] = x.get_slice("=", 1)
	var n := int(a[0]) if a.size() > 0 else 6
	var lvl := int(o.level)
	var eco := Content.economy
	var data := IslandData.open(Content.map_of(o.isle))
	var sum := {"won": 0, "alive": 0, "time": 0.0, "stuck": 0, "endless": 0}
	for s in range(int(o.from), int(o.from) + n):
		var so := Sortie.new()
		so.setup(data, _team(s, int(o.grow)), s, float(eco.foe_first) + float(eco.foe_per_level) * (lvl - 1), o.isle, lvl)
		if "trace" in a:
			so.said.connect(func(_w: Body, _m: String, g: String) -> void: print("%5.1f %s" % [so.time, g]))
			so.event.connect(func(k: String, p: Vector3, _w: Variant) -> void:
				if k in ["down", "death", "raise", "boat", "aboard", "tide", "spring", "ruined"]: print("%5.1f [%s] %s шаг %s %.2f, ущерб %.2f" % [so.time, k, p, Quest.step(so).do, Quest.share(so), so.quest.harm]))
		var marks := _play(so, "trace" in a, sum)
		sum.won += 1 if so.won() else 0
		sum.alive += so.heroes.filter(func(b: Body) -> bool: return b.aboard).size()
		sum.time += so.time
		print("%d: %s за %d с (шаги %s), вернулось %d из 5, врагов убито %d, дорога %d, ущерб %.2f" % [s, "сделано" if so.won() else "не сделано", so.time, marks, so.heroes.filter(func(b: Body) -> bool: return b.aboard).size(), so.kills, so.quest.way, so.quest.harm])
	var quit_ := _leave(data, o.isle)
	print("ИТОГО: сделано %d из %d, возвращается %.1f из 5, в среднем %d с, стояний %d, бесконечных %d, уход: %s" % [sum.won, n, float(sum.alive) / n, sum.time / n, sum.stuck, sum.endless, quit_])
	quit(1 if sum.endless or sum.stuck or quit_ != "все уплыли" or sum.won * 2 < n else 0)


func _team(s: int, grow: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = s * 77 + 3
	var team: Array = []
	var taken: Array[String] = []
	for i in 5:
		team.append(HeroMaker.make(rng, 2 if i == 0 else 1, taken))
		taken.append(team[-1].name)
		team[-1].level = grow
	return team


## Играет до конца. Стоянием считается три проверки подряд (по 6 секунд) без движения вдали от своей цели, не в драке и не за делом.
func _play(so: Sortie, loud: bool, sum: Dictionary) -> Array:
	var was := {}
	var lost := {}                ## сколько раз подряд уже стоял
	var marks: Array = []
	var now := 0
	while so.result == 0 and so.time < LONGEST:
		so.step(1.0 / 60.0)
		if int(so.quest.n) != now:
			now = so.quest.n
			marks.append(int(so.time))
		if so.steps % 360 != 0:
			continue
		for b: Body in so.heroes + so.foes:
			if was.has(b) and b.up() and not b.aboard and b.board <= 0.0 and b.role == "" and b.pos.distance_to(was[b]) < 0.3:
				var far: bool = b.goal != Vector2.INF and b.pos.distance_to(b.goal) > 1.2 and b.act != "work" if b.team == 0 and b.foe == null else b.team == 1 and b.foe != null and b.foe.up() and b.pos.distance_to(b.foe.pos) > 2.6 and b.style != "bow"
				if far and int(lost.get(b, 0)) >= 2:   # и два прошлых раза тоже
					sum.stuck += 1
					print("  %.0f с: %s стоит в %s, хочет %s, цель %s" % [so.time, b.cls if b.team else b.hero.name, b.pos, b.wish, b.foe.pos if b.foe else b.goal])
				if far:
					lost[b] = int(lost.get(b, 0)) + 1
				else:
					lost.erase(b)
			else:
				lost.erase(b)
			was[b] = b.pos if b.role == "" else Vector2.INF
	if so.result == 0:
		sum.endless += 1
		if loud:
			for b in so.heroes:
				print("  ", b.hero.name, b.pos, b.wish, " ", b.plan, " сбор ", so.camp)
	return marks


## Игрок передумал: пятёрка возвращается к лодке, остров не спасён.
func _leave(data: IslandData, isle: String) -> String:
	var so := Sortie.new()
	so.setup(data, _team(1, 1), 1, 0.4, isle, 1)
	while so.time < 4.0:
		so.step(1.0 / 60.0)
	so.home()
	while so.result == 0 and so.time < LONGEST:
		so.step(1.0 / 60.0)
	var twin := Report.replay({"start": so.start, "tape": so.tape, "steps": so.steps}, data)
	if twin.kills != so.kills or twin.result != so.result or twin.heroes[0].pos != so.heroes[0].pos:
		return "повтор разошёлся"
	return "все уплыли" if so.result > 0 and not so.won() and so.heroes.all(func(b: Body) -> bool: return b.aboard) else "не вышло, итог %d" % so.result
