extends SceneTree
## Вылазка без окна и без приказов: godot --headless --path . --script tests/sortie_sim.gd -- СКОЛЬКО [trace | from=ЗЕРНО]
## Быстро на всех ядрах: tools/sim.sh 48
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if OS.has_environment("FHP"):
		Sortie.FOE_HP = float(OS.get_environment("FHP"))
		Sortie.FOE_DMG = float(OS.get_environment("FDM"))
	var n := int(a[0]) if a.size() > 0 else 10
	var data := IslandData.open("shore_01")
	var tot := {"alive": 0, "win": 0, "kills": 0, "stuck": 0.0, "ms": 0.0}
	var why := {}
	var from := 0
	for x in a:
		if x.begins_with("from="):
			from = int(x.trim_prefix("from="))
	var lvl := 1
	var hard := 1.0
	var grow := 0
	for x in a:   # level= ступень, wits= foe= регуляторы, grow= уровень людей
		if x.begins_with("level="):
			lvl = int(x.trim_prefix("level="))
			hard = float(Content.economy.foe_first) + float(Content.economy.foe_per_level) * (lvl - 1)
		for k: String in ["wits", "foe", "fear", "trust", "clumsy"]:
			if x.begins_with(k + "="):
				HeroRules.now[k] = int(x.trim_prefix(k + "="))
		if x.begins_with("grow="):
			grow = int(x.trim_prefix("grow="))
	hard *= HeroRules.k("foe")
	var wish := {}
	var acts := {}
	for s in range(from, from + n):
		var rng := RandomNumberGenerator.new()
		rng.seed = s * 77 + 3
		var team: Array = []
		var taken: Array[String] = []
		for i in 5:
			team.append(HeroMaker.make(rng, 2 if i == 0 else 1, taken))
			taken.append(team[-1].name)
			team[-1].level = maxi(1, grow)
		var so := Sortie.new()
		so.setup(data, team, s, hard, "shore_01", lvl)
		if "trace" in a:
			so.said.connect(func(_w: Body, m: String, g: String) -> void: print("%5.1f %s: %s" % [so.time, m, g]))
			so.event.connect(func(k: String, _p: Vector3, _w: Variant) -> void:
				if k in ["down", "death", "raise", "boat", "aboard", "tide", "lift", "left"]: print("%5.1f [%s] врагов %d" % [so.time, k, so.foes.size()]))
		var evs := {}
		so.event.connect(func(k: String, _p: Vector3, _w: Variant) -> void: evs[k] = int(evs.get(k, 0)) + 1)
		var was := {}
		var idle := {}
		var worst := 0
		while so.result == 0 and so.time < 400.0:
			var t0 := Time.get_ticks_usec()
			so.step(1.0 / 60.0)
			worst = maxi(worst, Time.get_ticks_usec() - t0)
			if fmod(so.time, 1.0) < 0.0166:
				for b in so.heroes:
					if b.up():
						wish[b.wish] = int(wish.get(b.wish, 0)) + 1
				for b: Body in so.heroes + so.foes:
					if b.dead or b.aboard or b.down: continue
					# хотел идти, но за секунду не сдвинулся
					if b.run.length() > 0.8 and was.has(b.id) and (was[b.id] as Vector2).distance_to(b.pos) < 0.12:
						tot.stuck += 1.0
						if "trace" in a: print("%5.1f СТОИТ %s %s %s план %s цель %s" % [so.time, b.hero.get("name", b.cls), b.pos, b.y, b.plan, b.goal])
					was[b.id] = b.pos
		for d in so.deeds:
			acts[d.kind] = int(acts.get(d.kind, 0)) + 1
		var left := so.heroes.filter(func(b: Body) -> bool: return b.aboard).size()
		tot.alive += left
		tot.win += 1 if so.result > 0 else 0
		tot.kills += so.kills
		tot.ms = maxf(tot.ms, worst / 1000.0)
		for b in so.heroes:
			if not b.aboard: why[b.last_foe] = int(why.get(b.last_foe, 0)) + 1
		print("%d: итог %d за %d с, выжило %d/5, врагов убито %d | %s | %s" % [s, so.result, so.time, left, so.kills, " ".join(so.heroes.map(func(b: Body) -> String: return "%s%d/%s:%d%s" % [b.trade.left(5), b.hero.stars, "+".join(b.hero.traits.map(func(t: String) -> String: return t.left(4))), b.kills, "" if b.aboard else "†"])), evs])
	print("ИТОГО: выиграно %d из %d, выживает %.1f из 5, убито %.1f, стояний %d, худший шаг %.1f мс, гибель от %s" % [tot.win, n, float(tot.alive) / n, float(tot.kills) / n, tot.stuck, tot.ms, why])
	print("ЖЕЛАНИЯ %s ДЕЛА %s" % [JSON.stringify(wish), JSON.stringify(acts)])
	print("СУММА %d %d %d %d" % [n, tot.win, tot.alive, tot.kills])
	quit()
