extends SceneTree
## Бот принимает последнее вторжение отрядами с заданной прокачкой.
## godot --headless --path . --script tests/invasion_sim.gd -- ПРОКАЧКА(0-3) [СЛОЖНОСТЬ 0-2] [ЗЕРНО]


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var up := int(a[0])
	var c := Campaign.start(int(a[2]) if a.size() > 2 else 1, int(a[1]) if a.size() > 1 else 1)
	c.heroes.clear()
	var r := RandomNumberGenerator.new()
	for cls: String in ["sword", "spear", "archer", "heavy", "crossbow", "spear", "berserk", "cavalry"]:
		var h := c.recruit(cls, r)
		for t: String in Roster.TRACKS:
			h[t] = up
	var node: Dictionary = c.nodes[-1]
	var d := IslandData.open(node.island)
	var b := Battle.new(d, c.seed_value)
	b.waves = c.waves(node)
	b.supplies = c.supplies(node)
	b.wave_timer = 7.0
	var team := c.team(c.heroes.map(func(h: Dictionary) -> int: return h.id))
	var cells := b.deploy_cells(8)
	for i in 8:
		b.add_squad_hero(team[i], cells[i])
	var bot := BattleBot.new(b)
	var crowd := 0
	var slowest := 0
	while b.over == 0 and b.time < 1200.0:
		var t := Time.get_ticks_usec()
		b.tick()
		slowest = maxi(slowest, Time.get_ticks_usec() - t)
		bot.think(Battle.TICK)
		crowd = maxi(crowd, b.count(0) + b.count(1))
	print("прокачка %d, %s, сила %.1f: итог %d на волне %d, %.0f с, домов %d, отрядов %d, повержено %d, больше всего воинов разом %d, худший шаг %.1f мс" % [up, Campaign.HARD[c.hard][0], node.diff, b.over, b.wave, b.time, b.houses_left(), b.player_squads().size(), b.kills, crowd, slowest / 1000.0])
	quit()
