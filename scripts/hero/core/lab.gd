class_name Lab
extends RefCounted
## «Мастерская»: собрать людей, выбрать врага, прокрутить лагерь. Настоящих людей не касается: у неё свои файлы.

static var MOST := int(Content.rules.most_people)      ## людей, чтобы список не разрастался
static var MOST_LEVEL := int(Content.rules.most_level)
static var trade: String = Content.trades.keys()[0]
static var level := 1
static var stars := 1


## Готовые люди для мастерской и для замера скорости.
static func fill(s: HeroStore, n := 5, seed_value := -1) -> void:
	var rng := RandomNumberGenerator.new()
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	var trades: Array = Content.trades.keys()
	for i in n:
		add(s, rng, trades[rng.randi() % trades.size()], 1 + rng.randi() % 3, 1 + rng.randi() % 3)
	s.depth = int(Content.economy.levels)
	Camp.new(s).keep()


static func add(s: HeroStore, rng: RandomNumberGenerator, kind: String, lvl: int, star: int) -> Dictionary:
	if s.list.size() >= MOST:
		return {}
	var names: Array[String] = []
	for h: Dictionary in s.list + s.fallen:
		names.append(String(h.name))
	var h := HeroMaker.make(rng, 1, names, kind)
	while not s.by_id(h.id).is_empty():
		h.id = rng.randi()
	h.stars = star
	h.level = lvl
	s.list.append(h)
	if s.team.size() < HeroStore.TEAM:
		s.team.append(h.id)
	return h


static func drop(s: HeroStore, id: int) -> void:
	s.list.erase(s.by_id(id))
	s.team.erase(id)
