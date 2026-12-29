class_name IslandPlan
extends RefCounted
## План нового острова: сетка ярусов, подъёмы, мост, деревня, лес, тропы.
## Те же правила, что в tools/art/islandgen.py, но считается прямо на телефоне.
## План годится, если вся суша доступна пешком, причалить можно с разных сторон и есть что защищать.

const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const HOUSES := ["house_a", "house_b", "house_c", "house_d"]
const BIOMES := ["meadow", "autumn", "snow", "heath"]

var rng := RandomNumberGenerator.new()
var attempt := 0                       ## с какой попытки вышел годный план
var big := false             ## большой остров: событие похода
var cols := 0
var rows := 0
var g: PackedInt32Array                ## ярусы 0..4 по клеткам
var busy: PackedByteArray              ## 1 занято постройкой или лесом, 2 под подъёмом
var hops := {}                         ## индекс клетки -> индексы клеток через подъём или мост
var links: Array[Dictionary] = []      ## {b, d, kind}
var bridges: Array = []                ## [Vector2i, Vector2i]
var village := Vector2i.ZERO
var buildings: Array = []              ## [модель, столбец, ряд, поворот, размер]
var paths: Array = []
var forest: Array[Vector2i] = []
var stacks: Array = []
var meadow: Array[Vector2i] = []
var biome := "meadow"


## Ищет годный план, начиная с этого зерна. Один и тот же номер всегда даёт один и тот же остров.
static func find(seed_: int, from := 0) -> IslandPlan:
	for i in range(from, from + 400):
		var p := IslandPlan.new()
		p.rng.seed = seed_ * 1000 + i
		p.attempt = i
		p.biome = BIOMES[seed_ % 4]
		p.big = seed_ >= IslandMaker.BIG
		if p._plan():
			return p
	return null


func lv(k: Vector2i) -> int:
	return g[k.y * cols + k.x] if k.x >= 0 and k.y >= 0 and k.x < cols and k.y < rows else 0


func open(k: Vector2i) -> bool:
	return lv(k) > 0 and busy[k.y * cols + k.x] == 0


func cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in g.size():
		if g[i] > 0 and busy[i] == 0:
			out.append(Vector2i(i % cols, i / cols))
	return out


## Расстояния в шагах от клетки; недоступные клетки -1.
func reach(from: Vector2i) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(g.size())
	dist.fill(-1)
	var q := PackedInt32Array([from.y * cols + from.x])
	dist[q[0]] = 0
	var head := 0
	while head < q.size():
		var u := q[head]
		head += 1
		var next := dist[u] + 1
		for v: int in [u + 1, u - 1, u + cols, u - cols]:  # край сетки всегда море
			if dist[v] < 0 and g[v] == g[u] and busy[v] == 0:
				dist[v] = next
				q.append(v)
		if hops.has(u):
			for v: int in hops[u]:
				if dist[v] < 0 and busy[v] == 0:
					dist[v] = next
					q.append(v)
	return dist


func connected() -> bool:
	var all := 0
	var first := -1
	for i in g.size():
		if g[i] > 0 and busy[i] == 0:
			all += 1
			first = i if first < 0 else first
	if first < 0:
		return false
	for v in reach(Vector2i(first % cols, first / cols)):
		all -= int(v >= 0)
	return all == 0


func route(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var dist := reach(b)
	var out: Array[Vector2i] = []
	var u := a.y * cols + a.x
	if dist[u] < 0:
		return out
	while true:
		out.append(Vector2i(u % cols, u / cols))
		if dist[u] == 0:
			return out
		var opts: Array = [u + 1, u - 1, u + cols, u - cols]
		opts.append_array(hops.get(u, []))
		for v: int in opts:
			if dist[v] == dist[u] - 1 and (g[v] == g[u] or v in hops.get(u, [])):
				u = v
				break
	return out


func shore() -> Array[Vector2i]:
	return cells().filter(func(k: Vector2i) -> bool:
		return lv(k) == 1 and DIRS.any(func(d: Vector2i) -> bool: return lv(k + d) == 0))


# ---------- форма острова ----------
func _noise(sigma: float) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(cols * rows)
	for i in a.size():
		a[i] = rng.randfn()
	var r := ceili(sigma * 3.0)
	var w := PackedFloat32Array()
	for i in range(-r, r + 1):
		w.append(exp(-0.5 * i * i / (sigma * sigma)))
	for pass_ in 2:
		var b := a.duplicate()
		for y in rows:
			for x in cols:
				var s := 0.0
				for i in range(-r, r + 1):
					var q := x + i if pass_ == 0 else y + i
					var top := cols if pass_ == 0 else rows
					while q < 0 or q >= top:
						q = -q - 1 if q < 0 else 2 * top - 1 - q
					s += w[i + r] * (a[y * cols + q] if pass_ == 0 else a[q * cols + x])
				b[y * cols + x] = s
		a = b
	var peak := 1e-9
	for v in a:
		peak = maxf(peak, absf(v))
	for i in a.size():
		a[i] /= peak
	return a


## Оставляет только места, где помещается квадрат 2 на 2: на выступе в одну клетку отряду не встать.
func _fat(m: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(m.size())
	for y in rows - 1:
		for x in cols - 1:
			var i := y * cols + x
			if m[i] and m[i + 1] and m[i + cols] and m[i + cols + 1]:
				out[i] = 1
				out[i + 1] = 1
				out[i + cols] = 1
				out[i + cols + 1] = 1
	return out


## Связные пятна маски.
func _spots(m: PackedByteArray) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	var seen := PackedByteArray()
	seen.resize(m.size())
	for i in m.size():
		if m[i] == 0 or seen[i]:
			continue
		var q := PackedInt32Array([i])
		seen[i] = 1
		var head := 0
		while head < q.size():
			var u := q[head]
			head += 1
			for k in 4:
				var x := u % cols + DIRS[k].x
				var y := u / cols + DIRS[k].y
				if x < 0 or y < 0 or x >= cols or y >= rows:
					continue
				var v := y * cols + x
				if m[v] and not seen[v]:
					seen[v] = 1
					q.append(v)
		out.append(q)
	return out


func _clean(m: PackedByteArray, size: int) -> PackedByteArray:
	for s in _spots(m):
		if s.size() < size:
			for i in s:
				m[i] = 0
	return m


func _layout() -> bool:
	cols = rng.randi_range(29, 32) if big else rng.randi_range(20, 26)
	rows = rng.randi_range(22, 24) if big else rng.randi_range(17, 20)
	var n1 := _noise(2.2)
	var n2 := _noise(2.4)
	var bay := rng.randf() < 0.4
	var ba := rng.randf() * TAU
	var tx := rng.randf_range(-0.35, 0.35)
	var ty := rng.randf_range(-0.45, -0.05)
	var land := PackedByteArray()
	land.resize(cols * rows)
	var hh := PackedFloat32Array()
	hh.resize(cols * rows)
	for y in rows:
		for x in cols:
			var i := y * cols + x
			var u := (x - (cols - 1) / 2.0) / (cols / 2.0 - 0.8)
			var v := (y - (rows - 1) / 2.0) / (rows / 2.0 - 0.8)
			var base := 1.0 - Vector2(u, v).length() + n1[i] * 0.38
			if bay:
				base -= 0.75 * exp(-(pow((u - cos(ba) * 0.85) / 0.28, 2) + pow((v - sin(ba) * 0.85) / 0.28, 2)))
			land[i] = int(base > 0.16)
			hh[i] = base * 0.55 + n2[i] * 0.5 + u * tx + v * ty  # выше чаще сзади, чтобы не закрывать обзор
	land = _clean(_fat(land), 40)
	var sorted := PackedFloat32Array()
	for i in land.size():
		var x := i % cols
		if x == 0 or x == cols - 1 or i < cols or i >= cols * (rows - 1):
			land[i] = 0
		if land[i]:
			sorted.append(hh[i])
	if sorted.size() < 60 or _spots(land).size() != 1:
		return false
	sorted.sort()
	g = PackedInt32Array()
	g.resize(land.size())
	for i in land.size():
		g[i] = land[i]
	var cut := [rng.randf_range(0.36, 0.5), rng.randf_range(0.7, 0.8), rng.randf_range(0.9, 0.95)]
	for L in 3:
		var t := sorted[int(cut[L] * (sorted.size() - 1))]
		var up := PackedByteArray()
		up.resize(g.size())
		for i in g.size():
			up[i] = int(g[i] == L + 1 and hh[i] > t)
		up = _clean(_fat(up), [14, 9, 6][L])
		if L > 0 and rng.randf() >= 0.35:  # верхние ярусы не выходят прямо к нижнему
			for i in g.size():
				if up[i]:
					for d: int in [-1, 1, -cols, cols, -cols - 1, -cols + 1, cols - 1, cols + 1]:
						if g[i + d] < L + 1:
							up[i] = 0
							break
			up = _clean(_fat(up), [14, 9, 6][L])
		for i in g.size():
			if up[i]:
				g[i] = L + 2
	return _holes()


## Ямы в одну-три клетки засыпаем, а остров с большой ямой внутри плато не берём.
func _holes() -> bool:
	for L in range(1, 5):
		var low := PackedByteArray()
		low.resize(g.size())
		for i in g.size():
			low[i] = int(g[i] < L)
		for s in _spots(low):
			if 0 in s:  # открытое пространство вокруг
				continue
			if s.size() > 3:
				return false
			for i in s:
				g[i] = L
	return true


# ---------- подъёмы ----------
func _connect() -> void:
	var used := {}
	for L in range(2, 5):
		var m := PackedByteArray()
		m.resize(g.size())
		for i in g.size():
			m[i] = int(g[i] == L)
		for s in _spots(m):
			var cand: Array[Dictionary] = []
			for i in s:
				var b := Vector2i(i % cols, i / cols)
				for d in DIRS:
					var a := b - d
					var a2 := a - d
					var side := Vector2i(d.y, -d.x)
					if lv(a) == L - 1 and lv(a2) == L - 1 and lv(a + side) <= L and lv(a - side) <= L:
						cand.append({"b": b, "d": d})
			var want := 1 if s.size() < 12 else 2 if s.size() < 40 else 3
			var got: Array[Vector2i] = []
			for w in want:
				var best := {}
				var top := -1.0
				for c in cand:
					var a: Vector2i = c.b - c.d
					if used.has(a) or used.has(a - c.d) or used.has(c.b):
						continue
					var near := 5.0
					for o in got:
						near = minf(near, Vector2(a - o).length())
					var score: float = near + (1.2 if c.d.y < 0 else 0.0) + rng.randf()  # склоны к камере красивее
					if not got.is_empty() and near < 4.5:
						continue
					if score > top:
						top = score
						best = c
				if best.is_empty():
					break
				var foot: Vector2i = best.b - best.d
				links.append({"b": best.b, "d": best.d, "kind": ["ramp", "stairs", "stairs_tall"][L - 2]})
				got.append(foot)
				for k: Vector2i in [best.b, foot, foot - best.d]:
					used[k] = true
				busy[foot.y * cols + foot.x] = 2
				_hop(foot - best.d, best.b)


func _hop(a: Vector2i, b: Vector2i) -> void:
	for p: Array in [[a, b], [b, a]]:
		var i: int = p[0].y * cols + p[0].x
		if not hops.has(i):
			hops[i] = []
		hops[i].append(p[1].y * cols + p[1].x)


func _bridge() -> void:
	var top := 0.0
	var pick := []
	for k in cells():
		var L := lv(k)
		if L < 2:
			continue
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			for gap: int in [2, 3]:
				var e := k + d * (gap + 1)
				if lv(e) != L or lv(k - d) != L or lv(e + d) != L or not (open(e) and open(k - d) and open(e + d)):
					continue
				if range(1, gap + 1).any(func(i: int) -> bool: return lv(k + d * i) >= L or busy[(k.y + d.y * i) * cols + k.x + d.x * i] == 2):
					continue
				var way := reach(k)[e.y * cols + e.x]
				way = 99 if way < 0 else way
				var score := minf(way, 20) + rng.randf() + (3.0 if d.x else 0.0)
				if way > 7 and score > top:
					top = score
					pick = [k, e]
	if not pick.is_empty():
		bridges.append(pick)
		_hop(pick[0], pick[1])


# ---------- застройка ----------
func _put(model: String, k: Vector2i, size := 1.05) -> void:
	buildings.append([model, k.x + rng.randf_range(-0.06, 0.06), k.y + rng.randf_range(-0.06, 0.06), rng.randf_range(-0.7, 0.7), size])
	busy[k.y * cols + k.x] = 1


func _fits(k: Vector2i, keep: Dictionary) -> bool:
	if keep.has(k) or not open(k):
		return false
	var i := k.y * cols + k.x
	busy[i] = 1
	var ok := connected()
	busy[i] = 0
	return ok


static func _far(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## Клетки по возрастанию оценки. Оценка считается один раз: в ней есть случайность.
static func _ranked(list: Array[Vector2i], score: Callable) -> Array[Vector2i]:
	var pairs := list.map(func(k: Vector2i) -> Array: return [score.call(k), k])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array[Vector2i] = []
	for p: Array in pairs:
		out.append(p[1])
	return out


func _plan() -> bool:
	if not _layout():
		return false
	busy = PackedByteArray()
	busy.resize(g.size())
	_connect()
	if rng.randf() < 0.75:
		_bridge()
	if not connected():
		return false
	var all := cells()
	var coast := {}
	for k in shore():
		coast[k] = true
	var keep := {}
	for l in links:
		keep[l.b] = true
		keep[l.b - l.d * 2] = true
	for b: Array in bridges:
		keep[b[0]] = true
		keep[b[1]] = true
		for t in 9:  # под мостом не строят
			keep[Vector2i(Vector2(b[0]).lerp(Vector2(b[1]), t / 8.0).round())] = true
	var mid := Vector2(cols, rows) / 2.0
	var plain := all.filter(func(k: Vector2i) -> bool:
		if lv(k) > 2 or keep.has(k):
			return false
		var same := 0
		for x in range(-1, 2):
			for y in range(-1, 2):
				same += int(open(k + Vector2i(x, y)) and lv(k + Vector2i(x, y)) == lv(k))
		return same >= 8)
	if plain.is_empty():
		return false
	village = _ranked(plain, func(k: Vector2i) -> float: return Vector2(k).distance_to(mid) + rng.randf() * 4.0)[0]
	keep[village] = true
	var homes: Array[Vector2i] = []
	var want := rng.randi_range(8, 10) if big else rng.randi_range(4, 7)
	var ring := all.filter(func(k: Vector2i) -> bool: return k != village and _far(k, village) <= (6 if big else 4) and lv(k) <= 2 and not coast.has(k))
	for k in _ranked(ring, func(k: Vector2i) -> float: return Vector2(k).distance_to(village) + rng.randf() * 2.2):
		if homes.size() >= want:
			break
		if homes.any(func(h: Vector2i) -> bool: return _far(h, k) < 2) or not _fits(k, keep):
			continue
		var chapel := homes.size() == 1 and want >= 5 and lv(k + Vector2i.RIGHT) == lv(k) and lv(k + Vector2i.LEFT) == lv(k)
		_put("chapel" if chapel else HOUSES[rng.randi() % 4], k)
		homes.append(k)
	# хутор в стороне: второе направление обороны
	for k in _ranked(all, func(k: Vector2i) -> float: return -Vector2(k).distance_to(village) + rng.randf() * 5.0):
		var d := Vector2(k).distance_to(village)
		if lv(k) <= 2 and not coast.has(k) and d > 5.0 and d < 11.0 and _fits(k, keep):
			_put(HOUSES[rng.randi() % 4], k)
			homes.append(k)
			break
	if homes.size() < 3:
		return false
	var high := _ranked(all.filter(func(k: Vector2i) -> bool: return lv(k) >= 3), func(k: Vector2i) -> float: return -lv(k) + rng.randf() * 0.8)
	var marks := ["tower", "windmill"] if rng.randf() < 0.6 else ["windmill", "tower"]
	for m: String in marks.slice(0, 1 + int(rng.randf() < 0.6)):
		for k in high:
			if _fits(k, keep) and buildings.all(func(b: Array) -> bool: return maxf(absf(k.x - b[1]), absf(k.y - b[2])) > 2.0):
				_put(m, k, 1.12)
				break
	_grow_forest(all.size(), coast, keep, homes)
	_furnish(keep)
	_trails(coast, mid)
	_drop_dead_ends()
	_skerries()
	var left := cells()
	var beach := shore()
	if left.size() < 95 or beach.size() < 14:
		return false
	var angles := PackedFloat32Array()
	for k in beach:
		angles.append((Vector2(k) - mid).angle())
	angles.sort()
	angles.append(angles[0] + TAU)
	for i in range(1, angles.size()):
		if angles[i] - angles[i - 1] > 3.4:  # берег только с одной стороны: скучно
			return false
	if biome != "snow":
		for k in left:
			if lv(k) >= 2 and not keep.has(k) and Vector2(k).distance_to(village) > 4.0 and meadow.size() < 8:
				meadow.append(k)
	return true


## Лес растёт пятнами и не перекрывает проходы.
func _grow_forest(land: int, coast: Dictionary, keep: Dictionary, homes: Array[Vector2i]) -> void:
	var f := _noise(1.3)
	var goal := int(land * rng.randf_range(0.07, 0.13))
	for k in _ranked(cells(), func(k: Vector2i) -> float: return -f[k.y * cols + k.x]):
		if forest.size() >= goal:
			return
		if lv(k) < (1 if f[k.y * cols + k.x] > 0.3 else 2) or Vector2(k).distance_to(village) < 2.5 or coast.has(k):
			continue
		if homes.any(func(h: Vector2i) -> bool: return _far(h, k) < 2) or not _fits(k, keep):
			continue
		forest.append(k)
		busy[k.y * cols + k.x] = 1


func _furnish(keep: Dictionary) -> void:
	buildings.append(["well", village.x - 0.38, village.y - 0.35, 0.3, 1.05])
	var near := cells().filter(func(k: Vector2i) -> bool: return Vector2(k).distance_to(village) < 5.0 and not keep.has(k) and lv(k) <= 2)
	near = _ranked(near, func(_k: Vector2i) -> float: return rng.randf())
	var goods := ["stall", "crops", "cart", "hay", "crops", "barrels", "stall_b", "hay", "banner", "banner"]
	for i in mini(goods.size(), near.size()):
		var o := 0.0 if goods[i] == "crops" else -0.4
		buildings.append([goods[i], near[i].x + o, near[i].y + o, 0.1 if goods[i] == "crops" else rng.randf_range(-1.0, 1.0), 1.0])


## Тропы от площади к берегам, подъёмам и мосту.
func _trails(coast: Dictionary, mid: Vector2) -> void:
	var ends: Array[Vector2i] = []
	var a0 := rng.randf() * 1.5
	for i in 4:
		var dir := Vector2.from_angle(a0 + i * PI / 2.0)
		var best := Vector2i(-1, -1)
		var top := -INF
		for k: Vector2i in coast:
			if open(k) and (Vector2(k) - mid).dot(dir) > top:
				top = (Vector2(k) - mid).dot(dir)
				best = k
		if best.x >= 0:
			ends.append(best)
	for l in links:
		ends.append(l.b)
	for b: Array in bridges:
		ends.append(b[1])
	for e in ends:
		var way := route(village, e)
		var line := []
		for i in way.size():
			if i:
				for j in links.size():
					var low: Vector2i = links[j].b - links[j].d * 2
					if (way[i - 1] == low and way[i] == links[j].b) or (way[i] == low and way[i - 1] == links[j].b):
						line.append(["l", j, way[i] == low])
				for j in bridges.size():
					if way[i - 1] in bridges[j] and way[i] in bridges[j]:
						line.append(["b", j, way[i] == bridges[j][0]])
			line.append(way[i])
		if line.size() > 1:
			paths.append(line)


## Спуск в воду, где от подножия некуда идти: убирается вместе с клеткой.
func _drop_dead_ends() -> void:
	for j in range(links.size() - 1, -1, -1):
		var foot: Vector2i = links[j].b - links[j].d
		var low: Vector2i = foot - links[j].d
		if lv(low) != 1 or bridges.any(func(b: Array) -> bool: return low in b):
			continue
		if [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN].any(func(o: Vector2i) -> bool: return low + o != foot and lv(low + o) == 1 and open(low + o)):
			continue
		links.remove_at(j)
		for k: Vector2i in [low, foot]:
			g[k.y * cols + k.x] = 0
			busy[k.y * cols + k.x] = 0
		paths = paths.filter(func(line: Array) -> bool: return not line.any(func(q: Variant) -> bool: return q is Array and q[0] == "l" and q[1] == j))
		for line: Array in paths:
			for q: Variant in line:
				if q is Array and q[0] == "l" and q[1] > j:
					q[1] -= 1


## Морские скалы в стороне от берегов.
func _skerries() -> void:
	for i in 9:
		var a := rng.randf() * TAU
		var dir := Vector2(cos(a), sin(a) * 0.85)
		var q := 12.0
		while q < 32.0 and range(-3, 4).any(func(t: int) -> bool: return lv(Vector2i(((dir * (q + t) + Vector2(cols, rows)) / 2.0).floor())) > 0):
			q += 0.5
		q += rng.randf_range(1.5, 3.5)
		stacks.append([["stack_a", "stack_b", "stack_c", "stack_c"][rng.randi() % 4], dir.x * q, dir.y * q, rng.randf_range(0.8, 1.2)])
