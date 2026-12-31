extends SceneTree
## Не застревает ли кто на вылазке: godot --headless --path . --script tests/stuck_test.gd -- ЗЕРНО ЧИСЛО
## Стоит дольше 10 секунд вдали от цели, без замысла и не в драке.


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var d := IslandData.open("shore_01")
	var bad := 0
	for n in int(a[1]):
		var sd := int(a[0]) + n
		var rng := RandomNumberGenerator.new()
		rng.seed = sd
		var team: Array = []
		for i in 5:
			team.append(HeroMaker.make(rng, 1, [] as Array[String]))
			team[i].level = 1 + n % 5
		var so := Sortie.new()
		so.setup(d, team, sd, 0.9 + 0.3 * (n % 5), "shore_01", 1 + n % 10)
		var was := {}
		while so.result == 0 and so.time < 400.0:
			so.step(1.0 / 60.0)
			for b in so.foes:
				if b.role != "":   # сидел в засаде: отсчёт заново
					was.erase(b)
			if so.steps % 600 != 0:
				continue
			for b in so.heroes + so.foes:
				if was.has(b) and not b.dead and not b.down and not b.aboard and b.board <= 0.0 and b.role == "" and b.foe and b.foe.up() and (b.team == 1) and b.pos.distance_to(b.foe.pos) > 2.6 and b.pos.distance_to(was[b]) < 0.35 and not b.style == "bow":
					bad += 1
					print("зерно %d, %.0f с: %s стоит в (%.1f, %.1f, %.1f), цель %s в (%.1f, %.1f), путь %s" % [sd, so.time, b.cls if b.team else b.hero.name, b.pos.x, b.pos.y, b.y, b.foe.cls if b.foe.team else b.foe.hero.name, b.foe.pos.x, b.foe.pos.y, b.path])
				if b.role == "":
					was[b] = b.pos
	print("Застряли: %d на %d вылазок" % [bad, int(a[1])])
	quit(1 if bad else 0)
