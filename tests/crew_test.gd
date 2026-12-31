extends SceneTree
## Край острова, лучник вблизи и пятёрка у подъёма: godot --headless --path . --script tests/crew_test.gd
var bad := 0


func _init() -> void:
	for id: String in ["trial", "shore_01", "island_01"] + Content.lands.isles.keys():
		_edge(id)
	_archer()
	_pass()
	print("Провалено %d" % bad)
	quit(1 if bad else 0)


## У рваного края под ногами ровно та земля, что нарисована.
func _edge(id: String) -> void:
	var d := IslandData.open(id)
	d.bake_nav()
	var land := IslandView.mesh_of(id).generate_triangle_mesh()
	var off := 0
	var n := 0
	var line: Array[Vector2] = []
	for q in d.coast:
		for deep: float in [0.4, 0.7, 1.0, 1.3, 1.6, 1.9]:   # от края внутрь
			for ring: PackedVector2Array in Geometry2D.offset_polygon(q, -deep):
				line.append_array(Array(ring))
	for p in line:
		if d.nav(p) != 1:
			continue
		var hit := land.intersect_ray(Vector3(p.x, 20, p.y), Vector3.DOWN)
		if not hit.is_empty() and float(hit.position.y) > 0.8:   # уступ повыше: там край скалы, а не берег
			continue
		off += 1 if hit.is_empty() or absf(float(hit.position.y) - d.floor_at(p, d.height_at(p) + 0.1)) > 0.2 else 0
		n += 1
	_ok(n > 100 and off < n * 0.02, "%s: у края стоят на земле (точек %d, мимо %d)" % [id, n, off])


## Лучник, к которому подошли, бьётся луком и стрелой, а не только пятится.
func _archer() -> void:
	var d := IslandData.open(Trial.ISLE)
	HeroRules.now = HeroRules.clean({"them": {"e_grunt": 1}})
	var blows := 0
	for n in 8:
		var so := _start(d, Trial.ISLE, ["hunter"], n, 8, 1.0, 8)
		var was := ""
		while so.result == 0 and so.time < 60.0:
			so.step(1.0 / 60.0)
			var act := so.heroes[0].act
			blows += 1 if act != was and act in ["stave", "prick", "kick", "head", "trip"] else 0
			was = act
	_ok(blows >= 8, "лучник дерётся вблизи (ударов %d за 8 боёв)" % blows)
	HeroRules.now = HeroRules.clean({})


## Враг идёт по лестнице, пятёрка встречает его внизу.
func _pass() -> void:
	var d := IslandData.open("shore_01")
	var met := 0
	for n in 4:
		var so := _start(d, "shore_01", ["militia", "thief", "woodcutter", "farmer", "hunter"], n, 5, 0.6, 1)
		so.waves = [[2, "n", ["e_grunt", "e_grunt", "e_grunt", "e_grunt"]]]
		while so.result == 0 and so.time < 40.0:
			so.step(1.0 / 60.0)
			if so.crew.at != Vector2.INF and so.count(so.foes, so.crew.at, 3.0) > 0:
				met += 1 if so.count(so.heroes, so.crew.at, 3.2) >= 3 else 0
				break
	_ok(met >= 3, "пятёрка держит низ лестницы (%d из 4)" % met)


func _start(d: IslandData, isle: String, trades: Array, sd: int, level: int, ease_: float, deep: int) -> Sortie:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var team: Array = []
	for t: String in trades:
		team.append(HeroMaker.make(rng, 1, [] as Array[String], t))
		team[-1].level = level
	var so := Sortie.new()
	so.setup(d, team, sd, ease_, isle, deep)
	return so


func _ok(yes: bool, what: String) -> void:
	print("ok   " if yes else "FAIL ", what)
	bad += 0 if yes else 1
