extends SceneTree
## Осада с шестью отрядами и арена: кто внутри камня, кто топчется перед врагом за преградой, кто кружит, кто из стрелков идёт на врага.
## -- [ОСТРОВА] [trace]


func _initialize() -> void:
	var a := Array(OS.get_cmdline_user_args())
	var trace := "trace" in a
	if OS.has_environment("FIRM"):
		WarCouncil.FIRM = float(OS.get_environment("FIRM"))
	a.erase("trace")
	var sum := {}
	for id: String in a:
		var b: Battle
		if id.begins_with("арена"):
			b = Battle.new(IslandData.open(Arena.ISLAND), 3)
			Arena.fill(b, int(id.trim_prefix("арена")))
		else:
			b = Battle.new(IslandData.open(id), 5)
			b.self_rule = true
			b.waves = WaveMaker.make(3.5, 5, 5)
			b.wave_timer = 3.0
			var cells := b.deploy_cells(6)
			var team := ["sword", "spear", "archer", "sword", "heavy", "archer"]
			for i in mini(6, cells.size()):
				b.add_squad(0, team[i], 14, cells[i], 1.1)
		var q := {"камень": 0, "топчется": 0, "кружит": 0, "к врагу": 0, "всего": 0, "стрелки": 0, "в пути": 0, "меняют": 0}
		var past := {}
		var logs := {}
		var where := {}
		while b.over == 0 and b.time < 260.0:
			b.tick()
			if b.step_no % 20 != 0:
				continue
			for s in b.squads:
				if s.ship or s.shelter:
					continue
				var log: Array = logs.get_or_add(s.id, [])
				log.append("%s%s%s" % [s.cell, "M" if s.mode else "", " " + s.role])
				if log.size() > 8:
					log.pop_front()
				var many := 0
				if log.size() > 1 and s.team == 0 and s.mode == Squad.Mode.MARCH and s.own:
					q["в пути"] += 1
					if not String(log[-2]).begins_with("%sM" % s.cell) and String(log[-2]).contains("M"):
						q["меняют"] += 1
				var archers := s.team == 0 and s.shot > 0.0 and s.mode == Squad.Mode.MARCH and s.shaken <= 0.0
				if s.team == 0 and s.shot > 0.0:
					q["стрелки"] += 1
				if archers:
					for e in b.squads:
						if e.team == 1 and e.ship == null and e.shaken <= 0.0 and e.shot <= 0.0 and e.center.distance_to(s.center) < 6.0 and s.sample(s.gone + 1.5).distance_to(e.center) < s.center.distance_to(e.center) - 0.9 and not b._screened(s.center, e):
							q["к врагу"] += 1
							if trace:
								print("  %s %.0fс %s %s к врагу %s (%.1f), цель %s роль %s back %.1f cover %s" % [id, b.time, s.cls, s.center, e.center, e.center.distance_to(s.center), s.cell, s.role, s.back_t, s.cover_post])
							break
				for m in s.men:
					if m.air or m.down > 0.0 or m.leap >= 0.0 or m.aboard:
						continue
					q["всего"] += 1
					var why := ""
					for r: Vector3 in b.data._solid_grid.get(Vector2i(floori(m.pos.x), floori(m.pos.y)), []):
						if m.pos.distance_to(Vector2(r.x, r.y)) < r.z - 0.03:
							why = "камень"
							q["камень"] += 1
							break
					var h: Array = past.get_or_add(m, [])
					h.append([m.pos, m.walk, m.target != null and m.pos.distance_to(m.target.pos) > s.reach + 0.45])
					if h.size() > 5:
						h.pop_front()
						var way: float = (m.walk - h[0][1]) * UnitTypes.T[s.cls].size / (6.5 if s.mounted else 11.0)
						var gone := m.pos.distance_to(h[0][0])
						if s.shot <= 0.0 and h.all(func(x: Array) -> bool: return x[2]) and gone < 0.5:
							q["топчется"] += 1
							why = "топчется"
						elif way > 2.6 and gone < way * 0.2 and not s.fighting:
							q["кружит"] += 1
							why = "кружит"
							many += 1
					if why != "":
						var k := "%s %s %s%s %s" % [id, why, s.cls, " марш" if s.mode else "", b.data.cell_at(m.pos)]
						where[k] = int(where.get(k, 0)) + 1
				if trace and many > 4 and s.team == 0:
					print("  * %s %.0fс %s%d кружит %d из %d в %s, погоня %d, back %.1f: %s" % [id, b.time, s.cls, s.id, many, s.men.size(), b.data.cell_at(s.center), s.chase_id, s.back_t, " | ".join(log)])
		for k: String in q:
			sum[k] = int(sum.get(k, 0)) + int(q[k])
		if trace:
			var top := where.keys()
			top.sort_custom(func(x: String, y: String) -> bool: return where[x] > where[y])
			for k: String in top.slice(0, 7):
				print("  ", k, ": ", where[k], " с")
	print("передумали на ходу %d раз за %d с пути; " % [sum["меняют"], sum["в пути"]])
	print("в камне %.2f%%, топчутся %.2f%%, кружат %.2f%%; стрелки к врагу %.2f%%; бойцо-секунд %d" % [100.0 * sum["камень"] / sum["всего"], 100.0 * sum["топчется"] / sum["всего"], 100.0 * sum["кружит"] / sum["всего"], 100.0 * sum["к врагу"] / sum["стрелки"], sum["всего"]])
	quit()
