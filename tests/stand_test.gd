extends SceneTree
## Отряды всех видов ставят на каждую клетку острова: никто не в стене и не топчется.
## godot --headless --path . --script tests/stand_test.gd -- острова через пробел
func _initialize() -> void:
	var bad := 0
	for id in OS.get_cmdline_user_args():
		var d := IslandData.open(id)
		var b := Battle.new(d, 1)
		b.over = 1
		var cells: Array[Vector2i] = []
		for r in d.rows:
			for c in d.cols:
				if d.is_free(Vector2i(c, r)):
					cells.append(Vector2i(c, r))
		var wall := 0
		var far := 0
		var shake := 0
		var men := 0
		var kinds := ["sword", "cavalry", "heavy", "spear"]
		for at in range(0, cells.size(), 8):
			var kind: String = kinds[at / 8 % 4]
			var b2 := Battle.new(d, 1)
			b2.over = 1
			for k in 8:
				if at + k < cells.size():
					b2.station(b2.add_squad(0, kind, 12 if kind == "cavalry" else 20, cells[at + k]), cells[at + k])
			for i in 100:
				b2.tick()
			var was := {}
			for s in b2.squads:
				for m in s.men:
					was[m] = m.pos
			var trip := {}
			for i in 40:
				b2.tick()
				for m: Soldier in was:
					trip[m] = float(trip.get(m, 0.0)) + m.pos.distance_to(m.prev)
			for s in b2.squads:
				for m in s.men:
					men += 1
					if not d.can_stand(m.pos, m.y):
						wall += 1
					if m.pos.distance_to(d.cell_center(s.cell)) > 2.4 or absf(m.y - maxf(d.height_at(d.cell_center(s.cell)), 0.3)) > 1.0:
						far += 1
						print("  далеко %s %s клетка %s у %s y %.2f, клетка %.2f" % [id, kind, s.cell, m.pos, m.y, d.height_at(d.cell_center(s.cell))])
					if trip[m] > 0.25:
						shake += 1
						if shake <= 2:
							print("  %s %s %s у %s прошёл %.2f дом %s" % [id, kind, s.cell, m.pos, trip[m], m.home])
		print("%s: бойцов %d, в стене %d, не на месте %d, топчутся %d" % [id, men, wall, far, shake])
		bad += wall + far + shake
	print("ошибок ", bad)
	quit(1 if bad else 0)
