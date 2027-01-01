class_name Camp
extends RefCounted
## Лагерь между вылазками: связывает людей игрока (HeroStore) с их жизнью (Life).
## Настоящие события вылазки становятся памятью и чувствами, потом проходит несколько дней.

static var DAYS := int(Content.camp.numbers.days)               ## дней между вылазками
static var MOST := int(Content.camp.numbers.most_days * Content.camp.numbers.parts)     ## дальше (двое суток) лагерь ждёт
static var LOG := int(Content.camp.numbers.log)                 ## записей в летописи одного человека
## Что остаётся в летописи человека и что показывать вечером: чем больше, тем важнее.
static var WORTH: Dictionary = Content.life.worth

var store: HeroStore
var life := Life.new()
var routine: Routine
var builds: Build
var _of: Dictionary = {}


func _init(s: HeroStore) -> void:
	store = s
	var c := s.camp
	life.gentle = true
	life.day = int(c.get("day", 0))
	life._quit_day = int(c.get("quit", -9))
	life._news = int(c.get("news", 0))
	life.rng.seed = hash("%d %d" % [life.day, s.runs])
	for h: Dictionary in s.list:
		_add(h)
	builds = Build.new(s)
	routine = Routine.new(self)


func _add(h: Dictionary) -> Person:
	var rng := RandomNumberGenerator.new()
	rng.seed = h.id
	var p := Person.new(h, rng)
	life.add(p)
	_of[h.id] = p
	return p


func of(id: int) -> Person:
	return _of.get(id)


func keep() -> void:
	for p in life.people:
		if p.here():
			p.keep()
	store.camp.merge({"day": life.day, "quit": life._quit_day, "news": life._news, "seen": int(Time.get_unix_time_from_system())}, true)
	store.save()


## Вылазка кончилась. so: что было на самом деле. Возвращает записи вечера, самые важные первыми.
func evening(so: Sortie) -> Array:
	# игру сворачивали посреди вылазки: остальные в лагере тем временем жили
	store.camp.report = {}
	catch_up(so.heroes.map(func(b: Body) -> int: return b.hero.id))
	var from := life.journal.size()
	var team: Array[Person] = []
	for b in so.heroes:
		var p := of(b.hero.id)
		if p == null:   # погибшего уже убрали из списка людей, но друзья его помнят
			p = _add(b.hero)
		team.append(p)
		if b.aboard:
			p.runs += 1
			p.m.trust = clampf(p.m.trust + b.trust_d, 0.0, 1.0)
	var won := so.won()
	var where: String = Content.isles[so.start.place].name
	for i in team.size():
		var p := team[i]
		var b := so.heroes[i]
		if not b.aboard:
			p.state = "dead"
			p.how = "не вернулась с вылазки" if p.hero.fem else "не вернулся с вылазки"
			continue
		p.feel("won" if won else "lost")
		p.remember(life.day, "won" if won else "lost", "", 0.3)
		if b.falls > 0:
			p.feel("wounded", 0.7)
			p.hurt = 2
			write(p, Content.say("Вылазка %d, %s. [Лежал тяжело раненым, но выжил|Лежала тяжело раненой, но выжила]." % [store.runs, where], p.hero.fem))
		for j in team.size():
			if j != i and so.heroes[j].aboard:
				p.bind(team[j], 0.5)
	for d in so.deeds:
		var a := of(d.who)
		var o := of(d.whom)
		if a == null:
			continue
		match d.kind:
			"saved":
				if a.here():
					a.feel("has_saved")
					a.remember(life.day, "has_saved", o.name(), 0.8)
					write(a, Content.say("Вылазка %d. [Спас|Спасла] раненого, его имя %s." % [store.runs, o.name()], a.hero.fem))
				if o.here():
					o.feel("was_saved")
					o.remember(life.day, "was_saved", a.name(), 1.0)
					if o.tie(a) < Life.FRIEND:   # друзья благодарят без слов
						o.known.erase("t%s" % a.id())
			"fled":
				write(a, Content.say("Вылазка %d. [Дрогнул|Дрогнула] и [отступил|отступила]." % store.runs, a.hero.fem))
			"giant":
				write(a, Content.say("Вылазка %d. [Свалил|Свалила] громилу." % store.runs, a.hero.fem))
			"left":   # брошен на берегу: видели все, кто уплыл
				for p in team:
					if p.here() and p.tie(a) > 0.0:
						p.feel("ignored", 0.8)
	var lost := team.filter(func(p: Person) -> bool: return p.state == "dead")
	if not lost.is_empty():
		life.note("fallen", [], "Не вернулись: %s." % ", ".join(lost.map(func(p: Person) -> String: return p.name())) if lost.size() > 1 else "%s." % Content.say("Не [вернулся|вернулась] %s" % lost[0].name(), lost[0].hero.fem))
	for p in lost:
		var seen := life.journal.size()
		life._mourn(p, "вылазка")
		var close := life.here()
		if close.is_empty() or life.journal.slice(seen).any(func(e: Dictionary) -> bool: return e.kind in ["grief", "retire"]):
			continue
		# друзей не нашлось, но кто-то всё равно придёт
		var one: Person = close.reduce(func(a: Person, b: Person) -> Person: return a if a.tie(p) + a.q.empathy >= b.tie(p) + b.q.empathy else b)
		life.note("stone", [one, p], "%s кладёт камень на берегу. Имя на камне: %s." % [one.name(), p.name()], ["знали друг друга недолго, но забыть не выходит" if one.tie(p) >= 0.0 else "не дружили, и теперь уже не помириться"])
	pass_days(DAYS)
	var top := _tell(life.journal.slice(from))
	keep()
	return top


## Важное уходит в летописи людей, самое заметное показывается вечером.
func _tell(list: Array) -> Array:
	for e: Dictionary in list:
		_to_logs(e)
	list = list.filter(func(e: Dictionary) -> bool: return WORTH.get(e.kind, 0) > 0 and e.kind != "death")
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return WORTH[a.kind] > WORTH[b.kind])
	var top: Array = []
	for e: Dictionary in list:   # не больше двух записей одного вида
		if top.size() < 6 and top.filter(func(x: Dictionary) -> bool: return x.kind == e.kind).size() < 2:
			top.append(e)
	store.camp.evening = top
	return top


## Обычные дни при игроке: работают, тренируются, но сами за добычей не ходят.
func pass_days(n: int) -> void:
	# просьба одна за вечер: остаётся последняя, прежняя без ответа забывается
	store.camp.ask = {}
	routine.fresh()
	for i in n * Routine.PARTS:
		routine.quarter(false)


## Ночь: разговоры, раздумья, просьбы.
func night() -> void:
	life.pass_day()
	for a in life.asks:
		var said := life.journal.filter(func(e: Dictionary) -> bool: return e.kind == "ask")
		store.camp.ask = {"id": a.who.id(), "why": said[-1].why}


## Игрока не было: лагерь жил сам. Никто не умер и не ушёл на покой. busy: кто в это время на вылазке.
## Возвращает, сколько четвертей дня прошло. Рассказ лежит в store.camp.report.
func catch_up(busy: Array = []) -> int:
	if HeroStore.lab:
		return 0
	var sec := Absence.gone()
	var one := 86400 / Routine.PARTS / int(HeroRules.now.camp)
	var n := mini(sec / one, MOST)
	if n < 1:
		return 0
	Absence.spend(sec if n == MOST else n * one)
	live(n, busy)
	return n


## Лагерь живёт сам n четвертей дня.
func live(n: int, busy: Array = []) -> void:
	var off := life.people.filter(func(p: Person) -> bool: return busy.has(p.id()) and p.here())
	var was := off.map(func(p: Person) -> String: return p.state)
	for p: Person in off:
		p.state = "out"
	if not life.here().is_empty():
		var quit := life._quit_day
		var from := life.journal.size()
		routine.fresh()
		for i in n:
			life._quit_day = life.day + 1
			routine.quarter(true)
		life._quit_day = quit
		_tell(life.journal.slice(from))
		store.camp.report = routine.rep
		store.camp.unread = true
	for i in off.size():
		off[i].state = was[i]
	keep()


func answer(yes: bool) -> void:
	var a: Dictionary = store.camp.get("ask", {})
	var p := of(int(a.get("id", 0)))
	if p:
		life.answer({"who": p, "what": "rest"}, yes)
		if yes:
			p.rest = DAYS + 1
			store.team.erase(p.id())
	store.camp.ask = {}
	keep()


func _to_logs(e: Dictionary) -> void:
	if WORTH.get(e.kind, 0) < 6 or e.kind == "death":
		return
	for n: String in e.who:
		for p in life.people:
			if p.name() == n and p.here():
				write(p, e.text)


func write(p: Person, text: String) -> void:
	var l: Array = p.hero.log
	if l.is_empty() or l[-1].text != text:
		l.append({"day": life.day, "text": text})
	if l.size() > LOG:
		l.remove_at(1)


## Готов ли человек плыть: {go, text, why}. Один и тот же вечер даёт один и тот же ответ.
func ready(id: int) -> Dictionary:
	var p := of(id)
	if p == null:
		return {"go": false, "text": "", "why": ""}
	if p.state == "retired":
		return {"go": false, "text": Content.say("На покое: %s" % Content.life.jobs[p.hero.trade], p.hero.fem), "why": ""}
	if p.rest > 0 and life.fighters().size() > HeroStore.TEAM:
		return {"go": false, "text": "Отдыхает до следующего вечера", "why": ""}
	var team: Array[Person] = []
	for i: int in store.team:
		if i != id and _of.has(i):
			team.append(_of[i])
	var w := life.willing(p, team)
	var v := 0.0
	var no := ["", 0.0]
	var yes := ["", 0.0]
	for a: Array in w.go:
		v += a[0]
		if a[0] > yes[1] and a[1] != "":
			yes = [a[1], a[0]]
	for a: Array in w.no:
		v -= a[0]
		if a[0] > no[1]:
			no = [a[1], a[0]]
	v += (hash("%d %d" % [id, life.day]) % 100) * 0.001
	var fem: bool = p.hero.fem
	if v < 0.35 and life.fighters().size() > HeroStore.TEAM:
		return {"go": false, "text": Content.say("[Отказался|Отказалась] плыть: %s" % no[0], fem), "why": no[0]}
	if v < 0.6:
		return {"go": true, "text": Content.say("Поплывёт нехотя: %s" % no[0], fem), "why": no[0]}
	return {"go": true, "text": Content.say("Готов[|а] плыть: %s" % yes[0], fem), "why": yes[0]}


## Что люди сказали о новых постройках: остаётся на вкладке «Лагерь», сильное уходит в летопись.
func heard(list: Array[Dictionary]) -> void:
	store.camp.said = list
	for o in list:
		if o.event != "" and life.rng.randf() < 0.5:
			write(of(o.id), "%s: «%s»" % [Content.camp.builds[o.build].name, o.text])
	keep()


## Одна фраза о том, как человек относится к Голосу.
func feeling(id: int) -> String:
	var p := of(id)
	if p == null:
		return ""
	var m := p.m
	var t := "Ненавидит Голос" if m.hatred > 0.6 else "Зол[|а] на Голос" if m.hatred > 0.35 else "Боится Голоса" if m.fear > 0.45 else "Верит Голосу как себе" if m.trust > 0.8 else "Доверяет Голосу" if m.trust > 0.6 else "Присматривается к Голосу" if m.trust > 0.38 else "Не доверяет Голосу"
	if m.stress > 0.65:
		t += ", [измотан|измотана]"
	elif m.stress > 0.4:
		t += ", [устал|устала]"
	elif m.hope > 0.65:
		t += ", [полон|полна] надежды"
	return Content.say(t, p.hero.fem) + "."


func aim(id: int) -> String:
	var p := of(id)
	match p.goal if p else "dream":
		"revenge": return "Хочет отомстить за погибшего по имени %s." % p.goal_who
		"protect": return "Бережёт друга по имени %s." % p.goal_who
		"strong": return "Хочет стать сильнее."
		"teach": return "Помогает тем, кто ещё сражается."
		"home": return "Ищет дорогу домой."
	return ""
