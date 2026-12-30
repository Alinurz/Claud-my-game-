extends SceneTree
## Как отряды сами строят оборону. -- ОСТРОВ ЗЕРНО [ПАРАМЕТР=ЧИСЛО ...]: бой по секундам, кто где и чем занят.


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for q in a.slice(2):
		WarCouncil.K[q.get_slice("=", 0)] = float(q.get_slice("=", 1))
	var seed_value := int(a[1])
	var b := Battle.new(IslandData.open(a[0]), seed_value)
	b.self_rule = true
	b.waves = WaveMaker.make(3.4, seed_value)
	b.wave_timer = 5.0
	var team: Array = [["spear", "archer", "sword"], ["heavy", "archer", "archer"], ["pike", "crossbow", "sword"]][seed_value % 3]
	var cells := b.deploy_cells(4)
	for i in 3:
		b.add_squad(0, team[i], 14, cells[i], 1.15)
	b.event.connect(func(k: String, _p: Vector3, x: Variant) -> void:
		if k == "shout":
			print("        %s: %s" % [x[0].title, x[1]])
		elif k in ["squad_lost", "broken", "house_lost", "wave", "over"]:
			print("        %s %s" % [k, x.title if x is Squad else x if x is int else ""]))
	while b.over == 0 and b.time < 600.0:
		b.tick()
		if b.step_no % 60 == 0:
			var t := "%3d с" % b.time
			for s in b.squads:
				if s.ship == null:
					t += " | %s%s %d %s%s%s%s" % ["" if s.team == 0 else "!", s.cls, s.men.size(), s.cell, "→" if s.mode == Squad.Mode.MARCH else "", "x" if s.fighting else "", " " + s.role if s.team == 0 else ""]
			print(t)
	quit()
