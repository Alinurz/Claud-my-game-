extends SceneTree
## Наверх только по подъёмам: обходит каждый остров мелкими шагами, как идут бойцы.
## godot --headless --path . --script tests/tiers_test.gd [-- острова через пробел]
var bad := 0


func _initialize() -> void:
	var ids := OS.get_cmdline_user_args()
	if ids.is_empty():
		ids.append("island_01")
		for i in range(1, 29):
			ids.append("isle_%02d" % i)
		for i in 6:
			ids.append("new_%d" % (200 + i))
	for id in ids:
		_check(id)
	print("островов ", ids.size(), ", ошибок ", bad)
	quit(1 if bad else 0)


func _fail(t: String) -> void:
	bad += 1
	print("  FAIL ", t)


func _check(id: String) -> void:
	var d := IslandData.open(id)
	d.bake_nav()
	for q: Dictionary in d.ramps:
		if q.y1 - q.y0 < 0.9:
			_fail("%s: подъём у %s плоский, упирается в стену (%.2f > %.2f)" % [id, q.low, q.y0, q.y1])
	# без подъёмов и мостов с яруса на ярус не перейти
	var seen := {}
	for r in d.rows:
		for c in d.cols:
			var cell := Vector2i(c, r)
			if d.is_free(cell) and d.level(cell) > 1:
				var p := d.nearest_stand(d.cell_center(cell), d.height_at(d.cell_center(cell)))
				if not seen.has(d._nav_at(p)):
					var y := d.height_at(p)
					var got := d.flood(p, false)
					seen.merge(got)
					for h: float in got.values():
						if absf(h - y) > 0.7:
							_fail("%s: без подъёма прошли с высоты %.2f на %.2f" % [id, y, h])
							break
	# а по подъёмам дойти можно до каждой свободной клетки
	for cell in d.unreached():
		_fail("%s: до клетки %s (ярус %d) не дойти" % [id, cell, d.level(cell)])
