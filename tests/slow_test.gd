extends SceneTree
## Картинка боя на слабом телефоне: при 12-60 к/с никто не должен прыгать по экрану.
## Проверяет то же, что рисуется: места бойцов, погибших и кораблей в каждом кадре.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var bad := 0
	for fps: int in [60, 25, 18, 12]:
		var main: Node = load("res://scripts/main.gd").new()
		var data := IslandData.open("isle_05")
		var b := Battle.new(data, 3)
		b.self_rule = true
		b.waves = WaveMaker.make(4.5, 3)
		b.wave_timer = 0.5
		var cells := b.deploy_cells(4)
		var team := ["sword", "archer", "heavy", "spear"]
		for i in 4:
			b.add_squad(0, team[i], 14, cells[i], 1.2)
		main.free()
		var view := FakeView.new()
		view.battle = b
		var clock := BattleClock.new()
		clock.battle = b
		clock.view = view
		clock.threaded = true
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var was := {}
		var worst := {"боец": 0.0, "погибший": 0.0, "корабль": 0.0}
		var t := 0.0
		var past := [0.0, 0.0, 0.0]
		while b.over == 0 and t < 120.0:
			var dt := minf(rng.randf_range(0.6, 1.5) / fps * (6.0 if rng.randf() < 0.02 else 1.0), 0.1)
			t += dt
			past = [past[1], past[2], dt]
			clock.frame(dt)
			for k: Object in view.seen:
				var p: Vector3 = view.seen[k][0]
				if was.has(k):
					var what: String = view.seen[k][1]
					var d := p.distance_to(was[k]) - (dt + (0.05 if past[1] >= 0.1 else 0.0)) * 12.0  # после долгого кадра часы догоняют на шаг
					worst[what] = maxf(worst[what], d)
					if d > 0.45:
						if k is Soldier:
							print("  %.2f с: %s %s -> %s, три последних кадра %s, в воздухе %s прыжок %.2f сбит %.1f перенесено %d" % [b.time, k.squad.cls, was[k], p, past, k.air, k.leap, k.down, b.rescued])
						else:
							print("  %.2f с: корабль %s -> %s" % [b.time, was[k], p])
			was.clear()
			for k: Object in view.seen:
				was[k] = view.seen[k][0]
			clock._start()
			clock._join()
		clock.battle = null
		clock.free()
		view.free()
		var ok: bool = worst.values().max() < 0.45
		bad += int(not ok)
		print("%s %d к/с: лишний прыжок бойца %.2f, погибшего %.2f, корабля %.2f; кадр боя %.0f с" % ["ok  " if ok else "ПЛОХО", fps, worst["боец"], worst["погибший"], worst["корабль"], b.time])
	print("Провалено: ", bad)
	quit(bad)


class FakeView extends BattleView:
	var seen := {}

	func fill(alpha: float) -> void:
		seen.clear()
		for sh in battle.ships:
			var o := _ship_xf(sh, alpha).origin
			seen[sh] = [o, "корабль"]
		for s in battle.squads:
			for m in s.men:
				if m.shown and not m.v_hidden and not m.v_deck:
					seen[m] = [_at(m, alpha), "боец"]
		for m in battle.corpses:
			if m.shown and not m.v_hidden:
				seen[m] = [_at(m, alpha), "погибший"]

	func present(_alpha: float) -> void:
		pass

	func _at(m: Soldier, alpha: float) -> Vector3:
		var p := m.v_from.lerp(m.v_to, alpha)
		return Vector3(p.x, lerpf(m.v_y0, m.v_y1, alpha), p.y)
