class_name IslandMaker
extends RefCounted
## Строит остров по плану прямо на телефоне: рельеф, карту высот, маски земли, расстановку.
## Повторяет tools/art/island.py в облегчённом виде. Работает в фоновом потоке, узлов не трогает.
## Номер острова ("new_123") полностью определяет результат, поэтому хранить остров не нужно.

const CELL := 2.0
const UP := 6                   ## точек рабочей сетки на клетку
const PAD := 6                  ## клеток моря вокруг
const S := CELL / UP
const H: Array[float] = [-1.4, 0.5, 1.65, 3.45, 5.45]
const WAVE: Array[float] = [0.0, 0.07, 0.09, 0.08, 0.07]
const FAR := 1e6
const BIOMES := {
	"meadow": {"grass": ["b9c987", "a6c07c", "9ab877", "b4c48a"], "sand": "ecdcb6", "rock": ["c3b5ac", "a4979c", "7f7689"],
		"forest": ["pine_a", "pine_b", "pine_c"], "trees": ["tree_a", "tree_b", "tree_a", "birch", "tree_pink"], "bush": ["bush_a", "bush_b"], "tuft": "grass", "tall": "grass_tall", "flowers": 260},
	"autumn": {"grass": ["d6c27c", "c9b56c", "bfa964", "cdb878"], "sand": "e6d2ac", "rock": ["bfae9f", "a08f8d", "7d7079"],
		"forest": ["tree_gold", "tree_red", "pine_b"], "trees": ["tree_gold", "tree_red", "birch", "tree_bare"], "bush": ["bush_gold", "bush_b"], "tuft": "grass_dry", "tall": "tall_dry", "flowers": 60},
	"snow": {"grass": ["dfe6ea", "e8edf0", "eef2f4", "f5f7f8"], "sand": "cfc9bf", "rock": ["aeb4c2", "8f95a8", "6f748c"],
		"forest": ["pine_snow", "pine_snow", "pine_c"], "trees": ["pine_snow", "tree_bare"], "bush": ["bush_snow"], "tuft": "grass_snow", "tall": "grass_snow", "flowers": 0},
	"heath": {"grass": ["b9b58a", "b39fae", "a78fa8", "b8a6a8"], "sand": "e3d4bd", "rock": ["aba3a6", "8c8591", "6c667c"],
		"forest": ["pine_c", "tree_bare", "pine_a"], "trees": ["tree_bare", "birch", "pine_b"], "bush": ["bush_heath", "bush_heath", "bush_a"], "tuft": "grass_heath", "tall": "tall_dry", "flowers": 120},
}
## Радиус занятого места и половины сторон тени под постройкой.
## Половины сторон основания построек: та же таблица в tools/art/island.py.
const FOOT := {"stall": Vector2(0.62, 0.42), "stall_b": Vector2(0.62, 0.42), "cart": Vector2(0.4, 0.6), "well": Vector2(0.4, 0.4), "hay": Vector2(0.42, 0.42), "barrels": Vector2(0.36, 0.36),
	"house_a": Vector2(0.95, 0.75), "house_b": Vector2(0.95, 0.75), "house_c": Vector2(0.95, 0.75), "house_d": Vector2(0.95, 0.75), "chapel": Vector2(1.5, 0.8), "tower": Vector2(0.9, 0.9),
	"windmill": Vector2(0.85, 0.85), "crops": Vector2(0.85, 0.7), "banner": Vector2(0.22, 0.22)}
const CORNER := ["stall", "stall_b", "cart", "hay", "barrels", "banner", "well"]
const GOODS := ["stall", "stall_b", "cart", "hay", "barrels", "crops", "banner"]
const SPEC := {
	"chapel": [1.75, 1.5, 0.75], "house_a": [1.15, 0.85, 0.65], "house_b": [1.15, 0.85, 0.65], "house_c": [1.3, 0.85, 0.65], "house_d": [1.15, 0.85, 0.65],
	"tower": [1.35, 0.9, 0.9], "windmill": [1.2, 0.85, 0.85], "well": [0.5, 0.3, 0.3], "stall": [0.75, 0.5, 0.4], "stall_b": [0.75, 0.5, 0.4], "crops": [1.5, 0.0, 0.0],
	"hay": [0.6, 0.2, 0.2], "cart": [0.6, 0.3, 0.5], "barrels": [0.5, 0.2, 0.2], "banner": [0.3, 0.05, 0.05],
}

var plan: IslandPlan
var rng := RandomNumberGenerator.new()
var nx := 0
var nz := 0
var x0 := 0.0
var z0 := 0.0
var org := Vector2.ZERO
var region: Array[PackedFloat32Array] = []   ## сглаженные ярусы, граница на 0.5
var gone: Array[PackedFloat32Array] = []     ## расстояние до яруса снаружи
var deep: PackedFloat32Array                 ## расстояние вглубь суши
var brink: PackedFloat32Array                ## до ближайшей кромки любого яруса
var warp: PackedFloat32Array
var und: PackedFloat32Array
var tone: PackedFloat32Array
var woods: PackedFloat32Array
var top: PackedInt32Array
var heights: PackedFloat32Array
var pathd: PackedFloat32Array
var solid: PackedFloat32Array
var shadow: PackedFloat32Array
var sand: PackedFloat32Array
var props := {}
var links_out: Array[Dictionary] = []
var _seated: Array = []                  ## уже стоящие постройки: [точка, поворот, половины сторон]
var bridges_out: Array[Dictionary] = []
var _placed: Array[Vector3] = []
var _grass: Array[Color] = []
var _rock: Array[Color] = []
const BIG := 10000000            ## острова с такими номерами больше обычных
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _uv := PackedVector2Array()


static func is_new(id: String) -> bool:
	return id.begins_with("new_")


## Полный остров по его номеру. Вызывать можно из любого потока.
static func make(id: String) -> IslandData:
	var seed_ := int(id.trim_prefix("new_"))
	var from := 0
	while true:
		var m := IslandMaker.new()
		m.plan = IslandPlan.find(seed_, from)
		assert(m.plan != null, "Не нашёлся план для " + id)
		m.rng.seed = seed_ + 77
		var d := m._build(id)
		d.bake_nav()
		if d.landings().size() >= 8 and d.unreached().is_empty():  # кораблям есть где причалить, до каждой клетки можно дойти
			return d
		from = m.plan.attempt + 1
	return null


func _build(id: String) -> IslandData:
	var bio: Dictionary = BIOMES[plan.biome]
	for h: String in ["ffffff"] + bio.grass:
		_grass.append(Color(h))
	for h: String in bio.rock:
		_rock.append(Color(h))
	org = -Vector2(plan.cols, plan.rows) * CELL / 2.0
	x0 = org.x - PAD * CELL
	z0 = org.y - PAD * CELL
	nx = (plan.cols + 2 * PAD) * UP
	nz = (plan.rows + 2 * PAD) * UP
	_fields()
	for L in range(1, 5):
		for ring in _rings(region[L]):
			_tier(ring, L, Color(bio.sand))
	for l in plan.links:
		_link(l)
	for b: Array in plan.bridges:
		_bridge(b[0], b[1])
	_trails()
	_houses()
	_plants(bio)
	return _finish(id)


# ---------- поля ----------
func _blank(value := 0.0) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(nx * nz)
	a.fill(value)
	return a


func _noise(size: float) -> PackedFloat32Array:
	var f := FastNoiseLite.new()
	f.seed = rng.randi() & 0xffff
	f.frequency = 0.2 / size
	f.fractal_type = FastNoiseLite.FRACTAL_NONE
	var a := _blank()
	for z in nz:
		for x in nx:
			a[z * nx + x] = f.get_noise_2d(x * S, z * S) * 2.4
	return a


## Ярус, размытый гауссом: веса считаются сразу по клеткам, это в десятки раз быстрее размытия картинки.
func _smooth(level: int) -> PackedFloat32Array:
	var w: Array[Vector3] = []
	for i in UP:
		var p := (i + 0.5) / UP
		var e := func(t: float) -> float: return 1.0 / (1.0 + exp(-1.7 * t / 0.36))
		var a: float = e.call(p)
		var b: float = e.call(p - 1.0)
		w.append(Vector3(1.0 - a, a - b, b))
	var gc := plan.cols + 2 * PAD
	var gr := plan.rows + 2 * PAD
	var line := PackedFloat32Array()
	line.resize(gr * nx)
	for r in range(1, gr - 1):
		for x in range(UP, nx - UP):
			var c := x / UP
			var k := w[x % UP]
			var y := r - PAD
			line[r * nx + x] = k.x * int(plan.lv(Vector2i(c - 1 - PAD, y)) >= level) + k.y * int(plan.lv(Vector2i(c - PAD, y)) >= level) + k.z * int(plan.lv(Vector2i(c + 1 - PAD, y)) >= level)
	assert(gc * UP == nx)
	var out := _blank()
	for z in range(UP, nz - UP):
		var r := z / UP
		var k := w[z % UP]
		for x in nx:
			out[z * nx + x] = k.x * line[(r - 1) * nx + x] + k.y * line[r * nx + x] + k.z * line[(r + 1) * nx + x]
	return out


func _fields() -> void:
	var big := _noise(1.5)
	var small := _noise(0.67)
	warp = _blank()
	for i in warp.size():
		warp[i] = big[i] * 0.05 + small[i] * 0.025
	und = _noise(2.2)
	tone = _noise(1.2)
	woods = _noise(2.7)
	region = [_blank(), _smooth(1), _smooth(2), _smooth(3), _smooth(4)]
	for L: int in [4, 3, 2, 1]:
		var a := region[L]
		var amp := 1.0 if L < 3 else 0.8
		for i in a.size():
			if a[i] > 0.02:  # в открытом море шуму делать нечего
				a[i] += warp[i] * amp
			if L < 4:
				a[i] = maxf(a[i], region[L + 1][i] * 0.98)
		region[L] = a
	top = PackedInt32Array()
	top.resize(nx * nz)
	for L in range(1, 5):
		for i in top.size():
			if region[L][i] > 0.5:
				top[i] = L
	gone = [_blank()]
	for L in range(1, 5):
		gone.append(_distance(func(i: int) -> bool: return top[i] >= L))
	deep = _distance(func(i: int) -> bool: return top[i] < 1)
	brink = deep.duplicate()
	for L in range(2, 5):
		var inside := _distance(func(i: int) -> bool: return top[i] < L)
		for i in brink.size():
			brink[i] = minf(brink[i], maxf(gone[L][i], inside[i]))
	heights = _blank(H[0])
	for z in nz:
		for x in nx:
			var i := z * nx + x
			if top[i] > 0:
				heights[i] = _roof(x0 + (x + 0.5) * S, z0 + (z + 0.5) * S, top[i])


## Точное расстояние до ближайшей точки, где test верен (Felzenszwalb, два прохода).
func _distance(test: Callable) -> PackedFloat32Array:
	var a := _blank(FAR)
	for i in a.size():
		if test.call(i):
			a[i] = 0.0
	for pass_ in 2:
		var lines := nx if pass_ == 0 else nz
		var n := nz if pass_ == 0 else nx
		var step := nx if pass_ == 0 else 1
		var f := PackedFloat32Array()
		f.resize(n)
		var v := PackedInt32Array()
		v.resize(n)
		var edge := PackedFloat32Array()
		edge.resize(n + 1)
		for l in lines:
			var base := l if pass_ == 0 else l * nx
			for q in n:
				f[q] = a[base + q * step]
			var k := 0
			v[0] = 0
			edge[0] = -INF
			edge[1] = INF
			for q in range(1, n):
				var s := (f[q] + q * q - f[v[k]] - v[k] * v[k]) / (2.0 * (q - v[k]))
				while s <= edge[k]:
					k -= 1
					s = (f[q] + q * q - f[v[k]] - v[k] * v[k]) / (2.0 * (q - v[k]))
				k += 1
				v[k] = q
				edge[k] = s
				edge[k + 1] = INF
			k = 0
			for q in n:
				while edge[k + 1] < q:
					k += 1
				a[base + q * step] = (q - v[k]) * (q - v[k]) + f[v[k]]
	for i in a.size():
		a[i] = maxf(0.0, sqrt(a[i]) - 0.5) * S
	return a


func _sample(a: PackedFloat32Array, x: float, z: float) -> float:
	var px := clampf((x - x0) / S - 0.5, 0.0, nx - 1.001)
	var pz := clampf((z - z0) / S - 0.5, 0.0, nz - 1.001)
	var ix := int(px)
	var iz := int(pz)
	var i := iz * nx + ix
	return lerpf(lerpf(a[i], a[i + 1], px - ix), lerpf(a[i + nx], a[i + nx + 1], px - ix), pz - iz)


func _at(x: float, z: float) -> int:
	return clampi(int((z - z0) / S), 0, nz - 1) * nx + clampi(int((x - x0) / S), 0, nx - 1)


func _center(c: float, r: float) -> Vector2:
	return org + Vector2(c + 0.5, r + 0.5) * CELL


## Высота верха яруса. Пляж плавно уходит под воду.
func _roof(x: float, z: float, L: int) -> float:
	var w := _sample(und, x, z) * WAVE[L]
	if L > 1:
		return H[L] + w
	var near := clampf((_sample(gone[2], x, z) - 0.5) / 1.6, 0.0, 1.0)
	var t := smoothstep(0.0, 2.6, _sample(deep, x, z))
	return lerpf(H[1] + w, H[1] * t + 0.05 * (1.0 - t) + w * t, near)


# ---------- рельеф ----------
## Замкнутые контуры поля на уровне 0.5, упрощённые до крупных граней.
func _rings(a: PackedFloat32Array) -> Array[PackedVector2Array]:
	const T := 0
	const R := 1
	const B := 2
	const L := 3
	const SEG := {1: [L, T], 2: [T, R], 4: [R, B], 8: [B, L], 14: [T, L], 13: [R, T], 11: [B, R], 7: [L, B], 3: [L, R], 12: [R, L], 6: [T, B], 9: [B, T], 5: [L, T, R, B], 10: [T, R, B, L]}
	var next := {}
	for z in nz - 1:
		for x in nx - 1:
			var i := z * nx + x
			var code := int(a[i] > 0.5) + 2 * int(a[i + 1] > 0.5) + 4 * int(a[i + nx + 1] > 0.5) + 8 * int(a[i + nx] > 0.5)
			if code == 0 or code == 15:
				continue
			var id: Array[int] = [i * 2, (i + 1) * 2 + 1, (i + nx) * 2, i * 2 + 1]  # чётный: горизонтальное ребро, нечётный: вертикальное
			var seg: Array = SEG[code]
			for k in range(0, seg.size(), 2):
				next[id[seg[k]]] = id[seg[k + 1]]
	var out: Array[PackedVector2Array] = []
	while not next.is_empty():
		var start: int = next.keys()[0]
		var pts := PackedVector2Array()
		var e := start
		while next.has(e):
			var i := e >> 1
			var j := i + (nx if e & 1 else 1)
			var t := (0.5 - a[i]) / (a[j] - a[i])
			var p := Vector2(i % nx, i / nx) + (Vector2(0, t) if e & 1 else Vector2(t, 0))
			pts.append(Vector2(x0, z0) + (p + Vector2(0.5, 0.5)) * S)
			var after: int = next[e]
			next.erase(e)
			e = after
		var area := 0.0
		var length := 0.0
		for i in pts.size():
			var q := pts[(i + 1) % pts.size()]
			area += pts[i].cross(q) / 2.0
			length += pts[i].distance_to(q)
		if area > -2.5:  # дырка или крошка
			continue
		var n := maxi(8, int(length / 0.62))
		var ring := PackedVector2Array()
		var want := PackedFloat32Array()
		for i in n:
			want.append((i + 0.25 + rng.randf_range(-0.22, 0.22)) / n * length)
		var run := 0.0
		var k := 0
		for i in pts.size():
			var q := pts[(i + 1) % pts.size()]
			var d := pts[i].distance_to(q)
			while k < n and want[k] <= run + d:
				ring.append(pts[i].lerp(q, (want[k] - run) / maxf(d, 1e-6)))
				k += 1
			run += d
		out.append(ring)
	return out


func _tint(c: Color, k: float) -> Color:
	return Color(clampf(c.r * k, 0, 1), clampf(c.g * k, 0, 1), clampf(c.b * k, 0, 1)).srgb_to_linear()


## Треугольник с плоской нормалью, повёрнутый лицом к hint.
func _tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, hint: Vector3, jitter: float, ao := Vector3.ONE) -> void:
	var n := (b - a).cross(c - a)
	var k := 1.0 + rng.randfn(0.0, jitter)
	var flip := n.dot(hint) < 0.0
	n = (-n if flip else n).normalized()
	_v.append_array([a, b, c] if flip else [a, c, b])
	_n.append_array([n, n, n])
	_c.append_array([_tint(ca, k), _tint(cb, k), _tint(cc, k)] if flip else [_tint(ca, k), _tint(cc, k), _tint(cb, k)])
	_uv.append_array([Vector2(ao.x, 0), Vector2(ao.y, 0), Vector2(ao.z, 0)] if flip else [Vector2(ao.x, 0), Vector2(ao.z, 0), Vector2(ao.y, 0)])


## Луг: гладкие нормали, чтобы трава не дробилась на грани.
func _soft(V: PackedVector3Array, F: PackedInt32Array, C: PackedColorArray) -> void:
	var N := PackedVector3Array()
	N.resize(V.size())
	for i in range(0, F.size(), 3):
		var n := (V[F[i + 1]] - V[F[i]]).cross(V[F[i + 2]] - V[F[i]])
		if n.y < 0.0:
			var t := F[i + 1]
			F[i + 1] = F[i + 2]
			F[i + 2] = t
			n = -n
		for k in 3:
			N[F[i + k]] += n
	for i in range(0, F.size(), 3):
		var j := 1.0 + rng.randfn(0.0, 0.012)
		for k: int in [0, 2, 1]:
			var q := F[i + k]
			_v.append(V[q])
			_n.append(N[q].normalized())
			_c.append(_tint(C[q], j))
			_uv.append(Vector2(1, 0))


## Один ярус: верх, травяная кромка и гранёная скала под ней, а у нижнего ещё и пляж.
func _tier(ring: PackedVector2Array, L: int, sand_c: Color) -> void:
	var inner := PackedVector2Array()
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	var row := 0
	var z := box.position.y
	while z < box.end.y:
		var x := box.position.x + (row % 2) * 0.475
		while x < box.end.x:
			var q := Vector2(x + rng.randf_range(-0.24, 0.24), z + rng.randf_range(-0.24, 0.24))
			if _sample(region[L], q.x, q.y) > 0.72 and Geometry2D.is_point_in_polygon(q, ring):
				inner.append(q)
			x += 0.95
		z += 0.8265
		row += 1
	# триангуляция не обязана сохранить край, поэтому пропавшие отрезки делим пополам и повторяем
	var F := PackedInt32Array()
	for attempt in 6:
		F = Geometry2D.triangulate_delaunay(ring + inner)
		var n := ring.size()
		var have := {}
		for i in range(0, F.size(), 3):
			for k in 3:
				var a := F[i + k]
				var b := F[i + (k + 1) % 3]
				if a < n and b < n:
					have[mini(a, b) * n + maxi(a, b)] = true
		var fixed := PackedVector2Array()
		for i in n:
			fixed.append(ring[i])
			var j := (i + 1) % n
			if not have.has(mini(i, j) * n + maxi(i, j)):
				fixed.append((ring[i] + ring[j]) / 2.0)
		if fixed.size() == n or attempt == 5:
			break
		ring = fixed
	var all := ring + inner
	var V := PackedVector3Array()
	var C := PackedColorArray()
	for p in all:
		V.append(Vector3(p.x, _roof(p.x, p.y, L), p.y))
		var k := clampf(_sample(tone, p.x, p.y) * 0.16, -0.3, 0.3)
		C.append(Color(_grass[L].r * (1 + k * 0.55), _grass[L].g * (1 + k * 0.28), _grass[L].b * (1 + k * 0.1)))
	var keep := PackedInt32Array()
	for i in range(0, F.size(), 3):
		if Geometry2D.is_point_in_polygon((all[F[i]] + all[F[i + 1]] + all[F[i + 2]]) / 3.0, ring):
			keep.append_array([F[i], F[i + 1], F[i + 2]])
	_soft(V, keep, C)
	var n := ring.size()
	var out := PackedVector2Array()
	for i in n:
		var d := ring[(i + 1) % n] - ring[(i + n - 1) % n]
		out.append(Vector2(-d.y, d.x).normalized())
	if L == 1:
		_beach(ring, out, V, sand_c)
	else:
		_cliff(ring, out, V, L)


func _beach(ring: PackedVector2Array, out: PackedVector2Array, V: PackedVector3Array, sand_c: Color) -> void:
	const LV: Array[Vector2] = [Vector2(0, 0), Vector2(0.9, -0.35), Vector2(2.0, -0.95), Vector2(3.0, -1.7)]
	var n := ring.size()
	var rows: Array[PackedVector3Array] = []
	var flat := PackedFloat32Array()
	for i in n:
		flat.append(clampf((_sample(gone[2], ring[i].x, ring[i].y) - 0.5) / 1.4, 0.0, 1.0))
	for k in 4:
		var line := PackedVector3Array()
		for i in n:
			var o := out[i] * (LV[k].x * flat[i] + 0.22 * (1.0 - flat[i]) * k)
			line.append(Vector3(ring[i].x + o.x, V[i].y + LV[k].y * (1.0 + (1.0 - flat[i]) * 0.5), ring[i].y + o.y))
		rows.append(line)
	for k in 3:
		_strip(rows[k], rows[k + 1], out, func(_p: Vector3, i: int, low: bool) -> Color:
			return _rock[1].lerp(sand_c * (0.97 if k == 0 and not low else 0.9), flat[i]), 0.02, 0.6)


func _strip(a: PackedVector3Array, b: PackedVector3Array, out: PackedVector2Array, paint: Callable, jitter: float, up: float, ao := Callable()) -> void:
	var n := a.size()
	for i in n:
		var j := (i + 1) % n
		var hint := Vector3(out[i].x + out[j].x, up * 2.0, out[i].y + out[j].y)
		var c: Array[Color] = [paint.call(a[i], i, false), paint.call(a[j], j, false), paint.call(b[i], i, true), paint.call(b[j], j, true)]
		var s := [1.0, 1.0, 1.0, 1.0]
		if ao.is_valid():
			s = [ao.call(a[i], i), ao.call(a[j], j), ao.call(b[i], i), ao.call(b[j], j)]
		_tri(a[i], a[j], b[i], c[0], c[1], c[2], hint, jitter, Vector3(s[0], s[1], s[2]))
		_tri(a[j], b[j], b[i], c[1], c[3], c[2], hint, jitter, Vector3(s[1], s[3], s[2]))


func _cliff(ring: PackedVector2Array, out: PackedVector2Array, V: PackedVector3Array, L: int) -> void:
	var n := ring.size()
	var floor_y := PackedFloat32Array()
	for i in n:
		var p := ring[i] + out[i] * 0.55
		var under := 0
		for l in range(1, L):
			if _sample(region[l], p.x, p.y) > 0.5:
				under = l
		floor_y.append(H[under] - 0.45)
	var base := PackedFloat32Array()
	var lowest := INF
	for i in n:
		base.append(minf(floor_y[i], minf(floor_y[(i + 1) % n], floor_y[(i + n - 1) % n])))
		lowest = minf(lowest, base[i])
	var edge := func(i: int, o: float, y: float) -> Vector3: return Vector3(ring[i].x + out[i].x * o, y, ring[i].y + out[i].y * o)
	# травяная кромка нависает над скалой
	var lip: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	for i in n:
		var d := rng.randf_range(0.13, 0.34)
		var o := rng.randf_range(0.05, 0.13)
		var y := V[i].y
		lip[0].append(V[i])
		lip[1].append(edge.call(i, o, y - 0.06))
		lip[2].append(edge.call(i, o * 0.7, y - d))
		lip[3].append(edge.call(i, -0.06, y - d + 0.02))
	var gl := _grass[L]
	_strip(lip[0], lip[1], out, func(_p: Vector3, _i: int, _low: bool) -> Color: return gl, 0.02, 0.3)
	_strip(lip[1], lip[2], out, func(_p: Vector3, _i: int, low: bool) -> Color: return gl * (0.78 if low else 0.93), 0.035, 0.1)
	_strip(lip[2], lip[3], out, func(_p: Vector3, _i: int, low: bool) -> Color: return gl * (0.5 if low else 0.6), 0.02, -0.6)
	# скала: вертикальные столбы и слои
	var rows := maxi(4, int((H[L] - lowest) / 0.55))
	var col := PackedFloat32Array()
	while col.size() < n:
		var o := rng.randf_range(-0.04, 0.3)
		for k in rng.randi_range(1, 3):
			if col.size() < n:
				col.append(o)
	var prev := PackedVector3Array()
	var band := 0.0
	for k in rows + 1:
		var t := float(k) / rows
		var lay := rng.randf_range(-0.07, 0.1)
		var line := PackedVector3Array()
		for i in n:
			var y := lerpf(V[i].y - 0.1, base[i], t) + (rng.randfn(0.0, 0.09) if k > 0 and k < rows else 0.0)
			var o := col[i] * (0.35 + 0.65 * minf(1.0, t * 2.2)) + lay + 0.2 * pow(t, 1.4) + rng.randfn(0.0, 0.045) - 0.04
			line.append(edge.call(i, o * 0.3 - 0.05 if k == 0 else o, y))
		var next := rng.randfn(0.0, 0.035)
		if k > 0:
			var was := band
			_strip(prev, line, out, func(p: Vector3, i: int, low: bool) -> Color:
				var c := _rock[0].lerp(_rock[1], clampf((V[i].y - p.y) / 3.2, 0.0, 1.0))
				return c.lerp(_rock[2], clampf((0.55 - p.y) / 0.9, 0.0, 1.0)) * (1.0 + (next if low else was)), 0.045, 0.15,
				func(p: Vector3, i: int) -> float: return lerpf(0.5, 1.0, smoothstep(base[i] + 0.35, base[i] + 1.5, p.y)) * lerpf(0.72, 1.0, smoothstep(0.1, 0.55, V[i].y - p.y)))
		band = next
		prev = line


# ---------- подъёмы, мост ----------
func _put(model: String, p: Vector2, ry := 0.0, size := 1.0, y := INF) -> void:
	if not props.has(model):
		props[model] = []
	props[model].append([p.x, heights[_at(p.x, p.y)] if y == INF else y, p.y, ry, size])


## Точка на отрезке, где начинается верхний ярус. Доля пути или -1.
func _brim(a: Vector2, b: Vector2, L: int) -> float:
	for i in 101:
		var p := a.lerp(b, i / 100.0)
		if _sample(region[L], p.x, p.y) > 0.5:
			return i / 100.0
	return -1.0


func _link(l: Dictionary) -> void:
	var foot: Vector2i = l.b - l.d
	var a := _center(foot.x, foot.y)
	var b := _center(l.b.x, l.b.y)
	var up := plan.lv(l.b)
	var d := (b - a).normalized()
	var side := Vector2(d.y, -d.x)
	var ramp: bool = l.kind == "ramp"
	var wide := 0.9 if ramp else 0.55
	# край обрыва кривой: берём самую выступающую точку по ширине прохода
	var low_t := INF
	var sum := 0.0
	var count := 0
	for i in range(-3, 4):
		var t := _brim(a + side * wide * i / 3.0, b + side * wide * i / 3.0, up)
		if t >= 0.0:
			low_t = minf(low_t, t * CELL)
			sum += t * CELL
			count += 1
	var e := a + d * (low_t * 0.75 + sum / maxi(count, 1) * 0.25 + 0.2 if count else 1.0)
	# высота верха: кромка кривая, поэтому ищем саму площадку, а не низ у её края
	var y1 := -INF
	for q: float in [0.35, 0.7, 1.05]:
		for o: float in [-0.4, 0.0, 0.4]:
			var p := e + d * q + side * o
			y1 = maxf(y1, heights[_at(p.x, p.y)])
	var run: float = {"ramp": 3.3, "stairs": 2.5, "stairs_tall": 2.6}[l.kind]
	var low := e - d * run
	var y0 := heights[_at(low.x - d.x * 0.1, low.y - d.y * 0.1)]
	links_out.append({"kind": l.kind, "top": [e.x, e.y, y1], "bottom": [low.x, low.y, y0]})
	if ramp:
		_ramp(low, d, side, run, y0, y1, up)
	else:
		_put(l.kind, e, atan2(-d.x, -d.y), 1.0, y1 - (1.8 if l.kind == "stairs" else 2.0))
	var half := 1.0 if ramp else 0.72
	for z in range(int((minf(low.y, e.y) - 2.0 - z0) / S), int((maxf(low.y, e.y) + 2.0 - z0) / S) + 1):
		for x in range(int((minf(low.x, e.x) - 2.0 - x0) / S), int((maxf(low.x, e.x) + 2.0 - x0) / S) + 1):
			var rel := Vector2(x0 + (x + 0.5) * S, z0 + (z + 0.5) * S) - low
			var al := rel.dot(d)
			if al > -0.05 and al < run + 0.8 and absf(rel.dot(side)) < half:
				var y := lerpf(y0, y1, clampf(al / run, 0.0, 1.0))
				var i := z * nx + x
				heights[i] = y if al < run - 0.15 else maxf(heights[i], y)


## Травяной откос с плоскими камнями поперёк: сразу видно, где подниматься.
func _ramp(low: Vector2, d: Vector2, side: Vector2, run: float, y0: float, y1: float, up: int) -> void:
	var V := PackedVector3Array()
	var C := PackedColorArray()
	var F := PackedInt32Array()
	for i in 11:  # два последних ряда: ровная площадка до плато
		var u := i / 8.0
		var t := minf(u, 1.0)
		var ease := t * 0.75 + 0.25 * t * t * (3.0 - 2.0 * t)
		for j in 9:
			var s := j / 8.0 * 2.0 - 1.0
			var sk := maxf(0.0, absf(s) - 0.62) / 0.38
			var o := s * (1.05 + 0.3 * (1.0 - t)) * (1.0 + sk * (0.35 + 0.4 * t)) + (rng.randfn(0.0, 0.05) if sk > 0.0 else 0.0)
			var y := y0 - 0.04 + (y1 + 0.055 - y0) * ease
			y -= pow(sk, 1.25) * (y - y0 + 0.3)
			var p := low + d * run * u + side * o
			V.append(Vector3(p.x, y, p.y))
			C.append(_grass[maxi(1, up - 1)].lerp(_grass[up], t) if sk < 0.9 else _rock[0])
			if i < 10 and j < 8:
				var k := i * 9 + j
				F.append_array([k, k + 9, k + 1, k + 1, k + 9, k + 10])
	_soft(V, F, C)
	var stone := _rock[0].lerp(Color("fbf3e2"), 0.35)
	for i in 9:
		var t := (i + 0.5) / 9.0
		var y := lerpf(y0, y1, t * 0.75 + 0.25 * t * t * (3.0 - 2.0 * t))
		var o := -0.62
		var w := [rng.randf_range(0.8, 1.2), rng.randf_range(0.8, 1.2), rng.randf_range(0.8, 1.2)]
		for q: float in w:
			var wd: float = q / (w[0] + w[1] + w[2]) * 1.24
			var m := low + d * (run * t + rng.randfn(0.0, 0.02)) + side * (o + wd / 2.0)
			_block(m, side * wd * 0.46, d * 0.135, y - 0.1, y + 0.075 + rng.randf() * 0.02, stone)
			o += wd
	for s: float in [-1.0, 1.0]:
		for t: float in [0.2, 0.55, 0.85]:
			var p := low + d * run * t + side * s * (1.45 + 0.2 * t)
			_boulder(p, lerpf(y0, y1, t * 0.35), rng.randf_range(0.18, 0.32))


func _block(m: Vector2, u: Vector2, v: Vector2, lo: float, hi: float, c: Color) -> void:
	var q: Array[Vector3] = []
	for k: Array in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
		var p: Vector2 = m + u * k[0] * rng.randf_range(0.9, 1.0) + v * k[1] * rng.randf_range(0.88, 1.0)
		q.append(Vector3(p.x, hi + rng.randfn(0.0, 0.008), p.y))
	_tri(q[0], q[1], q[2], c, c, c, Vector3.UP, 0.04)
	_tri(q[0], q[2], q[3], c, c, c, Vector3.UP, 0.04)
	for i in 4:
		var a := q[i]
		var b := q[(i + 1) % 4]
		var hint := (a + b) / 2.0 - Vector3(m.x, hi, m.y)
		_tri(a, b, Vector3(b.x, lo, b.z), c, c, c, hint, 0.04)
		_tri(a, Vector3(b.x, lo, b.z), Vector3(a.x, lo, a.z), c, c, c, hint, 0.04)


func _boulder(p: Vector2, y: float, r: float) -> void:
	var rows: Array[PackedVector3Array] = []
	for k: Vector2 in [Vector2(1.0, -0.4), Vector2(1.08, 0.3), Vector2(0.62, 0.8)]:
		var line := PackedVector3Array()
		for i in 6:
			var a := i * TAU / 6.0 + r * 40.0
			var q := r * k.x * rng.randf_range(0.85, 1.12)
			line.append(Vector3(p.x + cos(a) * q, y + r * k.y, p.y + sin(a) * q))
		rows.append(line)
	var c := _rock[0]
	var tip := Vector3(p.x, y + r * 0.95, p.y)
	for i in 6:
		var j := (i + 1) % 6
		for k in 2:
			var hint := rows[k][i] - Vector3(p.x, y, p.y)
			_tri(rows[k][i], rows[k][j], rows[k + 1][i], c, c, c, hint, 0.05)
			_tri(rows[k][j], rows[k + 1][j], rows[k + 1][i], c, c, c, hint, 0.05)
		_tri(rows[2][i], rows[2][j], tip, c, c, c, Vector3.UP, 0.05)


func _bridge(from: Vector2i, to: Vector2i) -> void:
	var a := _center(from.x, from.y)
	var b := _center(to.x, to.y)
	var mid := (a + b) / 2.0
	var L := plan.lv(from)
	var ea := mid.lerp(a, maxf(0.0, _brim(mid, a, L)))
	var eb := mid.lerp(b, maxf(0.0, _brim(mid, b, L)))
	var u := (eb - ea).normalized()
	var length := ea.distance_to(eb) + 0.9
	mid = (ea + eb) / 2.0
	var ya := ea - u * 0.6
	var yb := eb + u * 0.6
	var y := (heights[_at(ya.x, ya.y)] + heights[_at(yb.x, yb.y)]) / 2.0 + 0.05
	_put("bridge", mid, -u.angle(), length / 5.0, y)
	ea = mid - u * length / 2.0
	eb = mid + u * length / 2.0
	bridges_out.append({"a": [ea.x, ea.y], "b": [eb.x, eb.y], "y": y})


# ---------- тропы, постройки, растения ----------
func _trails() -> void:
	pathd = _blank(9.0)
	for line: Array in plan.paths:
		var pts := PackedVector2Array()
		for q: Variant in line:
			if q is Vector2i:
				pts.append(_center(q.x, q.y))
				continue
			var ends: Array
			if q[0] == "l":
				ends = [links_out[q[1]].bottom, links_out[q[1]].top]
			else:
				ends = [bridges_out[q[1]].a, bridges_out[q[1]].b]
			if q[2]:
				ends.reverse()
			for e: Array in ends:
				pts.append(Vector2(e[0], e[1]))
		var fine := PackedVector2Array()
		for i in pts.size() - 1:
			for k in 8:
				fine.append(pts[i].lerp(pts[i + 1], k / 8.0))
		fine.append(pts[-1])
		for pass_ in 26:  # скругляем углы
			for i in range(1, fine.size() - 1):
				fine[i] = (fine[i - 1] + fine[i] * 2.0 + fine[i + 1]) / 4.0
		for p in fine:
			_near(p, 1.5, func(i: int, d: float) -> void: pathd[i] = minf(pathd[i], d))
	var v := _center(plan.village.x, plan.village.y)
	_near(v, 2.0, func(i: int, d: float) -> void: pathd[i] = minf(pathd[i], maxf(d - 0.55, 0.0)))
	for i in pathd.size():
		pathd[i] += warp[i] * 1.6


## Обходит точки рабочей сетки не дальше r от места.
func _near(p: Vector2, r: float, what: Callable) -> void:
	for z in range(maxi(0, int((p.y - r - z0) / S)), mini(nz, int((p.y + r - z0) / S) + 1)):
		for x in range(maxi(0, int((p.x - r - x0) / S)), mini(nx, int((p.x + r - x0) / S) + 1)):
			var d := p.distance_to(Vector2(x0 + (x + 0.5) * S, z0 + (z + 0.5) * S))
			if d <= r:
				what.call(z * nx + x, d)


func _houses() -> void:
	solid = _blank(9.0)
	shadow = _blank()
	for b: Array in plan.buildings:
		var spot := _seat(b[0], _center(b[1], b[2]), b[3], b[4])
		if spot.is_empty():
			continue
		var p: Vector2 = spot[0]
		var ry: float = spot[1]
		var k: float = spot[2]
		if FOOT.has(b[0]):
			_seated.append([p, ry, (FOOT[b[0]] as Vector2) * k])
		var spec: Array = SPEC[b[0]]
		var y := heights[_at(p.x, p.y)] - 0.02
		_put(b[0], p, ry, k, y)
		if b[0] == "tower":
			_put("pennant", p, 0.0, k, y)
		var r: float = spec[0] * k
		_near(p, r + 1.3, func(i: int, d: float) -> void: solid[i] = minf(solid[i], d - r))
		_contact(p, 0.9, 0.6, Vector2(spec[1], spec[2]) * k, ry)
	for s: Array in plan.stacks:
		_put(s[0], Vector2(s[1], s[2]), rng.randf() * TAU, s[3], 0.0)


## Насколько основание входит в скалу, свисает с обрыва или лежит на насыпи подъёма.
func _misfit(model: String, p: Vector2, y: float, ry: float, k: float) -> float:
	var bad := 0.0
	for u in range(-3, 4):
		for v in range(-3, 4):
			var q := p + (Vector2(u, v) / 3.0 * ((FOOT[model] as Vector2) * k + Vector2(0.12, 0.12))).rotated(-ry)
			var h := heights[_at(q.x, q.y)]
			bad += maxf(0.0, h - y - 0.3) + maxf(0.0, y - h - 0.45)
			for o in _seated:
				var e := (q - (o[0] as Vector2)).rotated(o[1]).abs()
				if e.x < o[2].x and e.y < o[2].y:
					bad += 0.3
			for g in bridges_out:
				if Geometry2D.get_closest_point_to_segment(q, Vector2(g.a[0], g.a[1]), Vector2(g.b[0], g.b[1])).distance_to(q) < 0.6:
					bad += 0.2
			for l in links_out:
				var lo := Vector2(l.bottom[0], l.bottom[1])
				var w := Vector2(l.top[0], l.top[1]) - lo
				var run := w.length()
				var al := (q - lo).dot(w / run)
				if al > -0.2 and al < run + 0.3 and absf((q - lo).cross(w / run)) < (1.9 if l.kind == "ramp" else 1.35):
					bad += 0.4
	return bad


## Лучшее место для постройки в той же клетке: [точка, поворот, размер]. Пусто: утварь никуда не помещается.
func _seat(model: String, p: Vector2, ry: float, k: float) -> Array:
	if not FOOT.has(model):
		return [p, ry, k]
	var c := org + (((p - org) / CELL).floor() + Vector2(0.5, 0.5)) * CELL
	var y0 := heights[_at(c.x, c.y)]
	var y1 := heights[_at(p.x, p.y)]
	var best := [p, ry, k]
	var cost := _misfit(model, p, y1, ry, k) if absf(y1 - y0) < 0.45 else 99.0
	for t: Array in [[0.0, 1.0, 0.0], [PI / 2.0, 1.0, 0.3], [0.0, 0.88, 0.6], [PI / 2.0, 0.88, 0.9], [0.0, 0.76, 1.4], [PI / 2.0, 0.76, 1.7]]:
		if cost <= t[2]:
			break
		for i in range(-5, 6):
			for j in range(-5, 6):
				if mini(absi(i), absi(j)) < 2 if model in CORNER else maxi(absi(i), absi(j)) > 2:
					continue  # утварь только в углах клетки, дом почти на месте: между ними проходит строй
				var q := c + Vector2(i, j) * 0.16
				var y := heights[_at(q.x, q.y)]
				if absf(y - y0) >= 0.45:
					continue
				var e: float = _misfit(model, q, y, ry + t[0], k * t[1]) + t[2] + 0.15 * q.distance_to(p)
				if e < cost:
					cost = e
					best = [q, ry + t[0], k * t[1]]
	return [] if cost > 0.7 and model in GOODS else best


## Мягкая тень-подложка под предметом.
func _contact(p: Vector2, r: float, k: float, box := Vector2.ZERO, ry := 0.0) -> void:
	_near(p, r * 1.4 + box.length(), func(i: int, d: float) -> void:
		var far := maxf(0.0, d - r * 0.55)
		if box != Vector2.ZERO:
			var q := (Vector2(x0 + (i % nx + 0.5) * S, z0 + (i / nx + 0.5) * S) - p).rotated(ry).abs() - box
			far = Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length()
		shadow[i] = 1.0 - (1.0 - shadow[i]) * (1.0 - k * pow(clampf(1.0 - far / (r * 0.8), 0.0, 1.0), 1.6)))


## Сажает предметы наугад там, где разрешает правило. rule(x, z) -> bool.
func _scatter(names: Array, count: int, rule: Callable, sep: float, size: Vector2, pad: float, path: float, lip: float, sh := 0.0, bulk := 0.0) -> void:
	var done := 0
	for t in count * 60:
		if done >= count:
			return
		var x := rng.randf_range(org.x, -org.x)
		var z := rng.randf_range(org.y, -org.y)
		var i := _at(x, z)
		if top[i] == 0 or solid[i] <= pad or pathd[i] <= path or brink[i] <= lip or not rule.call(x, z):
			continue
		if sep > 0.0:
			var clear := true
			for q in _placed:
				if (x - q.x) * (x - q.x) + (z - q.y) * (z - q.y) < (sep + q.z) * (sep + q.z):
					clear = false
					break
			if not clear:
				continue
			_placed.append(Vector3(x, z, bulk))
		var s := rng.randf_range(size.x, size.y)
		_put(names[rng.randi() % names.size()], Vector2(x, z), rng.randf() * TAU, s)
		if sh > 0.0:
			_contact(Vector2(x, z), sh * s, 0.42)
		done += 1


## Подъёмы видно целиком: рядом нет деревьев и валунов.
func _off_links(x: float, z: float, d := 1.5) -> bool:
	for l in links_out:
		var a := Vector2(l.bottom[0], l.bottom[1])
		var v := Vector2(l.top[0], l.top[1]) - a
		var q := Vector2(x, z) - a
		if (q - v * clampf(q.dot(v) / v.length_squared(), -0.25, 1.25)).length() < d:
			return false
	return true


## Валуны и деревья стоят в углах клеток: между ними проходит строй.
func _tight(x: float, z: float, d := 0.2) -> bool:
	var u := absf(fposmod((x - org.x) / CELL + 0.5, 1.0) - 0.5)
	var v := absf(fposmod((z - org.y) / CELL + 0.5, 1.0) - 0.5)
	return maxf(u, v) * CELL < d and _off_links(x, z)


func _plants(bio: Dictionary) -> void:
	sand = _blank()
	for i in sand.size():
		if top[i] == 1:
			var near := clampf((gone[2][i] - 0.3) / 1.4, 0.0, 1.0)
			sand[i] = clampf(0.5 - (deep[i] - 2.0 * near - warp[i] * 6.0) / 0.9, 0.0, 1.0)
	var land := 0
	for v in plan.g:
		land += int(v > 0)
	var K := land / 280.0
	var trees := {}
	for f in plan.forest:
		trees[f] = true
	var v := _center(plan.village.x, plan.village.y)
	var cell := func(x: float, z: float) -> Vector2i: return Vector2i(((Vector2(x, z) - org) / CELL).floor())
	var dry := func(x: float, z: float) -> bool: return sand[_at(x, z)] <= 0.4
	_scatter(bio.forest, trees.size() * 5, func(x: float, z: float) -> bool: return trees.has(cell.call(x, z)), 0.52, Vector2(0.8, 1.15), 0.35, 0.6, 0.45, 0.75, 0.16)
	_scatter(["rock_a", "rock_c", "rock_b"], trees.size() / 2, func(x: float, z: float) -> bool:
		var k: Vector2i = cell.call(x, z)
		var c := (Vector2(x, z) - _center(k.x, k.y)).abs()
		return trees.has(k) and maxf(c.x, c.y) < 0.3, 0.5, Vector2(0.6, 0.85), 0.25, 0.75, 0.15, 0.5)
	_scatter(bio.trees, int(52 * K), func(x: float, z: float) -> bool: return _tight(x, z, 0.42) and dry.call(x, z) and Vector2(x, z).distance_to(v) > 2.4, 0.9, Vector2(0.75, 1.1), 0.4, 0.6, 0.5, 0.8, 0.25)
	_scatter(bio.bush, int(70 * K), func(x: float, z: float) -> bool:
		var k := ((Vector2(x, z) - org) / CELL).round() * CELL + org
		return Vector2(x, z).distance_to(k) < 0.6 and dry.call(x, z) and _off_links(x, z, 1.2), 0.4, Vector2(0.7, 1.25), 0.1, 0.5, 0.3, 0.42)
	_scatter(["rock_a", "rock_b", "rock_b"], int(34 * K), func(x: float, z: float) -> bool: return _tight(x, z), 0.5, Vector2(0.45, 0.72), 0.25, 0.75, 0.15, 0.5)
	_scatter(["pebbles"], int(60 * K), func(x: float, z: float) -> bool: return not dry.call(x, z), 0.5, Vector2(0.6, 1.3), 0.1, 0.3, 0.3)
	_scatter(["log"], 4, func(x: float, z: float) -> bool: return not dry.call(x, z) and _tight(x, z, 0.3), 0.8, Vector2(0.9, 1.2), 0.3, 0.5, 0.6, 0.4)
	_scatter([bio.tuft], int((1100 if plan.biome == "snow" else 2300) * K), func(x: float, z: float) -> bool: return dry.call(x, z) and tone[_at(x, z)] > -0.9, 0.0, Vector2(0.7, 1.25), -0.05, 0.36, 0.1)
	_scatter([bio.tall], int(380 * K), func(x: float, z: float) -> bool: return dry.call(x, z) and woods[_at(x, z)] > 0.1, 0.0, Vector2(0.7, 1.2), 0.05, 0.5, 0.15)
	_scatter(["flowers"], int(bio.flowers * K), func(x: float, z: float) -> bool: return dry.call(x, z) and tone[_at(x, z)] > 0.5, 0.0, Vector2(0.8, 1.2), 0.05, 0.4, 0.2)
	_scatter(["reeds"], int(90 * K), func(x: float, z: float) -> bool: return top[_at(x, z)] == 1 and sand[_at(x, z)] > 0.3 and sand[_at(x, z)] < 0.95, 0.0, Vector2(0.7, 1.15), 0.1, 0.5, 0.3)


# ---------- итог ----------
func _finish(id: String) -> IslandData:
	var px := PackedByteArray()
	px.resize(nx * nz * 4)
	for i in nx * nz:
		var foot := 0.0  # затенение у подножия скал
		for L in range(2, 5):
			if top[i] < L and gone[L][i] < 0.9:
				foot = maxf(foot, pow(1.0 - gone[L][i] / 0.9, 1.5) * 0.55)
		px[i * 4] = int(255.0 * clampf(1.0 - (1.0 - shadow[i]) * (1.0 - foot), 0.0, 1.0))
		px[i * 4 + 1] = int(255.0 * clampf(0.5 - (pathd[i] - 0.42) / 0.8, 0.0, 1.0))
		px[i * 4 + 2] = int(255.0 * sand[i])
		px[i * 4 + 3] = int(255.0 * clampf(tone[i] * 0.17 + 0.5, 0.0, 1.0))
	var ground := Image.create_from_data(nx, nz, false, Image.FORMAT_RGBA8, px)
	ground.resize(nx * 4, nz * 4, Image.INTERPOLATE_CUBIC)
	var rocks := {}
	for s: Array in plan.stacks:
		var r: float = {"stack_a": 0.95, "stack_b": 0.8, "stack_c": 0.66}[s[0]] * s[3]
		_near(Vector2(s[1], s[2]), r, func(i: int, _d: float) -> void: rocks[i] = true)
	var sea := _distance(func(i: int) -> bool: return top[i] > 0 or rocks.has(i))
	var dry := _distance(func(i: int) -> bool: return top[i] == 0 and not rocks.has(i))
	var far := PackedByteArray()
	far.resize(nx * nz)
	for i in far.size():
		far[i] = clampi(int((sea[i] - dry[i]) / 14.0 * 255.0 + 32.0), 0, 255)
	var shore := Image.create_from_data(nx, nz, false, Image.FORMAT_L8, far)
	shore.resize(nx * 2, nz * 2, Image.INTERPOLATE_CUBIC)

	var sheep := []
	for t in 600:
		if sheep.size() >= 9 or plan.meadow.is_empty():
			break
		var c := plan.meadow[rng.randi() % plan.meadow.size()]
		var p := _center(c.x + rng.randf_range(-0.4, 0.4), c.y + rng.randf_range(-0.4, 0.4))
		var i := _at(p.x, p.y)
		if solid[i] > 0.5 and pathd[i] > 0.3 and brink[i] > 0.9:
			sheep.append([p.x, p.y])
	var levels := []
	for r in plan.rows:
		levels.append(Array(plan.g.slice(r * plan.cols, (r + 1) * plan.cols)))
	var low := PackedFloat32Array()
	for z in range(0, nz, 2):
		for x in range(0, nx, 2):
			low.append((heights[z * nx + x] + heights[z * nx + x + 1] + heights[(z + 1) * nx + x] + heights[(z + 1) * nx + x + 1]) / 4.0)
	var pair := func(k: Vector2i) -> Array: return [k.x, k.y]
	var hops := []
	for l in plan.links:
		hops.append({"low": pair.call(l.b - l.d * 2), "high": pair.call(l.b), "foot": pair.call(l.b - l.d)})
	for b: Array in plan.bridges:
		hops.append({"low": pair.call(b[0]), "high": pair.call(b[1])})
	var d := IslandData.from_dict({
		"id": id, "name": IslandNames.info(id).name, "biome": plan.biome, "cell": CELL, "cols": plan.cols, "rows": plan.rows, "origin": [org.x, org.y], "levels": levels,
		"links": links_out, "bridges": bridges_out, "forest": plan.forest.map(pair), "links_cells": hops,
		"map_origin": [x0, z0], "map_size": [nx * S, nz * S], "height_cols": nx / 2, "height_rows": nz / 2, "height_step": S * 2.0, "height": low,
		"props": props, "sheep": sheep,
	})
	d.ground_image = ground
	d.shore_image = shore
	d.terrain = [_v, _n, _c, _uv]
	return d
