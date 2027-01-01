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
var sea := 0.0                 ## на какой высоте плывут лодки, только для картинки
var coast: Array[PackedVector2Array] = []   ## рваные края всех кусков парящего острова, первый самый большой
var rim := PackedVector2Array()  ## край самого большого куска: отсюда вылезают враги
var pits: Array[Vector3] = []  ## глубокая вода, лава, гора: x, z, радиус, пройти нельзя
var spots: Array[Dictionary] = []  ## места под задания и сюжет: {kind, at, room}, см. docs/LANDS.md
var land := ""                ## одна из шести земель, см. assets/content/lands.json
var reach := 1.0               ## во сколько раз остров больше малого: под это подстраиваются камера и туман
var abyss := false             ## остров парит в туманной бездне, моря нет
var map_origin := Vector2.ZERO
var map_size := Vector2.ONE
var cover: Array[Vector3] = [] ## кусты: в них прячутся
var woods: Dictionary = {}     ## лесные клетки: пройти можно, но медленнее
var bulky: Dictionary = {}     ## клетки, где посередине стоит телега, прилавок или колодец
var blocked: Dictionary = {}   ## клетки, занятые постройками
var biome := "meadow"
var bridges: Array = []        ## [{a, b, y, half}] - концы настила и его высота
var solids: Array[Vector3] = []  ## круглые препятствия: x, z, радиус
var _solid_grid: Dictionary = {}
var _cover: Dictionary = {}    ## клетка метр на метр -> номера кустов
var _low: Dictionary = {}       ## препятствие -> высота, если через него можно перемахнуть
var ground_image: Image        ## есть только у островов, созданных на телефоне
var shore_image: Image
var terrain: Array = []        ## [вершины, нормали, цвета, UV] там же

var _h: PackedFloat32Array
var _hc := 0
var _hr := 0
var _hs := 1.0

## Мелкая сетка проходимости: 0 стена или вода, 1 ровная земля, 10+i подъём номер i.
const BRINK := 0.35   ## ближе к рваному краю не стоят
const NAV := 0.25
var ramps: Array[Dictionary] = []  ## {low, d, run, y0, y1, half, ease}
var _nav: PackedByteArray
var _span: PackedByteArray      ## 1, где над землёй есть мост
var _nc := 0
var _nr := 0
var _flat: Array[float] = [0.0, TIERS[1], TIERS[2], TIERS[3], TIERS[4]]  ## высота ровной земли каждого яруса
var _rooms: Dictionary = {}
var lanes: Dictionary = {}  ## узкие проходы мимо домов и вдоль обрыва: клетка -> {клетка: [точки, длина в клетках]}
var _cut: Dictionary = {}  ## соседние клетки, между которыми не протиснуться

static var TIERS: Array = Content.land.tiers      ## высота моря у берега и ровной земли ярусов 1-4
static var SOLID: Dictionary = Content.props.solid          ## круглые препятствия: радиус
## Длинные предметы: [радиус, смещения кругов вдоль X...]
static var LONG: Dictionary = Content.props.long
static var LOW: Dictionary = Content.props.low               ## невысокие предметы: высота
static var BUILDINGS: Array = Content.props.buildings


static func load_file(path: String) -> IslandData:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(parsed is Dictionary, "Не удалось прочитать карту " + path)
	return from_dict(parsed)


## Остров по имени: готовый из набора или созданный на месте ("new_123").
static func open(id: String) -> IslandData:
	return IslandMaker.make(id) if IslandMaker.is_new(id) else load_file("res://assets/maps/%s.json" % id)


static func from_dict(j: Dictionary) -> IslandData:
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
	d.sea = float(j.get("sea", 0.0))
	d.abyss = j.get("abyss", false)
	for q: Array in j.get("coast", []):
		d.coast.append(PackedVector2Array(q.map(_v)))
	if not d.coast.is_empty():
		d.rim = d.coast[0]
	d.biome = j.get("biome", "meadow")
	for p: Array in j.get("pits", []):
		d.pits.append(Vector3(p[0], p[1], p[2]))
	for s: Dictionary in j.get("spots", []):
		d.spots.append({"kind": s.kind, "at": _v(s.at), "room": float(s.room)})
	if j.has("land"):
		d.land = j.land
		d.reach = maxf(1.0, maxf(d.cols / 28.0, d.rows / 20.0))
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
	for l: Dictionary in j.links:
		var lo2 := _v(l.bottom)
		var run := lo2.distance_to(_v(l.top))
		d.ramps.append({"low": lo2, "d": (_v(l.top) - lo2) / run, "run": run, "y0": float(l.bottom[2]), "y1": float(l.top[2]), "ramp": l.kind == "ramp", "half": 0.74 if l.kind == "ramp" else 0.62})
		if l.kind != "ramp":  # валуны по бокам лестницы
			var lo := _v(l.bottom)
			var hi := _v(l.top)
			var side := (hi - lo).normalized().orthogonal()
			for i in 5:
				for k: float in [-1.02, 1.02]:
					var q := lo.lerp(hi, 0.1 + i * 0.2) + side * k
					d._add_solid(Vector3(q.x, q.y, 0.3))
	for b: String in BUILDINGS:
		for p: Array in d.props.get(b, []):
			d.blocked[d.cell_at(Vector2(p[0], p[2]))] = b
	for f: Array in j.get("forest", []):
		if not d.blocked.has(Vector2i(f[0], f[1])):
			d.woods[Vector2i(f[0], f[1])] = true
	for kind: String in SOLID:
		for p: Array in d.props.get(kind, []):
			if SOLID[kind] <= 0.14 and (d.woods.has(d.cell_at(Vector2(p[0], p[2]))) or d._by_cliff(Vector2(p[0], p[2]))):
				continue  # сквозь лес продираются;  тонкий ствол вплотную к скале: в щели между ними застревали
			d._add_solid(Vector3(p[0], p[2], SOLID[kind] * p[4]), float(LOW.get(kind, 0.0)) * float(p[4]))
			if kind in BUILDINGS or kind == "rock_c":
				d._add_wall(Vector4(p[0], p[2], SOLID[kind] * p[4] * 0.85, (2.6 if kind != "rock_c" else 1.0) * p[4]))
	for kind: String in Content.props.bushes:
		for p: Array in d.props.get(kind, []):
			d._add_cover(Vector3(p[0], p[1], p[2]))
	for kind: String in LONG:
		for p: Array in d.props.get(kind, []):
			for i in range(1, LONG[kind].size()):
				var o := Vector2(LONG[kind][i], 0.0) * float(p[4])
				d._add_solid(Vector3(p[0] + o.x * cos(p[3]), p[2] - o.x * sin(p[3]), LONG[kind][0] * p[4]), float(LOW.get(kind, 0.0)) * float(p[4]))
				if kind in BUILDINGS:
					d._add_wall(Vector4(p[0] + o.x * cos(p[3]), p[2] - o.x * sin(p[3]), LONG[kind][0] * p[4] * 0.8, 1.35 * p[4]))
	for k: Vector3 in d.solids:
		var c := d.cell_at(Vector2(k.x, k.y))
		if d.cell_center(c).distance_to(Vector2(k.x, k.y)) < k.z + 0.25:
			d.bulky[c] = true
	return d


## Строит сетку проходимости. Карта высот грубая, обрыв на ней выглядит крутым склоном,
## поэтому земля считается ровной только около высоты своего яруса, а наверх ведут лишь подъёмы и мосты.
func bake_nav() -> void:
	if not _nav.is_empty():
		return
	for lv in range(2, 5):
		var hs: Array[float] = []
		for r in rows:
			for c in cols:
				if level(Vector2i(c, r)) == lv:
					hs.append(height_at(cell_center(Vector2i(c, r))))
		if not hs.is_empty():
			hs.sort()
			_flat[lv] = hs[hs.size() / 2]
	_nc = ceili(map_size.x / NAV)
	_nr = ceili(map_size.y / NAV)
	var nav := PackedByteArray()
	nav.resize(_nc * _nr)
	var firm: Array[PackedVector2Array] = []
	for q in coast:
		firm.append_array(Geometry2D.offset_polygon(q, -BRINK))
	for y in _nr:
		for x in _nc:
			var p := map_origin + Vector2(x + 0.5, y + 0.5) * NAV
			var h := height_at(p)
			if not (h > 0.03 and h < 0.8 or absf(h - _flat[2] - 0.01) < 0.27 or absf(h - _flat[3] - 0.01) < 0.27 or absf(h - _flat[4] - 0.01) < 0.27):
				continue
			if not abyss or firm.any(func(f: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(p, f)):
				nav[y * _nc + x] = 1
	_dig(nav)
	if abyss:
		nav = _without_ledges(nav)
	for pass_no in 2:  # сначала насыпи и валуны по бокам становятся стеной, потом открываются сами подъёмы
		for i in ramps.size():
			var q: Dictionary = ramps[i]
			var top: Vector2 = q.low + q.d * q.run
			var from := _nav_at(Vector2(minf(q.low.x, top.x), minf(q.low.y, top.y)) - Vector2(2.2, 2.2))
			var to := _nav_at(Vector2(maxf(q.low.x, top.x), maxf(q.low.y, top.y)) + Vector2(2.2, 2.2))
			for y in range(maxi(from.y, 0), mini(to.y, _nr - 1) + 1):
				for x in range(maxi(from.x, 0), mini(to.x, _nc - 1) + 1):
					var rel := map_origin + Vector2(x + 0.5, y + 0.5) * NAV - (q.low as Vector2)
					var al: float = rel.dot(q.d)
					var ac: float = absf(rel.cross(q.d))
					if pass_no == 0:
						var side := 1.25
						if q.ramp:  # насыпь у подножия узкая, кверху шире
							var rise: float = (q.y1 - q.y0) * al / q.run
							var sk := pow(maxf(rise, 0.0) / (maxf(rise, 0.0) + 0.3), 0.8)
							side = (0.62 + 0.38 * sk) * (1.35 - 0.3 * al / q.run) * (1.0 + sk * (0.35 + 0.4 * al / q.run))
						if al > q.run * 0.2 and al < q.run + 0.05 and ac < side:
							nav[y * _nc + x] = 0
					elif al > -0.15 and al < q.run + 1.1 and ac < q.half:
						nav[y * _nc + x] = 10 + i
	var span := PackedByteArray()
	span.resize(_nc * _nr)
	for b: Dictionary in bridges:
		var lo := _nav_at((b.a as Vector2).min(b.b) - Vector2.ONE)
		var hi := _nav_at((b.a as Vector2).max(b.b) + Vector2.ONE)
		for y in range(maxi(lo.y, 0), mini(hi.y, _nr - 1) + 1):
			for x in range(maxi(lo.x, 0), mini(hi.x, _nc - 1) + 1):
				span[y * _nc + x] = 1
	_span = span
	_nav = nav
	_trim()
	_find_lanes()


## Реки, озёра и горы закрывают проход. Мост через них кладётся поверх.
func _dig(nav: PackedByteArray) -> void:
	for p in pits:
		var from := _nav_at(Vector2(p.x - p.z, p.y - p.z))
		var to := _nav_at(Vector2(p.x + p.z, p.y + p.z))
		for y in range(maxi(from.y, 0), mini(to.y, _nr - 1) + 1):
			for x in range(maxi(from.x, 0), mini(to.x, _nc - 1) + 1):
				if (map_origin + Vector2(x + 0.5, y + 0.5) * NAV).distance_to(Vector2(p.x, p.y)) < p.z:
					nav[y * _nc + x] = 0
		var c := cell_at(Vector2(p.x, p.y))
		if cell_center(c).distance_to(Vector2(p.x, p.y)) < p.z + 0.3:
			blocked[c] = "pit"


## Полка под скалой уже полуметра: на неё не встать, а упавший оттуда не выберется.
func _without_ledges(nav: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(nav.size())
	for y in _nr - 1:
		for x in _nc - 1:
			var i := y * _nc + x
			if nav[i] and nav[i + 1] and nav[i + _nc] and nav[i + _nc + 1]:
				for k: int in [i, i + 1, i + _nc, i + _nc + 1]:
					out[k] = 1
	return out


## Убирает из игры клетки, где не поместиться или куда не дойти (край обрыва, кромка воды).
func _trim() -> void:
	var free: Array[Vector2i] = []
	for r in rows:
		for c in cols:
			var k := Vector2i(c, r)
			if is_free(k):
				if height_at(cell_center(k)) < -0.3 or room(k).size() < 10 and not links.any(func(l: Dictionary) -> bool: return l.low == k or l.high == k):
					blocked[k] = "cliff"
				else:
					free.append(k)
	for k in free:
		for o: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			var n := k + o
			if is_free(n) and level(n) == level(k) and not _gap(k, n):
				_cut[[k, n]] = true
				_cut[[n, k]] = true
	var left := {}
	for k in free:
		left[k] = true
	var best := {}
	while not left.is_empty():
		var part := reachable_from(left.keys()[0])
		for k: Vector2i in part:
			left.erase(k)
		if part.size() > best.size():
			best = part
	for k in free:
		if not best.has(k):
			blocked[k] = "cliff"
	var lost := unreached()  # клетка есть, а ногами до неё не дойти
	if lost.size() < best.size() / 4:
		for k in lost:
			blocked[k] = "cliff"


## Дом или край обрыва занимает клетку целиком, хотя рядом с ним можно пройти. Такие места ищутся мелкой сеткой:
## если между близкими клетками есть короткая дорога, а по клеткам выходит крюк, они связываются напрямую.
func _find_lanes() -> void:
	const AROUND := [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
	var found: Array = []
	for r in rows:
		for c in cols:
			var a := Vector2i(c, r)
			if not is_free(a) or AROUND.all(func(o: Vector2i) -> bool: return is_free(a + o) and level(a + o) == level(a)):
				continue
			var near := _steps(a, 7.0)
			var want := {}
			for x in range(-3, 4):
				for z in range(0, 4):
					var b := a + Vector2i(x, z)
					if (z > 0 or x > 0) and is_free(b) and level(b) == level(a) and float(near.get(b, 9.0)) > Vector2(x, z).length() * 1.2 + 1.1:
						want[_nav_at(cell_center(b))] = b
			if not want.is_empty():
				_probe(a, want, near, found)
	found.sort_custom(func(p: Array, q: Array) -> bool: return p[2] < q[2])
	for q: Array in found:
		if float(_steps(q[0], 9.0).get(q[1], 9.0)) > q[2] + 1.0:
			var back: Array[Vector2] = q[3].duplicate()
			back.reverse()
			for k: Array in [[q[0], q[1], q[3]], [q[1], q[0], back]]:
				if not lanes.has(k[0]):
					lanes[k[0]] = {}
				lanes[k[0]][k[1]] = [k[2], q[2]]


## Дорога по клеткам до всего, что ближе limit.
func _steps(a: Vector2i, limit: float) -> Dictionary:
	var out := {a: 0.0}
	var queue: Array[Vector2i] = [a]
	var i := 0
	while i < queue.size():
		var k := queue[i]
		i += 1
		for n in neighbours(k):
			var w: float = out[k] + hop(k, n)
			if w < limit and w < float(out.get(n, INF)) - 0.01:
				out[n] = w
				queue.append(n)
	return out


func hop(a: Vector2i, b: Vector2i) -> float:
	if lanes.has(a) and lanes[a].has(b):
		return lanes[a][b][1]
	return Vector2(b - a).length()


## Мелкий поиск от центра клетки: от стен и камней держимся на ширину бойца с запасом.
func _probe(a: Vector2i, want: Dictionary, near: Dictionary, found: Array) -> void:
	var start := _nav_at(nearest_stand(cell_center(a), height_at(cell_center(a))))
	var cost := {start: 0}
	var from := {}
	var rows_: Array = []  # очереди по длине пути: 10 за шаг, 14 по диагонали
	rows_.resize(330)
	rows_[0] = [start]
	var left := want.size()
	for w in 330:
		if rows_[w] == null or left == 0:
			continue
		for k: Vector2i in rows_[w]:
			if cost[k] < w:
				continue
			if want.has(k):
				left -= 1
				var b: Vector2i = want[k]
				var l := w * NAV / 10.0 / cell
				if float(near.get(b, 9.0)) > l + 1.0:
					var pts: Array[Vector2] = []
					var q := k
					while from.has(q):
						q = from[q]
						if q != start:
							pts.push_front(map_origin + (Vector2(q) + Vector2(0.5, 0.5)) * NAV)
					found.append([a, b, l, _taut(cell_center(a), pts, cell_center(b))])
			for x in range(-1, 2):
				for z in range(-1, 2):
					var n := k + Vector2i(x, z)
					var v := w + (14 if x != 0 and z != 0 else 10)
					if v >= 330 or v >= int(cost.get(n, 9999)) or not _wide(n):
						continue
					cost[n] = v
					from[n] = k
					if rows_[v] == null:
						rows_[v] = []
					rows_[v].append(n)


var _wide_at: Dictionary = {}

func _wide(k: Vector2i) -> bool:
	if not _wide_at.has(k):
		_wide_at[k] = _spacious(map_origin + (Vector2(k) + Vector2(0.5, 0.5)) * NAV)
	return _wide_at[k]


func _spacious(p: Vector2) -> bool:
	if nav(p) != 1 or height_at(p) < 0.05:
		return false
	for o: Vector2 in [Vector2(0.3, 0), Vector2(-0.3, 0), Vector2(0, 0.3), Vector2(0, -0.3)]:
		if nav(p + o) == 0:
			return false
	for s: Vector3 in _solid_grid.get(Vector2i(floori(p.x), floori(p.y)), []):
		if s.z > 0.15 and p.distance_to(Vector2(s.x, s.y)) < s.z + 0.32:
			return false
	return true


## Оставляет только точки, где дорога поворачивает.
func _taut(a: Vector2, pts: Array[Vector2], b: Vector2) -> Array[Vector2]:
	var all: Array[Vector2] = [a]
	all.append_array(pts)
	all.append(b)
	var out: Array[Vector2] = []
	var i := 0
	while i < all.size() - 1:
		var j := all.size() - 1
		while j > i + 1:
			var n := ceili(all[i].distance_to(all[j]) / 0.12)
			var ok := true
			for q in range(1, n):
				if not _spacious(all[i].lerp(all[j], float(q) / n)):
					ok = false
					break
			if ok:
				break
			j -= 1
		if j < all.size() - 1:
			out.append(all[j])
		i = j
	return out


## Обход острова мелкими шагами, как идут бойцы. Настил моста записан со сдвигом 1000: под ним другое место.
func flood(from: Vector2, by_ramps := true) -> Dictionary:
	var a := _nav_at(from)
	var seen := {a: height_at(from)}
	var queue: Array[Vector2i] = [a]
	var i := 0
	while i < queue.size():
		var k := queue[i]
		i += 1
		for o: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n := Vector2i(k.x % 1000, k.y) + o
			if seen.has(n) and seen.has(n + Vector2i(1000, 0)):
				continue
			var p := map_origin + (Vector2(n) + Vector2(0.5, 0.5)) * NAV
			var deck := _deck(p)
			if not by_ramps and (nav(p) >= 10 or deck < 100.0):
				continue
			var h := step(p, seen[k])
			if is_nan(h):
				continue
			if h == deck:
				n.x += 1000
			if not seen.has(n):
				seen[n] = h
				queue.append(n)
	return seen


## Свободные клетки, до которых по земле, подъёмам и мостам на самом деле не дойти. У годного острова пусто.
func unreached() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen := {}
	for r in rows:
		for c in cols:
			var k := Vector2i(c, r)
			if is_free(k):
				if seen.is_empty():
					seen = flood(room(k)[0])
				else:
					var ok := false
					for p in room(k):
						ok = ok or seen.has(_nav_at(p)) or seen.has(_nav_at(p) + Vector2i(1000, 0))
					if not ok:
						out.append(k)
	return out


## Есть ли между соседними клетками место, чтобы пройти.
func _gap(a: Vector2i, b: Vector2i) -> bool:
	var d := cell_center(b) - cell_center(a)
	var side := Vector2(-d.y, d.x).normalized()
	for o: float in [0.0, 0.3, -0.3, 0.6, -0.6, 0.85, -0.85]:
		var ok := true
		for i in range(1, 9):
			if nav(cell_center(a) + side * o + d * (0.1 + 0.1 * i)) == 0:
				ok = false
				break
		if ok:
			return true
	return false


func _nav_at(p: Vector2) -> Vector2i:
	return Vector2i(((p - map_origin) / NAV).floor())


func nav(p: Vector2) -> int:
	var x := int((p.x - map_origin.x) / NAV)
	var y := int((p.y - map_origin.y) / NAV)
	return _nav[y * _nc + x] if x >= 0 and y >= 0 and x < _nc and y < _nr else 0


func _ramp_floor(i: int, p: Vector2) -> float:
	var q: Dictionary = ramps[i]
	var t := clampf((p - (q.low as Vector2)).dot(q.d) / q.run, 0.0, 1.0)
	if q.ramp:
		t = t * 0.75 + 0.25 * t * t * (3.0 - 2.0 * t)
	return lerpf(q.y0, q.y1, t) + (0.05 if q.ramp else 0.0)


## Пол, на который можно ступить с высоты y, или NAN, если там стена, вода или другой ярус.
func step(p: Vector2, y: float) -> float:
	var x := int((p.x - map_origin.x) / NAV)
	var z := int((p.y - map_origin.y) / NAV)
	if x < 0 or z < 0 or x >= _nc or z >= _nr:
		return NAN
	var i := z * _nc + x
	var h := NAN
	if _span[i] != 0:
		var deck := _deck(p)
		if y > deck - 0.6:
			return deck if absf(deck - y) < 0.36 else NAN
	var k := _nav[i]
	if k == 0:
		return NAN
	h = _ground(p) if k == 1 else _ramp_floor(k - 10, p)
	return h if absf(h - y) < 0.36 else NAN


## Высота земли своего яруса. У самого обрыва карта высот уже ползёт вверх или вниз по скале, а боец стоит ровно.
func _ground(p: Vector2) -> float:
	var h := height_at(p)
	if h <= 0.8:
		return h
	var best := 0.8
	for lv in range(2, 5):
		var near := clampf(h, _flat[lv] - 0.26, _flat[lv] + 0.28)
		if absf(near - h) < absf(best - h):
			best = near
	return best


## Высота настила моста в этой точке, INF вне моста.
func _deck(p: Vector2) -> float:
	for b: Dictionary in bridges:
		var ab: Vector2 = b.b - b.a
		var len := ab.length()
		var u := ab / len
		var along: float = (p - (b.a as Vector2)).dot(u)
		if along < -0.05 or along > len + 0.05 or absf((p - (b.a as Vector2)).cross(u)) > 0.55:
			continue
		var t := clampf(along / len, 0.0, 1.0) * 2.0 - 1.0
		return b.y + 0.34 * (1.0 - t * t)
	return INF


## Под ногами доски моста, а не земля.
func on_deck(p: Vector2, y: float) -> bool:
	return absf(_deck(p) - y) < 0.2


## Можно ли стоять: не стена, не вода, не внутри дома или камня.
func can_stand(p: Vector2, y: float) -> bool:
	return not is_nan(step(p, y)) and push_out(p, 0.15).distance_squared_to(p) < 0.0009


## Ближайшее место, где можно стоять, по возможности на том же ярусе.
func nearest_stand(p: Vector2, y: float) -> Vector2:
	if can_stand(p, y):
		return p
	for any: bool in [false, true]:
		for i in range(1, 13):
			for k in 16:
				var q := p + Vector2.from_angle(k * TAU / 16.0 + i * 0.2) * i * 0.22
				if any and nav(q) == 1 and push_out(q, 0.15).distance_squared_to(q) < 0.0009 or not any and can_stand(q, y):
					return q
	return p


## Свободные точки вокруг центра клетки, до которых можно дойти, не обходя стену.
func room(c: Vector2i) -> PackedVector2Array:
	if _rooms.has(c):
		return _rooms[c]
	var out := _room(c, false)
	if out.size() < 24:  # тесно: можно встать и на край подъёма
		out = _room(c, true)
	_rooms[c] = out
	return out


func _room(c: Vector2i, on_ramp: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	var mid := cell_center(c)
	var start := nearest_stand(mid, height_at(mid))
	var seen := {Vector2i.ZERO: floor_at(start, height_at(start) + 0.3)}
	var queue: Array[Vector2i] = [Vector2i.ZERO]
	var i := 0
	while i < queue.size():
		var k := queue[i]
		i += 1
		out.append(start + Vector2(k) * NAV)
		for o: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n := k + o
			if seen.has(n):
				continue
			var p := start + Vector2(n) * NAV
			if absf(p.x - mid.x) < 1.3 and absf(p.y - mid.y) < 1.3 and (nav(p) == 1 or on_ramp) and can_stand(p, seen[k]):
				seen[n] = step(p, seen[k])
				queue.append(n)
	return out


## Видно ли бойцу с земли прямую дорогу до точки: ни стены, ни дома между ними.
func clear_line(a: Vector2, ya: float, b: Vector2) -> bool:
	var n := ceili(a.distance_to(b) / 0.24)
	var y := ya
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		y = step(p, y)
		if is_nan(y):
			return false
		for s: Vector3 in _solid_grid.get(Vector2i(floori(p.x), floori(p.y)), []):
			if s.z > 0.4 and p.distance_squared_to(Vector2(s.x, s.y)) < s.z * s.z:
				return false
	return true


static func _v(a: Array) -> Vector2:
	return Vector2(a[0], a[1])


var _walls := {}               ## стены домов и большие скалы: о них ломаются стрелы


func _add_wall(w: Vector4) -> void:
	for x in range(floori(w.x - w.z), floori(w.x + w.z) + 1):
		for z in range(floori(w.y - w.z), floori(w.y + w.z) + 1):
			var k := Vector2i(x, z)
			if not _walls.has(k):
				_walls[k] = []
			_walls[k].append(w)


func near_wall(p: Vector2) -> bool:
	return _walls.has(Vector2i(floori(p.x), floori(p.y)))


## Упрётся ли в стену то, что летит над землёй на высоте up.
func walled(p: Vector2, up: float) -> bool:
	for w: Vector4 in _walls.get(Vector2i(floori(p.x), floori(p.y)), []):
		if up < w.w and p.distance_squared_to(Vector2(w.x, w.y)) < w.z * w.z:
			return true
	return false


func _add_cover(p: Vector3) -> void:
	var k := Vector2i(floori(p.x), floori(p.z))
	if not _cover.has(k):
		_cover[k] = []
	_cover[k].append(cover.size())
	cover.append(p)


## Номера кустов не дальше r от места p.
func cover_around(p: Vector2, y: float, r: float) -> Array[int]:
	var out: Array[int] = []
	for x in range(floori(p.x - r), floori(p.x + r) + 1):
		for z in range(floori(p.y - r), floori(p.y + r) + 1):
			for i: int in _cover.get(Vector2i(x, z), []):
				if absf(cover[i].y - y) < 0.6 and Vector2(cover[i].x, cover[i].z).distance_to(p) < r:
					out.append(i)
	return out


func _add_solid(s: Vector3, low := 0.0) -> void:
	solids.append(s)
	if low > 0.0:
		_low[s] = low
	var r := s.z + 0.4
	for x in range(floori(s.x - r), floori(s.x + r) + 1):
		for z in range(floori(s.y - r), floori(s.y + r) + 1):
			var k := Vector2i(x, z)
			if not _solid_grid.has(k):
				_solid_grid[k] = []
			_solid_grid[k].append(s)


## Невысокое препятствие прямо по ходу: [место и радиус, высота] или пусто.
func low_ahead(p: Vector2, dir: Vector2, far: float) -> Array:
	var q := p + dir * far
	for s: Vector3 in _solid_grid.get(Vector2i(floori(q.x), floori(q.y)), []):
		var d := Vector2(s.x, s.y) - p
		if _low.has(s) and d.length() < s.z + far and d.dot(dir) > d.length() * 0.8:
			return [s, _low[s]]
	return []


## Выталкивает точку из домов, стволов и валунов.
func push_out(p: Vector2, r: float) -> Vector2:
	var near: Array = _solid_grid.get(Vector2i(floori(p.x), floori(p.y)), [])
	for i in 3:  # между двумя камнями одного прохода мало
		var hit := false
		for s: Vector3 in near:
			var d := p - Vector2(s.x, s.y)
			var need := s.z + r
			var l := d.length()
			if l < need - 0.001:
				p = Vector2(s.x, s.y) + (d / l if l > 0.001 else Vector2.RIGHT) * need
				hit = true
		if not hit:
			break
	return p


## Высота пола с учётом моста: боец на настиле не проваливается, под мостом проходит.
func floor_at(p: Vector2, near_y: float) -> float:
	var deck := _deck(p)
	if near_y > deck - 0.9:
		return deck
	var k := nav(p) if not _nav.is_empty() else 0
	return _ramp_floor(k - 10, p) if k >= 10 else _ground(p) if k == 1 else height_at(p)


## Клетки, куда может причалить корабль, с направлением в открытое море.
func landings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in rows:
		for c in cols:
			var k := Vector2i(c, r)
			if level(k) != 1 or not is_free(k) or woods.has(k):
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


## Цена дороги от клетки до всех, куда можно дойти. Дешевле, чем искать путь к каждому дому отдельно.
func spread(start: Vector2i, extra: Dictionary = {}) -> Dictionary:
	var cost := {start: 0.0}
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
		for n in neighbours(cur):
			if done.has(n):
				continue
			var c: float = cost[cur] + hop(cur, n) + (0.6 if level(n) != level(cur) else 0.0) + float(extra.get(n, 0.0)) + (0.6 if bulky.has(n) or woods.has(n) else 0.0)
			if c < float(cost.get(n, INF)):
				cost[n] = c
				open.append([c, n])
	return cost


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
		if is_free(c + d) and level(c + d) == level(c) and not _cut.has([c, c + d]):
			out.append(c + d)
	for l: Dictionary in links:
		if l.low == c and is_free(l.high):
			out.append(l.high)
		elif l.high == c and is_free(l.low):
			out.append(l.low)
	if lanes.has(c):
		for n: Vector2i in lanes[c]:
			if is_free(n):
				out.append(n)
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


## Насыпь или боковые валуны подъёма: по ней не ходят и на ней ничего не стоит.
func mound(p: Vector2) -> bool:
	for q: Dictionary in ramps:
		var rel := p - (q.low as Vector2)
		var al: float = rel.dot(q.d)
		if al > -0.2 and al < q.run + 0.3 and absf(rel.cross(q.d)) < (1.9 if q.ramp else 1.35):
			return true
	return false


func _by_cliff(p: Vector2) -> bool:
	var h := height_at(p)
	for i in 8:
		if height_at(p + Vector2.from_angle(i * TAU / 8.0) * 0.65) > h + 0.5:
			return true
	return false
