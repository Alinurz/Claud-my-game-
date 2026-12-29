extends SceneTree
## Сколько времени отряды врага топчутся без дела: не дерутся, не жгут и не идут. -- ЗЕРНО остров остров ...
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for id in a.slice(1):
		var d := IslandData.open(id)
		var b := Battle.new(d, int(a[0]))
		b.waves = WaveMaker.make(4.5, int(a[0]) * 7 + 3)
		var kinds := ["sword", "spear", "archer", "heavy", "archer"]
		var cells := b.deploy_cells(5)
		for i in 5:
			b.add_squad(0, kinds[i], 14, cells[i])
		var total := 0.0
		var idle := 0.0
		var worst := 0.0
		var mark := {}
		while b.over == 0 and b.time < 420:
			b.tick()
			if b.step_no % 10 == 0:
				for s in b.squads:
					if s.team != 1 or s.ship != null or s.men.is_empty() or s.men[0].aboard:
						continue
					total += 0.5
					var busy := s.fighting or s.shaken > 0.0 or s.men.any(func(m: Soldier) -> bool: return m.torch or m.swing >= 0.0)
					if busy or not mark.has(s) or s.center.distance_to(mark[s][0]) > 1.0:
						mark[s] = [s.center, b.time]
					else:
						var t: float = b.time - mark[s][1]
						if t > 3.0:
							idle += 0.5
							worst = maxf(worst, t)
		print("%s: бой %.0f с, итог %d, дома %d/%d, врагов на берегу %.0f отрядо-секунд, без дела %.0f%%, дольше всего %.0f с" % [id, b.time, b.over, b.houses_left(), b.houses.size(), total, 100.0 * idle / maxf(total, 1.0), worst])
	quit()
