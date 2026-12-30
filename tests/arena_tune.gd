extends SceneTree
## Подбирает силу врагов на арене, при которой исход боя не решён заранее. -- [НОМЕРА БОЁВ]


func _initialize() -> void:
	for x in OS.get_cmdline_user_args():
		var n := int(x)
		var lo := 0.95 * float(Arena.LIST[n][5]) - 0.25
		var hi := 1.05 * float(Arena.LIST[n][5]) + 0.25
		var text := ""
		for step in 4:
			Arena.tune = (lo + hi) * 0.5
			var win := 0
			var sec := 0.0
			var left := 0
			for i in 5:
				var b := Battle.new(IslandData.open(Arena.ISLAND), i + 10)
				Arena.fill(b, n)
				while b.over == 0 and b.time < 240.0:
					b.tick()
				win += int(b.over > 0)
				sec += b.time / 5.0
				left += b.count(0) if b.over > 0 else -b.count(1)
			text += "  %.2f: %d/5 %.0fс (%d)" % [Arena.tune, win, sec, left / 5]
			if win > 2:
				lo = Arena.tune
			else:
				hi = Arena.tune
		print("%-28s сила %.2f |%s" % [Arena.LIST[n][0], (lo + hi) * 0.5, text])
	quit()
