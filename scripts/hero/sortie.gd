class_name Sortie
extends RefCounted
## Вылазка: пятеро с именами против отрядов врага. Правила боя и решения бойцов. Работает без окна.
## Прямой приказ Голоса всегда важнее собственных решений.

signal event(kind: String, at: Vector3, who: Variant)   ## удары, падения, приёмы: для звука и брызг
signal said(who: Body, mood: String, gist: String)       ## разговоры: слова непонятны, виден только смысл

const BLEED := 34.0           ## столько секунд живёт тяжелораненый без перевязки
const CROWD := 2              ## сколько врагов бьют одного героя одновременно, остальные кружат
const SEE := 9.0
## Удары: клип, длительность, доля попадания, рывок вперёд, урон, толчок, подброс, скольких задевает, половина угла
const MOVES := {
	"slash": [0.62, 0.42, 0.28, 1.0, 1.7, 0.0, 2, 1.1], "back": [0.56, 0.42, 0.2, 0.9, 1.6, 0.0, 2, 1.1], "chop": [0.86, 0.46, 0.35, 1.7, 3.4, 1.6, 1, 0.7],
	"thrust": [0.62, 0.42, 0.42, 1.15, 3.0, 0.0, 2, 0.45], "left": [0.52, 0.42, 0.3, 0.8, 2.6, 0.0, 1, 0.8], "kick": [0.6, 0.42, 0.2, 0.45, 5.2, 1.4, 1, 0.7],
	"spin": [0.95, 0.5, 0.2, 1.15, 4.2, 2.4, 9, 3.2], "slam": [1.05, 0.46, 0.2, 1.3, 4.4, 3.0, 9, 3.2],
}
const COMBO := {
	"spear": ["thrust", "thrust", "kick", "thrust", "slash"], "dual": ["slash", "left", "back", "left", "kick"], "great": ["slash", "back", "chop"],
	"shield": ["slash", "back", "left", "chop"], "staff": ["slash", "kick"], "bow": ["kick", "slash"],
}
const DODGERS := ["thief", "hunter", "fisher", "mage", "healer", "farmer"]
## Волны «Пустого берега»: секунда, берег, кто выходит.
const SHORE_01 := [
	[14.0, "w", ["e_grunt", "e_grunt", "e_grunt", "e_grunt"]],
	[52.0, "e", ["e_runner", "e_grunt", "e_grunt", "e_runner", "e_grunt"]],
	[95.0, "n", ["e_shield", "e_grunt", "e_grunt", "e_bow", "e_bow", "e_grunt"]],
	[138.0, "w", ["e_runner", "e_runner", "e_runner", "e_grunt", "e_grunt"]],
	[150.0, "e", ["e_shield", "e_grunt", "e_grunt", "e_bow"]],
	[192.0, "s", ["e_grunt", "e_grunt", "e_shield", "e_shield", "e_bow", "e_runner"]],
	[232.0, "w", ["e_brute", "e_grunt", "e_grunt", "e_grunt"]],
	[262.0, "e", ["e_runner", "e_runner", "e_grunt", "e_grunt", "e_bow"]],
	[290.0, "n", ["e_grunt", "e_grunt", "e_runner", "e_runner", "e_shield"]],
]
const BOAT_AT := 210.0
const BOAT_WAIT := 95.0
static var FOE_HP := 10.0           ## во столько раз враг живучее, чем в больших битвах
static var FOE_DMG := 8.0

var data: IslandData
var rng := RandomNumberGenerator.new()
var time := 0.0
var heroes: Array[Body] = []
var foes: Array[Body] = []
var shots: Array[Dictionary] = []   ## стрелы, гарпуны, огонь
var pyres: Array[Dictionary] = []   ## горящая земля
var waves: Array = []
var wave := 0
var result := 0               ## 0 идёт, 1 кто-то уплыл, -1 никто
var camp := Vector2(-1.0, 3.6)
var pier := Vector2(-2.0, 8.9)
var pier_end := Vector2(-2.0, 13.0)
var boat_t := BOAT_AT
var boat_in := false
var boat_left := 0.0
var leaving := false          ## Голос велел идти к лодке
var ease_ := 1.0              ## множитель силы врага
var kills := 0
var _id := 0
var _calm := 0.0
var _spoke := -3.0
var _notes: Dictionary = {}


func setup(d: IslandData, team: Array, seed_value: int, hard := 1.0) -> void:
	data = d
	if data._nav.is_empty():
		data.bake_nav()
	rng.seed = seed_value
	ease_ = hard
	waves = SHORE_01
	var i := 0
	for h: Dictionary in team:
		var b := Body.new()
		_id += 1
		b.id = _id
		b.hero = h
		b.trade = h.trade
		b.temper = h.temper
		var t: Dictionary = HeroMaker.TRADES[h.trade]
		b.style = t.style
		var k: float = 1.0 + 0.09 * (int(h.level) - 1) + 0.06 * (int(h.stars) - int(t.stars))
		b.max_hp = t.hp * k
		b.hp = b.max_hp * float(h.get("health", 1.0))
		b.dmg = t.dmg * k
		b.speed = {"thief": 2.35, "hunter": 2.1, "knight": 1.7, "smith": 1.75, "cook": 1.75}.get(h.trade, 1.95)
		b.reach = {"spear": 1.15, "great": 0.95, "dual": 0.72, "shield": 0.8, "staff": 0.85, "bow": 0.7}[b.style]
		b.mass = {"knight": 2.0, "smith": 1.7, "woodcutter": 1.6, "cook": 1.5, "mercenary": 1.6}.get(h.trade, 1.0)
		var a := i * TAU / maxi(team.size(), 1) + 0.6
		b.pos = data.nearest_stand(camp + Vector2.from_angle(a) * 1.35, 0.5)
		b.y = data.floor_at(b.pos, 1.0)
		b.face = atan2(camp.x - b.pos.x, camp.y - b.pos.y)
		b.think = rng.randf() * 0.3
		b.skill_cd = 2.0
		b.show_t = rng.randf() * 5.0
		heroes.append(b)
		i += 1


# ---------- приказы Голоса ----------
func order_go(list: Array, p: Vector2) -> void:
	var n := 0
	for b: Body in list:
		if not b.up():
			continue
		var o := Vector2.ZERO if list.size() == 1 else Vector2.from_angle(n * TAU / list.size()) * 0.75
		b.ordered = "go"
		b.order_at = data.nearest_stand(p + o, data.height_at(p) + 0.1)
		b.order_foe = null
		b.hold_t = 22.0
		b.think = 0.0
		b.path_to = Vector2.INF
		b.foe = null
		_break(b)
		n += 1


func order_kill(list: Array, f: Body) -> void:
	for b: Body in list:
		if b.up():
			b.ordered = "kill"
			b.order_foe = f
			b.think = 0.0
			_break(b)


func order_save(list: Array, who: Body) -> void:
	for b: Body in list:
		if b.up() and b != who:
			b.ordered = "save"
			b.order_foe = who
			b.think = 0.0
			_break(b)


func order_boat(list: Array) -> void:
	for b: Body in list:
		if b.up():
			b.ordered = "boat"
			b.hold_t = INF
			b.think = 0.0
			_break(b)


func order_free(list: Array) -> void:
	for b: Body in list:
		b.ordered = ""
		b.think = 0.0


## Приказ прерывает перевязку и ожидание, но не удар на середине.
func _break(b: Body) -> void:
	if b.act == "mend":
		b.act = ""
		b.mend = null


func cast_off() -> void:
	if not boat_in:
		return
	for b in heroes:
		if not b.aboard and not b.dead:
			b.dead = true
			b.last_foe = "остался на берегу" if not b.hero.fem else "осталась на берегу"
			event.emit("left", b.v3(), b)
	result = 1 if heroes.any(func(b: Body) -> bool: return b.aboard) else -1


func alive() -> int:
	return heroes.filter(func(b: Body) -> bool: return not b.dead).size()


# ---------- шаг ----------
func step(dt: float) -> void:
	if result != 0:
		return
	time += dt
	_story(dt)
	for b in heroes:
		_live(b, dt)
	for b in foes:
		_live(b, dt)
	_apart()
	_fly(dt)
	for i in range(foes.size() - 1, -1, -1):
		if foes[i].dead and foes[i].dead_t > 4.5:
			foes.remove_at(i)
	if not heroes.any(func(b: Body) -> bool: return b.up() or b.aboard) :
		# все лежат: спасать некому
		_calm += dt
		if _calm > 3.0:
			for b in heroes:
				if not b.dead and not b.aboard:
					_die(b)
			result = -1
	else:
		_calm = 0.0
	if boat_in and result == 0:
		var left := heroes.filter(func(b: Body) -> bool: return not b.dead and not b.aboard)
		if left.is_empty():
			result = 1 if heroes.any(func(b: Body) -> bool: return b.aboard) else -1


func _story(dt: float) -> void:
	while wave < waves.size() and time >= float(waves[wave][0]):
		_land(waves[wave][1], waves[wave][2])
		wave += 1
	if not boat_in:
		boat_t = maxf(0.0, BOAT_AT - time)
		if boat_t <= 0.0:
			boat_in = true
			boat_left = BOAT_WAIT
			event.emit("boat", Vector3(pier_end.x, 0.5, pier_end.y), null)
	else:
		boat_left -= dt
		if boat_left <= 0.0:
			cast_off()
	for p in pyres:
		p.t -= dt
	pyres = pyres.filter(func(p: Dictionary) -> bool: return p.t > 0.0)
	# тяжелораненый на руках у добравшегося до пристани уплывает вместе с ним
	for b in heroes:
		if b.talk_t > 0.0:
			b.talk_t -= dt


## Чёрный прилив выносит врагов из воды.
func _land(side: String, list: Array) -> void:
	var from := {"w": Vector2(-22.5, 4.6), "e": Vector2(22.0, 5.0), "n": Vector2(-1.6, -7.2), "s": Vector2(5.5, 9.6)}[side] as Vector2
	var at := Vector3.ZERO
	for i in list.size():
		var c: String = list[i]
		var t: Dictionary = UnitTypes.T[c]
		var f := Body.new()
		_id += 1
		f.id = _id
		f.team = 1
		f.cls = c
		f.style = ["shield", "spear", "bow", "great", "bow", "dual"][t.style]
		f.size = UnitTypes.body(c)
		f.max_hp = t.hp * FOE_HP * ease_
		f.hp = f.max_hp
		f.dmg = t.dmg * FOE_DMG * ease_ * (0.75 if c == "e_brute" else 1.0)
		f.speed = t.speed * 1.05
		f.reach = maxf(0.62, t.reach + 0.22)
		f.mass = t.mass
		f.radius = 0.2 * f.size
		f.pos = data.nearest_stand(from + Vector2((i % 3 - 1) * 0.7, (i / 3) * 0.7 - 0.5), data.height_at(from))
		f.y = data.floor_at(f.pos, data.height_at(from) + 0.3) - 0.55
		f.vy = 1.2
		f.air = true
		f.face = atan2(camp.x - f.pos.x, camp.y - f.pos.y)
		f.spot = rng.randf() * TAU
		f.think = i * 0.05
		f.show_t = rng.randf() * 5.0
		at = f.v3()
		foes.append(f)
	event.emit("tide", at, side)
	var eye := _nearest(heroes, from, 60.0)
	if eye:
		_say(eye, "alarm", "%s видит врага" % eye.hero.name)


# ---------- жизнь одного ----------
func _live(b: Body, dt: float) -> void:
	b.flash = maxf(0.0, b.flash - dt * 6.0)
	b.jolt_t += dt
	b.show_t += dt
	if b.aboard:
		return
	if b.dead:
		b.dead_t += dt
		_body(b, Vector2.ZERO, dt)
		return
	b.cool -= dt
	b.skill_cd -= dt
	b.guard_t -= dt
	b.turn_t -= dt
	b.slow -= dt
	b.stun = maxf(0.0, b.stun - dt)
	b.rage = maxf(0.0, b.rage - dt)
	b.breath = minf(1.0, b.breath + dt * (0.1 if b.foe else 0.22))
	b.fear = maxf(0.0, b.fear - dt * 0.035)
	if b.burn > 0.0:
		b.burn -= dt
		_wound(b, null, 7.0 * dt, "огонь")
		if b.dead or b.down:
			return
	if b.down:
		_bleed(b, dt)
		return
	if b.board > 0.0:  # уже на пристани: только вперёд
		_board(b, dt)
		return
	if b.lying > 0.0:
		if not b.air:
			b.lying -= dt
		_body(b, Vector2.ZERO, dt)
		return
	if b.act != "":
		_act(b, dt)
		return
	if b.stun > 0.0 or b.air:
		_body(b, Vector2.ZERO, dt)
		return
	b.think -= dt
	if b.think <= 0.0:
		b.think = 0.22 + rng.randf() * 0.12
		if b.team == 0:
			_mind(b)
		else:
			_foe_mind(b)
	if b.team == 0:
		_do(b, dt)
	else:
		_foe_do(b, dt)


# ---------- решения героя ----------
func _mind(b: Body) -> void:
	var near := _nearest(foes, b.pos, SEE)
	var close := near != null and near.pos.distance_to(b.pos) < 1.5
	if b.ordered == "kill" and (b.order_foe == null or b.order_foe.dead):
		b.ordered = ""
	if b.ordered == "save" and (b.order_foe == null or not b.order_foe.down or b.order_foe.dead):
		b.ordered = "" if b.carried == null else b.ordered
	if b.ordered == "go" and b.pos.distance_to(b.order_at) < 0.5:
		b.hold_t -= 0.28
		if b.hold_t <= 0.0:
			b.ordered = ""
	b.goal = Vector2.INF
	# --- приказ ---
	match b.ordered:
		"go":
			if b.carried or b.pos.distance_to(b.order_at) > 0.9 and b.hold_t > 21.0:
				b.plan = "go"
				b.goal = b.order_at
				b.foe = null
				return
			b.hold_t = minf(b.hold_t, 20.9)
			b.foe = _pick(b, b.order_at, 2.6 if b.style != "bow" and b.trade != "mage" else 7.0)
			b.plan = "fight" if b.foe else "go"
			b.goal = b.order_at
			return
		"boat":
			if boat_in or not near or b.carried:
				b.plan = "boat"
				b.goal = pier
				if close and b.carried == null and b.pos.distance_to(pier) > 1.0 and _facing(b, near):
					b.foe = near  # дорогу преградили
				else:
					b.foe = null
				if not boat_in and b.pos.distance_to(pier) < 2.0:
					b.foe = _pick(b, pier, 4.0)
					b.plan = "fight" if b.foe else "boat"
				return
			b.foe = _pick(b, b.pos if b.pos.distance_to(pier) < 3.0 else pier, 4.0)
			b.plan = "fight" if b.foe else "boat"
			b.goal = pier
			return
		"kill":
			b.foe = b.order_foe
			b.plan = "fight"
			return
		"save":
			b.plan = "save"
			b.mend = b.order_foe
			return
	# --- сам ---
	if b.carried:
		b.plan = "carry"
		b.goal = _haven(b)
		b.foe = null
		return
	var part := b.hp / b.max_hp
	var scared: float = {"brave": 0.12, "careful": 0.5, "kind": 0.22, "greedy": 0.34, "calm": 0.28, "hot": 0.1, "loner": 0.32, "joker": 0.25}[b.temper]
	# раненый товарищ
	var best: Body = null
	var best_v := 0.0
	for o in heroes:
		if not o.down or o.dead or o.carrier or o == b:
			continue
		var d := o.pos.distance_to(b.pos)
		var v: float = {"kind": 1.7, "brave": 1.15, "loner": 0.6, "greedy": 0.55, "careful": 0.75, "calm": 1.0, "hot": 0.9, "joker": 1.0}[b.temper] + float(b.hero.bonds.get(str(o.hero.id), 0)) * 0.12
		v += 0.8 if b.trade == "healer" else 0.0
		v += 0.5 * (1.0 - o.bleed / BLEED) - d * 0.06 - 0.25 * _count(foes, o.pos, 2.0)
		for q in heroes:
			if q != b and q.up() and q.mend == o and q.plan == "save":
				v -= 1.3
		if v > best_v and d < 16.0:
			best_v = v
			best = o
	if best and best_v > (0.55 if near == null else 0.9):
		if b.plan != "save":
			_say(b, "help", "%s спешит на помощь: %s" % [b.hero.name, best.hero.name])
		b.plan = "save"
		b.mend = best
		return
	b.mend = null
	# страх: дрогнувший бежит к лодке или к пристани
	if b.fear > 1.0 and b.temper not in ["brave", "hot"]:
		if b.plan != "flee":
			_say(b, "fear", "%s не выдерживает и отступает" % b.hero.name)
		b.plan = "flee"
		b.goal = pier if boat_in else _haven(b)
		b.foe = near if close and _facing(b, near) else null
		return
	# перевести дух
	if part < scared and near and near.pos.distance_to(b.pos) < 5.0 and _count(heroes, b.pos, 99.0) > 1 and b.rage <= 0.0:
		if b.plan != "rest":
			_say(b, "pain", "%s отходит перевести дух" % b.hero.name)
		b.plan = "rest"
		b.goal = _haven(b)
		b.foe = near if near.pos.distance_to(b.pos) < 0.9 else null
		return
	if leaving or boat_in and boat_left < 84.0:
		b.ordered = "boat"
		return
	# бой
	var mate := _middle(b)
	# держатся друг друга: гонятся недалеко, смелые дальше остальных
	var leash := 7.5 if b.temper in ["brave", "hot", "loner"] else 5.5
	if b.style == "bow" or b.trade in ["mage", "healer"]:
		leash += 1.5
	b.foe = _pick(b, (b.pos + mate) * 0.5, leash)
	if b.foe == null and near and near.pos.distance_to(b.pos) < 2.6:
		b.foe = near
	if b.foe:
		b.plan = "fight"
		return
	# пока тихо: вместе, но не вплотную; каждый занят своим
	if b.plan != "idle" or b.path_t > 6.0 or b.goal == Vector2.INF:
		b.plan = "idle"
	if b.last_act < time:
		b.last_act = time + rng.randf_range(4.0, 9.0)
		var spots: Array[Vector2] = [camp, camp + Vector2(1.5, 1.6), camp + Vector2(2.6, 1.5), camp + Vector2(-3.0, 0.8), pier + Vector2(0.8, -1.2), camp + Vector2(0.5, -2.2)]
		var s: Vector2 = spots[rng.randi() % spots.size()]
		if not foes.is_empty():   # враг на берегу: собираются вместе
			s = _middle(null).lerp(camp, 0.4)
		elif b.temper != "loner" and b.pos.distance_to(mate) > 6.0:
			s = mate
		b.order_at = data.nearest_stand(s + Vector2.from_angle(rng.randf() * TAU) * 1.1, data.height_at(s) + 0.1)
		if foes.is_empty() and time - _spoke > 7.0 and rng.randf() < 0.5:
			_chat(b)
	b.goal = b.order_at


## Разговор двоих в затишье.
func _chat(b: Body) -> void:
	var o := _nearest(heroes.filter(func(q: Body) -> bool: return q != b and q.up()), b.pos, 4.0)
	if o == null or b.talk_t > 0.0 or o.talk_t > 0.0:
		return
	b.face = atan2(o.pos.x - b.pos.x, o.pos.y - b.pos.y)
	o.face = b.face + PI
	var bond: int = b.hero.bonds.get(str(o.hero.id), 0)
	var t: Array = [["talk", "%s о чём-то расспрашивает: %s"], ["laugh", "%s смешит. Слушает %s"], ["sad", "%s вспоминает дом. Рядом %s"], ["angry", "%s спорит. Напротив %s"]][rng.randi() % 3 if b.temper != "hot" else 3]
	if b.temper == "joker":
		t = ["laugh", "%s шутит. Слушает %s"]
	_spoke = time
	b.hero.bonds[str(o.hero.id)] = clampi(bond + (1 if t[0] != "angry" else -1), -5, 10)
	_say(b, t[0], t[1] % [b.hero.name, o.hero.name])


func _say(b: Body, mood: String, gist: String) -> void:
	if b.talk_t > 0.0 and mood in ["talk", "laugh", "sad", "angry"] or time - float(_notes.get(gist, -99.0)) < 14.0:
		return
	_notes[gist] = time
	b.talk_t = 3.0
	said.emit(b, mood, gist)


## Кого бить: ближнего, раненого, того, кто насел на товарища. Втроём на одного не лезут.
func _pick(b: Body, around: Vector2, r: float) -> Body:
	var best: Body = null
	var best_v := -INF
	for f in foes:
		if f.dead or f.y < -0.2:
			continue
		var far := f.pos.distance_to(around)
		if far > r:
			continue
		var d := f.pos.distance_to(b.pos)
		var v := -d
		v += 1.2 if f == b.foe else 0.0
		v += (1.0 - f.hp / f.max_hp) * (2.6 if b.temper == "greedy" else 1.0)
		if f.foe and f.foe != b:
			v += 0.8 if f.foe.hp < f.foe.max_hp * 0.5 else 0.2
			v += 2.4 if f.foe.down else 0.0
			v += 1.0 if f.foe.trade in ["healer", "hunter", "mage"] else 0.0
		if f.lying > 0.0:
			v += 0.7
		if f.cls == "e_bow" and b.trade == "thief":
			v += 3.0
		var busy := 0
		for q in heroes:
			if q != b and q.up() and q.foe == f:
				busy += 1
		v -= busy * (1.1 if b.temper != "loner" else 2.4) * (0.4 if f.cls == "e_brute" else 1.0)
		if v > best_v:
			best_v = v
			best = f
	return best


func _middle(b: Body) -> Vector2:
	var s := Vector2.ZERO
	var n := 0
	for o in heroes:
		if o != b and o.up():
			s += o.pos
			n += 1
	return s / n if n > 0 else b.pos if b else camp


## Куда отойти: к целителю, к своим за спину, подальше от врагов.
func _haven(b: Body) -> Vector2:
	if boat_in:
		return pier
	var best := camp + Vector2(1.0, 1.3)
	var best_v := -INF
	for p: Vector2 in [camp + Vector2(1.0, 1.3), pier + Vector2(0, -0.6), camp + Vector2(5, 1.5), camp + Vector2(-6, 2), camp + Vector2(0, -3)]:
		var v := -p.distance_to(b.pos) * 0.4
		var f := _nearest(foes, p, 30.0)
		v += minf(8.0, f.pos.distance_to(p)) if f else 8.0
		if v > best_v:
			best_v = v
			best = p
	for o in heroes:
		if o != b and o.trade == "healer" and o.up() and best_v < 9.0:
			return o.pos + (o.pos - (_nearest(foes, o.pos, 30.0).pos if _nearest(foes, o.pos, 30.0) else o.pos)).normalized() * 0.8
	return best


# ---------- исполнение ----------
func _do(b: Body, dt: float) -> void:
	# помощь лежачему
	if b.plan == "save" and b.mend and b.mend.down and not b.mend.dead and (b.mend.carrier == null or b.mend.carrier == b):
		var o := b.mend
		if b.pos.distance_to(o.pos) > 0.55:
			_walk(b, o.pos, dt, 1.25)
			return
		var danger := _count(foes, o.pos, 3.2)
		if danger > 0 and not b.trade == "healer" or danger > 1:
			_lift(b, o)
		else:
			_begin(b, "mend", 2.6 if b.trade == "healer" else 5.0)
		return
	if b.carried:
		var to := b.goal if b.goal != Vector2.INF else _haven(b)
		if b.ordered == "go":
			to = b.order_at
		if b.pos.distance_to(to) > (0.6 if boat_in else 1.0):
			_walk(b, to, dt, 0.72)
			return
		if boat_in and b.pos.distance_to(pier) < 0.9:
			_board(b, dt)
			return
		if _count(foes, b.pos, 3.0) == 0 or b.ordered == "go":
			_drop(b)
			b.plan = "save"
		return
	if b.plan in ["boat", "flee"] and boat_in and b.pos.distance_to(pier) < 0.75:
		_board(b, dt)
		return
	if b.foe and not b.foe.dead and b.plan in ["fight", "boat", "flee", "rest"]:
		_duel(b, dt)
		return
	if b.goal != Vector2.INF and b.pos.distance_to(b.goal) > 0.35:
		_walk(b, b.goal, dt, {"idle": 0.45 if foes.is_empty() else 0.9, "rest": 1.1, "flee": 1.3, "go": 1.2}.get(b.plan, 1.0))
		return
	if b.plan == "rest" and b.hp < b.max_hp * 0.5:
		b.hp += dt * 1.6
	var f := _nearest(foes, b.pos, SEE)
	if f:
		_turn(b, f.pos, dt)
	elif b.plan == "idle" and b.talk_t <= 0.0 and rng.randf() < dt * 0.3:
		b.face += rng.randf_range(-0.8, 0.8)
	_body(b, Vector2.ZERO, dt)


func _lift(b: Body, o: Body) -> void:
	b.carried = o
	o.carrier = b
	b.plan = "carry"
	b.think = 0.0
	event.emit("lift", o.v3(), b)
	_say(b, "help", "%s уносит на себе: %s" % [b.hero.name, o.hero.name])


func _drop(b: Body) -> void:
	if b.carried:
		b.carried.carrier = null
		b.carried.pos = data.nearest_stand(b.pos + b.dir() * 0.3, b.y)
		b.carried.y = data.floor_at(b.carried.pos, b.y + 0.3)
		b.mend = b.carried
		b.carried = null


func _board(b: Body, dt: float) -> void:
	b.board += dt * 0.42
	b.face = lerp_angle(b.face, 0.0, dt * 8.0)
	b.pos = pier.lerp(pier_end, minf(b.board, 1.0))
	b.y = lerpf(b.y, 0.56, dt * 8.0)
	b.amp = 0.7
	b.walk += dt * 9.0
	if b.board >= 1.0:
		b.aboard = true
		b.foe = null
		event.emit("aboard", b.v3(), b)
		if b.carried:
			var o := b.carried
			o.aboard = true
			o.carrier = null
			b.carried = null
			b.saves += 1
			o.pos = b.pos
			o.y = b.y
			_bond(b, o, 3)
			event.emit("aboard", o.v3(), o)


## Поединок: дистанция, стрельба, серия ударов, приём ремесла.
func _duel(b: Body, dt: float) -> void:
	var f := b.foe
	var d := f.pos - b.pos
	var l := d.length()
	var need := b.reach + f.radius
	if b.style == "bow" or b.trade in ["mage", "healer"]:
		_shooter(b, f, l, dt)
		return
	_turn(b, f.pos, dt)
	if b.cool <= 0.0 and _skill(b, f, l):
		return
	if b.cool <= 0.0 and l < need + 0.35 and absf(f.y - b.y) < 0.6:
		var list: Array = COMBO[b.style]
		var n: String = list[b.chain % list.size()]
		if f.lying > 0.0:
			n = "chop" if b.style != "spear" else "thrust"
		elif _count(foes, b.pos, 1.2) >= 3 and b.breath > 0.45 and b.style in ["great", "dual"]:
			n = "spin"
			b.breath -= 0.35
		b.chain += 1
		_begin(b, n, float(MOVES[n][0]) * (0.85 if b.rage > 0.0 or b.style == "dual" else 1.0) * (1.25 if b.falls > 0 else 1.0))
		b.cool = b.act_len + (0.02 if b.chain % list.size() != 0 else {"calm": 0.75, "hot": 0.25, "careful": 0.8}.get(b.temper, 0.5) as float)
		return
	if l > need:
		# к врагу подходят не строем, а каждый со своей стороны
		var side := d.orthogonal().normalized() * (0.55 if l > 1.6 else 0.0) * (1.0 if b.id % 2 == 0 else -1.0)
		_walk(b, f.pos + side - d.normalized() * need * 0.7, dt, 1.15)
	else:
		# между ударами переступает вокруг противника
		var s := d.orthogonal().normalized() * (0.55 if b.id % 2 == 0 else -0.55) - d.normalized() * (0.3 if l < need * 0.75 else 0.0)
		_body(b, s, dt)


func _shooter(b: Body, f: Body, l: float, dt: float) -> void:
	_turn(b, f.pos, dt)
	if b.trade == "healer":
		var o: Body = null
		for q in heroes:
			if q.up() and q.hp < q.max_hp * 0.72 and q.pos.distance_to(b.pos) < 5.5 and (o == null or q.hp / q.max_hp < o.hp / o.max_hp):
				o = q
		if o and b.skill_cd <= 0.0:
			b.skill_cd = 6.5
			b.mend = o
			_begin(b, "heal", 0.9)
			return
	if b.trade == "mage" and b.skill_cd <= 0.0 and l < 6.5 and l > 1.6:
		b.skill_cd = 5.5
		_begin(b, "fire", 1.05)
		return
	if l < 1.15:
		if b.cool <= 0.0:
			_begin(b, "kick", 0.6)
			b.cool = 1.0
			return
		_body(b, (b.pos - f.pos).normalized() * b.speed * 0.8, dt)
		return
	var near := _nearest(foes, b.pos, 2.4)
	if near and b.cool > 0.3:
		var away := (b.pos - near.pos).normalized()
		_walk(b, b.pos + away * 1.2 + away.orthogonal() * 0.5, dt, 1.05)
		_turn(b, f.pos, dt * 2.0)
		return
	var r := 7.2 if b.style == "bow" else 5.2
	if l > r or not _sight(b, f):
		_walk(b, f.pos, dt, 1.0)
		return
	if b.cool <= 0.0:
		b.cool = 1.55 if b.style == "bow" else 1.7
		_begin(b, "shoot" if b.style == "bow" else "cast", 1.0 if b.style == "bow" else 0.8)
		return
	_body(b, Vector2.ZERO, dt)


func _sight(a: Body, b: Body) -> bool:
	var n := ceili(a.pos.distance_to(b.pos) / 0.35)
	for i in range(1, n):
		var k := float(i) / n
		if data.walled(a.pos.lerp(b.pos, k), lerpf(a.y, b.y, k) + 0.5):
			return false
	return true


## Приёмы ремёсел: то, чем каждый отличается.
func _skill(b: Body, f: Body, l: float) -> bool:
	if b.skill_cd > 0.0:
		return false
	match b.trade:
		"fisher":
			if l > 1.8 and l < 5.0 and f.mass < 4.0 and _sight(b, f):
				b.skill_cd = 7.0
				_begin(b, "harpoon", 0.8)
				return true
		"smith":
			if _count(foes, b.pos, 1.5) >= 2:
				b.skill_cd = 8.0
				_begin(b, "slam", 1.05)
				return true
		"mercenary", "woodcutter":
			if _count(foes, b.pos, 1.35) >= 2:
				b.skill_cd = 6.0 if b.trade == "mercenary" else 9.0
				_begin(b, "spin", 0.95)
				return true
		"thief":
			if l < 1.7 and l > 0.4 and f.foe != b and f.lying <= 0.0:
				b.skill_cd = 4.0
				_roll(b, (f.pos - b.pos).normalized().rotated(0.55), 1.45)
				b.rage = 0.8
				return true
		"cook":
			if l < 1.0 and f.lying <= 0.0:
				b.skill_cd = 6.0
				_begin(b, "bonk", 0.62)
				return true
		"farmer":
			if l < 1.3 and _count(foes, b.pos, 1.5) >= 2:
				b.skill_cd = 6.0
				_begin(b, "sweep", 0.7)
				return true
		"knight", "militia":
			var n := 0
			if l < 1.4:
				for q in foes:
					if not q.dead and q.foe and q.foe != b and q.pos.distance_to(b.pos) < 3.4 and q.foe.hp < q.foe.max_hp * 0.6:
						q.foe = b
						q.think = 2.5
						n += 1
			if n > 0:
				b.skill_cd = 9.0
				b.guard_t = 1.6
				event.emit("taunt", b.v3(), b)
				_say(b, "angry", "%s вызывает врагов на себя" % b.hero.name)
				return true
	return false


# ---------- действия ----------
func _begin(b: Body, what: String, len: float) -> void:
	b.act = what
	b.act_t = 0.0
	b.act_len = len
	b.struck = false
	b.side = 0.0


func _roll(b: Body, to: Vector2, k := 1.0) -> void:
	_begin(b, "roll", 0.46)
	b.run = to.normalized() * 3.6 * k
	b.breath -= 0.22
	event.emit("roll", b.v3(), b)


func _act(b: Body, dt: float) -> void:
	b.act_t += dt
	var k := b.act_t / b.act_len
	match b.act:
		"roll":
			_body(b, b.run * (1.0 - k * 0.6), dt)
		"mend":
			if b.mend == null or not b.mend.down or b.mend.dead or b.pos.distance_to(b.mend.pos) > 1.0:
				b.act = ""
				return
			b.mend.bleed += dt  # пока перевязывают, кровь не уходит
			_turn(b, b.mend.pos, dt)
			_body(b, Vector2.ZERO, dt)
			if k >= 1.0:
				_raise(b, b.mend)
		"parry", "hurt", "cheer":
			_body(b, Vector2.ZERO, dt)
		_:
			var m: Array = MOVES.get(_clip_move(b.act), [1.0, 0.5, 0.0, 1.0, 0.0, 0.0, 1, 0.5])
			var at: float = m[1]
			if k < at:
				if b.foe and not b.foe.dead:
					_turn(b, b.foe.pos, dt)
				var gap := 9.0 if b.foe == null else b.foe.pos.distance_to(b.pos) - b.foe.radius - b.radius
				var go := b.dir() * (float(m[2]) / (b.act_len * at)) if k > at * 0.45 and gap > 0.12 and b.style != "bow" else Vector2.ZERO
				_body(b, go, dt)
			else:
				_body(b, Vector2.ZERO, dt)
			if not b.struck and k >= at:
				b.struck = true
				_land_blow(b, m)
	if b.act_t >= b.act_len:
		b.act = ""
		b.think = minf(b.think, 0.05)


static func _clip_move(a: String) -> String:
	return {"bonk": "left", "sweep": "slash"}.get(a, a)


## Какой клип показывать.
static func clip_of(b: Body) -> String:
	return {"bonk": "left", "sweep": "slash", "slam": "chop", "harpoon": "thrust", "fire": "cast", "heal": "cast", "roll": "", "mend": ""}.get(b.act, b.act)


func _land_blow(b: Body, m: Array) -> void:
	match b.act:
		"shoot":
			_shoot(b, "arrow", 15.0, b.dmg)
			return
		"cast":
			_shoot(b, "spark", 8.0, b.dmg * (0.55 if b.trade == "mage" else 1.0))
			return
		"fire":
			_shoot(b, "fire", 6.5, b.dmg)
			return
		"harpoon":
			_shoot(b, "harpoon", 13.0, b.dmg)
			return
		"heal":
			if b.mend and b.mend.up():
				var o := b.mend
				o.hp = minf(o.max_hp, o.hp + 26.0 + 4.0 * int(b.hero.level))
				o.fear = maxf(0.0, o.fear - 0.4)
				event.emit("heal", o.v3(), o)
				_bond(b, o, 0)
			b.mend = null
			return
	var foe_list := foes if b.team == 0 else heroes
	var most: int = m[6]
	var arc: float = m[7]
	var push: float = m[4]
	var lift: float = m[5]
	var mult: float = m[3]
	var r := b.reach
	if b.act == "bonk":
		mult = 1.0
		push = 2.0
	elif b.act == "sweep":
		most = 9
		arc = 1.7
		push = 5.0
		lift = 1.5
	elif b.act == "slam":
		r = 1.5
		event.emit("slam", b.v3(), b)
	elif b.act == "spin":
		event.emit("spin", b.v3(), b)
	if b.team == 1:
		most = 3 if b.cls == "e_brute" else 1
		push *= 1.6 if b.cls == "e_brute" else 0.8
		lift = 2.2 if b.cls == "e_brute" else lift * 0.4
	var hits := 0
	var list := foe_list.filter(func(o: Body) -> bool: return not o.dead and not o.aboard and absf(o.y - b.y) < 0.7 and o.pos.distance_to(b.pos) < r + o.radius + 0.22)
	list.sort_custom(func(p: Body, q: Body) -> bool: return (p == b.foe) or q != b.foe and p.pos.distance_squared_to(b.pos) < q.pos.distance_squared_to(b.pos))
	for o: Body in list:
		if hits >= most:
			break
		var to := o.pos - b.pos
		if absf(angle_difference(b.face, atan2(to.x, to.y))) > arc:
			continue
		if o.down and o != b.foe:
			continue
		hits += 1
		var pow := b.dmg * mult * rng.randf_range(0.85, 1.15) * (1.3 if b.rage > 0.0 else 1.0)
		var behind := absf(angle_difference(b.face, o.face)) < 1.0
		if b.trade == "thief" and behind:
			pow *= 2.1
			event.emit("back", o.v3(), b)
		_hit(b, o, pow, to.normalized() * push, lift, b.act)
	if hits == 0:
		event.emit("miss", b.v3(0.35), b)
	elif hits >= 3 and b.team == 0:
		event.emit("many", b.v3(), b)


## Удар дошёл. Живой и готовый противник может отбить его или уйти перекатом.
func _hit(a: Body, o: Body, pow: float, push: Vector2, lift: float, kind: String) -> void:
	if o.act == "roll":
		event.emit("miss", o.v3(0.3), a)
		return
	var front := a == null or absf(angle_difference(o.face, atan2(a.pos.x - o.pos.x, a.pos.y - o.pos.y))) < 1.35
	if a and front and not o.down and o.lying <= 0.0 and o.stun <= 0.0 and o.guard_t > 0.0:
		# сталь о сталь: удар отбит, нападавший теряет равновесие
		o.breath -= 0.12
		o.push += push * 0.35 / o.mass
		event.emit("clash", (o.v3(0.42) + a.v3(0.42)) * 0.5, o)
		if a.mass < 5.0:
			a.stun = 0.55
			a.act = ""
			a.push -= push.normalized() * 1.6 / a.mass
		if o.team == 0 and o.act == "parry":
			o.act = ""
			o.cool = 0.0
			o.foe = a
			o.chain = 2 if o.style in ["great", "shield"] else o.chain  # ответ сразу, самым сильным ударом
		return
	if kind == "bonk" and o.mass < 5.0:
		o.stun = 2.2
		event.emit("bonk", o.v3(0.6), a)
	if o.team == 0:
		pow *= 0.8 if o.trade == "knight" else 1.0
	o.flash = 1.0
	o.jolt = push * 0.12
	o.jolt_t = 0.0
	var at := o.v3(0.35)
	event.emit("hit", at, [a, o, pow > o.max_hp * 0.3 or lift > 1.0])
	_wound(o, a, pow, a.cls if a else "")
	var k := 1.0 / maxf(0.6, o.mass)
	o.push += push * k * (1.6 if o.dead else 1.0)
	if o.mass < 4.0 and (lift * k > 1.0 or o.dead and push.length() > 2.0):
		o.air = true
		o.vy = maxf(o.vy, (lift if lift > 0.0 else 1.6) * minf(k, 1.2) + (0.8 if o.dead else 0.0))
		if not o.dead and not o.down:
			o.lying = 0.75
			o.act = ""
	elif not o.dead and not o.down and o.mass < 4.0 and pow > o.max_hp * 0.12:
		if o.act == "" or o.act_t < o.act_len * 0.3 and rng.randf() < 0.5:
			o.act = ""
			o.stun = maxf(o.stun, 0.22)
	if a and a.team == 1 and o.team == 0 and not o.down and not o.dead and o.foe == null and o.ordered != "go":
		o.foe = a


func _wound(o: Body, a: Body, pow: float, by: String) -> void:
	if o.dead or o.aboard:
		return
	if o.down:
		o.bleed -= pow * 0.25
		o.last_foe = by
		if o.bleed <= 0.0:
			_die(o)
		return
	o.hp -= pow
	if o.team == 0:
		o.hurt_sum += pow
		if o.temper == "hot" and o.hp < o.max_hp * 0.6 and o.rage <= 0.0 and rng.randf() < 0.3:
			o.rage = 6.0
			_say(o, "angry", "%s в ярости" % o.hero.name)
	if o.hp > 0.0:
		return
	if o.team == 1:
		o.dead = true
		o.act = ""
		o.way = rng.randi() % 4
		kills += 1
		if a and a.team == 0:
			a.kills += 1
			a.fear = maxf(0.0, a.fear - 0.15)
		event.emit("kill", o.v3(), [a, o])
		return
	# свой падает: ещё жив, но истекает кровью
	o.hp = 0.0
	o.down = true
	o.falls += 1
	o.bleed = BLEED / (1.0 + 0.6 * (o.falls - 1))
	o.act = ""
	o.stun = 0.0
	o.lying = 0.0
	o.foe = null
	o.ordered = ""
	o.last_foe = by
	if o.carried:
		_drop(o)
		o.mend = null
	event.emit("down", o.v3(), o)
	_say(o, "pain", "%s падает. Ещё можно вытащить" % o.hero.name)
	for h in heroes:
		if h.up():
			h.think = minf(h.think, 0.3)
			h.fear += {"careful": 0.5, "greedy": 0.5, "kind": 0.15, "calm": 0.1, "loner": 0.35, "joker": 0.3}.get(h.temper, 0.0) as float * (0.5 if _joker(h) else 1.0)


func _joker(h: Body) -> bool:
	return heroes.any(func(o: Body) -> bool: return o.temper == "joker" and o.up() and o != h and o.pos.distance_to(h.pos) < 5.0)


func _bleed(b: Body, dt: float) -> void:
	if b.carrier:
		var c := b.carrier
		if c.dead or c.down:
			b.carrier = null
		else:
			b.pos = c.pos
			b.y = c.y
			b.bleed -= dt * 0.5
			b.face = c.face
	else:
		b.bleed -= dt
		_body(b, Vector2.ZERO, dt)
	if b.bleed <= 0.0:
		_die(b)


func _die(b: Body) -> void:
	if b.dead:
		return
	b.dead = true
	b.down = true
	b.dead_t = 0.0
	if b.carrier:
		b.carrier.carried = null
		b.carrier.think = 0.0
		b.pos = data.nearest_stand(b.pos, b.y)
		b.carrier = null
	event.emit("death", b.v3(), b)
	for h in heroes:
		if h.up():
			var bond: int = h.hero.bonds.get(str(b.hero.id), 0)
			h.fear += 0.35 if h.temper in ["careful", "greedy", "loner"] else 0.15
			if h.temper in ["hot", "brave"] or bond >= 4:
				h.rage = 10.0
	var near := _nearest(heroes.filter(func(h: Body) -> bool: return h.up()), b.pos, 14.0)
	if near:
		_say(near, "sad", "%s видит, как умирает %s" % [near.hero.name, b.hero.name])


func _raise(b: Body, o: Body) -> void:
	o.down = false
	o.hp = o.max_hp * (0.5 if b.trade == "healer" else 0.3)
	o.fear = 0.0
	o.lying = 0.5
	o.think = 0.8
	b.saves += 1
	b.mend = null
	b.plan = "idle"
	_bond(b, o, 3)
	event.emit("raise", o.v3(), o)
	_say(o, "joy", "%s снова на ногах. Помог%s %s" % [o.hero.name, "ла" if b.hero.fem else "", b.hero.name])


func _bond(a: Body, b: Body, n: int) -> void:
	if a == b or n == 0:
		return
	for p: Array in [[a, b], [b, a]]:
		var k := str(p[1].hero.id)
		p[0].hero.bonds[k] = clampi(int(p[0].hero.bonds.get(k, 0)) + n, -5, 10)


# ---------- враги ----------
func _foe_mind(b: Body) -> void:
	var best: Body = null
	var best_v := -INF
	for h in heroes:
		if h.dead or h.aboard or h.carrier or h.board > 0.0:
			continue
		var d := h.pos.distance_to(b.pos)
		var v := -d + (1.0 if h == b.foe else 0.0)
		if h.down:
			# лежачего добивают, только если рядом никто не держит оборону
			if _count(heroes.filter(func(q: Body) -> bool: return q.up()), h.pos, 2.2) > 0:
				continue
			v -= 4.0
		if h.carried:
			v += 1.5
		if b.cls == "e_runner" and h.trade in ["healer", "hunter", "mage"]:
			v += 3.5
		v -= 0.55 * _on(h, b)
		if v > best_v:
			best_v = v
			best = h
	b.foe = best


func _on(h: Body, but: Body) -> int:
	var n := 0
	for f in foes:
		if f != but and not f.dead and f.foe == h:
			n += 1
	return n


func _foe_do(b: Body, dt: float) -> void:
	var h := b.foe
	if h == null or h.dead or h.aboard:
		_body(b, Vector2.ZERO, dt)
		return
	var d := h.pos - b.pos
	var l := d.length()
	_turn(b, h.pos, dt)
	if b.cls == "e_bow":
		if l < 6.0 and l > 1.4 and _sight(b, h):
			if b.cool <= 0.0:
				b.cool = 2.6 + rng.randf()
				_begin(b, "shoot", 1.0)
			elif l < 3.0:
				_body(b, -d.normalized() * b.speed * 0.6, dt)
			else:
				_body(b, Vector2.ZERO, dt)
			return
		if l > 1.4:
			_walk(b, h.pos, dt, 1.0)
			return
	var need := b.reach + 0.2
	if l > 2.6:
		_walk(b, h.pos + Vector2.from_angle(b.spot) * 0.7, dt, 1.12)
		return
	# бьют не больше двоих сразу, остальные ходят кругом и ждут
	var busy := 0
	for f in foes:
		if f != b and not f.dead and f.foe == h and f.turn_t > 0.0:
			busy += 1
	if b.turn_t <= 0.0 and b.cool <= 0.0 and busy < CROWD:
		b.turn_t = 2.4
	if b.turn_t > 0.0 or h.down:
		if l < need and b.cool <= 0.0:
			var brute := b.cls == "e_brute"
			var n := "chop" if brute or rng.randf() < 0.2 else ["slash", "thrust", "back"][rng.randi() % 3] as String
			_begin(b, n, 1.35 if brute else 0.72 if b.cls == "e_runner" else 0.95)
			b.cool = b.act_len + rng.randf_range(0.35, 1.1)
			b.turn_t = b.act_len
			_warn(b, h)
			return
		_walk(b, h.pos, dt, 1.05)
		return
	var ring := 1.55 + 0.12 * (b.id % 4)
	var turn := 1.0 if b.id % 2 == 0 else -1.0
	var v := d.normalized() * clampf(l - ring, -0.8, 0.8) * 1.4 + d.orthogonal().normalized() * turn * 0.5
	_body(b, v * b.speed * 0.6, dt)


## Герой видит замах и отвечает: щит и клинок отбивают, лёгкие перекатываются.
func _warn(b: Body, h: Body) -> void:
	if h.team != 0 or not h.up() or not h.ready() and h.act not in ["slash", "back", "left"] or h.carried or h.act_t > h.act_len * 0.3 and h.act != "":
		return
	var see := absf(angle_difference(h.face, atan2(b.pos.x - h.pos.x, b.pos.y - h.pos.y))) < 1.5
	var skill := 0.48 + 0.05 * int(h.hero.level) + 0.05 * int(h.hero.stars) + {"calm": 0.14, "careful": 0.1, "hot": -0.12}.get(h.temper, 0.0) as float
	skill *= 0.45 if not see else 1.0
	skill *= clampf(h.breath * 1.4, 0.15, 1.0) * (0.75 if h.falls > 0 else 1.0)
	if rng.randf() > skill:
		return
	var heavy := b.cls == "e_brute"
	if h.trade in DODGERS or heavy or h.style == "dual":
		var away := (h.pos - b.pos).normalized()
		var side := away.orthogonal() * (1.0 if rng.randf() < 0.5 else -1.0)
		var to := side + away * 0.35
		if is_nan(data.step(h.pos + to.normalized() * 0.9, h.y)):
			to = -side + away * 0.35
		h.act = "wait"
		_begin(h, "roll", 0.46)
		h.act_t = -(b.act_len * 0.46 - 0.24)  # ждёт до последнего мига
		h.run = to.normalized() * 3.4
		h.breath -= 0.2
	else:
		_begin(h, "parry", b.act_len * 0.46 + 0.28)
		h.guard_t = h.act_len
		_turn(h, b.pos, 1.0)
		h.foe = b


# ---------- снаряды ----------
func _shoot(b: Body, kind: String, v: float, pow: float) -> void:
	var f := b.foe
	if f == null:
		return
	var from := b.v3(0.42) + Vector3(b.dir().x, 0, b.dir().y) * 0.3
	var lead := f.run * clampf(from.distance_to(f.v3()) / v, 0.0, 0.8) * 0.7
	var to := f.v3(0.32) + Vector3(lead.x, 0, lead.y)
	var miss := 0.12 if b.team == 0 else 0.5
	to += Vector3(rng.randf_range(-miss, miss), 0, rng.randf_range(-miss, miss))
	var t := maxf(0.08, from.distance_to(to) / v)
	var g := 5.0 if kind in ["arrow", "fire"] else 1.5
	shots.append({"kind": kind, "p": from, "v": (to - from) / t + Vector3(0, g * t * 0.5, 0), "g": g, "team": b.team, "by": b, "dmg": pow * rng.randf_range(0.9, 1.15), "t": 0.0})
	event.emit("shot_" + kind, from, b)


func _fly(dt: float) -> void:
	for i in range(shots.size() - 1, -1, -1):
		var s := shots[i]
		s.t += dt
		s.v.y -= s.g * dt
		var was: Vector3 = s.p
		s.p += s.v * dt
		var p2 := Vector2(s.p.x, s.p.z)
		var hit: Body = null
		for o: Body in (foes if s.team == 0 else heroes):
			if o.dead or o.aboard or o.down or o.act == "roll":
				continue
			if o.pos.distance_to(p2) < o.radius + 0.14 and s.p.y > o.y - 0.1 and s.p.y < o.y + 0.75 * o.size:
				hit = o
				break
		var ground := data.floor_at(p2, was.y)
		var over: bool = s.p.y < ground or s.p.y < 0.0 or data.walled(p2, s.p.y) or s.t > 4.0
		if hit == null and not over:
			continue
		shots.remove_at(i)
		var by: Body = s.by
		var to := Vector2(s.v.x, s.v.z).normalized()
		if s.kind == "fire":
			event.emit("blast", s.p, by)
			pyres.append({"pos": Vector3(s.p.x, maxf(ground, 0.0), s.p.z), "t": 3.0})
			for o in foes:
				var l := o.pos.distance_to(p2)
				if not o.dead and l < 1.45 and absf(o.y - s.p.y) < 1.2:
					_hit(by, o, s.dmg * (1.0 - l * 0.35), (o.pos - p2).normalized() * 3.6, 2.6, "fire")
					o.burn = 2.0
		elif hit:
			if hit.style == "shield" and hit.team == 1 and hit.cls == "e_shield" and s.kind == "arrow" and rng.randf() < 0.6:
				event.emit("block", s.p, hit)
				continue
			if hit.team == 0 and hit.style == "shield" and hit.ready() and rng.randf() < 0.55:
				event.emit("block", s.p, hit)
				continue
			_hit(null if by.dead else by, hit, s.dmg, to * 0.9, 0.0, s.kind)
			if s.kind == "harpoon" and not hit.dead:
				hit.push = (by.pos - hit.pos) * 3.4
				hit.stun = 1.1
				hit.act = ""
				by.foe = hit
				event.emit("pull", hit.v3(), by)
		else:
			event.emit("stuck", s.p, s)


# ---------- движение ----------
func _turn(b: Body, p: Vector2, dt: float) -> void:
	var d := p - b.pos
	if d.length_squared() > 0.0004:
		b.face = lerp_angle(b.face, atan2(d.x, d.y), 1.0 - exp(-dt * 11.0))


func _walk(b: Body, to: Vector2, dt: float, k: float) -> void:
	b.path_t -= dt
	if b.path_to == Vector2.INF or b.path_to.distance_to(to) > 0.8 or b.path_t <= 0.0:
		b.path_to = to
		b.path_t = 0.7 + rng.randf() * 0.3
		b.path = _route(b, to)
	while b.path.size() > 1 and b.pos.distance_to(b.path[0]) < 0.35:
		b.path.pop_front()
	var next: Vector2 = b.path[0] if not b.path.is_empty() else to
	if b.path.size() <= 1:
		next = to
	var d := next - b.pos
	var fast := b.speed * k * (0.72 if b.falls > 0 else 1.0) * (0.6 if b.slow > 0.0 else 1.0)
	var v := d.normalized() * minf(fast, d.length() * 6.0)
	if d.length() > 0.05 and (b.foe == null or b.foe.pos.distance_to(b.pos) > 1.8 or b.plan in ["flee", "carry", "save", "go"]):
		_turn(b, next, dt)
	if b.skirt > 0.0:
		b.skirt -= dt
		v = v.rotated(1.25 * b.skirt_s)
	var was := b.pos
	_body(b, v, dt)
	# упёрся: обходит то с одной, то с другой стороны
	b.stall = b.stall + dt if b.pos.distance_to(was) < v.length() * dt * 0.25 and v.length() > 0.4 else maxf(0.0, b.stall - dt * 2.0)
	if b.stall > 0.25:
		b.stall = 0.0
		b.skirt = 0.45
		b.skirt_s = -b.skirt_s
		b.path_t = 0.0


func _route(b: Body, to: Vector2) -> Array[Vector2]:
	if data.clear_line(b.pos, b.y, to):
		return [to]
	var goal := data.cell_at(to)
	var cells := data.find_path(data.cell_at(b.pos), {goal: true})
	var pts: Array[Vector2] = []
	for i in range(1, cells.size()):
		pts.append_array(data.link_between(cells[i - 1], cells[i]))
		var c := data.cell_center(cells[i])
		pts.append(data.nearest_stand(c, data.height_at(c)))
	pts.append(to)
	# срезаем углы: идём сразу к самой дальней видимой точке
	while pts.size() > 1 and data.clear_line(b.pos, b.y, pts[1]):
		pts.pop_front()
	return pts


## Двигает тело с учётом толчка, полёта, стен и обрывов.
func _body(b: Body, v: Vector2, dt: float) -> void:
	b.run = v if b.act != "roll" else b.run
	var all := v + b.push
	b.push *= exp(-dt * (1.6 if b.air else 6.5))
	if b.push.length_squared() < 0.0025:
		b.push = Vector2.ZERO
	if b.air:
		b.vy -= 9.0 * dt
		b.y += b.vy * dt
		var np := b.pos + all * dt
		var fl := data.floor_at(np, b.y + 0.2)
		if fl <= b.y + 0.25 and not data.near_wall(np):
			b.pos = np
		else:
			b.push *= 0.3
		var g := data.floor_at(b.pos, b.y + 0.2)
		if g < -0.2 and b.team == 0:   # своих волна выносит обратно на берег
			b.pos = data.nearest_stand(b.pos, 0.4)
			g = data.floor_at(b.pos, 0.6)
		if b.y <= g and b.vy <= 0.0:
			b.y = g
			b.air = false
			if b.vy < -5.0 and not b.dead:
				_wound(b, null, (-b.vy - 4.0) * 9.0, "обрыв")
			if b.lying > 0.0 or b.dead:
				event.emit("land", b.v3(), b)
			b.vy = 0.0
			b.push *= 0.45
		return
	if all.length_squared() > 0.00001:
		var p := data.push_out(b.pos + all * dt, b.radius * 0.8)
		var h := data.step(p, b.y)
		if is_nan(h):
			# скользит вдоль стены
			for q: Vector2 in [Vector2(p.x, b.pos.y), Vector2(b.pos.x, p.y)]:
				h = data.step(q, b.y)
				if not is_nan(h):
					p = q
					break
		if not is_nan(h):
			b.pos = p
			b.y = move_toward(b.y, h, dt * 3.0)
		elif b.push.length() > 2.5 and data.floor_at(b.pos + b.push.normalized() * 0.5, b.y) < b.y - 0.5:
			b.air = true   # столкнули с обрыва
			b.lying = maxf(b.lying, 0.8)
			b.pos += b.push.normalized() * 0.35
			b.vy = 0.6
	var s := v.length()
	b.amp = lerpf(b.amp, clampf(s / 2.1, 0.0, 1.1) if b.act != "roll" else 0.0, 1.0 - exp(-dt * 12.0))
	b.walk += dt * (3.2 + s * 3.9) if s > 0.05 else 0.0
	if s > 0.1:
		b.side = clampf(v.normalized().dot(Vector2(cos(b.face), -sin(b.face))), -1.0, 1.0)


func _apart() -> void:
	var all: Array[Body] = []
	for b in heroes:
		if b.up() and b.board <= 0.0:
			all.append(b)
	for b in foes:
		if not b.dead:
			all.append(b)
	for i in all.size():
		var a := all[i]
		for j in range(i + 1, all.size()):
			var b := all[j]
			var d := b.pos - a.pos
			var need := (a.radius + b.radius) * 1.15
			var l2 := d.length_squared()
			if l2 >= need * need or absf(a.y - b.y) > 0.6 or a.act == "roll" or b.act == "roll":
				continue
			var l := sqrt(l2)
			var n := d / l if l > 0.01 else Vector2.from_angle(a.id)
			var w := b.mass / (a.mass + b.mass)
			for q: Array in [[a, -n * (need - l) * w * 0.5], [b, n * (need - l) * (1.0 - w) * 0.5]]:
				var p := data.push_out((q[0] as Body).pos + (q[1] as Vector2), 0.15)
				if not is_nan(data.step(p, (q[0] as Body).y)):
					q[0].pos = p


func _nearest(list: Array[Body], p: Vector2, r: float) -> Body:
	var best: Body = null
	for b in list:
		if b.dead or b.aboard or b.y < -0.3 or b.down and b.team == 0:
			continue
		var d := b.pos.distance_to(p)
		if d < r:
			r = d
			best = b
	return best


func _count(list: Array[Body], p: Vector2, r: float) -> int:
	var n := 0
	for b in list:
		if not b.dead and not b.aboard and not b.down and b.pos.distance_squared_to(p) < r * r:
			n += 1
	return n


func _facing(b: Body, f: Body) -> bool:
	if b.goal == Vector2.INF:
		return true
	return (f.pos - b.pos).normalized().dot((b.goal - b.pos).normalized()) > 0.2 or f.pos.distance_to(b.pos) < 0.6
