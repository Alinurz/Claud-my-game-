class_name IslandData
extends RefCounted
## Данные острова без графики: высоты, клетки, связи между ярусами.
## Их же будет использовать поиск пути отрядов.

var id := ""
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
var blocked: Dictionary = {}   ## клетки, занятые постройками и лесом
var biome := "meadow"
var bridges: Array = []        ## [{a, b, y, half}] - концы настила и его высота
var solids: Array[Vector3] = []  ## круглые препятствия: x, z, радиус
var _solid_grid: Dictionary = {}

var _h: PackedFloat32Array
var _hc := 0
var _hr := 0
var _hs := 1.0

const SOLID := {"pine_a": 0.12, "pine_b": 0.12, "pine_c": 0.14, "tree_a": 0.12, "tree_b": 0.12, "tree_gold": 0.12, "tree_pink": 0.12, "birch": 0.1,
	"pine_snow": 0.12, "tree_bare": 0.1, "rock_a": 0.45, "rock_b": 0.28, "rock_c": 0.7, "tower": 1.05, "windmill": 0.95, "chapel": 1.0, "house_a": 0.8, "house_b": 0.85, "house_c": 0.95,
	"house_d": 0.75, "well": 0.34, "tree_red": 0.12, "stall": 0.45, "stall_b": 0.45, "hay": 0.36, "cart": 0.4, "barrels": 0.25}
const BUILDINGS := ["chapel", "house_a", "house_b", "house_c", "house_d", "tower", "windmill"]


static func load_file(path: String) -> IslandData:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(parsed is Dictionary, "Не удалось прочитать карту " + path)
	var j: Dictionary = parsed
	var d := IslandData.new()
	d.id = j.id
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
	d.biome = j.get("biome", "meadow")
	for b: Dictionary in j.bridges:
		d.bridges.append({"a": _v(b.a), "b": _v(b.b), "y": float(b.y)})
	for i in j.links_cells.size():
		var l: Dictionary = j.links_cells[i]
		var via: Array[Vector2] = []
		if i < j.links.size():
			d.blocked[Vector2i(l.foot[0], l.foot[1])] = "slope"  # на клетке лежит подъём
			via = [_v(j.links[i].bottom), _v(j.links[i].top)]
		else:
			var b: Dictionary = d.bridges[i - j.links.size()]
			via = [b.a, b.b]
		d.links.append({"low": Vector2i(l.low[0], l.low[1]), "high": Vector2i(l.high[0], l.high[1]), "via": via})
	for b: String in BUILDINGS:
		for p: Array in d.props.get(b, []):
			d.blocked[d.cell_at(Vector2(p[0], p[2]))] = b
	for f: Array in j.get("forest", []):
		d.blocked[Vector2i(f[0], f[1])] = "forest"
	for kind: String in SOLID:
		for p: Array in d.props.get(kind, []):
			d._add_solid(Vector3(p[0], p[2], SOLID[kind] * p[4]))
	return d


static func _v(a: Array) -> Vector2:
	return Vector2(a[0], a[1])


func _add_solid(s: Vector3) -> void:
	solids.append(s)
	var r := s.z + 0.2
	for x in range(floori(s.x - r), floori(s.x + r) + 1):
		for z in range(floori(s.y - r), floori(s.y + r) + 1):
			var k := Vector2i(x, z)
			if not _solid_grid.has(k):
				_solid_grid[k] = []
			_solid_grid[k].append(s)


## Выталкивает точку из домов, стволов и валунов.
func push_out(p: Vector2, r: float) -> Vector2:
	var near: Array = _solid_grid.get(Vector2i(floori(p.x), floori(p.y)), [])
	for s: Vector3 in near:
		var d := p - Vector2(s.x, s.y)
		var need := s.z + r
		var l := d.length()
		if l < need:
			p = Vector2(s.x, s.y) + (d / l if l > 0.001 else Vector2.RIGHT) * need
	return p


## Высота пола с учётом моста: боец на настиле не проваливается, под мостом проходит.
func floor_at(p: Vector2, near_y: float) -> float:
	var h := height_at(p)
	for b: Dictionary in bridges:
		var ab: Vector2 = b.b - b.a
		var len := ab.length()
		var u := ab / len
		var along: float = (p - (b.a as Vector2)).dot(u)
		if along < -0.7 or along > len + 0.7 or absf((p - (b.a as Vector2)).dot(Vector2(-u.y, u.x))) > 0.62:
			continue
		var t := clampf(along / len, 0.0, 1.0) * 2.0 - 1.0
		var deck: float = b.y + 0.34 * (1.0 - t * t)
		if near_y > deck - 0.9:
			return maxf(deck, h)
	return h


## Клетки, куда может причалить корабль, с направлением в открытое море.
func landings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in rows:
		for c in cols:
			var k := Vector2i(c, r)
			if level(k) != 1 or not is_free(k):
				continue
			var from := cell_center(k)
			var best := {}
			for i in 16:
				var dir := Vector2.from_angle(i * TAU / 16.0)
				if dir.dot(from.normalized()) < 0.35:
					continue
				var shore := _shore(from, dir)
				if shore > 2.3 or not _clear_sea(from + dir * shore, dir):
					continue
				var score := shore - dir.dot(from.normalized())
				if best.is_empty() or score < best.score:
					best = {"cell": k, "dir": dir, "land": from + dir * (shore + 0.1), "score": score}
			if not best.is_empty():
				out.append(best)
	return out


func _shore(from: Vector2, dir: Vector2) -> float:
	var t := 0.0
	while t < 4.0:
		if height_at(from + dir * t) < 0.06:
			return t
		if height_at(from + dir * t) > 1.1:
			return 99.0
		t += 0.1
	return 99.0


func _clear_sea(from: Vector2, dir: Vector2) -> bool:
	var side := Vector2(-dir.y, dir.x)
	var t := 0.9
	while t < 40.0:
		for s: float in [-1.0, 0.0, 1.0]:
			var p := from + dir * t + side * s
			if height_at(p) > -0.2:
				return false
			for kind: String in ["stack_a", "stack_b", "stack_c", "dock", "boat", "rowboat"]:
				for q: Array in props.get(kind, []):
					if p.distance_squared_to(Vector2(q[0], q[2])) < 2.4:
						return false
		t += 0.7
	return true


## Кратчайший путь по клеткам. extra - надбавка за опасные клетки.
func find_path(start: Vector2i, goals: Dictionary, extra: Dictionary = {}) -> Array[Vector2i]:
	var cost := {start: 0.0}
	var from := {}
	var open: Array = [[0.0, start]]
	var done := {}
	while not open.is_empty():
		var bi := 0
		for i in range(1, open.size()):
			if open[i][0] < open[bi][0]:
				bi = i
		var cur: Vector2i = open[bi][1]
		open[bi] = open[-1]
		open.pop_back()
		if done.has(cur):
			continue
		done[cur] = true
		if goals.has(cur):
			var out: Array[Vector2i] = [cur]
			while from.has(cur):
				cur = from[cur]
				out.push_front(cur)
			return out
		for n in neighbours(cur):
			if done.has(n):
				continue
			var c: float = cost[cur] + Vector2(n - cur).length() + (0.6 if level(n) != level(cur) else 0.0) + float(extra.get(n, 0.0))
			if c < float(cost.get(n, INF)):
				cost[n] = c
				from[n] = cur
				open.append([c, n])
	return [] as Array[Vector2i]


func link_between(a: Vector2i, b: Vector2i) -> Array[Vector2]:
	for l: Dictionary in links:
		if l.low == a and l.high == b:
			return l.via
		if l.low == b and l.high == a:
			var r: Array[Vector2] = l.via.duplicate()
			r.reverse()
			return r
	return [] as Array[Vector2]


## Можно ли пройти между точками напрямую, не меняя ярус.
func straight(a: Vector2, b: Vector2) -> bool:
	var lv := level(cell_at(a))
	var d := b - a
	var n := ceili(d.length() / 0.3)
	var side := Vector2(-d.y, d.x).normalized() * 0.55
	for i in n + 1:
		var p := a + d * (float(i) / maxi(n, 1))
		for q: Vector2 in [p, p + side, p - side]:
			var c := cell_at(q)
			if level(c) != lv or not is_free(c):
				return false
	return true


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
