class_name IslandData
extends RefCounted
## Данные острова без графики: высоты, клетки, связи между ярусами.
## Их же будет использовать поиск пути отрядов.

var title := ""
var cell := 2.0
var cols := 0
var rows := 0
var origin := Vector2.ZERO
var levels: Array = []
var links: Array = []          ## [{low: Vector2i, high: Vector2i}] - подъёмы и мост
var props: Dictionary = {}
var sheep: Array = []
var map_origin := Vector2.ZERO
var map_size := Vector2.ONE
var blocked: Dictionary = {}   ## клетки, занятые постройками

var _h: PackedFloat32Array
var _hc := 0
var _hr := 0
var _hs := 1.0

const BUILDINGS := ["chapel", "house_a", "house_b", "house_c", "house_d", "tower", "windmill"]


static func load_file(path: String) -> IslandData:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(parsed is Dictionary, "Не удалось прочитать карту " + path)
	var j: Dictionary = parsed
	var d := IslandData.new()
	d.title = j.name
	d.cell = j.cell
	d.cols = int(j.cols)
	d.rows = int(j.rows)
	d.origin = Vector2(j.origin[0], j.origin[1])
	d.levels = j.levels
	d.map_origin = Vector2(j.map_origin[0], j.map_origin[1])
	d.map_size = Vector2(j.map_size[0], j.map_size[1])
	d._hc = int(j.height_cols)
	d._hr = int(j.height_rows)
	d._hs = j.height_step
	d._h = PackedFloat32Array(j.height)
	d.props = j.props
	d.sheep = j.sheep
	for l: Dictionary in j.links_cells:
		d.links.append({"low": Vector2i(l.low[0], l.low[1]), "high": Vector2i(l.high[0], l.high[1])})
	for b: String in BUILDINGS:
		for p: Array in d.props.get(b, []):
			d.blocked[d.cell_at(Vector2(p[0], p[2]))] = b
	return d


func height_at(p: Vector2) -> float:
	var x := (p.x - map_origin.x) / _hs - 0.5
	var y := (p.y - map_origin.y) / _hs - 0.5
	var x0 := clampi(int(floor(x)), 0, _hc - 2)
	var y0 := clampi(int(floor(y)), 0, _hr - 2)
	var fx := clampf(x - x0, 0.0, 1.0)
	var fy := clampf(y - y0, 0.0, 1.0)
	var i := y0 * _hc + x0
	return lerpf(lerpf(_h[i], _h[i + 1], fx), lerpf(_h[i + _hc], _h[i + _hc + 1], fx), fy)


func cell_at(p: Vector2) -> Vector2i:
	return Vector2i(((p - origin) / cell).floor())


func cell_center(c: Vector2i) -> Vector2:
	return origin + (Vector2(c) + Vector2(0.5, 0.5)) * cell


func level(c: Vector2i) -> int:
	if c.x < 0 or c.y < 0 or c.x >= cols or c.y >= rows:
		return 0
	return int(levels[c.y][c.x])


func is_free(c: Vector2i) -> bool:
	return level(c) > 0 and not blocked.has(c)


## Соседи, куда можно перейти: тот же ярус рядом либо проход (подъём, лестница, мост).
func neighbours(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if is_free(c + d) and level(c + d) == level(c):
			out.append(c + d)
	for l: Dictionary in links:
		if l.low == c:
			out.append(l.high)
		elif l.high == c:
			out.append(l.low)
	return out


func reachable_from(start: Vector2i) -> Dictionary:
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		for n in neighbours(queue.pop_back()):
			if not seen.has(n):
				seen[n] = true
				queue.append(n)
	return seen


## Пересечение луча с рельефом. Возвращает Vector3.INF, если луч ушёл в море.
func raycast(from: Vector3, dir: Vector3) -> Vector3:
	var t := (from.y - 8.0) / -dir.y
	var end := from.y / -dir.y
	while t < end:
		var p := from + dir * t
		if p.y <= height_at(Vector2(p.x, p.z)):
			return p
		t += 0.12
	return Vector3.INF
