extends SceneTree
## Видны ли чувства в движении: сколько бойцов пятится, жмётся к своим и рвётся вперёд. Каждый ли характер ведёт себя по-своему.


func _initialize() -> void:
	var back := [0.0, 0.0, 0.0, 0.0]
	var rush := [0.0, 0.0, 0.0, 0.0]
	var all := [0.0, 0.0, 0.0, 0.0]
	var far := [0.0, 0.0, 0.0, 0.0]  # скорость от врага: пятится, обычно; к врагу: рвётся, обычно
	var num := [0.0, 0.0, 0.0, 0.0]
	for n in [1, 2, 4]:
		for seed_value in 2:
			var b := Battle.new(IslandData.open(Arena.ISLAND), seed_value + 1)
			Arena.fill(b, n)
			while b.over == 0 and b.time < 90.0:
				b.tick()
				for s in b.squads:
					if s.shot > 0.0 or s.shaken > 0.0:
						continue
					for m in s.men:
						if m.target and m.down <= 0.0 and not m.air and m.leap < 0.0 and m.pos.distance_to(m.target.pos) < 1.8 and not s.pikes():
							all[m.temper] += 1
							back[m.temper] += int(m.fear > 0.55)
							rush[m.temper] += int(m.anger > 0.5)
							var to := (m.target.pos - m.pos).normalized()
							var v := (m.pos - m.prev).dot(to) / Battle.TICK
							var k := 0 if m.fear > 0.55 else 2 if m.anger > 0.5 else 1
							far[k] += v
							num[k] += 1
	for i in 4:
		print("%-10s в бою %6d шагов, пятится %4.1f%%, рвётся вперёд %4.1f%%" % [["спокойный", "обычный", "горячий", "трус"][i], all[i], back[i] / all[i] * 100, rush[i] / all[i] * 100])
	print("скорость к врагу: пятится %.2f, обычный %.2f, рвётся %.2f" % [far[0] / num[0], far[1] / num[1], far[2] / num[2]])
	var ok: bool = far[0] / num[0] < -0.25 and back[3] / all[3] > 1.15 * back[1] / all[1] and rush[2] / all[2] > 2.0 * rush[1] / all[1] and back[0] / all[0] < 0.02
	print("Провалено: %d" % (int(not ok) + _orders()))
	quit()


## Прямой приказ важнее своих решений: отряд с приказом стоит, где велели, остальные выходят к лодкам. После «Сами» идёт и он.
func _orders() -> int:
	var bad := 0
	for id: String in ["island_01", "isle_10", "isle_22"]:
		var b := Battle.new(IslandData.open(id), 3)
		b.self_rule = true
		b.waves = WaveMaker.make(3.0, 3)
		b.wave_timer = 1.0
		var cells := b.deploy_cells(4)
		var bow := b.add_squad(0, "archer", 14, cells[0])
		var men := b.add_squad(0, "heavy", 14, cells[1])
		var free := b.add_squad(0, "sword", 14, cells[2])
		b.order(men, cells[3])
		b.order(bow, cells[1])
		var walked := false
		while b.time < 28.0:
			b.tick()
			walked = walked or free.cell != cells[2]
			if men.alive() and men.cell != cells[3] and men.chase_id == 0 and men.cover_post != cells[3] or bow.alive() and bow.cell != cells[1] and bow.cover_post != cells[1]:
				print("FAIL %s: отряд с приказом ушёл с места на %.0f с" % [id, b.time])
				bad += 1
				break
		if not walked:
			print("FAIL %s: свободный отряд не вышел навстречу" % id)
			bad += 1
		men.own = true
		var was := men.cell
		for i in 1200:
			b.tick()
			if men.cell != was:
				break
		if men.alive() and men.cell == was:
			print("FAIL %s: отпущенный отряд не сдвинулся" % id)
			bad += 1
	return bad
