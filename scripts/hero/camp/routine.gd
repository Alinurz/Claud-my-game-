class_name Routine
extends RefCounted
## Распорядок лагеря: чем каждый занят утром и днём, кто с кем сам уходит за добычей, что строят, когда пируют.
## День из четырёх частей: утро, день, вечер, ночь. Каждый сам выбирает дело, причины как в Life.choose.
## Без игрока ходят только в подземелья и на пройденные ступени: могут вернуться ранеными или пустыми, но живыми.

static var PARTS := int(Content.camp.numbers.parts)
static var BUILD_MAX := int(Content.camp.numbers.build_max)
var camp: Camp
var life: Life
var store: HeroStore
var rng: RandomNumberGenerator
var busy: Array = []          ## номера тех, кто сейчас на вылазке с игроком
var rep: Dictionary = {}      ## что рассказать игроку
var _c: Dictionary = Content.camp


func _init(c: Camp) -> void:
	camp = c
	life = c.life
	store = c.store
	rng = life.rng
	store.camp.merge({"part": 0, "food": 0, "wood": 0, "built": {}, "plan": "", "labour": 0.0, "feast": -9})
	fresh()


func fresh() -> void:
	rep = {"days": 0.0, "trips": [], "who": {}, "food": 0, "wood": 0, "crystals": 0, "built": [], "ups": [], "feasts": 0}


func built(what: String) -> int:
	return int(store.camp.built.get(what, 0))


## Прошла четверть дня.
func quarter(trips: bool) -> void:
	var part := int(store.camp.part)
	rep.days += 1.0 / PARTS
	match part:
		0, 1:
			var out: Array[Person] = []
			if part == 1 and trips:
				out = _trip()
			for p in life.here():
				if not out.has(p):
					_act(p, decide(p))
		2:
			_feast()
		3:
			camp.night()
			_heal()
	store.camp.part = (part + 1) % PARTS


# ---------- кто чем занят ----------
## Выбор дела: {what, why}. Ничего не меняет.
func decide(p: Person) -> Dictionary:
	var trade: String = p.hero.trade
	var w: Dictionary = _c.work[trade]
	var q := p.q
	var m := p.m
	var was: String = p.hero.get("doing", {}).get("what", "")
	var sick := life.here().filter(func(o: Person) -> bool: return o != p and o.hurt > 0)
	var fr := life._friend(p, life.here())
	var top := cap()
	var plan := project()
	var list := {
		"work": [[0.45, ""], [q.duty * 0.5, "чувство долга"], [0.25 if w.has("food") and int(store.camp.food) < life.people.size() * 2 else 0.0, "еды мало"], [-m.stress * 0.4, ""]],
		"train": [[0.15, ""], [q.ambition * 0.55, "хочет стать сильнее"], [m.fight * 0.25, "рвётся в бой"], [0.3 if p.goal == "strong" else 0.25 if p.goal == "revenge" else 0.0, "[дал|дала] себе слово"], [-m.stress * 0.5, ""], [-9.0 if p.state == "retired" else 0.0, ""], [-0.4 if int(p.hero.level) >= top else 0.0, ""]],
		"rest": [[0.24, ""], [m.stress * 1.1, "[измотан|измотана]"], [1.2 if p.rest > 0 else 0.0, "Голос разрешил отдохнуть"], [q.self * 0.2, "бережёт силы"]],
		"sit": [[0.27, ""], [q.attach * 0.45, "тянется к людям"], [0.15 if fr else 0.0, "рядом друг: %s" % (fr.name() if fr else "")], [(1.0 - q.ambition) * 0.25, "никуда не спешит"]]}
	if plan != "":
		list["build"] = [[0.3, ""], [0.35 if w.has("wood") else 0.0, "умеет обращаться с деревом"], [q.duty * 0.3, "лагерю это нужно"], [-m.stress * 0.4, ""]]
	if not sick.is_empty():
		list["nurse"] = [[-0.05, ""], [q.empathy * 0.7, "чужая боль как своя"], [0.6 if w.has("heal") else 0.0, "это [его|её] ремесло"], [0.5 if sick.any(func(o: Person) -> bool: return p.tie(o) >= Life.FRIEND) else 0.0, "там друг"]]
	if p.hurt > 0:
		return {"what": "heal", "why": ["рана ещё не зажила"]}
	if list.has(was):
		list[was].append([-0.22, ""])   # одно и то же весь день надоедает
	var c := life.choose(list)
	return {"what": c.what, "why": life._why(p, c)}


## Готовое описание: что человек делает прямо сейчас.
func now(p: Person) -> String:
	var d: Dictionary = p.hero.get("doing", {})
	if d.is_empty():
		return ""
	var t: String = _c.work[p.hero.trade].now if d.what == "work" else _c.other[d.what][1]
	return t + (". Почему: %s" % "; ".join(d.why) if not d.why.is_empty() else "")


func _act(p: Person, d: Dictionary) -> void:
	p.hero["doing"] = d
	var id := str(p.id())
	if not rep.who.has(id):
		rep.who[id] = {}
	rep.who[id][d.what] = int(rep.who[id].get(d.what, 0)) + 1
	var w: Dictionary = _c.work[p.hero.trade]
	match d.what:
		"work":
			_store("food", w.get("food", 0))
			_store("wood", w.get("wood", 0))
			if w.has("find") and rng.randf() < w.find:
				_store("crystals", 1)
			if w.has("cheer") or w.has("calm"):
				for o in life.here():
					o.m.stress = maxf(0.0, o.m.stress - 0.006)
			if w.has("teach"):
				for o in life.here():
					if o != p and o.hero.get("doing", {}).get("what", "") == "train":
						_exp(o, 0.6)
		"build":
			_build(2.0 if w.has("wood") else 1.0)
		"train":
			_exp(p, _c.trip.train_exp * (1.0 + 0.3 * built("yard")))
			p.m.stress = minf(1.0, p.m.stress + 0.01)
		"rest", "sit":
			p.feel("rested", 0.2)
			var fr := life._friend(p, life.here())
			if d.what == "sit" and fr:
				p.bind(fr, 0.2)
				fr.bind(p, 0.2)
		"nurse":
			var sick := life.here().filter(func(o: Person) -> bool: return o != p and o.hurt > 0)
			if not sick.is_empty():
				var o: Person = sick.reduce(func(a: Person, b: Person) -> Person: return a if p.tie(a) >= p.tie(b) else b)
				o.bind(p, 0.5)
				o.feel("comfort", 0.5)
				if rng.randf() < (0.6 if w.has("heal") else 0.3):
					o.hurt -= 1


## Дробный опыт копится, целый идёт человеку. Без игрока никто не уходит далеко вперёд пройденного.
func cap() -> int:
	return mini(store.depth + 2, HeroStore.MAX_LEVEL)


func _exp(p: Person, x: float) -> void:
	var h := p.hero
	if int(h.level) >= cap():
		return
	h["part_exp"] = float(h.get("part_exp", 0.0)) + x
	var n := int(h.part_exp)
	h.part_exp -= n
	if HeroStore.grow(h, n) > 0:
		if not rep.ups.has(h.name):
			rep.ups.append(h.name)
		camp.write(p, "Уровень %d. Окреп%s без вылазок с Голосом." % [h.level, "ла" if h.fem else ""])


func _store(what: String, n: int) -> void:
	if n == 0:
		return
	n = maxi(1, roundi(n * HeroRules.k("loot")))
	if what == "crystals":
		n = mini(n, int(_c.trip.most_crystals) - int(rep.crystals))
		store.crystals += n
	else:
		store.camp[what] = int(store.camp[what]) + n
	rep[what] = int(rep[what]) + n


# ---------- стройка ----------
## Что строят сейчас. Игрок может выбрать сам, иначе люди берутся за то, чего больше не хватает.
func project() -> String:
	var plan: String = store.camp.plan
	if plan != "" and store.camp.get("paid", false):
		return plan
	if plan == "" or built(plan) >= BUILD_MAX:
		plan = _need()
	if plan == "" or int(store.camp.wood) < int(_c.wood[built(plan)]):
		return ""
	return plan


func _need() -> String:
	var hurt := life.here().filter(func(p: Person) -> bool: return p.hurt > 0).size()
	var tired: float = life.here().reduce(func(a: float, p: Person) -> float: return a + p.m.stress, 0.0) / maxi(life.here().size(), 1)
	var v := {"tents": 0.4 + tired, "kitchen": 0.55, "hospital": 0.35 + 0.25 * hurt, "yard": 0.45}
	var best := ""
	var top := -INF
	for k: String in v:
		if built(k) < BUILD_MAX and v[k] - built(k) * 0.5 > top:
			top = v[k] - built(k) * 0.5
			best = k
	return best


func _build(k: float) -> void:
	var plan := project()
	if plan == "":
		return
	var at := built(plan)
	if not store.camp.get("paid", false):   # дерево берут со склада, когда берутся за дело
		store.camp.wood = int(store.camp.wood) - int(_c.wood[at])
		store.camp.plan = plan
		store.camp.paid = true
	store.camp.labour = float(store.camp.labour) + k
	if store.camp.labour < float(_c.labour[at]):
		return
	store.camp.built[plan] = at + 1
	store.camp.merge({"labour": 0.0, "paid": false, "plan": ""}, true)
	rep.built.append(plan)
	life.note("built", [], "Построили сами: %s, ступень %d." % [(_c.builds[plan].name as String).to_lower(), at + 1])
	for p in life.here():
		p.feel("rested", 0.6)


# ---------- вечер и ночь ----------
func _feast() -> void:
	var price := int(life.here().size() * (2.0 - 0.3 * built("kitchen")))
	var cook := life.here().any(func(p: Person) -> bool: return Content.job(p.hero.trade, "feeds"))
	if life.here().size() < 2 or int(store.camp.food) < price or life.day - int(store.camp.feast) < (3 if cook else 4):
		return
	store.camp.food = int(store.camp.food) - price
	store.camp.feast = life.day
	rep.feasts += 1
	life.feast()
	for i in built("kitchen"):
		for p in life.here():
			p.feel("feast", 0.35)


func _heal() -> void:
	for p in life.here():
		p.m.stress = maxf(0.0, p.m.stress - 0.008 * built("tents"))
		if p.hurt > 0 and rng.randf() < 0.33 * built("hospital"):
			p.hurt -= 1


# ---------- за добычей ----------
## Кто-то зовёт остальных, каждый решает сам. Возвращает ушедших.
func _trip() -> Array[Person]:
	var out: Array[Person] = []
	if store.depth < 1:
		return out
	var able := life.fighters().filter(func(p: Person) -> bool: return p.hurt == 0 and p.rest == 0 and p.m.stress < 0.6)
	if able.size() < 3:
		return out
	var poor := int(store.camp.food) < life.here().size() * 2 or int(store.camp.wood) < 14
	var lead: Person = null
	var lead_why: Array = []
	var top := 0.0
	for p: Person in able:
		var c := life.choose({"call": [[p.q.ambition * 0.45, "хочет показать себя"], [p.q.courage * 0.35, "не сидится на месте"], [0.25 if poor else 0.0, "в лагере пустые кладовые"], [p.m.fight * 0.2, ""], [-p.m.stress * 0.6, ""], [-0.4 if int(p.hero.get("out", -9)) >= life.day - 1 else 0.0, ""]], "stay": [[0.62, ""]]})
		if c.what == "call" and c.sum > top:
			top = c.sum
			lead = p
			lead_why = life._why(p, c)
	if lead == null:
		return out
	out.append(lead)
	able.erase(lead)
	able.sort_custom(func(a: Person, b: Person) -> bool: return a.tie(lead) > b.tie(lead))
	for p: Person in able:
		if out.size() >= 5:
			break
		var c := life.choose({"go": [[0.4, ""], [p.tie(lead) * 0.08, "зовёт друг"], [p.q.courage * 0.3, "не из робких"], [p.q.duty * 0.25, "чувство долга"]], "stay": [[0.45, ""], [p.m.stress * 0.8, "[устал|устала]"], [p.q.anxiety * 0.3, "тревожно"], [0.25 if int(p.hero.get("out", -9)) >= life.day - 1 else 0.0, "только что [ходил|ходила]"]]})
		if c.what == "go":
			out.append(p)
	if out.size() < 3:
		out.clear()
		return out
	_go(out, lead, lead_why)
	return out


func _go(team: Array[Person], lead: Person, why: Array) -> void:
	var t: Dictionary = _c.trip
	var mean: float = team.reduce(func(a: float, p: Person) -> float: return a + int(p.hero.level), 0.0) / team.size()
	var cave := rng.randf() < 0.55
	var hole: Dictionary = _c.places[life.day % (_c.places as Array).size()]
	var at := 1 if cave else clampi(roundi(mean) - rng.randi() % 2, 1, store.depth)
	var where: String = hole.name if cave else "%s, опасность %d" % [Content.isles[Content.place].name, at]
	var force := 0.0
	for p in team:
		force += (0.75 + 0.5 * float(Content.trades[p.hero.trade].craft)) * (1.0 + 0.1 * (int(p.hero.level) - 1)) * (1.0 - 0.3 * p.m.stress)
	var foe := 3.1 * (1.0 + 0.09 * (at - 1)) * (0.9 if cave else 1.0)
	var won := rng.randf() < clampf(0.62 + (force - foe) * 0.16, 0.35, 0.96)
	var lines: Array = []
	var hurt: Array[Person] = []
	for p in team:
		p.hero["out"] = life.day
		p.hero["doing"] = {"what": "trip", "why": []}
		var id := str(p.id())
		if not rep.who.has(id):
			rep.who[id] = {}
		rep.who[id]["trip"] = int(rep.who[id].get("trip", 0)) + 1
		p.feel("won" if won else "lost", 0.35)
		_exp(p, float(t.exp) * (1.0 + Content.economy.exp_per_level * (at - 1)) * pow(0.6, maxi(0, int(p.hero.level) - at - 2)) * (1.0 if won else 0.6))
		for o in team:
			if o != p:
				p.bind(o, 0.25)
		if hurt.size() < team.size() - 1 and rng.randf() < float(t.wound) * (1.0 if won else 2.4) * (1.2 - 0.4 * p.q.anxiety):
			hurt.append(p)
	for p in hurt:
		_hurt(p, team.filter(func(o: Person) -> bool: return not hurt.has(o)), lines)
	var got := {"food": 0, "wood": 0, "crystals": 0}
	if won:
		var k := 0.7 + 0.1 * team.size()
		for r: String in ["food", "wood"]:
			got[r] = roundi((float(hole[r]) if cave else float(t[r]) * (1.0 + 0.2 * (at - 1))) * k)
		if not cave:
			got.crystals = mini(int(t.crystals), int(t.most_crystals) - int(rep.crystals))
		for r: String in got:
			var had := int(rep[r])
			_store(r, got[r])
			got[r] = int(rep[r]) - had
	var who := team.map(func(p: Person) -> String: return p.name())
	rep.trips.append({"where": where, "lead": lead.name(), "why": why, "who": who, "won": won, "got": got, "lines": lines, "hurt": hurt.map(func(p: Person) -> String: return p.name())})
	life.note("outing", team, "%s: %s." % [where, "вернулись с добычей" if won else "вернулись ни с чем"], why)


## Кого-то ранили. Всегда найдётся тот, кто вытащит: без игрока не гибнут.
func _hurt(p: Person, able: Array, lines: Array) -> void:
	p.hurt = rng.randi_range(1, 3)
	p.feel("wounded", 0.5)
	var o: Person = able.reduce(func(a: Person, b: Person) -> Person: return a if a.tie(p) + a.q.empathy * 2.0 + a.q.courage >= b.tie(p) + b.q.empathy * 2.0 + b.q.courage else b)
	lines.append(Content.say("%s [вытащил|вытащила] раненого, его имя %s." % [o.name(), p.name()], o.hero.fem))
	o.feel("has_saved", 0.6)
	p.feel("was_saved", 0.6)
	p.bind(o, 1.5)
	o.bind(p, 0.8)
	p.remember(life.day, "was_saved", o.name(), 0.7)
	camp.write(p, Content.say("[Ранен|Ранена] в походе без Голоса. Помощь пришла вовремя, имя: %s." % o.name(), p.hero.fem))


# ---------- рассказ игроку ----------
## Строки о том, что было: [[текст, вид]]. Вид: head, good, bad, text, soft.
static func told(r: Dictionary, st: HeroStore) -> Array:
	var c: Dictionary = Content.camp
	var out: Array = [["В лагере прошло: %s" % _days(float(r.days)), "head"]]
	var got: Array = []
	for k: Array in [["food", "еда"], ["wood", "дерево"], ["crystals", "кристаллы"]]:
		if int(r[k[0]]) > 0:
			got.append("%s +%d" % [k[1], r[k[0]]])
	if not got.is_empty():
		out.append(["Добыли: %s" % ", ".join(got), "good"])
	for b: String in r.built:
		out.append(["Построили сами: %s" % (c.builds[b].name as String).to_lower(), "good"])
	if not r.ups.is_empty():
		out.append(["Окрепли: %s" % ", ".join(r.ups), "good"])
	if int(r.feasts) > 0:
		out.append(["Пировали: %d" % r.feasts, "good"])
	if not r.trips.is_empty():
		out.append(["Ходили сами: %d" % r.trips.size(), "head"])
	for t: Dictionary in r.trips.slice(-4):
		var loot: Array = []
		for k: Array in [["food", "еда"], ["wood", "дерево"], ["crystals", "кристалл"]]:
			if int(t.got[k[0]]) > 0:
				loot.append("%s +%d" % [k[1], t.got[k[0]]])
		out.append(["%s. %s" % [t.where, "Добыча: %s." % ", ".join(loot) if t.won else "Вернулись ни с чем."], "good" if t.won else "bad"])
		out.append(["Шли: %s. Зачинщик: %s%s." % [", ".join(t.who), t.lead, ", причина: " + "; ".join(t.why) if not t.why.is_empty() else ""], "soft"])
		for l: String in t.lines:
			out.append([l, "text"])
	out.append(["Кто чем занимался", "head"])
	for h: Dictionary in st.list:
		var did: Dictionary = r.who.get(str(h.id), {})
		if did.is_empty():
			continue
		var keys := did.keys()
		keys.sort_custom(func(a: String, b: String) -> bool: return did[a] > did[b])
		var parts := keys.slice(0, 3).map(func(k: String) -> String: return Content.say(c.work[h.trade].do if k == "work" else c.other[k][0], h.fem))
		out.append(["%s: %s" % [h.name, ", ".join(parts)], "text"])
	return out


static func _days(d: float) -> String:
	var n := int(d)
	if n < 1:
		return "меньше дня"
	return "%d %s" % [n, "день" if n % 10 == 1 and n % 100 != 11 else "дня" if n % 10 in [2, 3, 4] and not n % 100 in [12, 13, 14] else "дней"]
