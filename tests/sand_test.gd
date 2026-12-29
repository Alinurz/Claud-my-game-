extends SceneTree
## Вязнут ли отдельные враги на берегу и в других местах: 4 секунды без дела вдали от своего места. -- ЗЕРНО остров ...
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var bad := 0
	for id in a.slice(1):
		var d := IslandData.open(id)
		var b := Battle.new(d, int(a[0]))
		b.waves = WaveMaker.make(6.0, int(a[0]) * 7 + 3)
		var kinds := ["sword", "spear", "archer", "cavalry", "heavy"]
		var cells := b.deploy_cells(5)
		for i in 5:
			b.add_squad(0, kinds[i], 8 if kinds[i] == "cavalry" else 14, cells[i])
		var mark := {}
		var sand := 0
		var land := 0
		var landed := 0
		while b.over == 0 and b.time < 300:
			b.tick()
			if b.step_no % 10 != 0:
				continue
			for m in b._all:
				if m.squad.team != 1 or m.aboard or m.air or m.leap >= 0.0 or m.down > 0.0:
					continue
				if not mark.has(m):
					landed += 1
					mark[m] = [m.pos, b.time, false]
				elif m.target or m.torch or m.swing >= 0.0 or m.pos.distance_to(m.home) < 1.2 or m.pos.distance_to(mark[m][0]) > 0.4:
					mark[m] = [m.pos, b.time, false]
				elif b.time - mark[m][1] > 4.0 and not mark[m][2]:
					mark[m][2] = true
					var low := d.height_at(m.pos) < 0.3
					sand += int(low)
					land += int(not low)
					if sand + land < 4:
						print("  %s %s у (%.1f, %.1f) высота %.2f, место (%.1f, %.1f), режим %d, стоит %d из %d" % [id, m.squad.cls, m.pos.x, m.pos.y, m.y, m.home.x, m.home.y, m.squad.mode, m.squad.men.size(), m.squad.full])
		print("%s: высадилось %d, увязли в песке %d, в других местах %d, перенесено %d" % [id, landed, sand, land, b.rescued])
		bad += sand + land
	quit(1 if bad else 0)
