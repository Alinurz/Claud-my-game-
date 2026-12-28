extends SceneTree
## Марши по всем островам: отряды от каждого причала идут к домам. Никто не должен застрять.
## godot --headless --path . --script tests/march_test.gd -- ПЕРВЫЙ ПОСЛЕДНИЙ


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var total := 0
	for n in range(int(a[0]), int(a[1]) + 1):
		var id := "isle_%02d" % n if n < 100 else "new_%d" % n  # от 100 и дальше: острова, созданные на месте
		var d := IslandData.open(id)
		var bad := 0
		var slow := 0.0
		var inside := 0
		var ports: Array[Dictionary] = Battle.new(d, 1).landing_cells
		for i in range(0, ports.size(), 3):
			var b := Battle.new(d, 1)
			b.over = 1
			for k in 3:
				if i + k < ports.size():
					var s := b.add_squad(0, ["sword", "cavalry", "heavy"][k], 8 if k == 1 else 14, ports[i + k].cell)
					var h := b.houses[(i + k * 2) % b.houses.size()]
					b.go(s, h.doors[k % h.doors.size()])
			while b.time < 110.0 and (b.time < 8.0 or not b.squads.all(func(s: Squad) -> bool: return _far(d, s).is_empty())):
				b.tick()
				for s in b.squads:
					for m in s.men:
						if d.push_out(m.pos, 0.0).distance_to(m.pos) > 0.03:
							inside += 1
			slow = maxf(slow, b.time)
			for s in b.squads:
				for m: Soldier in _far(d, s):
					bad += 1
					if bad < 4:
						print("  %s %s %s высота %.2f клетка %s, шёл в %s, режим %d" % [id, s.cls, m.pos, m.y, d.cell_at(m.pos), s.cell, s.mode])
		print("%s: застряло %d, самый долгий марш %.0f с, внутри камней и стен %d шагов" % [id, bad, slow, inside])
		total += bad + inside
	quit(1 if total else 0)


func _far(d: IslandData, s: Squad) -> Array:
	return s.men.filter(func(m: Soldier) -> bool: return s.mode == Squad.Mode.MARCH or m.pos.distance_to(d.cell_center(s.cell)) > 2.0)
