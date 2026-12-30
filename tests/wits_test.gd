extends SceneTree
## Самостоятельность отрядов помогает или вредит: одни и те же бои с ней и без неё.
## Без приказов игрока (стоят, где поставили) и с ботом вместо игрока. -- ОСТРОВА


func _initialize() -> void:
	var sum := {}
	if OS.has_environment("FIRM"):
		WarCouncil.FIRM = float(OS.get_environment("FIRM"))
	var base := WarCouncil.K.duplicate()
	for id: String in OS.get_cmdline_user_args():
		for seed_value in [1, 2, 3]:
			for hand: String in ["сами"]:
				for w: String in OS.get_environment("VARS").split(";") if OS.has_environment("VARS") else ["с ней", "совет"]:
					WarCouncil.K = base.duplicate()
					var r := _fight(id, seed_value, hand == "бот", w)
					var k := hand + " " + w
					if not sum.has(k):
						sum[k] = [0, 0, 0, 0, 0]
					for i in 5:
						sum[k][i] += r[i]
	for k: String in sum:
		print("%s: побед %d, своих осталось %d, отрядов %d, врагов осталось %d, домов %d" % ([k] + sum[k]))
	quit()


func _fight(id: String, seed_value: int, hand: bool, w: String) -> Array:
	var b := Battle.new(IslandData.open(id), seed_value)
	b.wits = w != "без неё"
	b.self_rule = w.begins_with("совет")
	b.moods = not "вялые" in w
	for q in w.split(" ").slice(1):
		if "=" in q:
			WarCouncil.K[q.get_slice("=", 0)] = float(q.get_slice("=", 1))
	b.waves = WaveMaker.make(3.4, seed_value)
	b.wave_timer = 5.0
	var team: Array = [["spear", "archer", "sword"], ["heavy", "archer", "archer"], ["pike", "crossbow", "sword"]][seed_value % 3]
	var cells := b.deploy_cells(4)
	for i in 3:
		b.add_squad(0, team[i], 14, cells[i], 1.15)
	var bot := BattleBot.new(b)
	while b.over == 0 and b.time < 600.0:
		b.tick()
		if hand:
			bot.think(Battle.TICK)
	return [int(b.over > 0), b.count(0), b.player_squads().size(), b.count(1), b.houses_left()]
