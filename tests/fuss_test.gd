extends SceneTree
## Лишние телодвижения и слепота своих отрядов без приказов игрока. -- ОСТРОВА
## ходы: самостоятельные перемещения; туда-обратно: вернулся за 8 с, никого не ударив; развороты строя;
## слепота: враг стоит ближе 1,2 к бойцу, а в отряде дольше 1,5 с никто его не бьёт.


func _initialize() -> void:
	var sum := {}
	for id: String in OS.get_cmdline_user_args():
		for seed_value in [1, 2, 3]:
			_fight(id, seed_value, sum)
	print("минут %.1f, ходов %d, туда-обратно %d, разворотов %d, слепота %.0f с" % [sum.t / 60.0, sum.go, sum.back, sum.turn, sum.blind])
	print("  слепы: ", sum.who)
	quit()


func _fight(id: String, seed_value: int, sum: Dictionary) -> void:
	var b := Battle.new(IslandData.open(id), seed_value)
	b.waves = WaveMaker.make(3.4, seed_value)
	b.weather = "night" if seed_value == 2 else "clear"
	b.wave_timer = 5.0
	var team: Array = [["spear", "archer", "sword"], ["heavy", "archer", "pike"], ["pike", "crossbow", "sword"]][seed_value % 3]
	var cells := b.deploy_cells(4)
	for i in 3:
		b.add_squad(0, team[i], 14, cells[i], 1.15)
	var was := {}
	for k: String in ["t", "go", "back", "turn", "blind"]:
		sum[k] = sum.get(k, 0.0)
	sum.who = sum.get("who", {})
	while b.over == 0 and b.time < 400.0:
		b.tick()
		sum.t += Battle.TICK
		for s in b.player_squads():
			if not was.has(s):
				was[s] = {"cell": s.cell, "from": s.cell, "t": -99.0, "face": s.face, "blind": 0.0, "hit": 0.0}
			var w: Dictionary = was[s]
			if s.fighting:
				w.hit = b.time
			if s.cell != w.cell:
				sum.go += 1
				if s.cell == w.from and b.time - w.t < 8.0 and w.hit < w.t:
					sum.back += 1
				w.from = w.cell
				w.cell = s.cell
				w.t = b.time
			if s.mode == Squad.Mode.HOLD and absf(angle_difference(s.face, w.face)) > 0.6:
				sum.turn += 1
			w.face = s.face
			var close: Soldier = null
			if s.shot <= 0.0 and s.shaken <= 0.0 and s.shelter == null:
				for e in s.near:
					for o in e.men:
						if not o.aboard and not o.air and s.men.any(func(m: Soldier) -> bool: return m.pos.distance_to(o.pos) < 1.2 and absf(m.y - o.y) < 0.5):
							close = o
							break
			if close and not s.men.any(func(m: Soldier) -> bool: return m.swing >= 0.0 or m.target != null):
				w.blind += Battle.TICK
				if w.blind > 1.5:
					sum.blind += Battle.TICK
					var k := "%s %s->%s" % [s.cls, "стоит" if s.mode == Squad.Mode.HOLD else "идёт", close.squad.cls]
					sum.who[k] = snappedf(float(sum.who.get(k, 0.0)) + Battle.TICK, 0.05)
			else:
				w.blind = 0.0
