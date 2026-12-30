extends SceneTree
## Слаженность: лезут ли стрелки к врагу, сносит ли корабль своих, дёргаются ли погибшие, идут ли враги мимо строя.
## -- [ОСТРОВА]: бои без приказов; арена проверяется всегда


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if OS.has_environment("CLEAR"):
		WarCouncil.CLEAR = OS.get_environment("CLEAR").to_float()
	var sum := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0]
	for id: String in a:
		for seed_value in 3:
			var b := Battle.new(IslandData.open(id), seed_value + 1)
			b.self_rule = true
			b.waves = WaveMaker.make(3.4, seed_value + 1)
			b.wave_timer = 5.0
			var team: Array = [["sword", "archer", "heavy"], ["spear", "archer", "sword"], ["heavy", "archer", "archer"]][seed_value]
			var cells := b.deploy_cells(4)
			for i in 3:
				b.add_squad(0, team[i], 14, cells[i], 1.15)
			_watch(b, sum, 400.0)
	_show("острова", sum)
	sum = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0]
	for n in [1, 2, 3, 5, 8]:
		var b := Battle.new(IslandData.open(Arena.ISLAND), 2)
		Arena.fill(b, n)
		_watch(b, sum, 90.0)
	_show("арена", sum)
	quit()


func _watch(b: Battle, sum: Array, limit: float) -> void:
	b.event.connect(func(k: String, p: Vector3, _x: Variant) -> void:
		if k == "landed":
			sum[4] += b._enemies_near(Vector2(p.x, p.z), 1.8, 1).size())
	var was := {}
	while b.over == 0 and b.time < limit:
		b.tick()
		for m in b.corpses:  # картинка погибшего: скачок между концом одного шага и началом следующего
			if m.shown:
				if was.has(m):
					sum[5] = maxf(sum[5], was[m].distance_to(m.v_from))
					sum[6] += was[m].distance_to(m.v_from)
				was[m] = m.v_to
		if b.step_no % 10 != 0:
			continue
		for s in b.squads:
			if s.team != 0 or s.shot <= 0.0 or not s.own or s.shaken > 0.0 or s.shelter:
				continue
			var foe: Squad = null
			var d := 6.0
			for e in b.squads:
				if e.team == 1 and e.shot <= 0.0 and e.ship == null and e.shaken <= 0.0 and e.center.distance_to(s.center) < d:
					d = e.center.distance_to(s.center)
					foe = e
			if foe == null:
				continue
			sum[0] += 0.5
			if b._screened(s.center, foe):
				sum[1] += 0.5
			if s.mode == Squad.Mode.MARCH:
				var to := s.sample(s.gone + 1.0) - s.sample(s.gone)
				if to.length() > 0.1 and to.normalized().dot((foe.center - s.center).normalized()) > 0.6 and not b._screened(s.center, foe):
					sum[2] += 0.5
			if d < 1.6:
				sum[3] += 0.5
	sum[7] += int(b.over > 0)


func _show(what: String, q: Array) -> void:
	print("%s: побед %d; стрелки рядом с врагом %.0f с, за спиной у пехоты %.0f%%, идут на врага %.1f%%, в рукопашной %.1f%%; корабль снёс %d; рывок погибшего до %.2f, всего %.0f" % [what, q[7], q[0], 100 * q[1] / maxf(q[0], 1), 100 * q[2] / maxf(q[0], 1), 100 * q[3] / maxf(q[0], 1), q[4], q[5], q[6]])
