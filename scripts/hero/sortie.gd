class_name Sortie
extends RefCounted
## Вылазка: пятеро с именами против отрядов врага. Правила боя и решения бойцов. Работает без окна.
## Решения героев считает Mind. Голос только подаёт знаки: послушать или нет, каждый решает сам.

signal event(kind: String, at: Vector3, who: Variant)   ## удары, падения, приёмы: для звука и брызг
signal said(who: Body, mood: String, gist: String)       ## разговоры: слова непонятны, виден только смысл

const BLEED := 34.0           ## столько секунд живёт тяжелораненый без перевязки
const CROWD := 2              ## сколько врагов бьют одного героя одновременно, остальные кружат
const SEE := 9.0
## Удары: клип, длительность, доля попадания, рывок вперёд, урон, толчок, подброс, скольких задевает, половина угла
const MOVES := {
	"slash": [0.62, 0.42, 0.28, 1.0, 1.7, 0.0, 2, 1.1], "back": [0.56, 0.42, 0.2, 0.9, 1.6, 0.0, 2, 1.1], "chop": [0.86, 0.46, 0.35, 1.7, 3.4, 1.6, 1, 0.7],
	"thrust": [0.62, 0.42, 0.42, 1.15, 3.0, 0.0, 2, 0.45], "left": [0.52, 0.42, 0.3, 0.8, 2.6, 0.0, 1, 0.8], "kick": [0.6, 0.42, 0.2, 0.45, 5.2, 1.4, 1, 0.7],
	"shove": [0.55, 0.4, 0.3, 0.3, 6.0, 0.0, 1, 0.8], "trip": [0.62, 0.42, 0.2, 0.35, 1.4, 1.7, 1, 0.7], "head": [0.52, 0.42, 0.3, 0.6, 2.4, 0.0, 1, 0.7],
	"stomp": [0.66, 0.46, 0.1, 1.5, 0.5, 0.0, 1, 1.0], "tackle": [0.75, 0.5, 1.7, 0.7, 5.0, 1.9, 1, 0.8], "toss": [0.9, 0.52, 0.1, 0.8, 5.0, 3.0, 1, 1.0],
	"leap": [0.85, 0.55, 1.9, 1.7, 3.4, 1.5, 1, 0.8], "flail": [0.74, 0.42, 0.35, 0.85, 2.2, 0.0, 2, 1.5],
	"spin": [0.95, 0.5, 0.2, 1.15, 4.2, 2.4, 9, 3.2], "slam": [1.05, 0.46, 0.2, 1.3, 4.4, 3.0, 9, 3.2],
}
const COMBO := {
	"spear": ["thrust", "thrust", "kick", "thrust", "slash"], "dual": ["slash", "left", "back", "left", "kick"], "great": ["slash", "back", "chop"],
	"shield": ["slash", "back", "left", "chop"], "staff": ["slash", "kick"], "bow": ["kick", "slash"],
}
static var FOE_HP := 10.0           ## во столько раз враг живучее, чем в больших битвах
static var FOE_DMG := 7.0

var data: IslandData
var rng := RandomNumberGenerator.new()
var time := 0.0
var heroes: Array[Body] = []
var foes: Array[Body] = []
var shots: Array[Dictionary] = []   ## стрелы, гарпуны, огонь
var pyres: Array[Dictionary] = []   ## горящая земля
var isle: Dictionary = {}     ## описание места из isles.json: волны, лодка, берега
var waves: Array = []
var wave := 0
var result := 0               ## 0 идёт, 1 кто-то уплыл, -1 никто
var camp := Vector2.ZERO
var pier := Vector2.ZERO
var pier_end := Vector2.ZERO
var boat_t := 0.0
var boat_in := false
var boat_left := 0.0
var leaving := false
var zones: Array[Dictionary] = []   ## опасные места от Голоса: {pos, r, t, who: кто поверил}
var signs: Array[Dictionary] = []   ## стрелки с неба: {pos, t, kind}
var deeds: Array[Dictionary] = []   ## важное за вылазку: {t, kind, who, whom}, номера людей
var ease_ := 1.0              ## множитель силы врага
var level := 1                ## опасность места: от неё умение и хитрость врага
var _party := 0
static var trails: Trails       ## дороги острова, одни на все вылазки
var kills := 0
var steps := 0                ## прожитых шагов: по ним повторяются знаки
var start: Dictionary = {}    ## с чего началась вылазка, для повтора
var tape: Array = []          ## знаки игрока: [шаг, вид, номера людей, место, о ком]
var _id := 0
var _calm := 0.0
var _spoke := -3.0
var _notes: Dictionary = {}


func setup(d: IslandData, team: Array, seed_value: int, hard := 1.0, place := "shore_01", lvl := 1) -> void:
	data = d
	level = lvl
	start = {"seed": seed_value, "team": team.duplicate(true), "hard": hard, "place": place, "level": lvl, "rules": HeroRules.now.duplicate(true)}
	if data._nav.is_empty():
		data.bake_nav()
	rng.seed = seed_value
	ease_ = hard
	isle = Content.isles[place]
	waves = isle.waves
	if not HeroRules.now.them.is_empty():   # «Мастерская»: в каждой высадке те, кого выбрал игрок
		var list: Array = []
		for c: String in HeroRules.now.them:
			for n in int(HeroRules.now.them[c]):
				list.append(c)
		waves = waves.map(func(w: Array) -> Array: return [w[0], w[1], list])
	camp = Content.v2(isle.camp)
	pier = Content.v2(isle.pier)
	pier_end = Content.v2(isle.pier_end)
	boat_t = isle.boat_at
	var i := 0
	for h: Dictionary in team:
		var b := Body.new()
		_id += 1
		b.id = _id
		b.hero = h.duplicate(true)   # расчёт не трогает сохранённого человека, итог запишет HeroStore
		b.trade = h.trade
		b.soul = Content.soul(h)
		var m: Dictionary = h.get("mind", {}).get("m", {})
		b.trust = HeroRules.trust(m.get("trust", 0.5))
		b.awe = m.get("fear", 0.1)
		if h.get("weak", "") == "":
			b.hero.weak = "none"
		var t: Dictionary = Content.trades[h.trade]
		b.style = t.style
		var k: float = 1.0 + 0.09 * (int(h.level) - 1) + 0.3 * (float(h.gift) - 0.45)
		b.max_hp = t.hp * k
		b.hp = b.max_hp * float(h.get("health", 1.0))
		b.dmg = t.dmg * k
		b.craft = HeroRules.craft(clampf(float(t.craft) + 0.055 * (int(h.level) - 1) + 0.15 * float(h.gift), 0.05, 1.0))
		b.nerve = 1.0
		b.fear = 0.0 if b.soul.steady > 0.5 else 0.3 * (1.0 - b.craft) * HeroRules.k("fear")   # новичку страшно ещё до боя
		b.speed = t.speed
		b.reach = {"spear": 1.15, "great": 0.95, "dual": 0.72, "shield": 0.8, "staff": 0.85, "bow": 0.7}[b.style]
		b.mass = t.mass
		var a := i * TAU / maxi(team.size(), 1) + 0.6
		b.pos = data.nearest_stand(camp + Vector2.from_angle(a) * 1.35, 0.5)
		b.y = data.floor_at(b.pos, 1.0)
		b.face = atan2(camp.x - b.pos.x, camp.y - b.pos.y)
		b.think = rng.randf() * 0.3
		b.skill_cd = 2.0
		b.show_t = rng.randf() * 5.0
		heroes.append(b)
		i += 1


# ---------- знаки Голоса ----------
## Голос подаёт знак. Каждый решает сам. Возвращает, кто послушал.
func sign_to(list: Array, kind: String, at := Vector2.INF, who: Body = null) -> Array[Body]:
	_tape(kind, list, at, who)
	var yes: Array[Body] = []
	var asked: Array = list.filter(func(b: Body) -> bool: return b.up() and b.board <= 0.0 and b != who)
	if asked.is_empty():
		return yes
	signs.append({"pos": who.pos if who else pier if kind == "boat" else at, "t": 3.5, "kind": kind})
	if kind == "danger":
		return _warned(asked, at)
	for b: Body in asked:
		var h := Mind.heed(self, b, kind, at, who)
		b.agreed = rng.randf() < h.p
		b.last_sign = kind
		b.sign_t = time
		if not b.agreed:
			b.no_t = 4.0
			b.ordered = ""
			Mind.reveal(self, b, h.trait)
			_say(b, "refuse", "%s не слушает: %s" % [b.hero.name, h.no])
			deed("refused", b)
			event.emit("refuse", b.v3(), b)
			continue
		yes.append(b)
	var n := 0
	for b in yes:
		b.no_t = 0.0
		b.own_will = false
		b.think = 0.0
		_break(b)
		match kind:
			"go":
				var o := Vector2.ZERO if yes.size() == 1 else Vector2.from_angle(n * TAU / yes.size()) * 0.75
				b.order_at = data.nearest_stand(at + o, data.height_at(at) + 0.1)
				b.order_foe = null
				b.hold_t = 22.0
				b.path_to = Vector2.INF
				b.foe = null
			"kill", "save":
				b.order_foe = who
			"boat":
				b.hold_t = INF
		b.ordered = kind
		n += 1
	return yes


## «Там опасно»: это весть, а не забор. Каждый понимает её по-своему, см. Mind.wary.
func _warned(asked: Array, at: Vector2) -> Array[Body]:
	var z := {"pos": at, "r": 2.6, "t": 40.0, "who": [], "how": {}, "told": {}, "proven": false}
	var yes: Array[Body] = []
	for b: Body in asked:
		var w := Mind.wary(self, b, at)
		z.how[b.id] = w[0]
		b.last_sign = "danger"
		b.sign_t = time
		b.agreed = w[0] != "deaf"
		b.think = 0.0
		Mind.reveal(self, b, w[2])
		_say(b, {"deaf": "refuse", "bold": "angry", "shun": "alarm"}.get(w[0], "alarm"), w[1])
		if b.agreed:
			yes.append(b)
			z.who.append(b.id)
	zones.append(z)
	return yes


## Место, о котором предупредил Голос и которого этот человек сторонится.
func shunned(b: Body, p: Vector2, extra := 0.0) -> Dictionary:
	if b.team == 0:
		for z in zones:
			if z.how.get(b.id, "") in ["shun", "watch"] and p.distance_to(z.pos) < z.r + extra:
				return z
	return {}


## Сбылось ли предупреждение: враг вышел оттуда, куда показывал Голос.
func _proof(z: Dictionary) -> void:
	if z.proven or not foes.any(func(f: Body) -> bool: return not f.dead and f.pos.distance_to(z.pos) < z.r + 1.0):
		return
	z.proven = true
	var said_ := false
	for b in heroes:
		if b.up() and z.how.has(b.id):
			b.trust_d += 0.04 if z.how[b.id] != "deaf" else 0.06
			b.trust = minf(1.0, b.trust + 0.04)
			if not said_:
				said_ = true
				_say(b, "alarm", "%s: Голос был прав, враг здесь" % b.hero.name)


func order_free(list: Array) -> void:
	_tape("free", list)
	for b: Body in list:
		b.ordered = ""
		b.think = 0.0


## Игрок бросил всех на берегу.
func abandon() -> void:
	_tape("abandon", [])
	for b in heroes:
		b.aboard = false
		if not b.dead:
			b.dead = true
			b.last_foe = "остался на берегу"
	result = -1


func _tape(kind: String, list: Array, at := Vector2.INF, who: Body = null) -> void:
	tape.append([steps, kind, list.map(func(b: Body) -> int: return b.id), at, who.id if who else -1])


## Повторяет знак с записи.
func again(t: Array) -> void:
	var list: Array = heroes.filter(func(b: Body) -> bool: return b.id in t[2])
	match t[1]:
		"free": order_free(list)
		"off": cast_off()
		"abandon": abandon()
		_:
			var who: Body = null
			for b: Body in heroes + foes:
				if b.id == int(t[4]):
					who = b
			sign_to(list, t[1], t[3], who)


## Важное событие для летописи и вечера в лагере.
func deed(kind: String, a: Body, b: Body = null) -> void:
	for d in deeds:
		if d.kind == kind and d.who == a.hero.id and d.whom == (b.hero.id if b else 0) and kind in ["fled", "refused"]:
			return
	deeds.append({"t": time, "kind": kind, "who": a.hero.id, "whom": b.hero.id if b else 0})


## Рядом с весельчаком и вожаком страх вдвое меньше.
func comfort(h: Body) -> float:
	return HeroRules.k("fear") * (0.5 if heroes.any(func(o: Body) -> bool: return (o.soul.cheer > 0.5 or o.soul.rally > 0.5) and o.up() and o != h and o.pos.distance_to(h.pos) < 5.0) else 1.0)


## Знак прерывает перевязку и ожидание, но не удар на середине.
func _break(b: Body) -> void:
	if b.act == "mend":
		b.act = ""
		b.mend = null


func cast_off() -> void:
	if not boat_in:
		return
	_tape("off", [])
	for b in heroes:
		if not b.aboard and not b.dead:
			b.dead = true
			b.last_foe = "остался на берегу" if not b.hero.fem else "осталась на берегу"
			deed("left", b)
			event.emit("left", b.v3(), b)
	result = 1 if heroes.any(func(b: Body) -> bool: return b.aboard) else -1


func alive() -> int:
	return heroes.filter(func(b: Body) -> bool: return not b.dead).size()


# ---------- шаг ----------
func step(dt: float) -> void:
	if result != 0:
		return
	time += dt
	steps += 1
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
		boat_t = maxf(0.0, float(isle.boat_at) - time)
		if boat_t <= 0.0:
			boat_in = true
			boat_left = isle.boat_wait
			event.emit("boat", Vector3(pier_end.x, 0.5, pier_end.y), null)
	else:
		boat_left -= dt
		if boat_left <= 0.0:
			cast_off()
	for z in zones:
		z.t -= dt
		_proof(z)
	zones = zones.filter(func(z: Dictionary) -> bool: return z.t > 0.0)
	for z in signs:
		z.t -= dt
	signs = signs.filter(func(z: Dictionary) -> bool: return z.t > 0.0)
	for p in pyres:
		p.t -= dt
	pyres = pyres.filter(func(p: Dictionary) -> bool: return p.t > 0.0)
	# тяжелораненый на руках у добравшегося до пристани уплывает вместе с ним
	for b in heroes:
		if b.talk_t > 0.0:
			b.talk_t -= dt


## Чёрный прилив выносит врагов из воды.
func _land(side: String, list: Array) -> void:
	var from := Content.v2(isle.sides[side])
	var at := Vector3.ZERO
	_party += 1
	list = list.duplicate()
	for k in (level - 1) / 2:   # чем опаснее, тем многочисленнее и пестрее
		list.append(["e_grunt", "e_runner", "e_shield", "e_bow"][(_party + k) % 4])
	var plan := _scheme(list)
	var mid := data.nearest_stand(from.lerp(camp, 0.45), data.height_at(from.lerp(camp, 0.45)) + 0.1)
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
		f.party = _party
		f.craft = clampf(float({"e_grunt": 0.16, "e_runner": 0.3, "e_shield": 0.34, "e_bow": 0.25, "e_brute": 0.4}.get(c, 0.3)) + 0.07 * (level - 1) + rng.randf_range(-0.06, 0.1), 0.05, 0.95)
		f.wit = clampf((0.3 + 0.06 * (level - 1) + float({"e_runner": 0.12, "e_bow": 0.08, "e_brute": -0.2}.get(c, 0.0)) + 0.1 * sin(_id * 2.4)) * HeroRules.k("wits"), 0.0, 1.0)
		f.nerve = rng.randf() + (1.0 if c == "e_brute" else 0.0)
		_assign(f, plan, i, list, from, mid)
		f.think = i * 0.05
		f.show_t = rng.randf() * 5.0
		at = f.v3()
		foes.append(f)
	event.emit("tide", at, side)
	event.emit("scheme", at, plan)
	for h in heroes:
		if h.up() and h.hero.weak == "water":
			Mind.scare(self, h, Content.people.weak.water.jolt)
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
	b.no_t -= dt
	b.fear = maxf(0.0, b.fear - dt * (0.16 if b.wish in ["flee", "rest"] and b.foe == null else 0.035))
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
			Mind.think(self, b)
		else:
			_foe_mind(b)
	if b.team == 0:
		_do(b, dt)
	else:
		_foe_do(b, dt)


# ---------- разговоры ----------
## Разговор двоих в затишье.
func _chat(b: Body) -> void:
	var o := _nearest(heroes.filter(func(q: Body) -> bool: return q != b and q.up()), b.pos, 4.0)
	if o == null or b.talk_t > 0.0 or o.talk_t > 0.0:
		return
	b.face = atan2(o.pos.x - b.pos.x, o.pos.y - b.pos.y)
	o.face = b.face + PI
	var bond: float = b.hero.bonds.get(str(o.hero.id), 0)
	var t: Array = [["talk", "%s о чём-то расспрашивает: %s"], ["laugh", "%s смешит. Слушает %s"], ["sad", "%s вспоминает дом. Рядом %s"], ["angry", "%s спорит. Напротив %s"]][rng.randi() % 3 if b.soul.wrath < 0.5 else 3]
	if b.soul.cheer > 0.5:
		t = ["laugh", "%s шутит. Слушает %s"]
	_spoke = time
	b.hero.bonds[str(o.hero.id)] = clampf(bond + (1.0 if t[0] != "angry" else -1.0), -10.0, 10.0)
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
		if d > 1.3 and not shunned(b, f.pos).is_empty():
			v -= 3.5   # туда лезут, только если больше некого бить
		v += b.soul.big if f.cls == "e_brute" else 0.0
		v += 1.2 if f == b.foe else 0.0
		v += (1.0 - f.hp / f.max_hp) * b.soul.finish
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
		v -= busy * b.soul.crowd * (0.4 if f.cls == "e_brute" else 1.0)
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
		if b.agreed and b.last_sign == "boat":
			b.trust_d += 0.03
		event.emit("aboard", b.v3(), b)
		if b.carried:
			var o := b.carried
			o.aboard = true
			o.carrier = null
			b.carried = null
			b.saves += 1
			deed("saved", b, o)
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
		var n := _choose(b, f, l)
		if n == "spin":
			b.breath -= 0.35
		b.chain += 1
		_begin(b, n, float(MOVES[n][0]) * (0.85 if b.rage > 0.0 or b.style == "dual" else 1.0) * (1.25 if b.falls > 0 else 1.0) * lerpf(1.14, 0.94, b.craft))
		b.cool = b.act_len + (0.02 if b.chain % list.size() != 0 else b.soul.pause as float) + 0.3 * (1.0 - b.craft) * rng.randf()
		_warn(b, f)
		return
	if b.cool <= 0.0 and l > 1.25 and l < 2.1 and f.lying <= 0.0 and f.mass < 4.0 and absf(f.y - b.y) < 0.3 and rng.randf() < dt * _daring(b):
		# издалека: умелый прыгает с ударом, неумелый просто налетает всем телом
		var n := "leap" if b.craft > 0.45 or b.craft > 0.3 and rng.randf() < 0.4 else "tackle"
		_begin(b, n, MOVES[n][0])
		b.breath -= 0.3
		b.cool = b.act_len + 0.5
		_warn(b, f)
		return
	if l > need:
		# к врагу подходят не строем, а каждый со своей стороны
		var side := d.orthogonal().normalized() * (0.55 if l > 1.6 else 0.0) * (1.0 if b.id % 2 == 0 else -1.0)
		_walk(b, f.pos + side - d.normalized() * need * 0.7, dt, 1.15)
	else:
		# между ударами переступает вокруг противника
		var s := d.orthogonal().normalized() * (0.55 if b.id % 2 == 0 else -0.55) - d.normalized() * (0.3 if l < need * 0.75 else 0.0)
		_body(b, s, dt)


## Как часто решается на прыжок или таран.
func _daring(b: Body) -> float:
	if b.breath < 0.45 or b.fear > 0.6:
		return 0.0
	return 0.9 if b.rage > 0.0 or b.team == 0 and b.soul.steady > 0.5 else 0.45 if b.team == 0 else 0.3 * b.nerve


## Чем ударить. Не заученная серия, а то, что подсказывают место, страх и умение.
func _choose(b: Body, f: Body, l: float) -> String:
	var crowd := _count(foes if b.team == 0 else heroes, b.pos, 1.25)
	var near := l < b.radius + f.radius + 0.42
	var raw := 1.0 - b.craft
	var light := f.mass < 4.0
	if f.lying > 0.0:
		return "stomp" if near and rng.randf() < 0.55 else "chop" if b.style != "spear" else "thrust"
	var w := {}
	if b.team == 0:
		var list: Array = COMBO[b.style]
		w[list[b.chain % list.size()]] = 3.0 * (0.45 + 0.55 * b.craft)
		if crowd >= 3 and b.breath > 0.45 and b.style in ["great", "dual"] and b.craft > 0.2:
			w["spin"] = 5.0
	elif b.cls == "e_brute":
		w = {"chop": 3.0, "slash": 1.4, "kick": 1.0, "stomp": 0.6}
	else:
		w = {"slash": 1.0, "thrust": 1.0, "back": 0.8, "chop": 0.5}
	w["flail"] = 2.6 * maxf(0.0, raw - 0.35) + 1.4 * b.fear
	if light:
		w["kick"] = w.get("kick", 0.0) + (0.9 if near else 0.25) + 0.5 * raw
		w["shove"] = (0.5 if near else 0.0) + (0.9 if crowd >= 2 else 0.0) * raw + (1.0 if f.guard_t > 0.0 else 0.0) + 0.8 * b.fear + (0.7 if b.style == "shield" else 0.0)
		w["trip"] = 1.1 * maxf(0.0, b.craft - 0.25)
		w["head"] = (0.9 if near else 0.0) * (1.4 if b.team == 0 and b.soul.wrath > 0.5 else 0.55)
		w["toss"] = (1.3 if near and f.mass <= b.mass * 1.05 else 0.0) * maxf(maxf(0.0, b.craft - 0.35), 0.5 if b.mass >= 1.5 else 0.0)
	if w.has(b.last_move):
		w[b.last_move] *= 0.3
	var sum := 0.0
	for k: String in w:
		sum += w[k]
	var x := rng.randf() * sum
	for k: String in w:
		x -= w[k]
		if x <= 0.0:
			b.last_move = k
			return k
	return "slash"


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
		"hop", "stumble":   # отскочил или споткнулся на промахе
			_body(b, b.run * maxf(0.0, 1.0 - k), dt)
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
	return {"bonk": "left", "sweep": "slash", "slam": "chop", "hop": "", "harpoon": "thrust", "fire": "cast", "heal": "cast", "roll": "", "mend": ""}.get(b.act, b.act)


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
	if b.team == 1 and b.act in ["trip", "tackle", "toss", "leap"]:
		lift = m[5]
	# неумелый промахивается, а с размаху ещё и теряет равновесие
	var slip := 0.26 * (1.0 - b.craft) + 0.12 * minf(b.fear, 1.0)
	if b.team == 0 and b.foe and b.foe.lying > 0.0 or b.act in ["stomp", "slam", "spin"]:
		slip *= 0.3
	if rng.randf() < slip:
		event.emit("miss", b.v3(0.35), b)
		if b.act in ["chop", "flail", "tackle", "leap", "toss", "kick"] and rng.randf() < 0.55 * (1.2 - b.craft):
			_trip_over(b)
		return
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
		var way := to.normalized() * push
		if b.act == "toss":   # бросает через себя
			way = -way
			o.pos = data.nearest_stand(b.pos - to.normalized() * 0.1, b.y) if o.mass < 4.0 and o.guard_t <= 0.0 else o.pos
		_hit(b, o, pow, way, lift, b.act)
		if b.act == "head" and o.mass < 4.0 and not o.dead and not o.down:
			o.stun = maxf(o.stun, 0.7)
	if b.act == "tackle" and hits > 0 and b.craft < 0.45:
		b.lying = 0.4   # повалились оба
	if hits == 0:
		event.emit("miss", b.v3(0.35), b)
	elif hits >= 3 and b.team == 0:
		event.emit("many", b.v3(), b)


func _trip_over(b: Body) -> void:
	_begin(b, "stumble", 0.6)
	b.run = b.dir() * 1.5
	if b.craft < 0.3 and rng.randf() < 0.3:
		b.act = ""
		b.lying = 0.55
	event.emit("stumble", b.v3(), b)


## Удар дошёл. Живой и готовый противник может отбить его или уйти перекатом.
func _hit(a: Body, o: Body, pow: float, push: Vector2, lift: float, kind: String) -> void:
	if o.act == "roll" or o.act == "hop" and o.act_t < 0.32:
		event.emit("miss", o.v3(0.3), a)
		return
	var front := a == null or absf(angle_difference(o.face, atan2(a.pos.x - o.pos.x, a.pos.y - o.pos.y))) < 1.35
	if a and o.guard_t > 0.0 and kind in ["shove", "tackle", "trip", "toss"]:
		o.guard_t = 0.0   # защиту клинком толчок не замечает
		o.stun = maxf(o.stun, 0.35)
		o.act = ""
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
		if o.soul.wrath > 0.5 and o.hp < o.max_hp * 0.6 and o.rage <= 0.0 and rng.randf() < 0.3:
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
			if o.cls == "e_brute":
				deed("giant", a)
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
	if time - o.sign_t < 25.0:
		# послушал и упал: доверие падает. Не послушал и упал: Голос был прав
		o.trust_d += -0.06 if o.agreed else 0.05
	event.emit("down", o.v3(), o)
	_say(o, "pain", "%s падает. Ещё можно вытащить" % o.hero.name)
	for h in heroes:
		if h.up():
			h.think = minf(h.think, 0.3)
			h.fear += h.soul.alarm * comfort(h)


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
			var bond: float = h.hero.bonds.get(str(b.hero.id), 0)
			h.fear += h.soul.grief * comfort(h)
			if h.soul.avenge > 0.5 or bond >= 4:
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
	deed("saved", b, o)
	if b.ordered == "save" and b.order_foe == o:
		b.trust_d += 0.05
		o.trust_d += 0.03
	_say(o, "joy", "%s снова на ногах. Помог%s %s" % [o.hero.name, "ла" if b.hero.fem else "", b.hero.name])


func _bond(a: Body, b: Body, n: int) -> void:
	if a == b or n == 0:
		return
	for p: Array in [[a, b], [b, a]]:
		var k := str(p[1].hero.id)
		p[0].hero.bonds[k] = clampf(float(p[0].hero.bonds.get(k, 0)) + n, -10.0, 10.0)


# ---------- враги ----------
## Замысел высадки. Чем опаснее место, тем реже прут напролом.
func _scheme(list: Array) -> String:
	if list.size() < 4 or rng.randf() > 0.3 + 0.14 * level:
		return "rush"
	var can := ["split", "bait"]
	if list.has("e_shield") and list.has("e_bow"):
		can.append("wall")
	return can[rng.randi() % can.size()]


func _assign(f: Body, plan: String, i: int, list: Array, from: Vector2, mid: Vector2) -> void:
	if f.cls == "e_brute":
		return
	match plan:
		"split":   # половина заходит сбоку
			if i % 2 == 1:
				var side := (camp - from).normalized().orthogonal() * (4.5 if _party % 2 else -4.5)
				f.role = "flank"
				f.role_at = data.nearest_stand(camp + side, data.height_at(camp + side) + 0.1)
				f.role_t = 16.0
		"bait":    # двое дразнят и отбегают, остальные ждут
			f.role = "bait" if i < 2 else "lurk"
			f.role_at = data.nearest_stand(mid + Vector2.from_angle(i * 1.7) * 0.9, data.height_at(mid) + 0.1)
			f.role_t = 26.0
		"wall":    # щиты впереди, остальные за ними
			if f.cls != "e_shield":
				f.role = "behind"
				f.role_t = 22.0


## Замыслы врага: true, если он занят своим делом и в драку пока не лезет.
func _act_role(b: Body, h: Body, dt: float) -> bool:
	if b.role == "":
		return false
	b.role_t -= dt
	var l := h.pos.distance_to(b.pos)
	if b.role_t <= 0.0 or b.jolt_t < 0.5 and b.role != "back":
		b.role = ""
		return false
	match b.role:
		"flank":
			if b.pos.distance_to(b.role_at) < 1.0 or l < 1.7:
				b.role = ""
				return false
			_walk(b, b.role_at, dt, 1.2)
		"bait":
			if b.role_at != Vector2.INF and b.ran:   # отбегает к засаде
				if b.pos.distance_to(b.role_at) > 0.9:
					_walk(b, b.role_at, dt, 1.25)
					return true
				b.ran = false
				if l < 4.5:
					b.role = ""
				return true
			if l < 2.3:
				b.ran = true
				event.emit("jeer", b.v3(), b)
				return true
			_walk(b, h.pos, dt, 1.1)
		"lurk":
			if l < 3.6 or foes.any(func(f: Body) -> bool: return f.party == b.party and f != b and f.role == "" and f.jolt_t < 1.0):
				for f in foes:   # все разом
					if f.party == b.party:
						f.role = ""
				return false
			if b.pos.distance_to(b.role_at) > 0.5:
				_walk(b, b.role_at, dt, 1.0)
			else:
				_turn(b, h.pos, dt)
				_body(b, Vector2.ZERO, dt)
		"behind":
			var s: Body = null
			for f in foes:
				if not f.dead and f.cls == "e_shield" and f.party == b.party and (s == null or f.pos.distance_to(b.pos) < s.pos.distance_to(b.pos)):
					s = f
			if s == null or l < 2.4 or s.foe and s.pos.distance_to(s.foe.pos) < 1.4 or b.cls == "e_bow" and l < 5.5:
				b.role = ""
				return false
			_walk(b, s.pos - (h.pos - s.pos).normalized() * 0.9 + Vector2.from_angle(b.spot) * 0.3, dt, 1.0)
		"back":   # ранен или остался один: отходит к своим
			var o := _comrade(b)
			var to: Vector2 = o.pos + (o.pos - h.pos).normalized() * 0.9 if o else b.pos + (b.pos - h.pos).normalized() * 2.0
			if l > 4.5 and (o == null or o.pos.distance_to(b.pos) < 1.4):
				_turn(b, h.pos, dt)
				_body(b, Vector2.ZERO, dt)
				return true
			_walk(b, data.nearest_stand(to, b.y), dt, 1.2)
	return true


func _comrade(b: Body) -> Body:
	var best: Body = null
	for f in foes:
		if f != b and not f.dead and f.role != "back" and (best == null or f.pos.distance_squared_to(b.pos) < best.pos.distance_squared_to(b.pos)):
			best = f
	return best


func _foe_mind(b: Body) -> void:
	# раненый и нестойкий один раз отходит к своим, одиночка ждёт подмоги
	if b.role == "" and not b.ran and b.mass < 4.0:
		var o := _comrade(b)
		var weak := b.hp < b.max_hp * 0.32 and b.nerve < 0.45
		var alone := b.nerve < 0.35 + 0.05 * level and o != null and o.pos.distance_to(b.pos) > 4.0 and _count(heroes, b.pos, 3.0) >= 2
		if weak or alone:
			b.ran = true
			b.role = "back"
			b.role_t = 4.0
			event.emit("fled", b.v3(), b)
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
		# умелый враг ищет слабое место: раненого, отставшего, стоящего спиной
		v += b.craft * (1.6 * (1.0 - h.hp / h.max_hp) + (1.2 if _count(heroes, h.pos, 2.5) <= 1 else 0.0) + (0.8 if h.foe and h.foe != b else 0.0))
		if v > best_v:
			best_v = v
			best = h
		if b.cls == "e_bow":   # стрелок с головой бьёт по раненым и по тем, кто лечит
			v += b.wit * (2.0 * (1.0 - h.hp / h.max_hp) + (1.5 if h.trade in ["healer", "mage"] else 0.0))
			if v > best_v:
				best_v = v
				best = h
	b.foe = best


## Враг подставился: оглушён, лежит, промахнулся с размаху или стоит спиной.
func _open(h: Body, from: Vector2) -> bool:
	return h.stun > 0.1 or h.lying > 0.0 or h.act != "" and h.struck and h.act_t > h.act_len * 0.5 and h.act_t < h.act_len * 0.85 or absf(angle_difference(h.face, atan2(from.x - h.pos.x, from.y - h.pos.y))) > 1.9


## Ждёт отставших своих, чтобы навалиться вместе. Под стрелами не ждёт.
func _gather(b: Body, h: Body, l: float, dt: float) -> bool:
	if b.wit < 0.35 or l < 3.4 or l > 5.5 or b.wait_t > 4.5 or b.jolt_t < 1.5 or b.mass > 4.0:
		return false
	var late := 0
	var here := 0
	for f in foes:
		if f != b and not f.dead and f.party == b.party and f.role == "":
			var d := f.pos.distance_to(h.pos)
			late += 1 if d > l + 2.0 and d < 16.0 else 0
			here += 1 if d <= l + 2.0 else 0
	if late <= here:
		return false
	b.wait_t += dt
	_turn(b, h.pos, dt)
	_body(b, Vector2.ZERO, dt)
	return true


## В какую сторону обходить: туда, где своих меньше, тогда героя берут в кольцо.
func _gap(b: Body, h: Body) -> float:
	var me := (b.pos - h.pos).angle()
	var pull := 0.0
	for f in foes:
		if f != b and not f.dead and f.foe == h and f.pos.distance_to(h.pos) < 3.0:
			var a := angle_difference((f.pos - h.pos).angle(), me)
			pull += signf(a) * maxf(0.0, 1.0 - absf(a) / 2.2)
	return pull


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
	if _act_role(b, h, dt):
		return
	var d := h.pos - b.pos
	var l := d.length()
	_turn(b, h.pos, dt)
	if b.cls == "e_bow":
		if l < 6.0 and l > 1.4 and _sight(b, h):
			if b.cool <= 0.0:
				b.cool = 2.6 + rng.randf()
				_begin(b, "shoot", 1.0)
			elif l < 2.2 + 1.4 * b.wit:   # отходит, а сообразительный ещё и за спины своих
				var o := _comrade(b) if b.wit > 0.4 else null
				if o and o.cls != "e_bow" and o.pos.distance_to(b.pos) < 6.0:
					_walk(b, data.nearest_stand(o.pos + (o.pos - h.pos).normalized() * 1.6, b.y), dt, 1.0)
				else:
					_body(b, -d.normalized() * b.speed * 0.6, dt)
			else:
				_body(b, Vector2.ZERO, dt)
			return
		if l > 1.4:
			_walk(b, h.pos, dt, 1.0)
			return
	var need := b.reach + 0.2
	if _gather(b, h, l, dt):
		return
	if l > 2.6:
		_walk(b, h.pos + Vector2.from_angle(b.spot) * 0.7, dt, 1.12)
		return
	# бьют не больше двоих сразу, остальные ходят кругом и ждут
	var busy := 0
	for f in foes:
		if f != b and not f.dead and f.foe == h and f.turn_t > 0.0:
			busy += 1
	if b.turn_t <= 0.0 and b.cool <= 0.0 and busy < CROWD + (1 if b.wit > 0.6 else 0):
		b.turn_t = 2.4
	elif b.turn_t <= 0.0 and l < 2.0 and b.act == "" and b.wit > 0.15 and _open(h, b.pos) and rng.randf() < dt * 5.0 * b.wit:
		b.turn_t = 1.2   # поймал на ошибке: бьёт вне очереди
		b.cool = 0.0
	if b.turn_t > 0.0 or h.down:
		if l < need and b.cool <= 0.0:
			var brute := b.cls == "e_brute"
			var n := _choose(b, h, l)
			_begin(b, n, 1.35 if brute else 0.76 if b.cls == "e_runner" else lerpf(1.05, 0.82, b.craft))
			b.cool = b.act_len + rng.randf_range(0.3, 1.1) * (1.15 - 0.5 * b.craft)
			b.turn_t = b.act_len
			_warn(b, h)
			return
		if b.cool <= 0.0 and l > 1.2 and l < 2.0 and b.mass < 4.0 and absf(h.y - b.y) < 0.3 and not h.down and rng.randf() < dt * _daring(b):
			_begin(b, "leap" if b.cls == "e_runner" else "tackle", 0.85)
			b.breath -= 0.4
			b.cool = b.act_len + 0.8
			b.turn_t = b.act_len
			_warn(b, h)
			return
		_walk(b, h.pos, dt, 1.05)
		return
	# ударил и сразу назад, пока не ответили
	if b.wit > 0.2 and l < 1.15 and b.cool > 0.25 and b.breath > 0.35 and b.mass < 4.0 and h.foe == b and h.ready() and _facing(h, b) and rng.randf() < dt * 3.0 * b.wit * (1.8 if b.cls == "e_runner" else 1.0):
		_begin(b, "hop", 0.42)
		b.run = -d.normalized() * 2.6
		b.breath -= 0.3
		return
	var ring := 1.55 + 0.12 * (b.id % 4)
	var turn := 1.0 if b.id % 2 == 0 else -1.0
	var gap := _gap(b, h) if b.wit > 0.3 else 0.0
	if absf(gap) > 0.15:
		turn = -signf(gap) * 1.6
	elif b.craft > 0.25 and h.foe != b:   # пока герой занят другим, заходит за спину
		turn = signf(angle_difference(atan2(-d.x, -d.y), h.face + PI))
	var v := d.normalized() * clampf(l - ring, -0.8, 0.8) * 1.4 + d.orthogonal().normalized() * turn * 0.5
	_body(b, v * b.speed * 0.6, dt)


## Видит замах и отвечает: щит и клинок отбивают, ловкие перекатываются, неумелые отскакивают. Одинаково для своих и врагов.
func _warn(b: Body, h: Body) -> void:
	if not h.up() or not h.ready() and h.act not in ["slash", "back", "left"] or h.carried or h.act_t > h.act_len * 0.3 and h.act != "" or h.mass > 4.0:
		return
	var see := absf(angle_difference(h.face, atan2(b.pos.x - h.pos.x, b.pos.y - h.pos.y))) < 1.5
	var skill := 0.38 + 0.5 * h.craft + float(h.soul.guard) if h.team == 0 else 0.04 + 0.5 * h.craft + 0.3 * h.wit
	skill *= (0.45 if not see else 1.0) * (1.0 - 0.3 * minf(h.fear, 1.0))
	skill *= clampf(h.breath * 1.4, 0.15, 1.0) * (0.75 if h.falls > 0 else 1.0)
	if h.team == 0 and zones.any(func(z: Dictionary) -> bool: return z.proven and z.how.get(h.id, "deaf") != "deaf" and z.pos.distance_to(h.pos) < z.r + 3.0):
		skill += 0.15   # предупреждён, значит готов
	if rng.randf() > skill:
		return
	var heavy := b.cls == "e_brute"
	var agile: bool = Content.trades[h.trade].dodge > 0 if h.team == 0 else h.cls in ["e_runner", "e_bow"]
	if agile or heavy or h.style == "dual":
		var away := (h.pos - b.pos).normalized()
		var side := away.orthogonal() * (1.0 if rng.randf() < 0.5 else -1.0)
		var to := side + away * 0.35
		if is_nan(data.step(h.pos + to.normalized() * 0.9, h.y)):
			to = -side + away * 0.35
		var roll := heavy or rng.randf() < 0.25 + h.craft
		h.act = "wait"
		_begin(h, "roll" if roll else "hop", 0.46 if roll else 0.42)
		h.act_t = -maxf(0.0, b.act_len * 0.46 - 0.24)  # ждёт до последнего мига
		h.run = to.normalized() * 3.4 if roll else (away + side * 0.4).normalized() * 2.6
		h.breath -= 0.2 if h.team == 0 else 0.4
	else:
		_begin(h, "parry", b.act_len * 0.46 + 0.28)
		h.guard_t = h.act_len
		_turn(h, b.pos, 1.0)
		h.foe = b
		if h.team == 1:
			h.breath -= 0.3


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
			if o.dead or o.aboard or o.down or o.act in ["roll", "hop"]:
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
	if b.wedge <= 2.2 and (b.pos.distance_to(b.wedge_at) > 0.35 or b.pos.distance_to(to) < 0.6):
		b.wedge_at = b.pos
		b.wedge = 0.0
	b.wedge += dt
	if b.wedge > 2.2 and trails:   # зажат по-настоящему: выбирается к ближайшей дороге, не глядя на помехи
		var out := trails.haven(b.pos, camp)
		b.pos = b.pos.move_toward(out, dt * 1.7)
		b.y = move_toward(b.y, data.floor_at(b.pos, maxf(b.y, data.height_at(b.pos)) + 0.3), dt * 4.0)
		b.amp = 0.7
		b.walk += dt * 7.0
		_turn(b, out, dt)
		if b.pos.distance_to(out) < 0.05:
			b.wedge = 0.0
			b.path_t = 0.0
		return
	b.path_t -= dt
	if b.path_to == Vector2.INF or b.path_to.distance_to(to) > 0.8 or b.path_t <= 0.0:
		b.path_to = to
		b.path_t = 0.7 + rng.randf() * 0.3
		b.path = _route(b, to)
	while b.path.size() > 1 and b.pos.distance_to(b.path[0]) < 0.35:
		b.path.pop_front()
	var next: Vector2 = b.path[0] if not b.path.is_empty() else to
	if b.path.size() <= 1 and (b.path.is_empty() or b.path[0].distance_to(to) < 1.0):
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
	# осторожный обходит место, о котором предупредил Голос, если ему не туда
	for z in zones:
		if b.team == 0 and b.plan not in ["save", "carry", "flee"] and z.how.get(b.id, "") in ["shun", "watch"] and to.distance_to(z.pos) > z.r and b.pos.distance_to(z.pos) > z.r * 0.8 and Geometry2D.get_closest_point_to_segment(z.pos, b.pos, to).distance_to(z.pos) < z.r:
			var side := (to - b.pos).orthogonal().normalized()
			for k: float in [1.0, -1.0] if side.dot(b.pos - z.pos) >= 0.0 else [-1.0, 1.0]:
				var w: Vector2 = data.nearest_stand(z.pos + side * k * (z.r + 0.7), b.y)
				if w.distance_to(z.pos) > z.r and data.clear_line(b.pos, b.y, w):
					return [w, to]
	if data.clear_line(b.pos, b.y, to):
		return [to]
	if trails == null or trails.data != data:
		trails = Trails.new(data)
	var pts := trails.path(b.pos, b.y, to, data.floor_at(to, data.height_at(to) + 0.2))
	if not pts.is_empty() and pts[-1].distance_to(to) < 1.0:
		pts.append(to)
	elif pts.is_empty():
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
			if a.team == b.team and a.team == 1:
				_bowl(a, b)
				_bowl(b, a)
			var l := sqrt(l2)
			var n := d / l if l > 0.01 else Vector2.from_angle(a.id)
			var w := b.mass / (a.mass + b.mass)
			for q: Array in [[a, -n * (need - l) * w * 0.5], [b, n * (need - l) * (1.0 - w) * 0.5]]:
				var p := data.push_out((q[0] as Body).pos + (q[1] as Vector2), 0.15)
				if not is_nan(data.step(p, (q[0] as Body).y)):
					q[0].pos = p


## Отброшенный сбивает с ног того, в кого влетел.
func _bowl(a: Body, b: Body) -> void:
	if a.air and a.push.length() > 2.4 and not b.air and b.lying <= 0.0 and b.mass < 3.0:
		b.lying = 0.55
		b.act = ""
		b.push += a.push * 0.4
		a.push *= 0.5
		event.emit("bowl", b.v3(), b)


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
