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
			r.mine = {"berserk": 2, "cavalry": 2, "engineer": 2, "veteran": 2}
		elif mode == 0:
			for k: Array in Siege.KNOBS:
				r[k[0]] = k[2]
			r.mine = {"sword": 1}
		var b := Battle.new(IslandData.open(id), 5)
		b.self_rule = true
		Siege.apply(b, r)
		b.waves = WaveMaker.make(6.0, 5, 4)
		b.wave_timer = 1.0
		for cls: String in Siege.team(r):
			var s := b.add_squad_hero({"cls": cls, "level": 1}, b.muster_cell())
			b.resize_squad(s, r.men)
		if b.player_squads().size() != Siege.sum(r.mine) or b.player_squads().any(func(s: Squad) -> bool: return s.men.size() != maxi(1, int(int(r.men) * 0.6) if s.mounted else int(r.men))):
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
	# выбранные игроком волны: приплывают ровно те и столько
	var them := {"e_grunt": 35, "e_bow": 10, "e_giant": 5, "b_frost": 1}
	var rng := RandomNumberGenerator.new()
	var b := Battle.new(IslandData.open(id), 7)
	b.waves = [WaveMaker.chosen(them, rng), WaveMaker.chosen(them, rng)]
	b.wave_timer = 0.1
	b.add_squad(0, "cavalry", 8, b.muster_cell())
	b.wave = 1   # на второй волне игра обычно меняет состав против всадников
	for i in 30:
		b.tick()
	var got := {}
	for s in b.squads:
		if s.team == 1:
			got[s.cls] = int(got.get(s.cls, 0)) + s.men.size()
	var ok := got.size() == them.size() and them.keys().all(func(k: String) -> bool: return got.get(k, 0) == them[k])
	print("%s приплыли выбранные: %s" % ["ok" if ok else "FAIL", got])
	bad += 0 if ok else 1
	# настройки: старые, испорченные, слишком большие
	var old := Siege.clean({"own": 3, "men": 20})
	var wild := Siege.clean(JSON.parse_string('{"mine": {"sword": 50, "нет": 3}, "them": {"e_grunt": 999, "e_shield": 999, "e_bow": 40, "b_iron": 7}}'))
	ok = Siege.team(old) == ["sword", "spear", "archer"] and old.men == 20 and Siege.sum(wild.mine) == 8 and Siege.sum(wild.them) <= Siege.MOST_FOES and not Siege.tuned(Siege.fresh()) and Siege.tuned(wild)
	print("%s настройки читаются: %s" % ["ok" if ok else "FAIL", wild])
	bad += 0 if ok else 1
	print("Провалено: %d" % bad)
	quit(bad)
