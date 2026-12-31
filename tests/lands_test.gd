extends SceneTree
## Острова шести земель годятся для заданий: от причала пешком можно дойти до каждой клетки и до каждого отмеченного места,
## на местах есть где встать, врагам есть откуда вылезти.
## godot --headless --path . --script tests/lands_test.gd [-- острова через пробел]
var bad := 0


func _initialize() -> void:
	var ids: Array = Array(OS.get_cmdline_user_args())
	if ids.is_empty():
		ids = Content.lands.isles.keys()
	for id: String in ids:
		_check(id)
	print("островов %d, ошибок %d" % [ids.size(), bad])
	quit(1 if bad else 0)


func _fail(t: String) -> void:
	bad += 1
	print("  FAIL ", t)


func _check(id: String) -> void:
	var d := IslandData.open(id)
	d.bake_nav()
	var free := 0
	for r in d.rows:
		for c in d.cols:
			free += int(d.is_free(Vector2i(c, r)))
	var kinds := {}
	for s: Dictionary in d.spots:
		kinds[s.kind] = int(kinds.get(s.kind, 0)) + 1
	print("%s «%s»: свободных клеток %d, места %s" % [id, d.title, free, kinds])
	for k in d.unreached():
		_fail("%s: до клетки %s не дойти" % [id, k])
	if d.rim.is_empty() or not kinds.has("landing") or not kinds.has("home") or int(kinds.get("edge", 0)) < 3:
		_fail("%s: нет причала, жилья или мест, где вылезают враги" % id)
		return
	var from: Vector2 = d.spots.filter(func(s: Dictionary) -> bool: return s.kind == "landing")[0].at
	var seen := d.flood(d.nearest_stand(from, d.height_at(from)))
	for s: Dictionary in d.spots:
		if not _near(d, seen, s.at, maxf(s.room, 1.0) + 1.0):
			_fail("%s: к месту %s у %s не подойти" % [id, s.kind, s.at])


## Дошли ли до точки или хотя бы до её края: посередине может стоять озеро или вулкан.
func _near(d: IslandData, seen: Dictionary, at: Vector2, room: float) -> bool:
	for r in range(0, ceili(room / 0.5) + 1):
		for i in 16:
			var k := d._nav_at(at + Vector2.from_angle(i * TAU / 16.0) * r * 0.5)
			if seen.has(k) or seen.has(k + Vector2i(1000, 0)):
				return true
	return false
