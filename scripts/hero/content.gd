class_name Content
extends RefCounted
## Содержимое игры про героев: таблицы из assets/content/*.json. Числа и тексты там, действия в коде.
## Новое ремесло, черта, страх или мечта добавляются в таблицу. Ошибки в таблицах ловит problems().

static var trades: Dictionary = _read("trades")
static var usual: Dictionary = _read("traits").usual       ## человек без особых черт
static var traits: Dictionary = _read("traits").list
static var people: Dictionary = _read("people")
static var isles: Dictionary = _read("isles")
static var economy: Dictionary = _read("economy")
static var life: Dictionary = _read("life")
static var camp: Dictionary = _read("camp")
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
		var t := -1.0
		for w: Array in isles[i].waves:
			if w[0] < t or not isles[i].sides.has(w[1]):
				bad.append("остров %s: волна на %s с" % [i, w[0]])
			t = w[0]
			for c: String in w[2]:
				if not UnitTypes.T.has(c):
					bad.append("остров %s: нет врага %s" % [i, c])
	return bad
