extends SceneTree
## Кружение: боец за 3 секунды прошёл заметный путь, а остался почти на месте (без драки).
## Отдельно считается у концов подъёмов. Бой с волнами и отряды, которым меняют приказ на ходу. -- ОСТРОВА [trace]

var trace := false


func watch(b: Battle, sec: float, tick := Callable()) -> Dictionary:
	var out := {"all": 0.0, "swirl": 0.0, "foot": 0.0, "where": {}}
	var log := {}  # id -> [[pos], пройдено]
	for i in int(sec / Battle.TICK):
		b.tick()
		if tick.is_valid():
			tick.call()
		for s in b.squads:
			for m in s.men:
				if m.aboard or m.air or m.leap >= 0.0 or m.down > 0.0 or m.target or m.torch or s.fighting or s.daze > 0.0:
					log.erase(m.id)
					continue
				if not log.has(m.id):
					log[m.id] = [[], 0.0]
				var q: Array = log[m.id]
				q[0].append(m.pos)
				if q[0].size() > 1:
					q[1] += (q[0][-1] as Vector2).distance_to(q[0][-2])
				if q[0].size() > 60:
					q[1] -= (q[0][0] as Vector2).distance_to(q[0][1])
					q[0].pop_front()
					out.all += Battle.TICK
					if q[1] > 1.6 and (q[0][0] as Vector2).distance_to(m.pos) < q[1] * 0.3:
						out.swirl += Battle.TICK
						for l: Dictionary in b.data.links:
							for c: Vector2i in [l.low, l.high]:
								if b.data.cell_center(c).distance_to(m.pos) < 2.4:
									out.foot += Battle.TICK
									var key := "%s отряд %s %s" % [c, "свой" if s.team == 0 else "враг", s.cls]
									out.where[key] = float(out.where.get(key, 0.0)) + Battle.TICK
									break
	return out


func show(what: String, r: Dictionary) -> void:
	print("%s: бойцо-секунд %.0f, кружат %.2f%%, из них у подъёмов %.0f с" % [what, r.all, 100.0 * r.swirl / maxf(r.all, 1.0), r.foot])
	if trace:
		var k: Array = r.where.keys()
		k.sort_custom(func(x: String, y: String) -> bool: return r.where[x] > r.where[y])
		for x: String in k.slice(0, 5):
			print("    %s: %.0f с" % [x, r.where[x]])


func _initialize() -> void:
	var a := Array(OS.get_cmdline_user_args())
	trace = "trace" in a
	a.erase("trace")
	for id: String in a:
		var b := Battle.new(IslandData.open(id), 4)
		b.waves = WaveMaker.make(4.0, 5)
		var cells := b.deploy_cells(2)
		for i in 2:
			b.add_squad(0, ["spear", "archer"][i], 14, cells[i]).men.map(func(m: Soldier) -> void: m.hp = 1e5)
		show(id + " враги", watch(b, 150.0))
		# свои ходят вверх и вниз, приказ меняется посреди дороги
		b = Battle.new(IslandData.open(id), 5)
		b.over = 1
		var free: Array = b.data.reachable_from(cells[0]).keys()
		free.sort()
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		for i in 5:
			b.add_squad(0, ["sword", "spear", "archer", "heavy", "cavalry"][i], 14, free[i * 7])
		show(id + " свои", watch(b, 150.0, func() -> void:
			if b.step_no % 130 == 1:
				var s := b.squads[rng.randi() % 5]
				for k in 20:
					var c: Vector2i = free[rng.randi() % free.size()]
					if b.occupant(c, 0) == null:
						b.order(s, c)
						break
			elif b.step_no % 60 == 1:
				var s := b.squads[(b.step_no / 60) % 5]
				if s.mode == Squad.Mode.HOLD:
					b.order(s, free[rng.randi() % free.size()])))
	quit()
