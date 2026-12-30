class_name HeroStore
extends RefCounted
## Люди игрока: кто призван, кто погиб, кристаллы и гарантия после неудач. Хранится в user://heroes.json.

const PATH := "user://heroes.json"
const PRICE := 20             ## кристаллов за одного человека
const FREE_EVERY := 4 * 3600  ## бесплатный призыв раз в четыре часа
const PITY := 5               ## после стольких 1★ подряд следующий не ниже 2★
const MAX_LEVEL := 10

static var path := PATH
var list: Array = []
var fallen: Array = []
var team: Array = []          ## номера пятёрки
var crystals := 0
var dry := 0
var free_at := 0
var runs := 0
var lost := 0                 ## провалов подряд
var done: Array = []          ## пройденные острова


static func load_saved() -> HeroStore:
	var s := HeroStore.new()
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if j is Dictionary:
		for k: String in ["list", "fallen", "team", "crystals", "dry", "free_at", "runs", "lost", "done"]:
			if j.has(k):
				s.set(k, j[k])
	else:
		s.crystals = PRICE * 5   # первая пятёрка сразу
	for h: Dictionary in s.list + s.fallen:
		for k: String in ["id", "age", "stars", "level", "exp", "kills", "runs", "saved"]:
			h[k] = int(h[k])
		for k: String in h.bonds:
			h.bonds[k] = int(h.bonds[k])
	s.team = s.team.map(func(v: Variant) -> int: return int(v)).filter(func(i: int) -> bool: return not s.by_id(i).is_empty())
	return s


func save() -> void:
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"list": list, "fallen": fallen, "team": team, "crystals": crystals, "dry": dry, "free_at": free_at, "runs": runs, "lost": lost, "done": done}))
	f.close()
	DirAccess.rename_absolute(path + ".new", path)


func by_id(id: int) -> Dictionary:
	for h: Dictionary in list:
		if int(h.id) == id:
			return h
	return {}


func crew() -> Array:
	return team.map(func(i: int) -> Dictionary: return by_id(i))


func free_in(now := int(Time.get_unix_time_from_system())) -> int:
	if list.is_empty() and crystals < PRICE:
		return 0   # совсем без людей не оставляем
	return clampi(free_at - now, 0, FREE_EVERY)


## Один призыв, один человек. Бесплатный раз в четыре часа.
func summon(rng: RandomNumberGenerator, free := false) -> Dictionary:
	if free:
		if free_in() > 0:
			return {}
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
	if team.size() < 5:
		team.append(h.id)
	save()
	return h


func toggle(id: int) -> void:
	if team.has(id):
		team.erase(id)
	elif team.size() < 5:
		team.append(id)
	save()


## Записывает итог вылазки. Погибшие уходят навсегда.
func settle(so: Sortie, isle: String) -> Dictionary:
	runs += 1
	var got := {"crystals": 0, "ups": [], "dead": [], "safe": []}
	var won := so.result > 0
	got.crystals = so.kills / 2
	if won:
		got.crystals += 20 + 6 * so.heroes.filter(func(b: Body) -> bool: return b.aboard).size() + (30 if not done.has(isle) else 0)
		lost = 0
		if not done.has(isle):
			done.append(isle)
	else:
		lost += 1
	for b in so.heroes:
		var h: Dictionary = b.hero
		h.kills += b.kills
		h.saved += b.saves
		if b.aboard:
			h.runs += 1
			h.exp += 6 + b.kills * 2 + b.saves * 5
			while h.level < MAX_LEVEL and h.exp >= need(h.level):
				h.exp -= need(h.level)
				h.level += 1
				got.ups.append(h)
			got.safe.append(b)
		else:
			got.dead.append(b)
			bury(b)
	crystals += got.crystals
	save()
	return got


## Смерть записывается сразу: закрыв игру посреди вылазки, погибшего не вернуть.
func bury(b: Body) -> void:
	var h: Dictionary = b.hero
	h["end"] = last_minutes(b)
	if by_id(h.id).is_empty():
		return
	fallen.append(h)
	list.erase(by_id(h.id))
	team.erase(h.id)
	save()


static func need(level: int) -> int:
	return 14 + level * 8


## Последние минуты для памяти.
static func last_minutes(b: Body) -> String:
	var f: bool = b.hero.fem
	if b.last_foe.begins_with("остал"):
		return "%s на Пустом берегу, когда лодка ушла." % ("Осталась" if f else "Остался")
	var by := {"e_grunt": "налётчик", "e_shield": "щитоносец", "e_bow": "стрелок", "e_runner": "головорез", "e_brute": "громила", "огонь": "огонь", "обрыв": "обрыв"}.get(b.last_foe, "Прилив") as String
	var t := "%s на Пустом берегу. Последний враг: %s." % ["Погибла" if f else "Погиб", by]
	if b.kills > 0:
		t += " До этого %s врагов: %d." % ["повергла" if f else "поверг", b.kills]
	if b.saves > 0:
		t += " %s своих: %d." % ["Спасла" if f else "Спас", b.saves]
	return t
