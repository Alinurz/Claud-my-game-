class_name Life
extends RefCounted
## Жизнь поселения без графики: знакомства, дружба, ссоры, горе, отказы, отставка, Горнило, память.
## Всё движется событиями и днями, а не кадрами. Каждое решение: выбор из желаний с оценкой числом,
## и у каждого желания есть слагаемые с причинами. Две сильнейшие причины победителя и есть ответ на вопрос «почему».
## Опыт до встраивания в игру: tests/life_sim.gd.

const FRIEND := 4.0
const FOE := -4.0
const SMALL := ["meet", "quarrel", "voice_good", "voice_bad", "dead", "memory_talk", "comfort", "ask", "answer", "feast", "trip", "gossip"]

var people: Array[Person] = []
var rng := RandomNumberGenerator.new()
var day := 0
var journal: Array[Dictionary] = []   ## {day, kind, who:[имена], text, why:[причины]}
var news: Array[Dictionary] = []      ## о чём говорят: {id, kind, who, day, people:[id близких]}
var asks: Array[Dictionary] = []      ## просьбы за сегодня, не больше одной
var groups := 0
var gentle := false                   ## малый лагерь 0.8: без бунтов и ухода, на покой не больше одного за вечер
var _quit_day := -9
var ritual_at := 0                    ## с какого дня Зал снова свободен
var _news := 0
var _by: Dictionary = {}


func setup(n: int, seed_value: int) -> void:
	rng.seed = seed_value
	var taken: Array[String] = []
	for i in n:
		var h := HeroMaker.make(rng, 1, taken)
		if taken.has(h.name) or h.name.ends_with(" II"):
			h.name = "%s %d" % [h.name.trim_suffix(" II"), i]
		taken.append(h.name)
		add(Person.new(h, rng))


func add(p: Person) -> void:
	people.append(p)
	_by[p.id()] = p


func fighters() -> Array[Person]:
	return people.filter(func(p: Person) -> bool: return p.state == "fighter")


func here() -> Array[Person]:
	return people.filter(func(p: Person) -> bool: return p.here())


func note(kind: String, who: Array, text: String, why: Array = []) -> void:
	journal.append({"day": day, "kind": kind, "who": who.map(func(p: Person) -> String: return p.name()), "text": text, "why": why})


func _t(p: Person, text: String) -> String:
	return Content.say(text, p.hero.fem)


# ---------- выбор ----------
## list: {имя желания: [[число, причина], ...]}. Возвращает {what, why, sum}. Случай решает только между близкими.
func choose(list: Dictionary) -> Dictionary:
	var best := ""
	var top := -INF
	for k: String in list:
		var v := rng.randf_range(-0.08, 0.08)
		for part: Array in list[k]:
			v += part[0]
		if v > top:
			top = v
			best = k
	var parts: Array = list[best].filter(func(a: Array) -> bool: return a[0] > 0.04 and a[1] != "")
	parts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	return {"what": best, "why": parts.slice(0, 2).map(func(a: Array) -> String: return a[1]), "sum": top}


func _friend(p: Person, among: Array[Person]) -> Person:
	return _edge(p, among, 1.0)


func _foe(p: Person, among: Array[Person]) -> Person:
	return _edge(p, among, -1.0)


func _edge(p: Person, among: Array[Person], s: float) -> Person:
	var best: Person = null
	var top := FRIEND
	for o in among:
		if o != p and p.tie(o) * s >= top:
			top = p.tie(o) * s
			best = o
	return best


## Пойдёт ли на вылазку. Слагаемые видны игроку заранее.
func willing(p: Person, team: Array[Person]) -> Dictionary:
	var fr := _friend(p, team)
	var fo := _foe(p, team)
	var loss := p.last("friend_died")
	var go := [[0.55, ""], [p.m.trust * 0.5, "доверяет Голосу"], [p.m.fear * 0.8, "боится ослушаться"], [p.q.duty * 0.4, "чувство долга"], [p.q.courage * 0.35, "не из робких"], [p.m.fight * 0.3, "ещё хочет сражаться"]]
	var no := [[p.m.stress * 0.95, "[измотан|измотана]"], [0.9 if p.hurt > 0 else 0.0, "рана ещё не зажила"], [p.m.hatred * 1.1, "ненавидит того, кто посылает"], [p.q.self * (1.0 - p.q.courage) * 0.9, "боится умереть"]]
	if fr:
		go.append([0.3 * p.q.attach + 0.1, "рядом будет друг: %s" % fr.name()])
	if fo:
		no.append([0.55, "не хочет идти рядом: %s" % fo.name()])
	if not loss.is_empty():
		no.append([0.35 * loss.w, "ещё не отпустило горе по имени %s" % loss.who])
	match p.goal:
		"revenge": go.append([0.55, "хочет отомстить за того, кого звали %s" % p.goal_who])
		"home": go.append([0.4, "ищет дорогу домой"])
		"protect":
			if team.any(func(o: Person) -> bool: return o.name() == p.goal_who):
				go.append([0.6, "[поклялся|поклялась] беречь друга: %s" % p.goal_who])
		"survive": no.append([0.3, "хочет просто выжить"])
		"strong": go.append([0.25, "хочет стать сильнее"])
	return {"go": go, "no": no}


# ---------- вылазка ----------
## Игрок предлагает состав. Кто-то откажется, кто-то вызовется сам.
func expedition(called: Array[Person], danger: float) -> Dictionary:
	var team: Array[Person] = []
	for p in called:
		var c := choose(willing(p, called))
		if c.what == "go":
			team.append(p)
		else:
			note("refuse", [p], _t(p, "{a} отказывается плыть.").format({"a": p.name()}), _why(p, c))
			p.remember(day, "refused", "", 0.4)
	for p in fighters():
		if team.size() >= called.size():
			break
		if called.has(p) or p.hurt > 0 or p.rest > 0:
			continue
		var w := willing(p, team)
		w.no.append([0.95, "не звали"])
		var c := choose(w)
		if c.what == "go":
			team.append(p)
			note("volunteer", [p], "%s вызывается сам%s." % [p.name(), "а" if p.hero.fem else ""], _why(p, c))
	if team.is_empty():
		return {"won": false, "team": team, "dead": []}
	for p in team:
		if p.runs == 0:
			note("first", [p], "%s впервые выходит в море." % p.name())
		p.runs += 1
	var dead: Array[Person] = []
	for p in team:
		if dead.has(p) or rng.randf() > danger * (1.15 - 0.05 * mini(p.runs, 8)):
			continue
		_fall(p, team, dead)
	var won := team.size() > dead.size() and rng.randf() > danger * 0.6
	for p in team:
		if dead.has(p):
			continue
		p.feel("won" if won else "lost")
		p.remember(day, "won" if won else "lost", "", 0.3)
		for o in team:
			if o != p and not dead.has(o):
				p.bind(o, 0.8)
	note("trip", team, "Вылазка: %s. %s" % [", ".join(team.map(func(p: Person) -> String: return p.name())), "Удача." if won else "Неудача."])
	for d in dead:
		_mourn(d, "вылазка")
	return {"won": won, "team": team, "dead": dead}


## Кто-то упал. Каждый рядом сам решает, вернуться ли за ним.
func _fall(p: Person, team: Array[Person], dead: Array[Person]) -> void:
	var tried: Person = null
	for o in team:
		if o == p or dead.has(o) or tried or o.hurt > 0 and o.last("was_saved").get("day", -1) == day:   # вытащенный сам уже не боец
			continue
		var b := o.tie(p)
		var c := choose({
			"save": [[o.q.empathy * 0.6, "не может бросить раненого"], [maxf(0.0, b) * 0.09, "там друг"], [o.q.courage * 0.45, "не из робких"], [o.m.guilt * 0.5, "однажды уже не [спас|спасла]"], [0.8 if o.goal == "protect" and o.goal_who == p.name() else 0.0, "[поклялся|поклялась] беречь"]],
			"run": [[o.q.self * 0.75, "своя жизнь дороже"], [o.q.anxiety * 0.4, "страх сильнее"], [maxf(0.0, -b) * 0.12, "давняя вражда"], [o.m.stress * 0.35, "нет больше сил"]]})
		if c.what == "save":
			tried = o
			if rng.randf() < 0.55 + 0.25 * o.q.courage:
				note("saved", [o, p], _t(o, "{a} [вернулся|вернулась] за раненым и [вытащил|вытащила]. Имя раненого: {b}.").format({"a": o.name(), "b": p.name()}), _why(o, c))
				o.feel("has_saved")
				p.feel("was_saved")
				p.feel("wounded")
				p.hurt = rng.randi_range(4, 10)
				p.remember(day, "was_saved", o.name(), 1.0)
				o.remember(day, "has_saved", p.name(), 0.8)
				p.bind(o, 4.0 * (0.6 + p.q.attach))
				o.bind(p, 2.0)
				return
			note("failed", [o, p], _t(o, "{a} бросается на помощь, но не успевает. Имя погибшего: {b}.").format({"a": o.name(), "b": p.name()}), _why(o, c))
			o.feel("failed")
			o.remember(day, "failed", p.name(), 1.0)
		elif b >= FRIEND:
			note("fled", [o, p], _t(o, "{a} не возвращается за другом. Имя друга: {b}.").format({"a": o.name(), "b": p.name()}), _why(o, c))
			o.feel("failed", 1.2)
			o.remember(day, "failed", p.name(), 1.0)
	if tried == null and rng.randf() < 0.25:
		p.feel("wounded", 1.4)
		p.hurt = 12
		p.remember(day, "left_behind", "", 1.0)
		note("alone", [p], _t(p, "{a} [выбрался|выбралась] в одиночку. За раненым никто не вернулся.").format({"a": p.name()}))
		return
	dead.append(p)
	p.state = "dead"
	p.how = "не вернулся с вылазки" if not p.hero.fem else "не вернулась с вылазки"


# ---------- горе ----------
func _mourn(d: Person, from: String) -> void:
	note("death", [d], "%s: %s." % [d.name(), d.how])
	_spread("died", d, 1.0)
	for p in here():
		var b := p.tie(d)
		if b < FRIEND:
			p.feel("died", 0.4 + maxf(0.0, b) * 0.1)
			continue
		p.feel("friend_died", 0.5 + b * 0.07)
		p.remember(day, "friend_died", d.name(), 1.0)
		# одно горе за раз: в тот же день второй обет не дают
		if p.last("vow").get("day", -1) != day and p.last("retired").get("day", -1) != day:
			_grieve(p, d, from)


## Одна и та же смерть, разные люди: месть, уход, забота, обвинение или тренировки.
func _grieve(p: Person, d: Person, from: String) -> void:
	var q := p.q
	var m := p.m
	var left := here().filter(func(o: Person) -> bool: return o != p and p.tie(o) >= FRIEND)
	var c := choose({
		"revenge": [[q.anger * 0.75, "гнев сильнее страха"], [q.courage * 0.45, "не из робких"], [m.fight * 0.2, ""], [-m.hatred * 0.5, ""]],   # кто ненавидит Голос, мстит не врагу
		"quit": [[-9.0 if p.state == "retired" or not _may_quit() else 0.0, ""], [m.stress * 0.55, "силы кончились"], [(1.0 - q.grit) * 0.4, "внутри что-то сломалось"], [(1.0 - m.hope) * 0.3, "не верит, что станет лучше"]],
		"protect": [[q.attach * 0.6, "держится за тех, кто остался"], [q.empathy * 0.45, "чужая боль как своя"], [0.15 if not left.is_empty() else -0.6, ""]],
		"blame": [[(1.0 - m.trust) * 0.32, "давно не доверяет Голосу"], [q.anger * 0.25, "ищет виноватого"], [m.hatred * 0.6, "копил[|а] злость"], [0.2 if from == "вылазка" else 0.6, "это Голос послал туда людей" if from == "вылазка" else "Голос сам забрал своего"]],
		"train": [[q.duty * 0.55, "чувство долга"], [q.ambition * 0.45, "хочет стать сильнее"], [q.grit * 0.3, "умеет собраться"]],
		"mourn": [[0.45, "нужно время"], [q.grit * 0.25, "переживёт молча"], [(1.0 - q.anger) * 0.15, ""]]})
	var why := _why(p, c)
	match c.what:
		"revenge":
			p.goal = "revenge"
			p.goal_who = d.name()
			p.m.fight = minf(1.0, p.m.fight + 0.3)
		"quit":
			_retire(p, why)
			return
		"protect":
			var o: Person = left.reduce(func(a: Person, b: Person) -> Person: return a if p.tie(a) > p.tie(b) else b)
			p.goal = "protect"
			p.goal_who = o.name()
		"blame":
			p.m.hatred = minf(1.0, p.m.hatred + 0.3)
			p.m.trust *= 0.5
		"train":
			p.goal = "strong"
	var line: String = {"revenge": "клянётся отомстить", "protect": "теперь не отходит от друга по имени %s" % p.goal_who, "blame": "винит во всём Голос", "train": "тренируется до ночи, чтобы такое не повторилось", "mourn": "молча носит камни на могилу"}[c.what]
	note("grief", [p], "%s: %s. Погиб близкий человек, %s." % [p.name(), line, d.name()], why)
	p.remember(day, "vow", c.what, 0.9)


## В малом лагере должно хватать людей на лодку.
func _may_quit() -> bool:
	return not gentle or fighters().size() > 5 and day - _quit_day >= 3


func _retire(p: Person, why: Array) -> void:
	_quit_day = day
	p.state = "retired"
	p.goal = "teach"
	p.urgent = false
	note("retire", [p], _t(p, "{a} больше не выйдет в море. Теперь {job}.").format({"a": p.name(), "job": Content.life.jobs[p.hero.trade]}), why)
	p.remember(day, "retired", "", 0.9)


# ---------- Горнило ----------
## Сначала близкие решают, заступиться ли. deaf: послушает ли игрок.
func crucible(victim: Person, heir: Person, deaf: bool) -> bool:
	var spoke := false
	for p in here():
		if p == victim or p == heir and p.tie(victim) < FRIEND or p.tie(victim) < 2.0:
			continue
		var c := choose({
			"defend": [[p.tie(victim) * 0.08, "это друг"], [p.q.courage * 0.4, "не из робких"], [p.q.empathy * 0.35, "не может смотреть молча"], [p.m.trust * 0.15, "верит, что Голос услышит"]],
			"silent": [[0.35, ""], [p.m.fear * 0.7, "боится стать следующим"], [p.q.self * 0.5, "своя жизнь дороже"]]})
		if c.what == "defend":
			spoke = true
			note("defend", [p, victim], "%s встаёт перед Горнилом и просит пощадить. Имя жертвы: %s." % [p.name(), victim.name()], _why(p, c))
			p.remember(day, "defended", victim.name(), 0.9)
			victim.bind(p, 3.0)
			p.feel("ignored" if deaf else "spared")
	if spoke and not deaf:
		victim.feel("spared")
		victim.feel("crucible", 0.7)
		note("spared", [victim], "Голос отступает. %s остаётся жить." % victim.name())
		return false
	victim.state = "dead"
	victim.how = "Горнило забрало навсегда"
	note("crucible", [victim, heir], "Горнило: %s исчезает навсегда, опыт получает %s." % [victim.name(), heir.name()])
	heir.feel("crucible_got")
	heir.remember(day, "crucible_got", victim.name(), 1.0)
	_spread("crucible", victim, 0.6)
	return true


## Новость. Свидетели узнают сразу, остальные позже, из разговоров.
func _spread(kind: String, d: Person, part: float) -> void:
	_news += 1
	news.append({"id": _news, "kind": kind, "who": d, "day": day})
	for p in here():
		if kind == "died" or rng.randf() < part:
			_learn(p, news[-1])


func _learn(p: Person, n: Dictionary) -> void:
	if p.known.has("n%d" % n.id):
		return
	p.known["n%d" % n.id] = true
	if n.kind != "crucible":
		return
	var d: Person = n.who
	var b := p.tie(d)
	p.remember(day, "crucible", d.name(), 1.0 if b >= FRIEND else 0.6)
	if b >= FRIEND:
		p.feel("crucible_friend", 0.6 + b * 0.05)
		_grieve(p, d, "горнило")
	else:
		p.feel("crucible_foe" if b <= FOE else "crucible")


# ---------- память ----------
## Насколько опасно испытание: видно игроку заранее. Возвращает {ok, part, lost} в сумме 1.
func ritual_risk(p: Person, mage: bool) -> Dictionary:
	var near := here().filter(func(o: Person) -> bool: return o != p and o.tie(p) >= FRIEND).size()
	var ready: float = 0.38 + p.q.grit * 0.4 + p.m.hope * 0.2 + minf(near, 3) * 0.06 + (0.1 if mage else 0.0) - p.m.stress * 0.35 - p.m.guilt * 0.2 - 0.05 * int(p.hero.stars)
	var ok := clampf(ready, 0.08, 0.9)
	var lost := clampf((1.0 - ok) * (0.45 - p.m.live * 0.35), 0.02, 0.3)
	return {"ok": ok, "part": 1.0 - ok - lost, "lost": lost}


func ritual(p: Person, mage: bool) -> String:
	var r := ritual_risk(p, mage)
	var x := rng.randf()
	ritual_at = day + 5 * int(p.hero.stars)
	var why := [_t(p, "стойкость %d из 10" % roundi(p.q.grit * 10.0)), "риск погибнуть был %d%%" % roundi(r.lost * 100.0)]
	if x < r.ok:
		p.hero.stars = mini(5, int(p.hero.stars) + 1)
		p.feel("memory_ok")
		var s := int(p.hero.stars)
		var what: String = "Дом: %s. %s" % [p.hero.home[1], p.hero.kin] if s == 2 else p.hero.witness if s == 3 else p.hero.secret
		if s >= 4:
			p.feel("failed", 0.8)
		if p.goal in ["dream", "survive"]:
			p.goal = "home"
		p.rest = 4
		note("memory", [p], "%s вспоминает. %s" % [p.name(), what], why)
		p.remember(day, "memory", what, 1.0)
		return "ok"
	if x < r.ok + r.part:
		p.feel("memory_part")
		p.rest = 8
		note("memory_part", [p], _t(p, "{a} просыпается с криком. [Вспомнил|Вспомнила] только обрывки и теперь боится спать.").format({"a": p.name()}), why)
		p.remember(day, "nightmare", "", 0.9)
		return "part"
	p.state = "dead"
	p.how = "не вернулся из собственного воспоминания" if not p.hero.fem else "не вернулась из собственного воспоминания"
	for o in here():
		o.feel("memory_lost", 0.3 + maxf(0.0, o.tie(p)) * 0.07)
	_mourn(p, "зал")
	return "lost"


# ---------- обычный день ----------
## Один день поселения. Можно считать по человеку за кадр: day_start, потом day_one для каждого.
func pass_day() -> void:
	day_start()
	for p in here():
		day_one(p)


func day_start() -> void:
	day += 1
	asks.clear()
	if day % 30 == 0:
		tidy()


func day_one(p: Person) -> void:
	if not p.here():
		return
	p.fade()
	_talk(p)
	if p.urgent or (day + p.id()) % 5 == 0:   # крупные решения: после важного события или раз в пять дней
		p.urgent = false
		_ponder(p)


## Одна встреча в день. Чаще с теми, кого знает; одиночка ищет людей реже.
func _talk(p: Person) -> void:
	if rng.randf() > 0.45 + p.q.attach * 0.4:
		return
	var o: Person = null
	var top := -INF
	for i in 4:
		var x: Person = people[rng.randi() % people.size()]
		if x == p or not x.here():
			continue
		var v := p.tie(x) * 0.25 + rng.randf() * 2.0 + (3.0 if p.last("was_saved").get("who", "") == x.name() and not p.known.has("t%s" % x.id()) else 0.0)
		if v > top:
			top = v
			o = x
	if o == null:
		return
	var b := p.tie(o)
	var first := not p.ties.has(str(o.id()))
	var kind := ""
	var about := ""
	var why: Array = []
	# благодарность за спасение
	var sav := p.last("was_saved")
	if sav.get("who", "") == o.name() and not p.known.has("t%s" % o.id()):
		p.known["t%s" % o.id()] = true
		kind = "thanks"
		why = [_t(o, "[спас|спасла] на вылазке, день %d" % sav.day)]
		o.feel("thanks")
		p.bind(o, 1.0)
		o.bind(p, 2.0)
	# новость, которой собеседник ещё не знает
	if kind == "":
		for n: Dictionary in news.slice(-12):
			if n.kind == "crucible" and p.known.has("n%d" % n.id) and not o.known.has("n%d" % n.id) and rng.randf() < 0.3 + p.m.hatred * 0.5 + p.q.empathy * 0.2 - p.m.fear * 0.3:
				kind = "crucible"
				about = n.who.name()
				why = ["не может молчать о том, что [видел|видела]" if p.m.hatred < 0.3 else "хочет, чтобы знали все"]
				note("gossip", [p, o], (Content.life.talk.crucible[0] as String).format({"a": p.name(), "b": o.name(), "c": about}), [_t(p, why[0])])
				_learn(o, n)
				p.bind(o, 0.6)
				return
	if kind == "":
		var clash: float = (p.q.anger + o.q.anger) * 0.1 + p.m.stress * 0.1 - b * 0.03 + absf(p.m.hatred - o.m.hatred) * 0.25 + (p.q.self - 0.5) * 0.1
		if not first and rng.randf() < clash:
			kind = "quarrel"
			var loss := p.last("friend_died")
			about = loss.get("who", "")
			why = ["разошлись в том, можно ли верить Голосу" if absf(p.m.hatred - o.m.hatred) > 0.3 else "вспыльчивый нрав" if p.q.anger > 0.65 or o.q.anger > 0.65 else "устали и на взводе" if p.m.stress > 0.5 else "свой интерес дороже" if p.q.self > 0.65 else "давние обиды" if b < 0.0 else "слово за слово"]
			var hit: float = -1.6 - (p.q.anger + o.q.anger) * 1.2
			p.bind(o, hit)
			o.bind(p, hit)
			p.feel("quarrel")
			o.feel("quarrel")
		elif o.m.stress > 0.55 and p.q.empathy > 0.5 and b > 0.0:
			kind = "comfort"
			why = ["видит, что человеку плохо"]
			o.feel("comfort")
			o.bind(p, 1.5)
			p.bind(o, 0.5)
		else:
			var like: float = 0.75 + (p.q.empathy + o.q.empathy) * 0.35 - absf(p.q.anger - o.q.anger) * 0.8 - absf(p.q.duty - o.q.duty) * 0.4
			p.bind(o, like)
			o.bind(p, like * 0.9)
			p.feel("rested", 0.3)
			if p.m.hatred > 0.4 and o.m.hatred > 0.3:
				kind = "voice_bad"
			elif p.m.faith > 0.6:
				kind = "voice_good"
			elif not p.last("friend_died").is_empty() and rng.randf() < 0.25:
				kind = "dead"
				about = p.last("friend_died").who
			elif not p.last("memory").is_empty() and rng.randf() < 0.3:
				kind = "memory_talk"
	if first:
		note("meet", [p, o], _line("meet", p, o, about))
	elif kind != "" and (kind in ["thanks", "quarrel"] or rng.randf() < 0.25):
		note(kind, [p, o], _line("quarrel" if kind == "quarrel" and about != "" else kind, p, o, about), why)
	for x: Array in [[p, o], [o, p]]:
		var now: float = x[0].tie(x[1])
		var key := "f%s" % x[1].id()
		if b < FRIEND and now >= FRIEND and not x[0].known.has(key):
			x[0].known[key] = true
			if not x[1].known.has("f%s" % x[0].id()) and x[1].tie(x[0]) >= FRIEND * 0.6:
				x[1].known["f%s" % x[0].id()] = true
				note("friend", [p, o], _line("friend", p, o, ""), ["много времени вместе" if kind != "thanks" else "одному из них спасли жизнь"])
		elif b > FOE and now <= FOE and not x[0].known.has("e%s" % x[1].id()):
			x[0].known["e%s" % x[1].id()] = true
			x[1].known["e%s" % x[0].id()] = true
			note("foe", [p, o], _line("foe", p, o, ""), why)


func _line(kind: String, a: Person, b: Person, c: String) -> String:
	var l: Array = Content.life.talk[kind]
	var i := rng.randi() % l.size()
	if kind == "quarrel":
		i = 0 if c != "" else 1
	return (l[i] as String).format({"a": a.name(), "b": b.name(), "c": c, "home": a.hero.home[1]})


## Большое решение: жить как жил, попросить, уйти на покой, вернуться, собрать несогласных.
func _ponder(p: Person) -> void:
	if p.state == "retired":
		var fr := _friend(p, fighters())
		var c := choose({"stay": [[0.9, ""], [p.m.stress * 0.8, ""]], "back": [[p.m.fight * 0.5, "снова хочет сражаться"], [p.m.hope * 0.3, "верит в лучшее"], [0.35 * p.q.attach if fr else 0.0, "друг всё ещё выходит в море: %s" % (fr.name() if fr else "")], [p.q.duty * 0.25, "чувство долга"]]})
		if c.what == "back" and p.m.stress < 0.25:
			p.state = "fighter"
			p.goal = "protect" if fr else "strong"
			p.goal_who = fr.name() if fr else ""
			note("return", [p], "%s снова берёт оружие." % p.name(), _why(p, c))
		return
	var losses: int = p.mem.filter(func(r: Dictionary) -> bool: return r.kind == "friend_died").size()
	var like := here().filter(func(o: Person) -> bool: return o != p and p.tie(o) >= 1.5 and o.m.hatred > 0.35)
	var list := {
		"stay": [[1.05, ""], [-p.m.hatred * 0.5, ""], [p.m.fight * 0.25, ""], [p.m.hope * 0.2, ""], [p.q.duty * 0.15, ""], [p.m.fear * 0.2, ""]],
		"rest": [[0.35 if gentle else 0.0, ""], [p.m.stress * 1.25, "[измотан|измотана]"], [0.5 if p.hurt > 0 else 0.0, "рана ещё не зажила"], [p.m.trust * 0.15, "верит, что Голос услышит"], [-2.0 if day - p.asked < 6 or not asks.is_empty() or p.rest > 0 else 0.0, ""]],
		"quit": [[p.m.stress * 0.7, "силы кончились"], [losses * 0.22, "слишком много потерь: %d" % losses], [p.q.self * 0.3, "хочет дожить до старости"], [(1.0 - p.m.fight) * 0.35, "не видит смысла сражаться"], [0.3 if p.goal == "survive" else -0.4 if p.goal in ["revenge", "protect", "home"] else 0.0, "хочет просто выжить"]],
		"rise": [[p.m.hatred * 1.1, "ненавидит Голос"], [p.q.courage * 0.3, "не из робких"], [minf(like.size(), 3) * 0.18, "рядом есть единомышленники: %d" % like.size()], [-p.m.fear * 0.5, ""], [-1.5 if p.group > 0 or like.is_empty() or p.m.hatred < 0.4 else 0.0, ""]],
		"leave": [[p.m.hatred * 0.8, "ненавидит Голос"], [(1.0 - p.m.trust) * 0.4, "больше не верит ни слову"], [0.3 if p.group > 0 else -0.6, "вместе с единомышленниками"], [-p.m.fear * 0.6, ""]],
	}
	if gentle:
		list.erase("rise")
		list.erase("leave")
	if not _may_quit():
		list.erase("quit")
	var c := choose(list)
	var why := _why(p, c)
	match c.what:
		"rest":
			p.asked = day
			asks.append({"who": p, "what": "rest"})
			note("ask", [p], "%s просит несколько дней отдыха." % p.name(), why)
		"quit":
			_retire(p, why)
		"rise":
			var o: Person = like[0]
			p.group = o.group if o.group > 0 else groups + 1
			groups = maxi(groups, p.group)
			o.group = p.group
			note("rise", [p, o], "%s и %s собирают тех, кто больше не хочет слушать Голос." % [p.name(), o.name()], why)
		"leave":
			p.state = "left"
			p.how = "ушёл из поселения" if not p.hero.fem else "ушла из поселения"
			note("leave", [p], "%s уходит из поселения." % p.name(), why)
			for q in here():
				if q.tie(p) >= FRIEND:
					q.feel("lost", 0.7)


## Ответ игрока на просьбу.
func answer(a: Dictionary, yes: bool) -> void:
	var p: Person = a.who
	p.feel("granted" if yes else "denied")
	p.remember(day, "granted" if yes else "denied", "", 0.5)
	if yes:
		p.rest = 5
	note("answer", [p], "Голос %s. %s %s." % ["соглашается" if yes else "отказывает", p.name(), "отдыхает" if yes else _t(p, "[запомнил|запомнила] это")])


func feast() -> void:
	for p in here():
		p.feel("feast")
	note("feast", [], "Сегодня в лагере пир.")


func _why(p: Person, c: Dictionary) -> Array:
	return c.why.map(func(t: String) -> String: return _t(p, t))


## Мелочи старше месяца стираются, важное остаётся навсегда.
func tidy() -> void:
	journal = journal.filter(func(e: Dictionary) -> bool: return e.day > day - 30 or not e.kind in SMALL)
	news = news.filter(func(n: Dictionary) -> bool: return n.day > day - 60)


## История одного человека из общего журнала.
func story(p: Person) -> Array[Dictionary]:
	return journal.filter(func(e: Dictionary) -> bool: return e.who.has(p.name()))
