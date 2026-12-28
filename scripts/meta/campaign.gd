class_name Campaign
extends RefCounted
## Поход через архипелаг: карта, отряды, монеты, сохранение.

const PATH := "user://campaign.json"
const COLUMNS := 10
## Сложность похода: название, множитель силы волн, пояснение.
const HARD := [["Спокойный", 0.7, "Можно ошибаться"], ["Обычный", 1.0, "Потери неизбежны"], ["Суровый", 1.3, "Каждый приказ важен"]]
const REGION := ["meadow", "meadow", "autumn", "autumn", "heath", "heath", "snow", "snow", "snow", "heath"]
const WEATHER := {"meadow": ["clear", "clear", "sunset"], "autumn": ["sunset", "clear", "rain"], "heath": ["fog", "sunset", "rain"], "snow": ["clear", "fog", "clear"]}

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


static func biome_islands() -> Dictionary:
	var out := {"meadow": [], "autumn": [], "snow": [], "heath": []}
	for i in range(1, 29):
		out[["meadow", "autumn", "snow", "heath"][(i - 1) % 4]].append("isle_%02d" % i)
	return out


static func start(s: int, level := 1) -> Campaign:
	var c := Campaign.new()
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
			if pool[b].is_empty():
				b = "meadow" if not pool["meadow"].is_empty() else "autumn"
			var island: String = "island_01" if c == 0 else pool[b].pop_back()
			# награды чередуются, чтобы в каждом столбце был выбор
			var reward: String = ["coins", "recruit", "relic"][(i + c) % 3] if c > 0 else "recruit"
			var node := {"id": nodes.size(), "col": c, "y": (i + 0.5) / n + r.randf_range(-0.05, 0.05), "island": island, "diff": (1.6 + c * 1.0 + (0.5 if reward != "coins" else 0.0)) * HARD[hard][1],
				"reward": reward, "prize": _prize(reward, c, r), "weather": WEATHER[b][r.randi() % 3], "next": [], "state": "open" if c == 0 else "ahead"}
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
			var pool: Array = ["sword", "spear", "archer"] if c < 1 else (["heavy", "engineer", "archer", "berserk"] if c < 4 else ["heavy", "crossbow", "berserk", "cavalry", "engineer"])
			return pool[r.randi() % pool.size()]
		"relic":
			return Roster.RELICS.keys()[r.randi() % Roster.RELICS.size()]
	return str(6 + c)


func limit() -> int:
	return 8


func open_nodes() -> Array:
	return nodes.filter(func(n: Dictionary) -> bool: return n.state == "open")


func team(ids: Array) -> Array:
	var out: Array = []
	for h: Dictionary in heroes:
		if h.id in ids:
			out.append({"cls": h.cls, "level": h.level, "title": h.name, "hero": h})
	return out


## Итог боя. Возвращает описание добычи для экрана результатов.
func settle(node: Dictionary, sent: Array, result: Dictionary) -> Dictionary:
	var out := {"coins": 0, "fallen": [], "recruit": null, "relic": ""}
	battles += 1
	for h: Dictionary in heroes.duplicate():
		if h.id in sent and not h.id in result.alive:
			heroes.erase(h)
			fallen.append(h.name)
			out.fallen.append(h.name)
			if h.relic != "":
				relics.append(h.relic)
	col = node.col
	node.state = "won" if result.result > 0 else "lost"
	if result.result > 0:
		out.coins = int(result.houses) * 2 + int(node.diff)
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
	coins += out.coins
	for n: Dictionary in nodes:
		if n.state == "open" or (n.state == "ahead" and n.col <= col):
			n.state = "closed"  # прилив забрал пройденные воды
	for id: int in node.next:
		nodes[id].state = "open"
	if heroes.is_empty() or (node.col == COLUMNS - 1 and result.result <= 0):
		finished = -1
	elif node.col == COLUMNS - 1:
		finished = 1
	return out


func level_cost(h: Dictionary) -> int:
	return Roster.LEVEL_COST[h.level] if h.level < 3 else -1


func level_up(h: Dictionary) -> bool:
	var c := level_cost(h)
	if c < 0 or coins < c:
		return false
	coins -= c
	h.level += 1
	return true


func give_relic(h: Dictionary, relic: String) -> void:
	if not relic in relics:
		return
	relics.erase(relic)
	if h.relic != "":
		relics.append(h.relic)
	h.relic = relic


# ---------- сохранение ----------
func save() -> void:
	var f := FileAccess.open(PATH + ".tmp", FileAccess.WRITE)
	f.store_string(JSON.stringify({"v": 1, "seed": seed_value, "hard": hard, "nodes": nodes, "heroes": heroes, "fallen": fallen, "relics": relics, "coins": coins, "col": col, "next_id": next_id, "finished": finished, "battles": battles}))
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
		h.level = int(h.level)
	c.fallen = j.fallen
	c.relics = j.relics
	c.coins = int(j.coins)
	c.col = int(j.col)
	c.next_id = int(j.next_id)
	c.finished = int(j.finished)
	c.battles = int(j.battles)
	return c


static func erase() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
