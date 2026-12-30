class_name Campaign
extends RefCounted
## Поход через архипелаг: карта, отряды, монеты, сохранение.

const PATH := "user://campaign.json"
const COLUMNS := 15
const FORCE := {3: 0.55, 4: 0.5, 5: 0.58, 8: 1.0}   ## сила волн по числу отрядов
## Сложность похода: название, множитель силы волн, пояснение.
const HARD := [["Спокойный", 0.6, "Можно ошибаться"], ["Обычный", 1.0, "Потери неизбежны"], ["Суровый", 1.3, "Каждый приказ важен"]]
const REGION := ["meadow", "meadow", "meadow", "autumn", "autumn", "autumn", "autumn", "heath", "heath", "heath", "snow", "snow", "snow", "snow", "meadow"]
const WEATHER := {"meadow": ["clear", "clear", "sunset", "rain"], "autumn": ["sunset", "clear", "rain", "night"], "heath": ["fog", "sunset", "rain", "night"], "snow": ["clear", "fog", "clear", "night"]}

var seed_value := 0
var hard := 1
var nodes: Array = []        ## {id, col, y, island, diff, reward, prize, weather, next: [id], state: open|won|lost|closed|ahead}
var heroes: Array = []
var fallen: Array = []
var relics: Array = []       ## найденные, но не выданные
var coins := 6
var col := -1
var next_id := 0
var finished := 0            ## 1 - поход завершён победой, -1 - поражением
var battles := 0
var built: Dictionary = {}   ## постройки поселения: ключ -> ступень
var shop: Array = []         ## артефакты в лавке
var bands: Array = [[], [], []]  ## роты: сохранённые составы, номера командиров по порядку важности
var band := 0                ## какая рота выбрана
## Столбцы карты, где один из островов создаётся прямо на телефоне.
const BIG := [6, 11]
## Столбцы, где нужно продержаться до рассвета.
const NIGHTS := [3, 7, 10]
const FOGGY := [2, 3, 5, 6, 7, 9, 10, 11, 13]
## Столбцы, где один из островов держит вожак.
const BOSSES := {4: "b_sigga", 8: "b_iron", 12: "b_frost"}


static func biome_islands() -> Dictionary:
	var out := {"meadow": [], "autumn": [], "snow": [], "heath": []}
	for i in range(1, 29):
		out[["meadow", "autumn", "snow", "heath"][(i - 1) % 4]].append("isle_%02d" % i)
	return out


static func start(s: int, level := 1, base := {}) -> Campaign:
	var c := Campaign.new()
	c.built = base.duplicate()
	c.stock()
	c.hard = level
	c.seed_value = s
	var r := RandomNumberGenerator.new()
	r.seed = s
	for cls: String in ["sword", "archer", "spear", "sword", "archer", "spear"]:
		c.recruit(cls, r)
	c._make_map(r)
	return c


func recruit(cls: String, r: RandomNumberGenerator) -> Dictionary:
	var h := Roster.hero(next_id, cls, r)
	next_id += 1
	for i in level_of("barracks"):
		h[["level", "weapon", "armor"][i]] = 1
	heroes.append(h)
	return h


func _make_map(r: RandomNumberGenerator) -> void:
	var pool := biome_islands()
	for k: String in pool:
		var a: Array = pool[k]
		for i in range(a.size() - 1, 0, -1):
			var j := r.randi_range(0, i)
			var t: String = a[i]
			a[i] = a[j]
			a[j] = t
	var before: Array = []
	for c in COLUMNS:
		var n := 1 if c == 0 or c == COLUMNS - 1 else r.randi_range(2, 3)
		var here: Array = []
		for i in n:
			var b: String = REGION[c]
			var last := c == COLUMNS - 1
			var island := "island_01"  # поход начинается дома и дома кончается
			if c > 0 and not last and not (c in FOGGY and i == 0) and not pool[b].is_empty():
				island = pool[b].pop_back()
			elif c > 0 and not last:  # этих островов нет в наборе: каждый поход они другие
				island = "new_%d" % (r.randi_range(1, 200000) * 4 + IslandPlan.BIOMES.find(b))
			# награды чередуются, чтобы в каждом столбце был выбор
			var reward: String = ["coins", "recruit", "relic"][(i + c) % 3] if c > 0 else "recruit"
			var node := {"id": nodes.size(), "col": c, "y": (i + 0.5) / n + r.randf_range(-0.05, 0.05), "island": island, "diff": (1.5 + c * 0.57 + (0.5 if reward != "coins" else 0.0)) * HARD[hard][1],
				"reward": reward, "prize": _prize(reward, c, r), "weather": WEATHER[b][r.randi() % 4], "next": [], "state": "open" if c == 0 else "ahead"}
			if BOSSES.has(c) and i == n - 1:
				node.boss = BOSSES[c]
				node.diff -= 0.9
				node.reward = "relic"
				node.prize = _prize("relic", c, r)
				if c == 12:
					node.weather = "night"
			if BIG.has(c) and i == 0:  # большой остров: больше домов, берега и награды
				node.island = "new_%d" % (IslandMaker.BIG + r.randi_range(1, 200000) * 4 + IslandPlan.BIOMES.find(b))
				node.big = true
				node.reward = "coins"
				node.prize = str(16 + c)
			elif NIGHTS.has(c) and i == 1 and not node.has("boss"):
				node.hold = 230.0 + c * 5.0
				node.weather = "night"
			if c == 0:  # с длинными копьями знакомятся сразу
				node.prize = "pike"
			if last:
				node.invasion = true
				node.reward = "coins"
				node.prize = "0"
				node.weather = "sunset"
			nodes.append(node)
			here.append(node)
		for i in before.size():
			# каждый остров ведёт к ближайшим по высоте, и ни один не остаётся без дороги
			var near := here.duplicate()
			var from: Dictionary = before[i]
			near.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return absf(x.y - from.y) < absf(y.y - from.y))
			for k in mini(2, near.size()):
				from.next.append(near[k].id)
		for h: Dictionary in here:
			if not before.is_empty() and not before.any(func(q: Dictionary) -> bool: return h.id in q.next):
				var near := before.duplicate()
				near.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return absf(x.y - h.y) < absf(y.y - h.y))
				near[0].next.append(h.id)
		before = here


func _prize(reward: String, c: int, r: RandomNumberGenerator) -> String:
	match reward:
		"recruit":
			var pool: Array = ["sword", "spear", "archer"] if c < 1 else (["heavy", "engineer", "pike", "archer", "berserk"] if c < 4 else ["heavy", "crossbow", "pike", "berserk", "cavalry", "engineer"])
			return pool[r.randi() % pool.size()]
		"relic":
			return Roster.RELICS.keys()[r.randi() % Roster.RELICS.size()]
	return str(6 + c)


## Сколько отрядов берёт остров: чем важнее бой, тем больше. Поэтому в дело идут разные отряды.
func limit(node := {}) -> int:
	if node.is_empty():
		return 8
	return 8 if node.has("invasion") else 5 if node.has("boss") or node.has("big") else 3 if node.col < 4 else 4


func open_nodes() -> Array:
	return nodes.filter(func(n: Dictionary) -> bool: return n.state == "open")


func team(ids: Array) -> Array:
	var out: Array = []
	for h: Dictionary in heroes:
		if h.id in ids:
			out.append({"cls": h.cls, "level": h.level, "title": h.name, "hero": h})
	return out


## Кто из выбранной роты идёт на остров. Свободные места занимают самые сильные, сначала те, кто не записан в другие роты.
func lineup(node := {}) -> Array:
	var out: Array = []
	for id: int in bands[band]:
		if heroes.any(func(h: Dictionary) -> bool: return h.id == id):
			out.append(id)
	var spare := heroes.filter(func(h: Dictionary) -> bool: return not h.id in out)
	var rank := func(h: Dictionary) -> int:
		var n := 0
		for t: String in Roster.TRACKS:
			n += Roster.step(h, t)
		for i in bands.size():
			if i != band and h.id in bands[i]:
				n -= 100
		return n * 1000 - heroes.find(h)  # при равной силе порядок прежний
	spare.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return rank.call(a) > rank.call(b))
	out.append_array(spare.map(func(h: Dictionary) -> int: return h.id))
	return out.slice(0, limit(node))


## Запомнить состав. Кто не поместился на малый остров, остаётся в роте; кого игрок убрал сам (away), уходит из неё.
func remember(ids: Array, away := -1) -> void:
	var out := ids.duplicate()
	for id: int in bands[band]:
		if not id in out and id != away and heroes.any(func(h: Dictionary) -> bool: return h.id == id):
			out.append(id)
	bands[band] = out


## Итог боя. Возвращает описание добычи для экрана результатов.
func settle(node: Dictionary, sent: Array, result: Dictionary) -> Dictionary:
	var out := {"coins": 0, "fallen": [], "recruit": null, "relic": "", "saved": [], "saved_by": []}
	battles += 1
	for h: Dictionary in heroes.duplicate():
		if h.id in sent and not h.id in result.alive:
			heroes.erase(h)
			if randf() < 0.25 * level_of("healer"):
				heroes.append(h)
				out.saved.append(h.name)
				continue
			fallen.append(h.name)
			out.fallen.append(h.name)
			if h.relic != "":
				relics.append(h.relic)
	col = node.col
	node.state = "won" if result.result > 0 else "lost"
	if result.result > 0:
		out.coins = int(result.houses) * 2 + int(node.diff) + 3 * level_of("hall")
		match node.reward:
			"coins":
				out.coins += int(node.prize)
			"recruit":
				var r := RandomNumberGenerator.new()
				r.seed = seed_value + node.id * 77
				out.recruit = recruit(node.prize, r)
			"relic":
				relics.append(node.prize)
				out.relic = node.prize
	if result.result > 0 and node.has("boss"):
		out.coins += 12
	if result.result > 0 and node.has("hold"):
		out.coins += 6
	coins += out.coins
	stock()
	for n: Dictionary in nodes:
		if n.state == "open" or (n.state == "ahead" and n.col <= col):
			n.state = "closed"  # прилив забрал пройденные воды
	for id: int in node.next:
		nodes[id].state = "open"
	# от войска почти ничего не осталось: из спасённых деревень приходят добровольцы
	var help := RandomNumberGenerator.new()
	help.seed = seed_value + node.id * 131
	while not heroes.is_empty() and heroes.size() < 3 and node.id != nodes[-1].id:
		out.saved_by.append(recruit(["sword", "spear", "archer"][help.randi() % 3], help).name)
	if heroes.is_empty() or (node.id == nodes[-1].id and result.result <= 0):
		finished = -1
	elif node.id == nodes[-1].id:
		finished = 1
	return out


## Цена следующей ступени ветви или -1, если она высшая.
func step_cost(h: Dictionary, track: String, ahead := 0) -> int:
	var n := Roster.step(h, track) + ahead
	if n >= 3:
		return -1
	var c := float(Roster.TRACKS[track][2][n])
	if track in ["weapon", "armor"]:
		c *= 1.0 - 0.15 * level_of("forge")
	return maxi(1, roundi(c))


## Стоимость выбранного набора ступеней: {ветвь: сколько}.
func plan_cost(h: Dictionary, plan: Dictionary) -> int:
	var sum := 0
	for t: String in plan:
		for i in int(plan[t]):
			var c := step_cost(h, t, i)
			if c < 0:
				return -1
			sum += c
	return sum


func buy_plan(h: Dictionary, plan: Dictionary) -> bool:
	var c := plan_cost(h, plan)
	if c <= 0 or coins < c:
		return false
	coins -= c
	for t: String in plan:
		h[t] = Roster.step(h, t) + int(plan[t])
	return true


# ---------- поселение ----------
func level_of(k: String) -> int:
	return int(built.get(k, 0))


func build(k: String) -> bool:
	var n := level_of(k)
	if n >= 3 or coins < int(Settlement.COST[n]):
		return false
	coins -= int(Settlement.COST[n])
	built[k] = n + 1
	if k == "market":
		stock()
	return true


## Лавка обновляется после каждого боя.
func stock() -> void:
	shop.clear()
	var all := Roster.RELICS.keys()
	all.shuffle()
	for i in level_of("market"):
		shop.append({"relic": all[i], "cost": randi_range(12, 18)})


func buy_relic(i: int) -> bool:
	if i >= shop.size() or coins < int(shop[i].cost):
		return false
	coins -= int(shop[i].cost)
	relics.append(shop[i].relic)
	shop.remove_at(i)
	return true


func waves(node: Dictionary) -> Array:
	var s: int = seed_value + node.id * 31
	if node.has("hold"):  # до рассвета волны идут одна за другой
		var w := WaveMaker.make(node.diff, s, 9, "", FORCE[limit(node)] * 0.75)
		for q: Dictionary in w:
			q.pause = 30.0
		return w
	return WaveMaker.invasion(node.diff, s) if node.has("invasion") else WaveMaker.make(node.diff, s, -1, node.get("boss", ""), FORCE[limit(node)])


func supplies(node: Dictionary) -> int:
	return 3 + level_of("workshop") + mini(int(node.col) / 3, 4) + (4 if node.has("invasion") else 0)


func take_relic(h: Dictionary) -> void:
	if h.relic != "":
		relics.append(h.relic)
		h.relic = ""


func give_relic(h: Dictionary, relic: String) -> void:
	if not relic in relics:
		return
	relics.erase(relic)
	if h.relic != "":
		relics.append(h.relic)
	h.relic = relic


# ---------- сохранение ----------
func save() -> void:
	Settlement.store(built)
	var f := FileAccess.open(PATH + ".tmp", FileAccess.WRITE)
	f.store_string(JSON.stringify({"v": 1, "seed": seed_value, "hard": hard, "nodes": nodes, "heroes": heroes, "fallen": fallen, "relics": relics, "coins": coins, "col": col, "next_id": next_id, "finished": finished, "battles": battles, "built": built, "shop": shop, "bands": bands, "band": band}))
	f.close()
	# сначала пишем рядом, потом подменяем: обрыв питания не испортит поход
	DirAccess.rename_absolute(PATH + ".tmp", PATH)


static func load_saved() -> Campaign:
	if not FileAccess.file_exists(PATH):
		return null
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not j is Dictionary or j.get("v", 0) != 1:
		return null
	var c := Campaign.new()
	c.seed_value = int(j.seed)
	c.hard = int(j.get("hard", 1))
	c.nodes = j.nodes
	for n: Dictionary in c.nodes:
		n.id = int(n.id)
		n.col = int(n.col)
		n.next = n.next.map(func(x: float) -> int: return int(x))
	c.heroes = j.heroes
	for h: Dictionary in c.heroes:
		h.id = int(h.id)
		for t: String in Roster.TRACKS:
			h[t] = int(h.get(t, 0))
	c.fallen = j.fallen
	c.relics = j.relics
	c.coins = int(j.coins)
	c.col = int(j.col)
	c.next_id = int(j.next_id)
	c.finished = int(j.finished)
	c.battles = int(j.battles)
	c.built = Settlement.saved()
	for k: String in j.get("built", {}):  # походы 0.4.0 хранили поселение у себя
		c.built[k] = maxi(c.level_of(k), int(j.built[k]))
	c.shop = j.get("shop", [])
	var kept: Array = j.get("bands", [])
	for i in mini(kept.size(), c.bands.size()):
		c.bands[i] = kept[i].map(func(x: float) -> int: return int(x))
	c.band = clampi(int(j.get("band", 0)), 0, c.bands.size() - 1)
	return c


static func erase() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
