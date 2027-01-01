class_name Build
extends RefCounted
## Постройки лагеря: что стоит, на каком месте, сколько стоит следующая ступень. Строит игрок, сразу и за дерево.

static var C: Dictionary = Content.camp
static var PLOTS: Array = Content.camp.plots
static var MOST: int = Content.camp.wood.size()     ## ступеней у каждой постройки
var store: HeroStore


func _init(s: HeroStore) -> void:
	store = s
	store.camp.merge({"wood": int(C.start_wood), "built": {}, "sites": {}, "said": []})
	_from_old()


## До 0.9.5 люди строили сами: начатое достраивается, постройки получают места на новом острове.
func _from_old() -> void:
	var c := store.camp
	if c.has("plan"):
		if c.get("paid", false) and C.builds.has(c.plan):
			c.built[c.plan] = mini(at(c.plan) + 1, MOST)
		for who: Dictionary in c.get("report", {}).get("who", {}).values():
			who.erase("build")
		for k: String in ["plan", "paid", "labour"]:
			c.erase(k)
	for k: String in C.builds:
		if at(k) > 0 and not c.sites.has(k):
			c.sites[k] = vacant()[0]


func at(kind: String) -> int:
	return int(store.camp.built.get(kind, 0))


func site(kind: String) -> int:
	return int(store.camp.sites.get(kind, -1))


## Номера свободных мест.
func vacant() -> Array[int]:
	var out: Array[int] = []
	var taken: Array = store.camp.sites.values().map(func(x: Variant) -> int: return int(x))
	for i in PLOTS.size():
		if not taken.has(i):
			out.append(i)
	return out


## Сколько дерева нужно на следующую ступень, 0 если расти некуда.
func price(kind: String) -> int:
	return int(C.wood[at(kind)]) if at(kind) < MOST else 0


func can(kind: String, plot: int) -> bool:
	return price(kind) > 0 and int(store.camp.wood) >= price(kind) and (at(kind) > 0 or vacant().has(plot))


## Покупка. Записывается сразу: закрыв игру посреди стройки, ничего не потеряешь.
func buy(kind: String, plot: int) -> bool:
	if not can(kind, plot):
		return false
	store.camp.wood = int(store.camp.wood) - price(kind)
	if at(kind) == 0:
		store.camp.sites[kind] = plot
	store.camp.built[kind] = at(kind) + 1
	store.save()
	return true
