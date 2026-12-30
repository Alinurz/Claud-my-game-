extends SceneTree
## Замысел врага должен быть виден по делу, а не по крику: одна и та же волна с разными замыслами против неподвижной обороны.
## godot --headless --path . --script tests/intent_test.gd -- ОСТРОВ [trace]

var bad := 0


func check(ok: bool, what: String) -> void:
	print("ok " if ok else "FAIL ", what)
	bad += int(not ok)


## Итог волны: когда первый бой, сколько ждали дразнящие, кого ударили первым, когда загорелся первый дом.
func play(id: String, plan: String, seed_value: int, trace: bool) -> Dictionary:
	var b := Battle.new(IslandData.open(id), seed_value)
	b.wits = false  # проверяется замысел врага, а не то, успели ли свои перехватить
	var cells := b.deploy_cells(3)
	var kinds := ["sword", "spear", "archer"]
	for i in 3:
		b.add_squad(0, kinds[i], 14, cells[i])
	b.waves = [{"plan": plan, "pause": 30.0, "ships": [{"model": "ship_m", "squads": [["e_grunt", 12]], "side": 1}, {"model": "ship_m", "squads": [["e_grunt", 12]], "side": 1}]}]
	b.wave_timer = 0.1
	var out := {"fire": -1.0, "fight": 0.0, "walk": 0.0, "first": "", "bait": 0.0, "spread": 0.0, "strike": -1.0, "join": -1.0, "split": false, "torch": 0.0, "clash": -1.0}
	if trace:
		b.event.connect(func(k: String, _p: Vector3, x: Variant) -> void:
			if k == "shout":
				print("      %.0f с, отряд %d (%s, %s): %s" % [b.time, x[0].id, x[0].plan, x[0].stage, x[1]]))
	while b.over == 0 and b.time < 110.0:
		b.tick()
		var land := b.squads.filter(func(s: Squad) -> bool: return s.team == 1 and s.ship == null)
		for s: Squad in land:
			var busy := s.men.any(func(m: Soldier) -> bool: return m.target != null)
			out.fight += Battle.TICK * float(busy)
			out.walk += Battle.TICK * float(s.evade)
			out.bait += Battle.TICK * float(s.stage == "bait")
			out.torch += Battle.TICK * float(s.men.any(func(m: Soldier) -> bool: return m.torch))
			if s.stage == "strike" and out.strike < 0.0:
				out.strike = b.time
			if s.stage == "pin":
				out.split = true
			if busy and not s.evade and out.first == "":
				for m in s.men:
					if m.target:
						out.first = m.target.squad.cls
						out.clash = b.time
		for h in b.houses:
			if h.heat > 0.0 and out.fire < 0.0:
				out.fire = b.time
	out.houses = b.houses.size() - b.houses_left()
	return out


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var id: String = a[0] if a.size() > 0 else "island_01"
	var trace := a.size() > 1
	var sum := {}
	for plan: String in ["front", "flank", "burn", "hunt"]:
		sum[plan] = []
		for seed_value in 4:
			if trace:
				print("   ", plan, " ", seed_value)
			var q := play(id, plan, seed_value, trace)
			sum[plan].append(q)
			if trace:
				print("   ", q)
	var mean := func(plan: String, k: String) -> float:
		var t := 0.0
		for q: Dictionary in sum[plan]:
			t += q[k]
		return t / sum[plan].size()
	var n := func(plan: String, f: Callable) -> int: return sum[plan].filter(f).size()
	check(mean.call("flank", "bait") > 5.0 and mean.call("front", "bait") == 0.0, "дразнящие ждут в среднем %.0f с" % mean.call("flank", "bait"))
	check(n.call("flank", func(q: Dictionary) -> bool: return q.strike > 0.0) >= 3, "удар в спину в %d волнах из 4" % n.call("flank", func(q: Dictionary) -> bool: return q.strike > 0.0))
	var fire := n.call("burn", func(q: Dictionary) -> bool: return q.fire > 0.0 and (q.clash < 0.0 or q.fire < q.clash + 1.0)) as int
	check(fire >= 3, "поджигатели добираются до дома раньше драки в %d волнах из 4" % fire)
	check(mean.call("burn", "torch") > mean.call("front", "torch") * 2.0, "дома жгут: поджог %.0f с, в лоб %.0f с" % [mean.call("burn", "torch"), mean.call("front", "torch")])
	var bows := n.call("hunt", func(q: Dictionary) -> bool: return q.first == "archer") as int
	check(bows >= 2, "охотники первыми бьют лучников в %d волнах из 4 (в лоб: %d)" % [bows, n.call("front", func(q: Dictionary) -> bool: return q.first == "archer")])
	print("Провалено: %d" % bad)
	quit(bad)
