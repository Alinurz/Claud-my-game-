class_name Trails
extends RefCounted
## Дороги для вылазки: мелкая сетка по всему острову, с лодками, ящиками и палатками.
## Клетки острова в 2 метра слишком крупные: за перевёрнутой лодкой на берегу люди упирались и не могли обойти.

const STEP := 0.5
var data: IslandData
var _net := AStar2D.new()
var _o: Vector2
var _w := 0
var _main: Dictionary = {}     ## точки, связанные с лагерем


func _init(d: IslandData) -> void:
	data = d
	_o = d.map_origin
	_w = int(d.map_size.x / STEP)
	var hs := {}
	for z in int(d.map_size.y / STEP):
		for x in _w:
			var p := _o + (Vector2(x, z) + Vector2(0.5, 0.5)) * STEP
			if d.nav(p) == 0 or d.push_out(p, 0.17).distance_squared_to(p) > 0.0004:
				continue
			var i := z * _w + x
			var y := d.floor_at(p, 0.0)
			if y < -0.15:
				continue
			hs[i] = y
			var near := 1.0
			for s in [Vector2(0.45, 0), Vector2(-0.45, 0), Vector2(0, 0.45), Vector2(0, -0.45)]:
				if d.nav(p + s) == 0 or d.push_out(p + s, 0.17).distance_squared_to(p + s) > 0.0004:
					near += 0.35   # вдоль самых стен и воды идут неохотно
			_net.add_point(i, p, near)
			for q: int in [i - 1, i - _w, i - _w - 1, i - _w + 1]:
				if hs.has(q) and _open(p, y, _net.get_point_position(q)):
					_net.connect_points(i, q)


func _open(a: Vector2, y: float, b: Vector2) -> bool:
	for k: float in [0.33, 0.67, 1.0]:
		y = data.step(a.lerp(b, k), y)
		if is_nan(y):
			return false
	return true


func _near(p: Vector2, y: float) -> int:
	var c := Vector2i((p - _o) / STEP)
	var best := -1
	var far := INF
	for r in 5:
		for z in range(-r, r + 1):
			for x in range(-r, r + 1):
				if maxi(absi(x), absi(z)) != r:
					continue
				var i := (c.y + z) * _w + c.x + x
				if _net.has_point(i):
					var q := _net.get_point_position(i)
					var l := q.distance_squared_to(p) + absf(data.floor_at(q, y) - y) * 4.0
					if l < far:
						far = l
						best = i
		if best >= 0 and r > 0:
			break
	return best


## Точки пути без первой. Если дойти нельзя, ведёт к ближайшему достижимому месту.
func path(a: Vector2, y: float, b: Vector2, yb: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var i := _near(a, y)
	var j := _near(b, yb)
	if i < 0 or j < 0:
		return out
	out.assign(_net.get_point_path(i, j, true))
	return out


## Ближайшее место, откуда можно дойти до лагеря: для сорвавшихся на пятачок под скалой.
func haven(p: Vector2, camp: Vector2) -> Vector2:
	if _main.is_empty():
		var line := [_near(camp, data.height_at(camp))]
		_main[line[0]] = true
		while not line.is_empty():
			for q in _net.get_point_connections(line.pop_back()):
				if not _main.has(q):
					_main[q] = true
					line.append(q)
	var best := camp
	for i: int in _main:
		var q := _net.get_point_position(i)
		if q.distance_squared_to(p) < best.distance_squared_to(p):
			best = q
	return best
