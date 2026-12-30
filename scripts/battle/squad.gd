class_name Squad
extends RefCounted
## Отряд: общий приказ, путь, построение, способность.

## Построения: название, значок, промежутки, пояснение.
const FORMS := [["Каре", "form_square", 1.0, "Обычный строй"], ["Линия", "form_line", 1.0, "Больше бойцов в драке, слабее с боков"],
	["Рассыпной", "form_loose", 1.65, "Стрелы ранят вдвое слабее, но строй легче прорвать"], ["Стена", "form_wall", 0.84, "Крепче держит удар, копья прорвать труднее, идёт медленно"]]

enum Mode { HOLD, MARCH }

var id := 0
var team := 0                ## 0 - игрок, 1 - враг
var cls := "sword"
var men: Array[Soldier] = []
var full := 12               ## полная численность
var power := 1.0             ## множитель уровня
var title := ""
var color := Color.WHITE
var hero: Dictionary = {}    ## командир из кампании

var hp := 1.0
var speed := 1.5
var dmg := 1.0
var reach := 0.5
var cd := 1.0
var block := 0.0
var block_arrow := 0.0
var mass := 1.0
var shot := 0.0              ## дальность стрельбы
var sweep := 1
var pierce := false
var mounted := false
var leaper := false
var regen := 1.0
var cool_k := 1.0            ## множитель перезарядки способности
var steady := 1.0            ## множитель потери духа
var relic := ""
var form := 0                ## построение: Squad.FORMS
var morale := 1.0
var shaken := 0.0            ## сколько ещё бежит
var spent := false           ## одноразовый артефакт уже сработал
var fed := 0                 ## убитые враги для волчьего клыка
var boss := ""
var boss_cd := 5.0
var dye := 0                 ## номер цвета знамени, 0 - враг
var clash_t := 0.0           ## сколько длится стычка, для плашки

var mode := Mode.HOLD
var cell := Vector2i.ZERO    ## клетка, которую держит или куда идёт
var anchor := Vector2.ZERO
var center := Vector2.ZERO   ## среднее положение живых
var face := 0.0
var path: Array[Vector2] = []
var path_cells: Array[Vector2i] = []   ## клетка, если точка пути - её центр, иначе (-1,-1)
var lengths: PackedFloat32Array = []
var gone := 0.0              ## пройдено по пути
var fighting := false
var near: Array[Squad] = []  ## вражеские отряды поблизости
var ability := ""
var ability_cd := 0.0
var wall_t := 0.0
var rage_t := 0.0
var charge := false
var volley: Vector2 = Vector2.INF
var volley_n := 0
var toll := 0.0              ## сколько бойцов ещё потеряет, отходя из схватки
var toll_t := 0.0
var heal_t := 0.0
var goal: House              ## дом, который враг решил сжечь
var think := 0.0
var mark := Vector2.ZERO     ## где враг был в последний раз, когда продвигался
var mark_t := 0.0            ## сколько секунд с тех пор топчется
var storm := 0.0             ## обхода нет: идёт напролом
var back_t := 0.0            ## когда стрелки снова могут отступить
var ship: Ship
var plan := "front"          ## замысел врага: front в лоб, flank в обход, burn жечь дома, hunt убить слабый отряд
var guard_id := 0            ## вожак, которого прикрывает этот отряд
var prey_id := 0             ## на кого охотится
var skirt := 0.0             ## обходит копья и в драку не ввязывается
var skirt_cd := 0.0
var poke := 0.0              ## сколько секунд упирается в копья
var daze := 0.0              ## вожак убит: мечутся и кричат
var rank := 0                ## опыт врага: 0 новички, 1 бывалые, 2 ветераны
var windup := 0.0            ## вожак замахивается: сколько осталось до удара
var windup_r := 0.0
var angry := false           ## вожак на половине здоровья
var great := false           ## следующий приём - сильный, раз за бой
var might_t := 0.0           ## латники после удара оземь: сильнее и быстрее
var escort_id := 0           ## стрелки ходят за этим отрядом
var goal_t := 0.0             ## до какого времени враг не меняет выбранный дом
var cover_post := Vector2i(-1, -1)  ## откуда пехота вышла закрыть стрелков: потом вернётся
var todo: Array[Vector2i] = []  ## план боя: оставшиеся точки пути
var ambush := false          ## в засаде: не шевелится, пока враг не подойдёт
var hid := false             ## засада в лесу: враг о ней не знает
var wait_signal := false     ## план начнёт по общему сигналу
var wave_no := 0             ## с какой волной пришёл
var stage := ""              ## чего ждёт враг: gather сбор на берегу, bait дразнит издалека, pin держит копья спереди
var wait_t := 0.0
var wait_men := 0            ## сколько было бойцов, когда начали ждать
var told := ""                ## что уже выкрикнул: одно и то же не повторяет
var post := Vector2i.ZERO    ## где ждёт
var evade := false           ## проскакивает мимо, в драку не ввязывается
var twin_id := 0             ## вторая половина разделившегося отряда
var assault := false         ## дойдя до конца плана, сам нападает на ближайшего врага
var chase_id := 0            ## кого догоняет: дерётся на бегу, а не только по прибытии
var fight_t := 0.0           ## сколько длится эта схватка: первые удары с разбега самые сильные
var lull := 9.0
var lost_t := 0.0            ## быстро теряет людей: карточка мигает
var recent := 0.0            ## сколько бойцов потеряно недавно
var shelter: House           ## дом, где отряд восстанавливается или куда идёт за этим
var lost_hits := 0
var spots: Array[Vector2] = []  ## места в строю с учётом стен и деревьев
var spots_key: Array = []
var brace := 1.0             ## запас копейной стены: 1 держит, 0 прорвана
var broken := false          ## стена прорвана и ещё не собралась
var wide := 0                ## раскрылся перед схваткой в линию: сколько бойцов в ряду, 0 - обычный строй
var shift := 0.0             ## сдвиг линии вбок, где с одной стороны тесно
var wide_t := 0.0            ## сколько ещё держать линию, когда враг пропал
var elite := false           ## ветераны: не пятятся, бьют чаще, отвечают на удары
var own := true               ## игрок ему ничего не приказывал: место и роль выбирает сам
var role := ""               ## front встречает, flank сбоку, shoot стрелки, reserve запас
var fire_t := 0.0            ## под стрелами: сколько ещё считать, что обстреливают
var duty := 0                ## номер угрозы, которой занят
var halt_t := -99.0           ## до какого времени стоит и ждёт врага, который идёт на него
var sent_t := -99.0           ## когда совет отправил отряд: пару секунд решение не меняют, иначе отряд топчется туда-сюда
var firm := false            ## игрок поставил отряд рядом с врагом: сам с места не уходит
var firm_t := 99.0            ## сколько секунд прошло с приказа
var mop := false             ## рядом горстка врагов: выходят из строя добить
var turn_t := 0.0            ## сколько ещё строй не разворачивается
var held := 0                ## сколько врагов сейчас упёрлось в копья


func cell_far(c: Vector2i) -> int:
	return maxi(absi(c.x - cell.x), absi(c.y - cell.y))


func setup(kind: String, level_power := 1.0) -> void:
	cls = kind
	var t: Dictionary = UnitTypes.T[kind]
	power = level_power
	hp = t.hp * power
	leaper = t.get("leap", false)
	speed = t.speed
	dmg = t.dmg * power
	reach = t.reach
	cd = t.cd
	block = t.block
	block_arrow = t.block_arrow
	mass = t.mass
	shot = t.range
	sweep = t.get("sweep", 1)
	pierce = t.get("pierce", false)
	mounted = t.get("mounted", false)
	ability = t.get("ability", "")
	boss = t.get("boss", "")
	elite = t.get("elite", false)


func spacing() -> float:
	return 0.5 if mounted else 0.72 if UnitTypes.T[cls].size > 1.2 else 0.37


## На каком расстоянии копья останавливают врага и насколько стойко.
func hold_reach() -> float:
	return 1.25 if cls == "pike" else 0.88


## Сам ищет драки: дерётся со встречными, а не идёт мимо.
func eager() -> bool:
	return assault or chase_id > 0


func alive() -> bool:
	return not men.is_empty()


func spears() -> bool:
	return cls == "spear" or cls == "pike"


## Копейщики, стоящие на месте, не подпускают врага спереди.
func pikes() -> bool:
	return spears() and mode == Mode.HOLD and shaken <= 0.0 and form != 2 and not broken and shelter == null and ship == null


## Все бойцы уже в доме.
func inside() -> bool:
	return shelter != null and men.all(func(m: Soldier) -> bool: return m.hidden)


func wounded() -> bool:
	return men.size() < full or men.any(func(m: Soldier) -> bool: return m.hp < hp * 0.7)


func big() -> bool:
	return mass > 5.0


func total_len() -> float:
	return lengths[-1] if not lengths.is_empty() else 0.0


func sample(s: float) -> Vector2:
	if path.size() < 2:
		return anchor
	if s <= 0.0:
		return path[0] + (path[0] - path[1]).normalized() * minf(-s, 0.0)
	for i in range(1, path.size()):
		if s <= lengths[i] or i == path.size() - 1:
			var seg := lengths[i] - lengths[i - 1]
			return path[i - 1].lerp(path[i], clampf((s - lengths[i - 1]) / maxf(seg, 0.001), 0.0, 1.0))
	return path[-1]


func columns() -> int:
	if wide > 0 and wall_t <= 0.0 and form == 0:
		return clampi(wide, 1, maxi(1, men.size()))
	if form == 1 and wall_t <= 0.0:
		return clampi(ceili(men.size() / 2.0), 1, 5 if mounted else 7)
	return maxi(1, ceili(sqrt(men.size() * (1.35 if wall_t > 0.0 or form == 3 else 1.0))))


## Место бойца в строю на клетке: квадрат, развёрнутый к врагу.
func hold_slot(i: int) -> Vector2:
	var n := men.size()
	var cols := columns()
	var rows := ceili(float(n) / cols)
	var sp := spacing() * (0.86 if wall_t > 0.0 else float(FORMS[form][2]))
	var row := i / cols
	var in_row := mini(cols, n - row * cols)
	var o := Vector2(((i % cols) - (in_row - 1) * 0.5) * sp, ((rows - 1) * 0.5 - row) * sp)
	if wide > 0:
		o.x += shift
	return anchor + Vector2(o.x * cos(face) + o.y * sin(face), -o.x * sin(face) + o.y * cos(face))


## Точка колонны, к которой сейчас идёт боец. Он следует по пути, а не срезает угол через обрыв.
func march_point(m: Soldier) -> Vector2:
	var cols := (3 if mounted else 4) if charge else (2 if mounted else maxi(3, mini(wide, 9)))
	var sp := spacing()
	# отряд уже встал: отставшие идут до самого конца, а не ждут в хвосте колонны, которой больше нет
	var goal := total_len() if mode == Mode.HOLD else minf(gone - (m.slot / cols) * sp * 1.05, total_len())
	var side := ((m.slot % cols) - (cols - 1) * 0.5) * sp * (0.9 if m.stuck < 0.6 and m.idle < 0.8 and not m.narrow else 0.0)
	var p := _beside(m.prog, side)
	for i in 6:
		if m.prog >= goal or m.pos.distance_squared_to(p) > 0.3:
			break
		m.prog = minf(m.prog + 0.12, goal)
		p = _beside(m.prog, side)
	return p


func nearest_on_path(p: Vector2, limit: float) -> float:
	var best := 0.0
	var d := INF
	for i in range(1, path.size()):
		if lengths[i - 1] > limit:
			break
		var q := Geometry2D.get_closest_point_to_segment(p, path[i - 1], path[i])
		var w := q.distance_squared_to(p)
		if w < d - 0.01:
			d = w
			best = lengths[i - 1] + q.distance_to(path[i - 1])
	return best


func _beside(s: float, side: float) -> Vector2:
	var p := sample(s)
	var d := sample(s + 0.25) - sample(s - 0.1)
	d = d.normalized() if d.length() > 0.01 else Vector2(sin(face), cos(face))
	return p + Vector2(d.y, -d.x) * side


func take_slots() -> void:
	for i in men.size():
		men[i].slot = i


## Перестроение без толкотни: передние места занимают те, кто уже впереди.
func reform() -> void:
	if men.is_empty():
		return
	var f := Vector2(sin(face), cos(face))
	var side := Vector2(cos(face), -sin(face))
	men.sort_custom(func(a: Soldier, b: Soldier) -> bool: return a.pos.dot(f) > b.pos.dot(f))
	var cols := columns()
	var out: Array[Soldier] = []
	for r in range(0, men.size(), cols):
		var row := men.slice(r, r + cols)
		row.sort_custom(func(a: Soldier, b: Soldier) -> bool: return a.pos.dot(side) < b.pos.dot(side))
		out.append_array(row)
	men = out
	take_slots()
