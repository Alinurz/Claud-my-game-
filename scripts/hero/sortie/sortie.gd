class_name Sortie
extends RefCounted
## Вылазка: пятеро с именами против отрядов врага. Правила боя и решения бойцов. Работает без окна.
## Здесь состояние, знаки Голоса и ход времени. Правила разложены рядом: SortieHero, SortieFoe, SortieStrike,
## Duel, SortieHurt, SortieMove. Решения героев считает Mind. Голос только подаёт знаки: послушать или нет, каждый решает сам.

signal event(kind: String, at: Vector3, who: Variant)   ## удары, падения, приёмы: для звука и брызг
signal said(who: Body, mood: String, gist: String)       ## разговоры: слова непонятны, виден только смысл

static var BLEED: float = Content.combat.bleed     ## столько секунд живёт тяжелораненый без перевязки
static var FORCE: float = Content.combat.grow.force     ## прибавка силы и крови за уровень, у своих и врагов одна
static var CRAFT: float = Content.combat.grow.craft     ## прибавка умения за уровень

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
var camp := Vector2.ZERO      ## точка сбора пятёрки; на острове с заданием идёт вместе с людьми
var pier := Vector2.ZERO
var pier_end := Vector2.ZERO
var boat_at := INF            ## когда придёт лодка; на острове с заданием её зовут
var boat_t := 0.0
var quest: Dictionary = {}    ## ход задания, пусто на обычном острове, см. Quest
var crew := {"at": Vector2.INF, "dir": Vector2.DOWN, "party": 0, "wait": 0.0, "near": INF, "rush": 0.0, "t": 0.0}   ## какой проход держит пятёрка, см. Crew
var trial := false            ## «Проба оружия»: ни лодки, ни подкреплений, бой до последнего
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
var litter: Array[Dictionary] = []   ## что можно схватить с земли, см. Scramble
var laid := 0
var tracks: Array = []        ## следы пятёрки: [когда, где], по ним ищут враги, см. Sight
var flown: Dictionary = {}    ## из каких кустов птицы уже улетели
var tape: Array = []          ## знаки игрока: [шаг, вид, номера людей, место, о ком]
var _id := 0
var _calm := 0.0
var spoke := -3.0
var _notes: Dictionary = {}


func setup(d: IslandData, team: Array, seed_value: int, hard := 1.0, place := Content.place, lvl := 1) -> void:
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
	boat_at = isle.get("boat_at", INF)
	boat_t = boat_at
	trial = isle.has("trial")
	Scramble.scatter(self)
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
		var k: float = 1.0 + FORCE * (int(h.level) - 1) + 0.3 * (float(h.gift) - 0.45)
		b.max_hp = t.hp * k
		b.hp = b.max_hp * float(h.get("health", 1.0))
		Scramble.arm(b, t.weapon, t.get("off", ""), t.dmg * k)
		b.mail = t.get("mail", {})
		b.craft = HeroRules.craft(clampf(float(t.craft) + CRAFT * (int(h.level) - 1) + 0.15 * float(h.gift), 0.05, 1.0))
		b.nerve = 1.0
		b.fear = 0.0 if b.soul.steady > 0.5 else 0.3 * (1.0 - b.craft) * HeroRules.k("fear")   # новичку страшно ещё до боя
		b.speed = t.speed
		b.mass = t.mass
		Stride.measure(b)
		var a := i * TAU / maxi(team.size(), 1) + 0.6
		b.pos = data.nearest_stand(camp + Vector2.from_angle(a) * 1.35, 0.5)
		b.y = data.floor_at(b.pos, 1.0)
		b.face = atan2(camp.x - b.pos.x, camp.y - b.pos.y)
		b.think = rng.randf() * 0.3
		b.skill_cd = 2.0
		b.show_t = rng.randf() * 5.0
		heroes.append(b)
		i += 1
	Quest.setup(self)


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
			say(b, "refuse", "%s не слушает: %s" % [b.hero.name, h.no])
			deed("refused", b)
			event.emit("refuse", b.v3(), b)
			continue
		yes.append(b)
	var n := 0
	for b in yes:
		b.no_t = 0.0
		b.own_will = false
		b.think = 0.0
		break_off(b)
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
				if who.team == 1:   # Голос показал врага
					b.known[who.id] = [time, who.pos]
			"hide":
				b.lair = Sight.cover_near(self, b, at, Sight.K.hide.far)
				b.order_at = b.lair if b.lair != Vector2.INF else data.nearest_stand(at, data.height_at(at) + 0.1)
				b.hold_t = float(Sight.K.hide.wait)
				b.foe = null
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
		b.path_t = 0.0
		if w[0] != "bold":   # решил сейчас, значит и идёт сейчас, а не когда надоест стоять
			b.last_act = 0.0
		Mind.reveal(self, b, w[2])
		say(b, w[0], w[1])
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
				say(b, "alarm", "%s: Голос был прав, враг здесь" % b.hero.name)


func order_free(list: Array) -> void:
	_tape("free", list)
	for b: Body in list:
		b.ordered = ""
		b.think = 0.0


## Задание брошено: пятёрка уходит к лодке.
func home() -> void:
	if quest.is_empty() or quest.won or quest.home:
		return
	_tape("home", [])
	Quest.home(self)


## Голос показывает дорогу, пока люди советуются.
func hint(way: int) -> void:
	_tape("way", [], Vector2(way, 0.0))
	Council.hint(self, way)


## Удалась ли вылазка: кто-то вернулся, а задание, если оно было, сделано.
func won() -> bool:
	return result > 0 and (quest.is_empty() or quest.won)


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
		"home": home()
		"way": hint(int(t[3].x))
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
func break_off(b: Body) -> void:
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
	SortieMove.apart(self)
	SortieStrike.fly(self, dt)
	for i in range(foes.size() - 1, -1, -1):
		if foes[i].dead and foes[i].dead_t > 4.5:
			foes.remove_at(i)
	if not heroes.any(func(b: Body) -> bool: return b.up() or b.aboard) :
		# все лежат: спасать некому
		_calm += dt
		if _calm > 3.0:
			for b in heroes:
				if not b.dead and not b.aboard:
					SortieHurt.die(self, b)
			result = -1
	else:
		_calm = 0.0
	if boat_in and result == 0:
		var left := heroes.filter(func(b: Body) -> bool: return not b.dead and not b.aboard)
		if left.is_empty():
			result = 1 if heroes.any(func(b: Body) -> bool: return b.aboard) else -1


func _story(dt: float) -> void:
	Crew.plan(self, dt)
	while wave < waves.size() and time >= float(waves[wave][0]):
		SortieFoe.land(self, waves[wave][1], waves[wave][2])
		wave += 1
	if trial:
		if wave >= waves.size() and foes.all(func(f: Body) -> bool: return f.dead):
			result = 1
	elif not boat_in:
		if not quest.is_empty():
			Quest.run(self, dt)
		boat_t = maxf(0.0, boat_at - time)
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


# ---------- жизнь одного ----------
func _live(b: Body, dt: float) -> void:
	b.flash = maxf(0.0, b.flash - dt * 6.0)
	b.jolt_t += dt
	b.show_t += dt
	if b.aboard:
		return
	if b.dead:
		b.dead_t += dt
		SortieMove.body(self, b, Vector2.ZERO, dt)
		return
	b.cool -= dt
	b.skill_cd -= dt
	b.guard_t -= dt
	b.turned -= dt
	if b.team == 0:
		Spirit.live(self, b, dt)
	b.turn_t -= dt
	b.slow -= dt
	b.stun = maxf(0.0, b.stun - dt)
	b.rage = maxf(0.0, b.rage - dt)
	b.breath = minf(1.0, b.breath + dt * (0.1 if b.foe else 0.22))
	b.no_t -= dt
	b.fear = maxf(0.0, b.fear - dt * (0.16 if b.wish in ["flee", "rest"] and b.foe == null else 0.035))
	if b.burn > 0.0:
		b.burn -= dt
		SortieHurt.wound(self, b, null, 7.0 * dt, "огонь")
		if b.dead or b.down:
			return
	if b.down:
		SortieHurt.bleed(self, b, dt)
		return
	Flesh.bleed(self, b, dt)
	if b.dead or b.down:
		return
	if b.board > 0.0:  # уже на пристани: только вперёд
		SortieHero.board(self, b, dt)
		return
	if b.lying > 0.0:
		b.stunt = ""
		if not b.air:
			b.lying -= dt
		SortieMove.body(self, b, Vector2.ZERO, dt)
		return
	if b.climb > 0.0:
		b.climb -= dt
		return
	if Stride.live(self, b, dt):
		return
	if b.act != "":
		SortieStrike.act(self, b, dt)
		return
	if Despair.bound(self, b):
		return
	if b.stun > 0.0 or b.air:
		SortieMove.body(self, b, Vector2.ZERO, dt)
		return
	b.think -= dt
	Sight.track(self, b)
	if b.think <= 0.0:
		Sight.look(self, b)
		b.think = float(Mind.K.think[0]) + rng.randf() * float(Mind.K.think[1])
		if b.team == 0:
			Mind.think(self, b)
		else:
			SortieFoe.think(self, b)
	if Despair.turn(self, b, dt) or Scramble.turn(self, b, dt):
		return
	if b.team == 0:
		SortieHero.do_turn(self, b, dt)
	else:
		SortieFoe.do_turn(self, b, dt)


# ---------- разговоры ----------
## Разговор двоих в затишье.
func chat(b: Body) -> void:
	var o := nearest(heroes.filter(func(q: Body) -> bool: return q != b and q.up()), b.pos, 4.0)
	if o == null or b.talk_t > 0.0 or o.talk_t > 0.0:
		return
	b.face = atan2(o.pos.x - b.pos.x, o.pos.y - b.pos.y)
	o.face = b.face + PI
	var bond: float = b.hero.bonds.get(str(o.hero.id), 0)
	var t: Array = [["talk", "%s о чём-то расспрашивает: %s"], ["laugh", "%s смешит. Слушает %s"], ["sad", "%s вспоминает дом. Рядом %s"], ["angry", "%s спорит. Напротив %s"]][rng.randi() % 3 if b.soul.wrath < 0.5 else 3]
	if b.soul.cheer > 0.5:
		t = ["laugh", "%s шутит. Слушает %s"]
	spoke = time
	b.hero.bonds[str(o.hero.id)] = clampf(bond + (1.0 if t[0] != "angry" else -1.0), -10.0, 10.0)
	say(b, t[0], t[1] % [b.hero.name, o.hero.name])


func say(b: Body, mood: String, gist: String) -> void:
	if b.talk_t > 0.0 and mood in ["talk", "laugh", "sad", "angry"] or time - float(_notes.get(gist, -99.0)) < 14.0:
		return
	_notes[gist] = time
	b.talk_t = 3.0
	said.emit(b, mood, gist)


func middle(b: Body) -> Vector2:
	var s := Vector2.ZERO
	var n := 0
	for o in heroes:
		if o != b and o.up():
			s += o.pos
			n += 1
	return s / n if n > 0 else b.pos if b else camp


## Темно ли на острове сейчас: ночью видно недалеко.
func dark() -> bool:
	return Quest.on(self) and Quest.step(self).get("sky", "") == "night"


func sight(a: Body, b: Body) -> bool:
	var n := ceili(a.pos.distance_to(b.pos) / 0.35)
	for i in range(1, n):
		var k := float(i) / n
		if data.walled(a.pos.lerp(b.pos, k), lerpf(a.y, b.y, k) + 0.5):
			return false
	return true


func nearest(list: Array[Body], p: Vector2, r: float) -> Body:
	var best: Body = null
	for b in list:
		if b.dead or b.aboard or b.y < -0.3 or b.down and b.team == 0:
			continue
		var d := b.pos.distance_to(p)
		if d < r:
			r = d
			best = b
	return best


func count(list: Array[Body], p: Vector2, r: float) -> int:
	var n := 0
	for b in list:
		if not b.dead and not b.aboard and not b.down and b.pos.distance_squared_to(p) < r * r:
			n += 1
	return n


func facing(b: Body, f: Body) -> bool:
	if b.goal == Vector2.INF:
		return true
	return (f.pos - b.pos).normalized().dot((b.goal - b.pos).normalized()) > 0.2 or f.pos.distance_to(b.pos) < 0.6
