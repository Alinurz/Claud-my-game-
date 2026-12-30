extends SceneTree
## Регуляторы осады в крайних положениях: число врагов, скорость, сохранение, подкрепление. -- ОСТРОВ


func _initialize() -> void:
	var id: String = (OS.get_cmdline_user_args() + PackedStringArray(["isle_08"]))[0]
	var bad := 0
	for mode in 3:
		var r := Siege.fresh()
		if mode == 1:
			for k: Array in Siege.KNOBS:
				r[k[0]] = k[3]
		elif mode == 0:
			for k: Array in Siege.KNOBS:
				r[k[0]] = k[2]
		var b := Battle.new(IslandData.open(id), 5)
		b.self_rule = true
		Siege.apply(b, r)
		b.waves = WaveMaker.make(6.0, 5, 4)
		b.wave_timer = 1.0
		for i in int(r.own):
			var s := b.add_squad_hero({"cls": Siege.TEAM[i], "level": 1}, b.muster_cell())
			b.resize_squad(s, r.men)
		if b.player_squads().size() != int(r.own) or b.player_squads().any(func(s: Squad) -> bool: return s.men.size() != int(r.men)):
			bad += 1
			print("FAIL своих не столько")
		var most := 0
		var step := 0
		var saved := false
		while b.over == 0 and b.time < 90.0:
			var t := Time.get_ticks_usec()
			b.tick()
			step = maxi(step, Time.get_ticks_usec() - t)
			most = maxi(most, b.count(1))
			if b.time > 40.0 and not saved:
				saved = true
				var z := Battle.new(b.data, 5)
				BattleSave.unpack(z, BattleSave.pack(b))
				if z.count(0) != b.count(0) or z.count(1) != b.count(1):
					bad += 1
					print("FAIL сохранение")
				var ids := {}
				for s in b.squads:
					for m in s.men:
						if ids.has(m.id):
							bad += 1
							print("FAIL одинаковые номера бойцов")
						ids[m.id] = 1
				for s in b.player_squads():
					b.resize_squad(s, s.men.size() + 3)
		print("%s: волн %d, врагов сразу до %d, своих %d, итог %d, самый долгий шаг %.0f мс" % [["минимум", "максимум", "обычные"][mode], b.wave, most, b.count(0), b.over, step / 1000.0])
	print("Провалено: %d" % bad)
	quit(bad)
