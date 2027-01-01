extends SceneTree
## Гибкий бой: новички неуклюжи, умелые чисты, движений много, замыслы врага и «опасное место» работают.
## godot --headless --path . --script tests/flex_test.gd
var bad := 0


func check(ok: bool, what: String) -> void:
	print(("ok " if ok else "FAIL ") + what)
	bad += 0 if ok else 1


func _init() -> void:
	var data := IslandData.open("shore_01")
	var rows := {}
	var foe_acts := {}
	var plans := {}
	for raw: bool in [true, false]:
		var got := {"miss": 0, "blow": 0, "slip": 0, "acts": {}, "alive": 0}
		for s in 4:
			var so := _team(data, s, 2)
			for b in so.heroes:
				b.craft = 0.1 if raw else 0.9
			so.event.connect(func(k: String, at: Vector3, w: Variant) -> void:
				if k == "miss" and w is Body and w.team == 0: got.miss += 1
				if k == "hit" and w[0] and w[0].team == 0 and w[0].v3().distance_to(at) < 1.8: got.blow += 1   # только ближний бой: промах стрелы и камня нигде не считается
				if k == "stumble" and w.team == 0: got.slip += 1
				if k == "scheme": plans[w] = int(plans.get(w, 0)) + 1)
			var was := {}
			while so.result == 0 and so.time < 300.0:
				so.step(1.0 / 60.0)
				for b: Body in so.heroes + so.foes:
					if b.act != was.get(b.id, "") and b.act != "":
						var d: Dictionary = got.acts if b.team == 0 else foe_acts
						d[b.act] = int(d.get(b.act, 0)) + 1
					was[b.id] = b.act
			got.alive += so.heroes.filter(func(b: Body) -> bool: return b.aboard).size()
		rows[raw] = got
		print("%s: %s" % ["новички" if raw else "умелые", got])
	print("враги: %s, замыслы: %s" % [foe_acts, plans])
	var r: Dictionary = rows[true]
	var m: Dictionary = rows[false]
	check(float(r.miss) / r.blow > 1.4 * float(m.miss) / m.blow, "новички мажут заметно чаще")
	check(r.slip > m.slip * 2, "новички спотыкаются чаще")
	check(m.alive >= r.alive, "умелые выживают не хуже")
	check(m.acts.size() >= 12 and foe_acts.size() >= 11, "движений много и у своих, и у врагов")
	check(plans.size() >= 3, "высадки с разными замыслами")
	# опасное место
	var how := {}
	for s in 12:
		var so := _team(data, 50 + s, 1)
		so.sign_to(so.heroes.duplicate(), "danger", so.camp)
		for b in so.heroes:
			var h: String = so.zones[0].how[b.id]
			how[h] = int(how.get(h, 0)) + 1
		for i in 60 * 8:
			so.step(1.0 / 60.0)
		for b in so.heroes:
			if so.zones[0].how[b.id] == "shun" and b.foe == null and b.pos.distance_to(so.camp) < 2.2:
				how["остался внутри"] = int(how.get("остался внутри", 0)) + 1
	print("опасное место: ", how)
	check(how.size() >= 4 and how.values().slice(0, 4).all(func(n: int) -> bool: return n >= 3), "опасное место понимают по-разному")
	check(int(how.get("остался внутри", 0)) <= 1, "кто решил обойти, тот вышел")
	print("Провалено %d" % bad)
	quit(1 if bad else 0)


func _team(data: IslandData, s: int, lvl: int) -> Sortie:
	var rng := RandomNumberGenerator.new()
	rng.seed = s * 31 + 7
	var team: Array = []
	for i in 5:
		team.append(HeroMaker.make(rng, 1))
	var so := Sortie.new()
	so.setup(data, team, s, float(Content.economy.foe_first), "shore_01", lvl)
	return so
