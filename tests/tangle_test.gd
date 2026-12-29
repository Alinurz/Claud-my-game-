extends SceneTree
## Застревают ли свои среди рогаток, вышек и камушков: отряды ходят туда и обратно. -- острова
func _initialize() -> void:
	var bad := 0
	for id in OS.get_cmdline_user_args():
		var d := IslandData.open(id)
		var b := Battle.new(d, 5)
		b.over = 1
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var cells: Array[Vector2i] = []
		for r in d.rows:
			for c in d.cols:
				if d.is_free(Vector2i(c, r)):
					cells.append(Vector2i(c, r))
		for i in 14:
			b._raise(["barricade", "barricade", "tower"][i % 3], cells[rng.randi() % cells.size()], rng.randf() * TAU, 1.0)
		var kinds := ["sword", "spear", "archer", "berserk", "heavy", "cavalry"]
		for k: String in kinds:
			b.station(b.add_squad(0, k, 8 if k == "cavalry" else 14, cells[rng.randi() % cells.size()]), cells[rng.randi() % cells.size()])
		var held := 0
		var steps := 0
		var run := {}
		var away := 0
		for trip in 6:
			for s in b.squads:
				b.order(s, cells[rng.randi() % cells.size()])
			for i in 1100:
				b.tick()
				for m in b._all:
					steps += 1
					if m.pos.distance_to(m.home) > 0.45 and m.pos.distance_to(m.prev) < 0.012 and (m.squad.mode == Squad.Mode.HOLD or m.prog < m.squad.gone - 2.5):
						run[m] = int(run.get(m, 0)) + 1
						if run[m] == 30:
							held += 1
					else:
						run.erase(m)
			for s in b.squads:
				if s.mode == Squad.Mode.HOLD:
					for m in s.men:
						if m.pos.distance_to(m.home) > 0.5:
							away += 1
		print("%s: стояли на месте дольше 1,5 с: %d, не дошли до места %d, перенесено %d" % [id, held, away, b.rescued])
		bad += b.rescued + away
	quit(1 if bad else 0)
