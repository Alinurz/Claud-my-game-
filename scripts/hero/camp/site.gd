class_name Site
extends RefCounted
## Двор лагеря без графики: где можно ходить, кто где стоит, как фея уводит всех в холл и выводит после стройки.
## Ставить постройку можно, только когда внутри все до одного, поэтому никого не застроит.

signal said(text: String)                 ## говорит фея
signal sails(isle: String)               ## кусок показался из тумана
signal docked(isle: String)              ## прирос
signal opinion(f: Dictionary, o: Dictionary)   ## человек дошёл до постройки и высказался

static var C: Dictionary = Content.camp
static var W: Dictionary = Content.camp.walk
static var FIRE := Content.v2(Content.camp.home.fire)
static var YARD := Content.v2(Content.camp.home.yard)
static var HALL := Content.v2(Content.camp.home.hall)
static var HALF := Content.v2(Content.camp.hall.half)

var land: Homeland
var builds: Build
var life: Life
var stage := "free"              ## free, gather, build, leave, join
var folk: Array[Dictionary] = [] ## {id, still, do, pos, way, wait, pace, v, face, walk, slot, inside, tell, lag}
var fairy := Vector3.ZERO
var fairy_v := Vector2.ZERO
var coming: Array[String] = []   ## какие острова прирастают сейчас
var _due: Array[Array] = []      ## [миг, остров, что случится]
var made: Array[String] = []     ## куплено за эту стройку
var carried := 0                 ## скольких фея донесла сама: пешком не вышло
var rng := RandomNumberGenerator.new()
var _grid := AStarGrid2D.new()
var _t := 0.0
var _taken: Array[Vector2] = []   ## середины занятых мест
var _dry: Dictionary = {}         ## клетка -> место: земля, по которой ходят, без построек
var _dry_for := 0
var _tell: Array[Dictionary] = []   ## дошли и ждут очереди сказать
var _quiet := 0.0                   ## до этого мига ещё договаривают


func _init(h: Homeland, b: Build, l: Life) -> void:
	land = h
	builds = b
	life = l
	rng.randomize()
	refit()
	var at := FIRE + Vector2(-0.9, -0.9)
	fairy = Vector3(at.x, float(W.high), at.y)


# ---------- земля ----------
## Заново отмечает, где пройти нельзя. Звать после каждой постройки.
func refit() -> void:
	_taken.clear()
	for k: String in C.builds:
		if builds.at(k) > 0:
			_taken.append(Content.v2(Build.PLOTS[builds.site(k)].at))
	var cell := float(W.grid)
	_grid.region = Rect2i(Vector2i.ZERO, Vector2i((land.bounds.size / cell).ceil()))
	_grid.cell_size = Vector2.ONE * cell
	_grid.offset = land.bounds.position + Vector2.ONE * cell * 0.5
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	if _dry_for != land.lands.size():   # сама земля меняется, только когда прирос кусок
		_dry_for = land.lands.size()
		_dry.clear()
		for y in _grid.region.size.y:
			for x in _grid.region.size.x:
				var p := _grid.get_point_position(Vector2i(x, y))
				if land.open(p, W.body):
					_dry[Vector2i(x, y)] = p
	_grid.fill_solid_region(_grid.region, true)
	for c: Vector2i in _dry:
		if _open(_dry[c]):
			_grid.set_point_solid(c, false)


## Не занято ли постройкой или стеной холла.
func _open(p: Vector2) -> bool:
	for at in _taken:
		if p.distance_to(at) < float(W.plot) + float(W.body):
			return false
	# стены холла: сзади и по бокам, спереди столбы по краям
	var q := (p - HALL).abs()
	var wall: float = C.hall.wall
	if q.x < HALF.x + wall and q.y < HALF.y + wall:
		return q.x < HALF.x - wall and p.y - HALL.y > wall - HALF.y and (p.y - HALL.y < HALF.y - wall or q.x < float(C.hall.door))
	return true


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(((p - _grid.offset) / float(W.grid)).round())


func can(p: Vector2) -> bool:
	var c := _cell(p)
	return _grid.region.has_point(c) and not _grid.is_point_solid(c)


func near(p: Vector2) -> Vector2:
	if can(p):
		return p
	for i in range(1, 30):
		for k in 12:
			var q := p + Vector2.from_angle(k * TAU / 12.0 + i * 0.3) * i * 0.18
			if can(q):
				return q
	return FIRE + Vector2(0, 1.6)


func clear(a: Vector2, b: Vector2) -> bool:
	var n := ceili(a.distance_to(b) / 0.1)
	for i in n + 1:
		if not can(a.lerp(b, float(i) / maxi(n, 1))):
			return false
	return true


## Дорога, срезанная на прямых. Пусто, если дойти нельзя.
func path(a: Vector2, b: Vector2) -> PackedVector2Array:
	a = near(a)
	b = near(b)
	var all := _grid.get_point_path(_cell(a), _cell(b))
	var out := PackedVector2Array()
	if all.is_empty():
		return out
	all[-1] = b
	var from := a
	var i := 0
	while i < all.size():
		var j := all.size() - 1
		while j > i and not clear(from, all[j]):
			j -= 1
		out.append(all[j])
		from = all[j]
		i = j + 1
	return out


## Внутри холла, под крышей.
static func under(p: Vector2) -> bool:
	return absf(p.x - HALL.x) < HALF.x and absf(p.y - HALL.y) < HALF.y


## Место для прогулки: вокруг костра, не на пятёрке и не под крышей.
func spot() -> Vector2:
	var far: Dictionary = land.lands[rng.randi() % land.lands.size()] if rng.randf() < float(W.far) else land.lands[0]
	for t in 24:   # изредка уходят погулять на приросший кусок
		var p: Vector2 = (FIRE if far.isle == "" else far.at) + Vector2.from_angle(rng.randf() * TAU) * (rng.randf_range(2.3, 6.2) if far.isle == "" else rng.randf() * 5.0)
		if can(p) and not under(p) and folk.all(func(f: Dictionary) -> bool: return (f.pos as Vector2).distance_to(p) > float(W.gap)):
			return p
	return near(FIRE + Vector2(2.4, 1.6))


# ---------- люди ----------
## still: стоит в пятёрке у костра. do: чем занят.
func add(id: int, still: bool, do: String) -> Dictionary:
	var n := folk.size()
	var f := {"id": id, "still": still, "do": do, "way": PackedVector2Array(), "wait": 1.5 + n, "pace": rng.randf_range(0.42, 0.68), "v": Vector2.ZERO, "face": 0.0, "walk": 0.0, "slot": Vector2.ZERO, "inside": false, "tell": {}, "lag": 0.0, "rush": 1.0, "home": Vector2.ZERO}
	if still:
		var a := -1.2 + n * 0.62
		f.pos = near(FIRE + Vector2(sin(a), -cos(a)) * 1.3)
		f.face = -a * 0.55
	else:
		var at := builds.site("yard")
		var yard := YARD if at < 0 else Content.v2(Build.PLOTS[at].at).move_toward(FIRE, float(W.plot) + 0.7)
		f.pos = near(yard + Vector2.from_angle(n * 1.3) * 0.7) if do == "train" else spot()
		f.face = n * 1.9
	f.home = f.pos
	folk.append(f)
	return f


func _slots() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for row: Array in C.hall.rows:
		for i in int(row[1]):
			out.append(HALL + Vector2((i - (int(row[1]) - 1) * 0.5) * float(row[2]), row[0]))
	return out


# ---------- стройка ----------
## Фея зовёт всех в холл. Дальние выходят сразу, ближние чуть позже, у входа не толпятся. Первые идут вглубь.
func call_in() -> void:
	stage = "gather"
	made.clear()
	_tell.clear()
	_t = 0.0
	_quiet = 0.0
	var slots := _slots()
	var line := folk.duplicate()
	line.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.pos.distance_to(HALL) < b.pos.distance_to(HALL))
	for i in line.size():
		var f: Dictionary = line[i]
		f.slot = slots[i % slots.size()]
		f.way = path(f.pos, f.slot)
		f.rush = clampf(f.pos.distance_to(f.slot) / 7.0, 1.0, W.rush)   # издалека бегут
		f.wait = 0.5 + i * 0.22
		f.inside = false
		f.lag = 0.0
	said.emit(_line("call"))


func all_inside() -> bool:
	return folk.all(func(f: Dictionary) -> bool: return f.inside)


## Касание: не ждать, пока все дойдут.
func hurry() -> void:
	if stage == "gather":
		for f in folk:
			_put_in(f)
		_ready()
	elif stage == "join":
		if _due.is_empty():
			stage = "free"
		_t = 9999.0
		_sail()
	elif stage == "leave":
		if folk.all(func(f: Dictionary) -> bool: return f.way.is_empty()):   # уже на месте: договаривать не обязательно
			_tell.clear()
			_quiet = 0.0
			for f in folk:
				f.tell = {}
		for f in folk:
			if not f.way.is_empty():
				f.pos = f.way[-1]
				f.way = PackedVector2Array()
			f.wait = 0.0


func _put_in(f: Dictionary) -> void:
	f.pos = f.slot
	f.way = PackedVector2Array()
	f.v = Vector2.ZERO
	f.inside = true


func _ready() -> void:
	stage = "build"
	said.emit(_line("wait"))


func buy(kind: String, plot: int) -> bool:
	if stage != "build" or not all_inside() or not builds.buy(kind, plot):
		return false
	if not made.has(kind):
		made.append(kind)
	refit()
	return true


## Стройка кончена: все выходят и смотрят, что появилось. Возвращает, что сказал каждый.
func open() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	stage = "leave"
	_t = 0.0
	said.emit(_line("empty" if made.is_empty() else "open"))
	var line := folk.duplicate()
	line.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.pos.y > b.pos.y)   # кто ближе к выходу, тот первый
	var taken: Array[Vector2] = []
	for i in line.size():
		var f: Dictionary = line[i]
		f.inside = false
		f.wait = 0.6 + i * 0.4
		f.tell = {}
		var to: Vector2 = f.home if can(f.home) else spot()
		if not made.is_empty():
			var p := _person(f.id)
			if p:
				f.tell = Opinion.of(p, made, life, builds)
				out.append(f.tell)
				to = view_of(builds.site(f.tell.build), taken)
				taken.append(to)
		f.way = path(f.pos, to)
	return out


func _person(id: int) -> Person:
	for p in life.people:
		if p.id() == id:
			return p
	return null


## Откуда смотрят на постройку: перед ней, не толкаясь.
func view_of(plot: int, taken: Array[Vector2]) -> Vector2:
	var at := Content.v2(Build.PLOTS[plot].at)
	var ahead := (FIRE - at).angle()
	for ring in 5:
		for k: float in [0.0, 0.3, -0.3, 0.6, -0.6, 0.9, -0.9, 1.2, -1.2]:
			var p := at + Vector2.from_angle(ahead + k) * (float(W.plot) + 0.6 + ring * 0.6)
			if can(p) and not under(p) and taken.all(func(q: Vector2) -> bool: return q.distance_to(p) > float(W.gap)):
				return p
	return spot()


func _line(kind: String) -> String:
	var l: Array = C.fairy[kind]
	return l[rng.randi() % l.size()]


# ---------- прирастает кусок ----------
## Спасённые острова подплывают один за другим. Люди бросают дела и смотрят.
func greet(isles: Array) -> void:
	stage = "join"
	_t = 0.0
	coming.assign(isles)
	_due.clear()
	for i in isles.size():
		_due.append([float(W.gap_sail) * i, isles[i], "sail"])
		_due.append([float(W.gap_sail) * i + float(W.sail), isles[i], "dock"])
	_due.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for f in folk:
		f.way = PackedVector2Array()
		f.wait = 0.0
	said.emit(_line("join").format({"b": Content.isles[isles[0]].name}))


func _sail() -> void:
	while not _due.is_empty() and _t >= _due[0][0]:
		var d: Array = _due.pop_front()
		if d[2] == "sail":
			sails.emit(d[1])
			continue
		land.dock(d[1])
		refit()
		docked.emit(d[1])
		var say: Array = Homeland.GROW[d[1]].say
		var line := folk.duplicate()
		line.shuffle()
		for i in mini(say.size(), line.size()):
			opinion.emit(line[i], {"mood": "joy", "text": say[i], "act": "cheer"})
	if _due.is_empty() and _t > float(W.sail) + float(W.gap_sail) * (coming.size() - 1) + float(W.joy):
		stage = "free"


# ---------- ход времени ----------
func step(dt: float) -> void:
	_t += dt
	for f in folk:
		_move(f, dt)
	_fly(dt)
	match stage:
		"gather":
			if all_inside():
				_ready()
		"join":
			_sail()
		"leave":
			_speak()
			if _tell.is_empty() and folk.all(func(f: Dictionary) -> bool: return f.way.is_empty() and f.tell.is_empty()) and _t > _quiet:
				stage = "free"
				for f in folk:
					f.wait = rng.randf_range(0.5, 5.0)


func _speak() -> void:
	if _tell.is_empty() or _t < _quiet - float(W.look) + float(W.say):
		return
	var f: Dictionary = _tell.pop_front()
	_quiet = _t + float(W.look)
	opinion.emit(f, f.tell)
	f.tell = {}


func _move(f: Dictionary, dt: float) -> void:
	f.v = Vector2.ZERO
	if f.wait > 0.0:
		f.wait -= dt
		return
	if f.way.is_empty():
		match stage:
			"gather":
				if f.pos.distance_to(f.slot) < 0.05:
					_put_in(f)
				else:
					_lost(f, dt)
			"join":
				var at := Content.v2(Homeland.GROW[coming[0]].at)
				f.face = lerp_angle(f.face, atan2(at.x - f.pos.x, at.y - f.pos.y), minf(1.0, dt * 4.0))
			"build":
				f.face = lerp_angle(f.face, 0.0, dt * 4.0)
			"leave":
				if not f.tell.is_empty():
					var at := Content.v2(Build.PLOTS[builds.site(f.tell.build)].at)
					f.face = lerp_angle(f.face, atan2(at.x - f.pos.x, at.y - f.pos.y), minf(1.0, dt * 6.0))
					if not _tell.has(f):
						_tell.append(f)
			"free":
				if f.still and f.pos.distance_to(f.home) > 0.1:
					f.way = path(f.pos, f.home)
				elif f.still:
					f.face = lerp_angle(f.face, -atan2(f.home.x - FIRE.x, FIRE.y - f.home.y) * 0.55, dt * 4.0)
				elif f.do != "train":
					f.way = path(f.pos, spot())
					f.wait = rng.randf_range(4.0, 11.0)
				elif f.pos.distance_to(f.home) > 0.1:
					f.way = path(f.pos, f.home)
		return
	var to: Vector2 = f.way[0]
	var d: Vector2 = to - f.pos
	var quick: float = float(W.call) * f.rush if stage == "gather" else W.late if stage == "leave" else f.pace
	var go := minf(quick * dt, d.length())
	f.pos += d.normalized() * go
	f.v = d.normalized() * quick
	f.face = lerp_angle(f.face, atan2(d.x, d.y), minf(1.0, dt * 7.0))
	if d.length() - go < 0.02:
		f.way.remove_at(0)


## Не дошёл: ищет дорогу ещё раз, а если её нет, фея доносит его сама.
func _lost(f: Dictionary, dt: float) -> void:
	f.lag += dt
	f.way = path(f.pos, f.slot)
	if f.way.is_empty() and f.lag > float(W.give_up):
		carried += 1
		_put_in(f)


func _fly(dt: float) -> void:
	var door := HALL + Vector2(0, HALF.y + 0.5)
	var to := Vector3(FIRE.x - 0.9, W.high, FIRE.y - 0.9)
	match stage:
		"join":
			var at := Content.v2(Homeland.GROW[coming[0]].at)
			to = Vector3(lerpf(FIRE.x, at.x, 0.45), float(W.high) + 0.7, lerpf(FIRE.y, at.y, 0.45))
		"gather":   # сначала облетает двор, потом ждёт у входа
			to = Vector3(FIRE.x + sin(_t * 1.6) * 3.4, float(W.high) + 0.2, FIRE.y + cos(_t * 1.6) * 2.4) if _t < 3.0 else Vector3(door.x + 1.1, W.high, door.y)
		"build":
			to = Vector3(door.x + 1.6, W.high, door.y + 0.3)
		"leave":
			var at := FIRE if made.is_empty() else Content.v2(Build.PLOTS[builds.site(made[int(_t / 4.0) % made.size()])].at).move_toward(FIRE, 1.4)
			to = Vector3(at.x, float(W.high) + 0.5, at.y)
	var was := fairy
	fairy = fairy.move_toward(fairy.lerp(to, 1.0 - exp(-dt * 2.5)), float(W.fairy) * dt)
	fairy_v = Vector2(fairy.x - was.x, fairy.z - was.z) / maxf(dt, 0.001)
