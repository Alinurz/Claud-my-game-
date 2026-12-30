extends SceneTree
## Бот проходит целый поход: сложность, экономика, потери.
## godot --headless --path . --script tests/campaign_sim.gd -- ЗЕРНО [СЛОЖНОСТЬ 0-2] [СТУПЕНЬ ПОСЕЛЕНИЯ 0-3]


func _initialize() -> void:
	var c := Campaign.start(int(OS.get_cmdline_user_args()[0]), int(OS.get_cmdline_user_args()[1]) if OS.get_cmdline_user_args().size() > 1 else 1)
	var out: PackedStringArray = []
	if OS.get_cmdline_user_args().size() > 2:  # третье число: ступень всех построек поселения
		var base := {}
		for k: String in Settlement.B:
			base[k] = int(OS.get_cmdline_user_args()[2])
		c = Campaign.start(int(OS.get_cmdline_user_args()[0]), int(OS.get_cmdline_user_args()[1]), base)
	while c.finished == 0:
		var open := c.open_nodes()
		var node: Dictionary = open[0]
		for n: Dictionary in open:
			if n.reward == "recruit" and c.heroes.size() < c.limit() or n.reward != "recruit" and node.reward == "recruit" and c.heroes.size() >= c.limit():
				node = n
		for k: String in c.relics.duplicate():
			for h: Dictionary in c.heroes:
				if h.relic == "":
					c.give_relic(h, k)
					break
		while true:
			# самая дешёвая доступная ступень, поровну между отрядами
			var h: Dictionary = {}
			var way := ""
			var low := 999
			for q: Dictionary in c.heroes:
				for t: String in Roster.TRACKS:
					var cost := c.step_cost(q, t)
					if cost > 0 and cost + Roster.step(q, t) * 4 < low:
						low = cost + Roster.step(q, t) * 4
						h = q
						way = t
			if way == "" or not c.buy_plan(h, {way: 1}):
				break
		for q: Dictionary in c.heroes:
			if q.relic == "" and not c.relics.is_empty():
				c.give_relic(q, c.relics[0])
		var pick := c.heroes.duplicate()  # сильнейшие, но стрелков не больше половины
		var worth := func(h: Dictionary) -> float: return h.level * 1.3 + h.weapon + h.armor + (0.5 if h.relic != "" else 0.0) + (0.6 if h.cls in ["heavy", "spear", "sword"] else 0.0) - (3.0 if h.cls == "engineer" else 0.0)
		pick.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return worth.call(x) > worth.call(y))
		var ids: Array = []
		var bows := 0
		for h: Dictionary in pick:
			var far: bool = h.cls in ["archer", "crossbow"]
			if ids.size() < c.limit(node) and (not far or bows < c.limit(node) / 2):
				ids.append(h.id)
				bows += int(far)
		var d := IslandData.open(node.island)
		var b := Battle.new(d, c.seed_value + node.id)
		b.waves = c.waves(node)
		b.weather = node.weather
		b.supplies = c.supplies(node)
		b.wave_timer = 7.0
		b.hold = node.get("hold", 0.0)
		var team := c.team(ids)
		var cells := b.deploy_cells(team.size())
		for i in team.size():
			var t: Dictionary = team[i]
			b.add_squad_hero(t, cells[i])
		var bot := BattleBot.new(b)
		var own := OS.has_environment("OWN")  # OWN=1: приказов нет, отряды решают сами
		b.self_rule = own
		while b.over == 0 and b.time < 900:
			b.tick()
			if not own:
				bot.think(Battle.TICK)
		if b.over == 0:
			print("ЗАСТРЯЛ бой на %s, волна %d/%d" % [node.island, b.wave, b.waves.size()])
			for q: Squad in b.squads:
				print("  ", q.team, " ", q.cls, " ", q.men.size(), " клетка ", q.cell, " центр ", d.cell_at(q.center), " режим ", q.mode, " цель ", q.goal, " бой ", q.fighting, " якорь ", q.anchor, " корабль ", q.ship)
				if q.team == 1:
					for m in q.men:
						print("      ", m.pos, " y ", m.y, " клетка ", d.cell_at(m.pos), " свободна ", d.is_free(d.cell_at(m.pos)))
			for sh in b.ships:
				print("  корабль ", sh.state, " ", sh.cell, " ", sh.queue.size())
		var alive := b.player_squads().map(func(s: Squad) -> int: return s.hero.id)
		var got := c.settle(node, ids, {"result": b.over, "houses": b.houses_left(), "alive": alive})
		out.append("%d) %s сл.%.1f отр.%d итог %d дома %d/%d пал %d %.0fс м.%d" % [node.col + 1, node.island, node.diff, ids.size(), b.over, b.houses_left(), b.houses.size(), got.fallen.size(), b.time, c.coins])
	print("поход %s: %s\n  " % [OS.get_cmdline_user_args()[0], "ПОБЕДА" if c.finished > 0 else "ПОРАЖЕНИЕ"], "\n  ".join(out))
	quit()
