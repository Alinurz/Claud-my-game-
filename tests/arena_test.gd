extends SceneTree
## Арена: каждый бой по нескольку раз. LINES=1 сравнивает со строем без линий, SEEDS сколько раз. -- [НОМЕРА БОЁВ]
## Меряет: победы, сколько своих уцелело, длительность, долю дерущихся, сколько врагов насели на одного, цену шага.


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for x: Variant in (Array(a) if not a.is_empty() else range(Arena.LIST.size())):
		var n := int(x)
		for smart in ([false, true] if OS.get_environment("LINES") == "1" else [true]):
			var win := 0
			var left := 0
			var foes := 0
			var sec := 0.0
			var busy := 0.0
			var seeds := maxi(3, OS.get_environment("SEEDS").to_int())
			var cost := 0.0
			var peak := 0
			for seed_value in seeds:
				var b := Battle.new(IslandData.open(Arena.ISLAND), seed_value + 1)
				Arena.fill(b, n)
				b.lines = smart
				var best := 0.0
				while b.over == 0 and b.time < 180.0:
					var t0 := Time.get_ticks_usec()
					b.tick()
					var took := Time.get_ticks_usec() - t0
					cost = maxf(cost, took / 1000.0)
					if b.step_no % 10 == 0:
						var all := 0
						var hot := 0
						for s in b.squads:
							for m in s.men:
								all += 1
								hot += int(m.target != null and m.squad.shot <= 0.0 and m.pos.distance_to(m.target.pos) < m.squad.reach + 0.3)
								peak = maxi(peak, m.eyes)
						best = maxf(best, float(hot) / maxi(all, 1))
				win += int(b.over > 0)
				left += b.count(0)
				foes += b.count(1)
				sec += b.time / seeds
				busy += best / seeds
			print("%-30s %s: побед %d из %d, своих %d, врагов %d, %3.0f с, вплотную дерутся разом до %2.0f%%, на одного до %d, худший шаг %.0f мс" % [Arena.LIST[n][0], "новые " if smart else "без линий", win, seeds, left, foes, sec, busy * 100, peak, cost])
	quit()
