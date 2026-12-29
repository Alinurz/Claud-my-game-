extends SceneTree
## Жмутся ли бойцы к обрывам и не тонут ли в скале. -- ЗЕРНО остров остров ... [trace]
## Отряды игрока стоят наверху у подъёмов: враг видит их снизу, но дойти может только по лестнице.
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var bad := false
	for id in a.slice(1):
		if id == "trace":
			continue
		var d := IslandData.open(id)
		var b := Battle.new(d, int(a[0]))
		b.waves = WaveMaker.make(4.5, int(a[0]) * 7 + 3)
		var kinds := ["spear", "archer", "sword", "spear", "archer", "sword"]
		var used := {}
		for l: Dictionary in d.links:
			if not kinds.is_empty() and not used.has(l.high) and d.is_free(l.high):
				used[l.high] = true
				b.add_squad(0, kinds.pop_front(), 14, l.high)
		var steps := [0, 0]
		var why := {}
		var sunk := [0, 0]
		var run := {}
		var long := 0
		var shown := 0
		while b.over == 0 and b.time < 300:
			b.tick()
			for s in b.squads:
				if s.ship != null or s.shelter != null:
					continue
				for m in s.men:
					if m.aboard or m.air or m.leap >= 0.0 or m.down > 0.0:
						continue
					steps[s.team] += 1
					if d.height_at(m.pos) - m.y > 0.3 and d.nav(m.pos) < 10 and m.y < d._deck(m.pos) - 0.6:
						sunk[s.team] += 1
					var to := (m.target.pos if m.target else m.home) - m.pos
					if m.target == null and s.goal and s.mode == Squad.Mode.HOLD:
						to = s.goal.pos - m.pos
					var push := to.length() > 0.45 and m.swing < 0.0 and not m.torch and m.pos.distance_to(m.prev) < 0.018 and d.nav(m.pos + to.normalized() * 0.4) == 0
					if push and s.shot <= 0.0 or push and m.target == null:
						var k := "%s %s%s%s%s" % ["враг" if s.team else "свой", "марш" if s.mode == Squad.Mode.MARCH else "стоит", " цель" if m.target else "", " дом" if s.goal else "", " отстал" if s.mode == Squad.Mode.HOLD and m.prog < s.total_len() - 0.3 else ""]
						why[k] = int(why.get(k, 0)) + 1
						run[m] = int(run.get(m, 0)) + 1
						if run[m] == 30:
							long += 1
							if "trace" in a and shown < 12:
								shown += 1
								print("  %.0f с %s %s у %s y %.2f к %s, цель %s, путь %.1f из %.1f, prog %.1f, путь %s" % [b.time, k, s.cls, m.pos, m.y, m.pos + to, m.target.squad.cls if m.target else "-", s.gone, s.total_len(), m.prog, s.path])
					else:
						run.erase(m)
		var n := 0
		for k: String in why:
			n += why[k]
		print("%s: упираются %.2f%% времени, дольше 1,5 с: %d раз, в скале свои %.2f%% враги %.2f%%, перенесено %d, %s" % [id, 100.0 * n / maxf(steps[0] + steps[1], 1.0), long, 100.0 * sunk[0] / maxf(steps[0], 1.0), 100.0 * sunk[1] / maxf(steps[1], 1.0), b.rescued, why])
	quit()
