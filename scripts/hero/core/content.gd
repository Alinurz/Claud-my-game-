class_name Content
extends RefCounted
## Содержимое игры про героев: таблицы из assets/content/*.json. Числа и тексты там, действия в коде.
## Новое ремесло, черта, страх или мечта добавляются в таблицу. Ошибки в таблицах ловит problems().

static var trades: Dictionary = _read("trades")
static var usual: Dictionary = _read("traits").usual       ## человек без особых черт
static var traits: Dictionary = _read("traits").list
static var people: Dictionary = _read("people")
static var isles: Dictionary = _read("isles")
static var quest: Dictionary = _read("quest")   ## как пятёрка идёт к цели, работает и ждёт своих
static var place: String = isles.keys()[0]       ## сюда плывут первым делом; лагерь стоит на camp.home.isle
static var economy: Dictionary = _read("economy")
static var life: Dictionary = _read("life")
static var camp: Dictionary = _read("camp")
static var foes: Dictionary = _read("foes")     ## враги вылазки: ум, умение, оружие, вид
static var combat: Dictionary = _read("combat") ## удары, серии и общие числа боя
static var mind: Dictionary = _read("mind")     ## как герои и враги выбирают, что делать, см. Mind и SortieFoe
static var sight: Dictionary = _read("sight")   ## кто кого видит и слышит, см. Sight
static var gait: Dictionary = _read("gait")     ## походка: шаг и бег, манера ходить, заминки в пути, привычки стоя
static var clips: Dictionary = _read("clips")   ## движения тела, см. HeroRig
static var look: Dictionary = _read("look")     ## цвета, размеры и эффекты, см. Look
static var sounds: Dictionary = _read("sounds") ## звуки и случаи, когда они играют
static var weather: Dictionary = _read("weather")
static var props: Dictionary = _read("props")   ## предметы острова: размеры, препятствия, дым
static var land: Dictionary = _read("land")     ## ярусы, краски и названия создаваемых островов
static var lands: Dictionary = _read("lands")   ## шесть земель и восемнадцать островов на них
static var quality: Dictionary = _read("quality") ## уровни качества картинки, см. Quality
static var rules: Dictionary = _read("rules")   ## регуляторы и пределы мастерской
static var _forms := RegEx.create_from_string("\\[([^|\\]]*)\\|([^\\]]*)\\]")


static func _read(file: String) -> Dictionary:
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/content/%s.json" % file))
	if j is Dictionary:
		return j
	push_error("Не читается assets/content/%s.json" % file)
	return {}


## Текст в нужном роде: «[Знал|Знала] каждый замок».
static func say(text: String, fem: bool) -> String:
	return _forms.sub(text, "$2" if fem else "$1", true)


static func v2(a: Array) -> Vector2:
	return Vector2(a[0], a[1])


## Есть ли у ремесла или у вида врага такое свойство. Код спрашивает о свойстве, а не о названии.
static func job(trade: String, flag: String) -> bool:
	return trades.get(trade, {}).has(flag)


static func foe(cls: String, flag: String) -> bool:
	return foes.get(cls, {}).has(flag)


## Числа характера: обычный человек плюс отличия каждой черты и мечты.
static func soul(h: Dictionary) -> Dictionary:
	var s := usual.duplicate()
	var first := true
	for t: String in h.traits:
		var do: Dictionary = traits[t].do
		for k: String in do:
			# первая черта задаёт число как есть, следующие добавляют своё отличие от обычного
			s[k] = do[k] if first else s[k] + do[k] - usual[k]
		first = false
	var dream: Dictionary = people.dreams.get(h.get("dream", ""), {}).get("do", {})
	for k: String in dream:
		s[k] += dream[k]
	s.rest = clampf(s.rest, 0.05, 0.6)
	s.leash = clampf(s.leash, 4.0, 9.0)
	s.save = maxf(s.save, 0.2)
	s.pause = maxf(s.pause, 0.2)
	s.alarm = maxf(s.alarm, 0.0)
	return s


## Ошибки в таблицах: пустой список, если всё в порядке.
static func _scramble() -> Array[String]:   ## оружие, находки и крайние меры
	var bad: Array[String] = []
	for t: String in combat.tools:
		if not combat.arms.has(combat.tools[t].style) or not combat.reach.has(combat.tools[t].style):
			bad.append("оружие в руках %s: нет вида %s" % [t, combat.tools[t].style])
		if combat.tools[t].has("throw") and not combat.moves.has(combat.tools[t].throw):
			bad.append("оружие в руках %s: нечем бросать" % t)
	for t: String in trades.values().map(func(o: Dictionary) -> String: return o.weapon) + foes.values().map(func(o: Dictionary) -> String: return o.look.weapon) + [combat.loss.stub]:
		if not combat.tools.has(t):
			bad.append("оружие %s не описано в combat.json, tools" % t)
	for p: String in combat.finds:
		if not combat.tools.has(combat.finds[p].tool) or not ResourceLoader.exists("res://assets/models/%s.glb" % p):
			bad.append("находка %s: нет предмета или оружия" % p)
	for way: String in combat.despair.ways:
		for k: String in combat.despair.ways[way].like:
			if not usual.has(k) and k not in ["fear", "craft", "raw", "heavy", "empty"]:
				bad.append("крайняя мера %s: неизвестное число %s" % [way, k])
	return bad


static func _gait() -> Array[String]:   ## манеры ходить
	var bad: Array[String] = []
	for o: Dictionary in trades.values() + traits.values() + foes.values():
		if o.has("gait") and not gait.manners.has(o.gait):
			bad.append("походка %s не описана в gait.json" % o.gait)
	return bad


static func _camp(bad: Array[String]) -> void:   ## постройки и что о них думают
	for b: String in camp.builds:
		if camp.builds[b].steps.size() != camp.wood.size():
			bad.append("постройка %s: ступеней не столько же, сколько цен" % b)
		for step: Array in camp.builds[b].steps:
			for m: Array in step:
				if not ResourceLoader.exists("res://assets/models/%s.glb" % m[0]):
					bad.append("постройка %s: нет модели %s" % [b, m[0]])
		if not camp.opinions.own.say.has(b):
			bad.append("постройка %s: нечего сказать мастеру" % b)
	if camp.plots.size() < camp.builds.size():
		bad.append("мест в лагере меньше, чем построек")
	for k: String in camp.grow:
		if not isles.has(k) or not ResourceLoader.exists("res://assets/models/%s.glb" % camp.grow[k].part):
			bad.append("кусок %s: нет такого острова или модели" % k)
	for t: String in camp.work:
		if not camp.builds.has(camp.work[t].get("fond", "")):
			bad.append("ремесло %s: нет любимой постройки" % t)
	for o: String in camp.opinions:
		if camp.opinions[o].event != "" and not life.events.has(camp.opinions[o].event):
			bad.append("мнение %s: нет чувства %s" % [o, camp.opinions[o].event])


static func problems() -> Array[String]:
	var bad: Array[String] = []
	for t: String in trades:
		for k: String in ["title", "fem", "rank", "weight", "style", "weapon", "hp", "dmg", "skill", "cloth", "trim", "speed", "mass", "dodge", "craft"]:
			if not trades[t].has(k):
				bad.append("ремесло %s: нет поля %s" % [t, k])
		if people.past.get(t, []).size() < 3:
			bad.append("ремесло %s: меньше трёх историй" % t)
		if not camp.work.has(t):
			bad.append("ремесло %s: нет работы в лагере" % t)
	_camp(bad)
	for c: String in foes:
		for k: String in ["name", "one", "max", "style", "hp", "speed", "dmg", "mass", "size", "craft", "wit", "look", "mail"]:
			if not foes[c].has(k):
				bad.append("враг %s: нет поля %s" % [c, k])
		if not combat.arms.has(foes[c].get("style", "")):
			bad.append("враг %s: его оружие не описано в combat.json" % c)
	for t: String in trades:
		if not combat.reach.has(trades[t].style) or not combat.arms.has(trades[t].style):
			bad.append("ремесло %s: оружие %s не описано в combat.json" % [t, trades[t].style])
	for style: String in combat.arms:
		for m: String in combat.arms[style].moves:
			if not combat.moves.has(m):
				bad.append("оружие %s: нет удара %s" % [style, m])
		for m: Dictionary in combat.moves.values():
			if m.kind != "aid" and not combat.arms[style].answer.has(m.kind):
				bad.append("оружие %s: нет ответа на %s" % [style, m.kind])
		for kind: String in combat.arms[style].answer:
			for how: String in combat.arms[style].answer[kind]:
				if not combat.answers.has(how):
					bad.append("оружие %s: неизвестный ответ %s" % [style, how])
	for m: String in combat.answers:
		if not clips.has(m):
			bad.append("ответ %s: нет движения в clips.json" % m)
	for m: String in combat.moves:
		for z: String in combat.moves[m].get("aim", {}):
			if not combat.zones.has(z):
				bad.append("удар %s: нет места %s" % [m, z])
		if not clips.has(combat.moves[m].get("clip", m)):
			bad.append("удар %s: нет движения в clips.json" % m)
		if combat.moves[m].has("next") and not combat.moves.has(combat.moves[m].next):
			bad.append("удар %s: нет продолжения %s" % [m, combat.moves[m].next])
	bad.append_array(_scramble())
	bad.append_array(_gait())
	for c: String in combat.reinforce:
		if not foes.has(c):
			bad.append("подкрепление: нет врага %s" % c)
	for t: String in traits:
		var o: Dictionary = traits[t]
		for k: String in ["name", "fem", "about", "do", "anti", "brow", "weight"]:
			if not o.has(k):
				bad.append("черта %s: нет поля %s" % [t, k])
		for k: String in o.do:
			if not usual.has(k):
				bad.append("черта %s: неизвестное число %s" % [t, k])
		for k: String in o.anti:
			if not traits.has(k):
				bad.append("черта %s: нет черты %s" % [t, k])
			elif not traits[k].anti.has(t):
				bad.append("черта %s не дружит с %s, а обратно не записано" % [t, k])
	for d: String in people.dreams:
		for k: String in people.dreams[d].do:
			if not usual.has(k):
				bad.append("мечта %s: неизвестное число %s" % [d, k])
	if economy.stars.reduce(func(a: float, b: float) -> float: return a + b) != 100:
		bad.append("шансы звёзд не дают 100")
	if people.memory.size() != economy.stars.size():
		bad.append("описаний памяти не столько же, сколько звёзд")
	for i: String in isles:
		var job: Dictionary = isles[i].get("quest", {})
		var flows: Array = [isles[i].waves] + job.get("steps", []).map(func(s: Dictionary) -> Array: return s.get("waves", []))
		if not job.is_empty():
			flows.append(job.guards.map(func(g: Array) -> Array: return [0, g[0], g[1]]))
			for s: Dictionary in job.steps:
				if s.do not in ["council", "reach", "work", "hold", "leave"]:
					bad.append("остров %s: нет такого шага %s" % [i, s.do])
				if s.do == "council":
					for w: Dictionary in s.ways:
						flows.append(w.get("waves", []))
					if s.ways.size() != 2 or s.ways.filter(func(w: Dictionary) -> bool: return w.get("bold", false)).size() != 1:
						bad.append("остров %s: на совете нужны две дороги, одна из них смелая" % i)
			if job.steps.size() < 2 or job.steps[-1].do != "leave":
				bad.append("остров %s: задание не кончается уходом к лодке" % i)
		for list: Array in flows:
			_waves(i, list, bad)
	return bad


## Карта места: на одном острове бывает несколько заданий.
static func map_of(id: String) -> String:
	return isles[id].get("map", id) if isles.has(id) else id


static func _waves(i: String, list: Array, bad: Array[String]) -> void:
	var t := -1.0
	for w: Array in list:
		if w[0] < t or not isles[i].sides.has(w[1]):
			bad.append("остров %s: волна на %s с" % [i, w[0]])
		t = w[0]
		for c: String in w[2]:
			if not foes.has(c):
				bad.append("остров %s: нет врага %s" % [i, c])
