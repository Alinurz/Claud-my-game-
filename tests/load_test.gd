extends SceneTree
## Нагрузка на процессор: стоимость шага боя для 50-300 воинов.
## godot --headless --path . --script tests/load_test.gd


func _initialize() -> void:
	var d := IslandData.load_file("res://assets/maps/island_01.json")
	print("бойцов | средний шаг, мс | 99%, мс | нагрузка при 20 шагах/с | самый долгий, мс")
	for n: int in [50, 100, 150, 200, 300]:
		var b := Benchmark.crowd(d, n)
		var times: Array[float] = []
		var avg := 0.0
		for t in 600:
			var t0 := Time.get_ticks_usec()
			b.tick()
			times.append((Time.get_ticks_usec() - t0) / 1000.0)
			avg += times[-1] / 600.0
		times.sort()
		print("%6d | %15.2f | %7.2f | %.0f%% одного ядра | %.1f" % [b.count(0) + b.count(1), avg, times[594], avg * 2.0, times[-1]])
	quit()
