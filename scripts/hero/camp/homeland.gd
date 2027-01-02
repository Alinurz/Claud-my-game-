class_name Homeland
extends RefCounted
## Родной остров из кусков: каждый спасённый остров прирастает к нему своим. Где земля, где можно пройти, чем помогает кусок.

static var GROW: Dictionary = Content.camp.grow
const EDGE := -0.3             ## ближе к рваному краю не ходят
const CHEST := 0.6             ## выше и ниже двора людям хода нет
var store: HeroStore
var lands: Array[Dictionary] = []   ## {isle, data, at, coast, firm}, первая сам осколок
var bounds: Rect2
var _y := 0.0


func _init(base: IslandData, s: HeroStore) -> void:
	store = s
	store.camp.merge({"joined": []})
	_y = base.height_at(Site.FIRE)
	_add("", base, Vector2.ZERO)
	for isle: String in joined():
		dock(isle)


func joined() -> Array:
	return store.camp.joined.filter(func(k: String) -> bool: return GROW.has(k))


## Спасены, но ещё не приросли.
func waiting() -> Array:
	return GROW.keys().filter(func(k: String) -> bool: return store.done.has(k) and not store.camp.joined.has(k))


## Чем помогают приросшие куски: food и wood каждое утро, heal к шансу, что рана затянется.
static func gift(s: HeroStore, kind: String) -> float:
	var sum := 0.0
	for k: String in s.camp.get("joined", []):
		sum += float(GROW.get(k, {}).get("gift", {}).get(kind, 0.0))
	return sum


func dock(isle: String) -> void:
	_add(isle, IslandData.open(GROW[isle].part), Content.v2(GROW[isle].at))


func _add(isle: String, d: IslandData, at: Vector2) -> void:
	var coast: Array[PackedVector2Array] = []
	var firm: Array[PackedVector2Array] = []
	for q in d.coast:
		var here := Transform2D(0.0, at) * q
		coast.append(here)
		firm.append_array(Geometry2D.offset_polygon(here, EDGE))
		for p in here:
			bounds = bounds.expand(p)
	lands.append({"isle": isle, "data": d, "at": at, "coast": coast, "firm": firm})


func height(p: Vector2) -> float:
	var h := -INF
	for l in lands:
		if l.coast.any(func(q: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(p, q)):
			h = maxf(h, (l.data as IslandData).height_at(p - l.at))
	return h if h > -INF else (lands[0].data as IslandData).height_at(p)


## Можно ли здесь пройти: ровно, не край, не вода, не дерево.
func open(p: Vector2, body: float) -> bool:
	var ok := false
	for l in lands:
		var d: IslandData = l.data
		var q: Vector2 = p - l.at
		if d.push_out(q, body).distance_squared_to(q) > 0.0004 or d.pits.any(func(c: Vector3) -> bool: return q.distance_to(Vector2(c.x, c.y)) < c.z + body):
			return false
		if l.coast.any(func(s: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(p, s)):
			var h := d.height_at(q) - _y
			if h > CHEST:
				return false   # скала одного куска заходит на другой
			ok = ok or h > -CHEST and l.firm.any(func(s: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(p, s))
	return ok
