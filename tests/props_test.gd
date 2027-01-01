extends SceneTree
## Постройки и утварь не должны торчать из скал и свисать с обрывов. -- [острова], без них все острова игры
static var FOOT: Dictionary = IslandMaker.FOOT
func _initialize() -> void:
	var ids: Array = Array(OS.get_cmdline_user_args())
	if ids.is_empty():
		ids = Content.lands.before.keys() + Content.lands.isles.keys()
	const SEEN := 4   ## известные мелочи, см. BUGS.md: флаг и сено «Тихой гавани», два дома краем на насыпи
	var bad := 0
	for id: String in ids:
		var d := IslandData.open(id)
		for k: String in FOOT:
			for p: Array in d.props.get(k, []):
				var up := 0.0
				var down := 0.0
				var hill := 0
				var rock := 0
				var air := 0
				for x in range(-3, 4):
					for z in range(-3, 4):
						var o: Vector2 = Vector2(x, z) / 3.0 * FOOT[k] * float(p[4])
						var q := Vector2(p[0], p[2]) + o.rotated(-float(p[3]))
						var h := d.height_at(q)
						up = maxf(up, h - p[1])
						down = maxf(down, p[1] - h)
						rock += int(h - p[1] > 0.5)
						air += int(p[1] - h > 0.7)
						if d.nav(q) >= 10 or d.mound(q):
							hill += 1
				if rock > 5 or air > 8 or hill > 15:
					bad += 1
					print("%s %s у (%.1f, %.1f) y %.2f: в скале %.2f, свисает %.2f, на подъёме %d; из 49 точек в скале %d, в воздухе %d" % [id, k, p[0], p[2], p[1], up, down, hill, rock, air])
		bad += _crowd(id, d)
	print("плохо стоят: ", bad)
	quit(1 if bad > SEEN else 0)


## Постройки друг в друге и под мостом.
func _crowd(id: String, d: IslandData) -> int:
	var all: Array = []
	for k: String in FOOT:
		for p: Array in d.props.get(k, []):
			all.append([k, p])
	var bad := 0
	for i in all.size():
		var under := 0
		for q: Vector2 in _dots(all[i]):
			for b: Dictionary in d.bridges:
				under += int(Geometry2D.get_closest_point_to_segment(q, b.a, b.b).distance_to(q) < 0.6)
		if under > 6:
			bad += 1
			print("%s %s у (%.1f, %.1f) под мостом: %d из 49" % [id, all[i][0], all[i][1][0], all[i][1][2], under])
		for j in all.size():
			if i == j:
				continue
			var inside := 0
			var o: Array = all[j][1]
			var f: Vector2 = FOOT[all[j][0]] * float(o[4])
			for q: Vector2 in _dots(all[i]):
				var u := (q - Vector2(o[0], o[2])).rotated(float(o[3])).abs()
				inside += int(u.x < f.x and u.y < f.y)
			if inside > 8:
				bad += 1
				print("%s %s у (%.1f, %.1f) стоит в %s у (%.1f, %.1f): %d из 49" % [id, all[i][0], all[i][1][0], all[i][1][2], all[j][0], o[0], o[2], inside])
	return bad


func _dots(e: Array) -> Array:
	var out: Array = []
	var p: Array = e[1]
	for x in range(-3, 4):
		for z in range(-3, 4):
			var v: Vector2 = Vector2(x, z) / 3.0 * FOOT[e[0]] * float(p[4])
			out.append(Vector2(p[0], p[2]) + v.rotated(-float(p[3])))
	return out
