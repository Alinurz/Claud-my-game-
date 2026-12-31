extends SceneTree
## Бесконечный поход на полную: врагов втрое больше, корабли втрое быстрее. Сколько врагов стоят без дела, упёршись в стену.
## godot --headless --path . --script tests/horde_test.gd -- ОСТРОВА [trace]
func _initialize() -> void:
	var a := Array(OS.get_cmdline_user_args())
	var trace := "trace" in a
	a.erase("trace")
	var bad := 0
	for id: String in a:
		var b := Battle.new(IslandData.open(id), 5)
		b.self_rule = true
		b.waves = WaveMaker.make(4.5, 5, 6)
		b.wave_timer = 1.0
		var d := Siege.fresh()
		d.foes = 300
		d.sail = 300
		d.pause = 0
		d.might = 150
		Siege.apply(b, d)
		var cells := b.deploy_cells(8)
		for i in mini(8, cells.size()):
			b.add_squad(0, Siege.TEAM[i], 24, cells[i], 1.2)
		var past := {}
		var sum := 0
		var idle := 0
		var wall := 0
		var long := {}
		var moves := {}
		var most := 0
		var fire := 0
		var ms := PackedFloat32Array()
		while b.over == 0 and b.time < 150.0:
			var t0 := Time.get_ticks_usec()
			b.tick()
			ms.append((Time.get_ticks_usec() - t0) / 1000.0)
			for s in b.squads:
				for m in s.men:
					if m.swing >= 0.0 and m.swing < 0.06:
						moves[m.move] = int(moves.get(m.move, 0)) + 1
			if b.step_no % 40 != 0:
				continue
			var n := 0
			for s in b.squads:
				if s.team == 0 or s.ship:
					continue
				for m in s.men:
					if m.air or m.down > 0.0 or m.aboard or m.hidden:
						continue
					n += 1
					sum += 1
					var was: Array = past.get(m, [Vector2.INF, 0])
					var still: bool = m.pos.distance_to(was[0]) < 0.15 and (m.target == null or m.pos.distance_to(m.target.pos) > s.reach + 0.5 and s.shot <= 0.0) and not m.torch and s.stage == "" and (m.swing < 0.0)
					var c: int = was[1] + 1 if still else 0
					past[m] = [m.pos, c]
					if c >= 2:   # больше четырёх секунд
						idle += 1
						var f := Vector2(sin(m.yaw), cos(m.yaw))
						var at := b.data.push_out(m.pos + f * 0.4, 0.1)
						if is_nan(b.data.step(m.pos + f * 0.45, m.y)) or at.distance_to(m.pos + f * 0.4) > 0.02:
							wall += 1
							long[m] = maxi(long.get(m, 0), c)
							if trace and c == 4:
								print("  %.0fс %s %s цель %s план %s режим %d дом %s место %s до места %.1f" % [b.time, s.cls, m.pos, "%.1f" % m.pos.distance_to(m.target.pos) if m.target else "нет", s.plan, s.mode, s.goal != null, s.cell, m.pos.distance_to(m.home)])
			most = maxi(most, n)
			fire += b.squads.reduce(func(x: int, s: Squad) -> int: return x + s.men.filter(func(m: Soldier) -> bool: return m.torch).size() if s.team == 1 else x, 0)
		ms.sort()
		var part := 100.0 * wall / maxi(sum, 1)
		print("%s: врагов разом до %d, стоят без дела %.1f%%, из них лицом в стену %.1f%%, дольше 10 с: %d чел. жгут %.0f%%. Шаг: средний %.1f, худший 1%% %.1f мс. Удары %s. Свои %d, итог %d" % [id, most, 100.0 * idle / maxi(sum, 1), part, long.values().filter(func(c: int) -> bool: return c >= 5).size(), 100.0 * fire / maxi(sum, 1), Array(ms).reduce(func(x: float, y: float) -> float: return x + y, 0.0) / ms.size(), ms[ms.size() * 99 / 100], moves, b.count(0), b.over])
		bad += int(part > 3.0)
	quit(1 if bad else 0)
