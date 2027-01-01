extends SceneTree
## Походка и очередь: стопы не скользят, через брёвна прыгают на твёрдую землю, на одного не лезут толпой. godot --headless --path . --script tests/gait_test.gd
var bad := 0


func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	bad += 0 if ok else 1


func _init() -> void:
	_feet()
	for h: String in Gait.HABITS:
		for part: String in Gait.HABITS[h].pose.keys() + [Gait.HABITS[h].wave[0]]:
			if not HeroRig.PARTS.has(part):
				check(false, "привычка %s: нет части тела %s" % [h, part])
	_sorties()
	_turns()
	print("Провалено %d" % bad)
	quit(1 if bad else 0)


## Опорная стопа стоит на месте: её скорость по земле против скорости тела.
func _feet() -> void:
	const DT := 1.0 / 60.0
	for v: float in [0.5, 1.0, 1.9]:
		var r := HeroRig.create(HeroMaker.make(RandomNumberGenerator.new(), 1, [], "militia").look, "shield")
		var phase := 0.0
		var slip := 0.0
		var n := 0
		var was := 0.0
		for i in 240:
			phase += v * DT * PI / Stride.length(v, Vector2(0, 1))
			var g := HeroRig.rest(r.style)
			r.gait.move(r, g, Vector2(0, v), 0.0, phase, false, DT)
			r.goal = g
			r.settle(DT)
			var u := fposmod(phase / TAU, 1.0)
			var f: float = Gait._mode(v).stance
			if i > 120 and u > f * 0.2 and u < f * 0.8:
				slip += (r.pose[HeroRig.FOOT_L].z - was) / DT + v
				n += 1
			was = r.pose[HeroRig.FOOT_L].z
		check(absf(slip / n) < v * 0.15, "стопа не скользит на скорости %.1f (проскальзывает %.2f м/с)" % [v, slip / n])
		r.free()


func _sorties() -> void:
	var n := {"vault": 0, "trip": 0, "pant": 0}
	var wrong := [0]
	for s in 3:
		var rng := RandomNumberGenerator.new()
		rng.seed = 100 + s
		var team: Array = []
		for t: String in ["farmer", "thief", "militia", "mercenary", "hunter"]:
			team.append(HeroMaker.make(rng, 1, [] as Array[String], t))
		HeroRules.now = HeroRules.clean({})
		var so := Sortie.new()
		so.setup(IslandData.open("shore_01"), team, 900 + s, 1.0, "shore_01", 2)
		so.event.connect(func(k: String, _p: Vector3, who: Variant) -> void:
			if k in n:
				n[k] += 1
			if k == "step" and not so.data.can_stand((who as Body).pos, (who as Body).y):
				wrong[0] += 1)
		while so.result == 0 and so.time < 240.0:
			so.step(1.0 / 60.0)
			n.pant += so.heroes.filter(func(b: Body) -> bool: return b.stunt == "pant" and b.stunt_t < 0.01).size()
	check(n.vault > 5, "перемахивают через брёвна и камни (%d за 3 вылазки)" % n.vault)
	check(wrong[0] == 0, "после прыжка стоят на твёрдой земле (мимо %d)" % wrong[0])
	check(n.trip > 2 and n.trip < 60, "спотыкаются, но не на каждом шагу (%d)" % n.trip)
	check(n.pant > 0, "переводят дух после боя (%d)" % n.pant)


## Один против четверых: дерётся один, изредка двое, остальные ждут.
func _turns() -> void:
	var n: Array[int] = [0, 0, 0]
	for s in 4:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var h := HeroMaker.make(rng, 3, [] as Array[String], "knight")
		HeroRules.now = HeroRules.clean({"them": {"e_grunt": 2, "e_runner": 1, "e_shield": 1}})
		var so := Sortie.new()
		so.setup(IslandData.open("trial"), [h], 40 + s, 1.0, "trial", 3)
		while so.result == 0 and so.time < 40.0:
			so.step(1.0 / 60.0)
			var near := so.foes.filter(func(f: Body) -> bool: return not f.dead and f.pos.distance_to(so.heroes[0].pos) < 2.6)
			if near.size() >= 3 and so.heroes[0].up():
				n[mini(2, near.filter(func(f: Body) -> bool: return f.turn_t > 0.0).size())] += 1
	var all := float(maxi(1, n[0] + n[1] + n[2]))
	check(n[1] / all > 0.4 and n[2] / all < 0.55, "дерутся по очереди (никто %d%%, один %d%%, двое %d%%)" % [n[0] / all * 100, n[1] / all * 100, n[2] / all * 100])
	HeroRules.now = HeroRules.clean({})
