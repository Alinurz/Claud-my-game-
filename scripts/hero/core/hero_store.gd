class_name HeroStore
extends RefCounted
## Люди игрока: кто призван, кто погиб, кристаллы и гарантия после неудач. Хранится в user://heroes.json.

const PATH := "user://heroes.json"
const VERSION := 2            ## вид файла. 1: 0.7.0, без номера
static var PRICE := int(Content.economy.price)                  ## кристаллов за одного человека
static var TEAM := int(Content.economy.team)                    ## людей на вылазке
static var FREE_EVERY := int(Content.economy.free_hours) * 3600
static var PITY := int(Content.economy.pity)                    ## после стольких 1★ подряд следующий не ниже 2★
static var MAX_LEVEL := int(Content.economy.max_level)

const FIELDS := ["list", "fallen", "team", "crystals", "dry", "free_at", "runs", "lost", "done", "camp", "depth", "level", "rules", "isle"]

static var path := PATH
static var _place := ""
static var _real: Array = []
static var lab := false        ## «Мастерская»: свои люди, время само не идёт, открыты все ступени
var list: Array = []
var fallen: Array = []
var team: Array = []          ## номера пятёрки
var crystals := 0
var dry := 0
var free_at := 0
var runs := 0
var lost := 0                 ## провалов подряд
var depth := 0                ## самая высокая пройденная опасность
var level := 1                ## выбранная опасность следующей вылазки
var isle: String = Content.place  ## выбранный остров следующей вылазки
var rules: Dictionary = {}    ## регуляторы, см. HeroRules
var done: Array = []          ## пройденные острова
var camp: Dictionary = {}     ## жизнь лагеря между вылазками, см. Camp


## Читает людей. Испорченный файл заменяет запасной копией, старый вид переводит в новый и хранит его копию рядом.
static func load_saved() -> HeroStore:
	var s := HeroStore.new()
	var j := _read(path)
	if j.is_empty():
		j = _read(path + ".bak")
	if j.is_empty():
		s.crystals = int(Content.economy.start)   # первая пятёрка сразу
		s.set_rules({})
		return s
	var v := int(j.get("version", 1))
	if v < VERSION and not FileAccess.file_exists("%s.v%d" % [path, v]):
		DirAccess.copy_absolute(path, "%s.v%d" % [path, v])
	for k: String in FIELDS:
		if j.has(k):
			s.set(k, j[k])
	s.set_rules(s.rules)
	if not j.has("depth") and not s.done.is_empty():
		s.depth = 1
	for h: Dictionary in s.list + s.fallen:
		HeroMaker.upgrade(h)
	s.team = s.team.map(func(i: Variant) -> int: return int(i)).filter(func(i: int) -> bool: return not s.by_id(i).is_empty())
	return s


func set_rules(d: Dictionary) -> void:
	rules = HeroRules.clean(d)
	HeroRules.now = rules


## Чьи люди: "" настоящие, "lab" мастерская, "bench" замер скорости. У каждых свои файлы.
static func use(place: String) -> void:
	if _place == place:
		return
	if _place == "":
		_real = [path, SortieSave.path]
	_place = place
	lab = place != ""
	path = "user://%s_heroes.json" % place if lab else _real[0]
	SortieSave.path = "user://%s_sortie.dat" % place if lab else _real[1]


## Стереть всё, для проверок.
static func wipe() -> void:
	for e: String in ["", ".bak", ".v1"]:
		DirAccess.remove_absolute(path + e)


static func _read(file: String) -> Dictionary:
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	return j if j is Dictionary and j.has("list") else {}


## Когда лагерь видели последний раз, 0 если никогда.
static func seen() -> int:
	return int(_read(path).get("camp", {}).get("seen", 0))


func save() -> void:
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		return
	var out := {"version": VERSION}
	for k: String in FIELDS:
		out[k] = get(k)
	f.store_string(JSON.stringify(out))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak")
	DirAccess.rename_absolute(path + ".new", path)


func by_id(id: int) -> Dictionary:
	for h: Dictionary in list:
		if int(h.id) == id:
			return h
	return {}


func crew() -> Array:
	return team.map(func(i: int) -> Dictionary: return by_id(i))


## Сколько людей ещё сражается.
func fit() -> int:
	return list.filter(func(h: Dictionary) -> bool: return h.get("mind", {}).get("state", "") != "retired").size()


func free_in(now := int(Time.get_unix_time_from_system())) -> int:
	if fit() < TEAM and crystals < PRICE:
		return 0   # маяк не оставляет лагерь пустым: до полной пятёрки зовёт бесплатно
	return clampi(free_at - now, 0, FREE_EVERY)


## Один призыв, один человек. Бесплатный раз в четыре часа.
func summon(rng: RandomNumberGenerator, free := false) -> Dictionary:
	if free:
		if free_in() > 0:
			return {}
		if fit() >= 5:
			free_at = int(Time.get_unix_time_from_system()) + FREE_EVERY
	elif crystals < PRICE:
		return {}
	else:
		crystals -= PRICE
	var names: Array[String] = []
	for h: Dictionary in list + fallen:
		names.append(String(h.name))
	var need_ := 2 if dry >= PITY or lost >= 3 else 1
	var h := HeroMaker.make(rng, need_, names)
	# звёзды выпали, а ремесло пусть будет новым: трое одинаковых воров подряд скучны
	var trades := list.map(func(o: Dictionary) -> String: return o.trade)
	for i in 12:
		if not trades.has(h.trade):
			break
		var o := HeroMaker.make(rng, need_, names)
		if o.stars == h.stars and not trades.has(o.trade):
			h = o
	while not by_id(h.id).is_empty():
		h.id = rng.randi()
	dry = dry + 1 if h.stars < 2 else 0
	if h.stars >= 2:
		lost = 0
	list.append(h)
	if team.size() < TEAM:
		team.append(h.id)
	save()
	return h


func toggle(id: int) -> void:
	if team.has(id):
		team.erase(id)
	elif team.size() < TEAM:
		team.append(id)
	save()


## Записывает итог вылазки. Погибшие уходят навсегда.
func settle(so: Sortie) -> Dictionary:
	var place: String = so.start.place
	runs += 1
	var got := {"crystals": 0, "ups": [], "dead": [], "safe": []}
	var won := so.won()
	var eco := Content.economy
	got.crystals = so.kills / int(eco.kills_per_crystal)
	if won:
		got.crystals += int(eco.win) + int(eco.per_level) * (so.level - 1) + int(eco.per_alive) * so.heroes.filter(func(b: Body) -> bool: return b.aboard).size() + (0 if done.has(place) else int(eco.first_time))
		lost = 0
		if not done.has(place):
			done.append(place)
			got["first"] = true
		if so.level > depth:   # следующая вылазка сама предлагает новую ступень
			depth = so.level
			level = mini(depth + 1, int(eco.levels))
			got["opened"] = level
	else:
		lost += 1
	for b in so.heroes:
		if not b.aboard:
			got.dead.append(b)
			bury(b, place)
			continue
		var h := by_id(b.hero.id)
		_learned(h, b)
		h.kills += b.kills
		h.saved += b.saves
		h.runs += 1
		# на слишком лёгком месте учиться почти нечему
		var use: float = (1.0 + eco.exp_per_level * (so.level - 1)) * pow(0.6, maxi(0, int(h.level) - so.level - 2))
		for i in grow(h, roundi((int(eco.exp_run) + b.kills * int(eco.exp_kill) + b.saves * int(eco.exp_save)) * use)):
			got.ups.append(h.id)
		b.hero = h
		got.safe.append(b)
	got.crystals = roundi(got.crystals * HeroRules.k("loot"))
	crystals += got.crystals
	save()
	return got


## Опыт превращается в уровни. Возвращает, сколько уровней прибавилось.
static func grow(h: Dictionary, x: int) -> int:
	var n := 0
	h.exp += x
	while h.level < MAX_LEVEL and h.exp >= need(h.level):
		h.exp -= need(h.level)
		h.level += 1
		n += 1
	return n


## Что вылазка узнала о человеке: связи, раскрытые черты, слабость.
static func _learned(h: Dictionary, b: Body) -> void:
	h.bonds = b.hero.bonds
	h.known = b.hero.get("known", h.known)
	if b.hero.has("weak_known"):
		h.weak_known = true
	if h.runs >= 2:   # за три вылазки человека узнают и так
		h.known = h.traits.duplicate()


## Смерть записывается сразу: закрыв игру посреди вылазки, погибшего не вернуть.
func bury(b: Body, place: String) -> void:
	var h := by_id(b.hero.id)
	if h.is_empty():
		return
	_learned(h, b)
	h.kills += b.kills
	h.saved += b.saves
	h["end"] = last_minutes(b, place)
	b.hero = h
	fallen.append(h)
	list.erase(h)
	team.erase(h.id)
	save()


## Во сколько раз враг сильнее обычного. Зависит от выбранной опасности, а не от уровня людей:
## на слабых ступенях можно окрепнуть и пойти выше. После поражений подряд Прилив чуть слабеет.
func threat(at := level) -> float:
	var eco := Content.economy
	var few := pow(maxi(team.size(), 1) / float(TEAM), 0.6)   # на неполную пятёрку и врагов слабее
	return HeroRules.k("foe") * few * (eco.foe_first + eco.foe_per_level * (at - 1) - eco.foe_mercy * mini(lost, 3))


static func need(level: int) -> int:
	return 14 + level * 8


## Последние минуты для памяти.
static func last_minutes(b: Body, place: String) -> String:
	var f: bool = b.hero.fem
	if b.last_foe.begins_with("остал"):
		return "%s %s, когда лодка ушла." % ["Осталась" if f else "Остался", Content.isles[place].where]
	var by: String = Content.foes.get(b.last_foe, {}).get("one", {"огонь": "огонь", "обрыв": "обрыв"}.get(b.last_foe, "Прилив"))
	var t := "%s %s. Последний враг: %s." % ["Погибла" if f else "Погиб", Content.isles[place].where, by]
	if b.kills > 0:
		t += " До этого %s врагов: %d." % ["повергла" if f else "поверг", b.kills]
	if b.saves > 0:
		t += " %s своих: %d." % ["Спасла" if f else "Спас", b.saves]
	return t
