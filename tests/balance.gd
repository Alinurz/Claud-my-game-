extends SceneTree
## Прогон баланса ботом: godot --headless --path . --script tests/balance.gd -- СЛОЖНОСТЬ [боёв] [отрядов] [уровень]

const ARMY := ["sword", "archer", "spear", "sword", "heavy", "archer", "berserk", "crossbow"]


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var diff := float(a[0])
	var games := int(a[1]) if a.size() > 1 else 6
	var squads := int(a[2]) if a.size() > 2 else 4
	var level := int(a[3]) if a.size() > 3 else 0
	var wins := 0
	var houses := 0.0
	var lost := 0.0
	var men := 0.0
	var sec := 0.0
	var foes := 0.0
	for g in games:
		var f := "res://assets/maps/isle_%02d.json" % (g % 28 + 1)
		var d := IslandData.load_file(f)
		var b := Battle.new(d, g + 1)
		b.waves = WaveMaker.make(diff, g + 10)
		var spots := b.deploy_cells(squads)
		var full := 0
		for i in squads:
			var n := UnitTypes.squad_size(ARMY[i], level)
			b.add_squad(0, ARMY[i], n, spots[i], UnitTypes.LEVEL_POWER[level])
			full += n
		var bot := BattleBot.new(b)
		while b.over == 0 and b.time < 700.0:
			b.tick()
			bot.think(Battle.TICK)
		wins += 1 if b.over == 1 else 0
		houses += float(b.houses_left()) / b.houses.size()
		lost += squads - b.player_squads().size()
		men += 1.0 - float(b.count(0)) / full
		sec += b.time
		foes += b.kills
		if b.time >= 700.0:
			print("  затянулся бой на ", d.id, " врагов ", b.count(1), " ", b.squads.filter(func(s: Squad) -> bool: return s.team == 1).map(func(s: Squad) -> Array: return [s.cls, s.men.size(), s.mode, s.center, s.cell, s.goal != null, s.fighting]))
	print("сложность %4.1f, отрядов %d ур.%d: побед %d/%d, домов цело %.0f%%, потеряно отрядов %.1f, потери бойцов %.0f%%, врагов %.0f, время %.0f с" % [diff, squads, level + 1, wins, games, houses / games * 100, lost / games, men / games * 100, foes / games, sec / games])
	quit()
