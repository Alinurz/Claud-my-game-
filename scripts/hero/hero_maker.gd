class_name HeroMaker
extends RefCounted
## Кого приводит призыв: имя, ремесло, память (звёзды), скрытый дар, две черты, слабость, мечта, внешность и прошлое.
## Звёзды говорят, сколько человек помнит. Ремесло и дар выпадают отдельно и от звёзд не зависят.

const VERSION := 2            ## вид записи о человеке, растёт вместе с upgrade()


static func _weighted(rng: RandomNumberGenerator, table: Dictionary) -> String:
	var sum := 0
	for t: String in table:
		sum += int(table[t].weight)
	var r := rng.randi_range(1, sum)
	for t: String in table:
		r -= int(table[t].weight)
		if r <= 0:
			return t
	return table.keys()[0]


## Сколько помнит. need: звёзд не меньше (гарантия после неудач).
static func _stars(rng: RandomNumberGenerator, need: int) -> int:
	var odds: Array = Content.economy.stars
	var sum := 0
	for i in range(need - 1, odds.size()):
		sum += int(odds[i])
	var r := rng.randi_range(1, sum)
	for i in range(need - 1, odds.size()):
		r -= int(odds[i])
		if r <= 0:
			return i + 1
	return need


## Две черты, которые уживаются в одном человеке.
static func _traits(rng: RandomNumberGenerator) -> Array:
	var a := _weighted(rng, Content.traits)
	var rest := {}
	for t: String in Content.traits:
		if t != a and not Content.traits[a].anti.has(t):
			rest[t] = Content.traits[t]
	return [a, _weighted(rng, rest)]


static func _one(rng: RandomNumberGenerator, list: Array) -> Variant:
	return list[rng.randi() % list.size()]


## Один человек. taken: занятые имена.
static func make(rng: RandomNumberGenerator, need := 1, taken: Array[String] = [], trade := "") -> Dictionary:
	var lore := Content.people
	if trade == "":
		trade = _weighted(rng, Content.trades)
	var info: Dictionary = Content.trades[trade]
	var fem := rng.randf() < (0.7 if trade == "healer" else 0.2 if trade in ["smith", "woodcutter", "knight"] else 0.45)
	var all: Array = lore.names_f if fem else lore.names_m
	var free: Array = all.filter(func(n: String) -> bool: return not taken.has(n))
	var who: String = _one(rng, free) if not free.is_empty() else all[0] + " II"
	var traits := _traits(rng)
	var age := rng.randi_range(17, 62)
	var kin: Array = _one(rng, lore.kin)
	var kin_f: bool = kin[0] == "f" or kin[0] == "x" and not fem
	return {"v": VERSION, "id": rng.randi(), "name": who, "trade": trade, "fem": fem, "age": age, "stars": _stars(rng, need), "gift": snappedf(clampf(rng.randfn(0.45, 0.22), 0.0, 1.0), 0.01),
		"traits": traits, "known": [traits[0]], "weak": _one(rng, lore.weak.keys()), "dream": _one(rng, lore.dreams.keys()),
		"story": Content.say(_one(rng, lore.past[trade]), fem), "home": _one(rng, lore.homes), "kin": Content.say(kin[1], fem).format({"n": _one(rng, lore.names_f if kin_f else lore.names_m)}),
		"witness": Content.say(_one(rng, lore.witness), fem), "secret": Content.say(_one(rng, lore.secret), fem),
		"look": _look(rng, trade, fem, age, int(Content.traits[traits[0]].brow)), "level": 1, "exp": 0, "kills": 0, "runs": 0, "saved": 0, "bonds": {}, "log": []}


static func _look(rng: RandomNumberGenerator, trade: String, fem: bool, age: int, brow: int) -> Dictionary:
	var info: Dictionary = Content.trades[trade]
	var face := "f" if fem else "m"
	face += "_old" if age > 50 else "_a" if brow > 0 else "_k" if brow < 0 else ""
	var hairs: Array = ["long", "braid", "bun", "bob", "tail"] if fem else (["grey", "short", "tail"] if age > 50 else ["short", "messy", "messy", "long", "tail"])
	var tone := HeroLook.HAIRS[rng.randi_range(6, 7) if age > 50 else rng.randi_range(0, 5)]
	var beards: Array = ["", "", "stubble", "moustache", "goatee", "full"] if age > 24 else ["", "", "", "stubble"]
	if trade in ["smith", "woodcutter"]:
		beards = ["full", "full", "moustache"]
	var hair: String = _one(rng, hairs)
	# под глубокими шапками пышная причёска торчит насквозь
	if trade in ["thief", "knight", "cook", "woodcutter", "fisher", "militia", "mage", "farmer", "hunter"] and hair in ["messy", "bun"]:
		hair = "short" if not fem else "braid"
	if trade in ["thief", "knight"]:
		hair = "short"
	return {"trade": trade, "sex": "f" if fem else "m", "face": face, "hair": hair, "beard": "" if fem or trade in ["knight", "thief"] else String(_one(rng, beards)),
		"weapon": info.weapon, "off": info.get("off", ""), "skin": HeroLook.SKINS[mini(rng.randi() % 7, 4) if rng.randf() < 0.5 else rng.randi() % 2], "hair_color": tone,
		"cloth": _one(rng, info.cloth), "trim": _one(rng, info.trim)}


## Переводит запись прежней версии в нынешнюю. Имя, прошлое, уровень и заслуги не меняются.
static func upgrade(h: Dictionary) -> Dictionary:
	for k: String in ["id", "age", "stars", "level", "exp", "kills", "runs", "saved"]:
		h[k] = int(h[k])
	for k: String in h.bonds:
		h.bonds[k] = float(h.bonds[k])
	var v := int(h.get("v", 1))
	if v < 2:   # 0.7.0: одна черта temper, памяти и дара не было
		var rng := RandomNumberGenerator.new()
		rng.seed = h.id
		var lore := Content.people
		h.traits = [h.temper]
		h.erase("temper")
		var pool: Array = Content.traits.keys().filter(func(t: String) -> bool: return t != h.traits[0] and not Content.traits[h.traits[0]].anti.has(t))
		h.traits.append(_one(rng, pool))
		h.known = [h.traits[0]]
		h.gift = 0.45
		h.weak = _one(rng, lore.weak.keys())
		h.dream = _one(rng, lore.dreams.keys())
		h.home = _one(rng, lore.homes)
		var kin: Array = _one(rng, lore.kin)
		h.kin = Content.say(kin[1], h.fem).format({"n": _one(rng, lore.names_f if kin[0] == "f" or kin[0] == "x" and not h.fem else lore.names_m)})
		h.witness = Content.say(_one(rng, lore.witness), h.fem)
		h.secret = Content.say(_one(rng, lore.secret), h.fem)
		h.log = []
	h.v = VERSION
	return h


static func style(h: Dictionary) -> String:
	return Content.trades[h.trade].style


static func title(h: Dictionary) -> String:
	var t: Dictionary = Content.trades[h.trade]
	return t.fem if h.fem else t.title


static func trait_name(h: Dictionary, t: String) -> String:
	return Content.traits[t].fem if h.fem else Content.traits[t].name


static func trait_about(h: Dictionary, t: String) -> String:
	var o: Dictionary = Content.traits[t]
	return o.get("about_f", o.about) if h.fem else o.about
