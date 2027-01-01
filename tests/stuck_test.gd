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
				var idle: bool = b.role == "" and b.act == "" and b.lying <= 0.0 and b.style != "bow" and b.foe != null and b.foe.up() and b.pos.distance_to(b.foe.pos) > 2.6
				if not idle or not was.has(b) or b.pos.distance_to(was[b][0]) > 0.35:   # дерётся, ждёт по замыслу или идёт: отсчёт заново
					was[b] = [b.pos, so.time]
				elif so.time - was[b][1] > 10.0:
					bad += 1
					print("зерно %d, %.0f с: %s стоит в (%.1f, %.1f, %.1f), цель %s в (%.1f, %.1f), путь %s" % [sd, so.time, b.cls, b.pos.x, b.pos.y, b.y, b.foe.hero.name, b.foe.pos.x, b.foe.pos.y, b.path])
					was[b] = [b.pos, so.time]
	print("Застряли: %d на %d вылазок" % [bad, int(a[1])])
	quit(1 if bad else 0)
