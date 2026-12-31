extends SceneTree
## Драка чем придётся: godot --headless --path . --script tests/scramble_test.gd
## Потеря и подбор оружия, камни, крайние меры, прыжок с уступа, выход врага через край, ни одного скачка тела.
var bad := 0


func _init() -> void:
	_arms()
	_leap()
	_grab()
	_stones()
	_save()
	_smooth()
	print("Провалено %d" % bad)
	quit(1 if bad else 0)


## Выбитое оружие ложится рядом, хозяин подбирает его и снова сражается своим.
func _arms() -> void:
	var so := _start("trial", ["farmer"], {"e_grunt": 1}, 3)
	so.step(1.0 / 60.0)
	var b := so.heroes[0]
	var own := b.own
	so.foes[0].pos = b.pos + Vector2(9, 0)
	Scramble.lose(so, b, "twisted", Vector2(1, 0))
	_ok(b.tool == "" and b.style == "fists" and so.litter.any(func(it: Dictionary) -> bool: return it.tool == own), "без оружия дерётся кулаками, оружие лежит рядом")
	b.foe = null
	so.foes[0].hp = 0.0
	so.foes.clear()
	for i in 600:
		if b.tool != own:
			b.want_t -= 1.0 / 60.0
			if b.act == "":
				Scramble.turn(so, b, 1.0 / 60.0)
			else:
				SortieStrike.act(so, b, 1.0 / 60.0)
	_ok(b.tool == own and b.style == Scramble.TOOLS[own].style, "поднял своё: %s" % b.tool)
	Scramble.lose(so, b, "snapped", Vector2(1, 0))
	_ok(b.tool == Scramble.LOSS.stub, "древко лопнуло, в руках обломок")
	b.lost.append("arm_r")
	_ok(not Scramble.fits(b, "sword"), "без правой руки меч не взять")


## Зажатый троими у края уступа трус прыгает вниз и остаётся жив.
func _leap() -> void:
	var so := _start("shore_01", ["thief"], {}, 5)
	var d := so.data
	var b := so.heroes[0]
	var spots: Array[Vector2] = []
	for x in range(-40, 41):
		for z in range(-25, 26):
			var p := Vector2(x, z) * 0.5
			b.pos = p
			b.y = d.floor_at(p, d.height_at(p) + 0.1)
			if d.nav(p) == 1 and b.y > 0.6 and Despair._ledge(so, b) != Vector2.INF:
				spots.append(p)
	_ok(spots.size() > 3, "на острове есть откуда прыгать (мест %d)" % spots.size())
	var good := 0
	var n := mini(spots.size(), 12)
	for i in n:
		so = _start("shore_01", ["thief"], {}, i)
		b = so.heroes[0]
		b.pos = spots[i * spots.size() / n]
		b.y = d.floor_at(b.pos, d.height_at(b.pos) + 0.1)
		var high := b.y
		Despair._do(so, b, "leap", [] as Array[Body])
		for t in 90:
			SortieMove.body(so, b, Vector2.ZERO, 1.0 / 60.0)
		good += 1 if not b.air and not b.dead and b.y < high - 0.4 and b.hp > b.max_hp * 0.7 and d.nav(b.pos) == 1 else 0
	_ok(good >= n - 1, "спрыгнул и цел (%d из %d)" % [good, n])
	var chose := [0]
	for i in n:   # сам решается, когда трое прижали к краю
		so = _start("shore_01", ["thief"], {"e_grunt": 3}, i)
		so.waves = [[0, "n", ["e_grunt", "e_grunt", "e_grunt"]]]
		so.step(1.0 / 60.0)
		b = so.heroes[0]
		b.pos = spots[i * spots.size() / n]
		b.y = d.floor_at(b.pos, d.height_at(b.pos) + 0.1)
		b.fear = 0.8
		var back := -Despair._ledge(so, b)
		for k in 3:
			var f := so.foes[k]
			f.climb = 0.0
			f.pos = d.nearest_stand(b.pos + back.rotated((k - 1) * 0.9) * 0.9, b.y)
			f.y = d.floor_at(f.pos, b.y + 0.3)
		so.event.connect(func(kind: String, _at: Vector3, _who: Variant) -> void: chose[0] += 1 if kind == "leap" else 0)
		for q in 120:
			so.step(1.0 / 60.0)
	_ok(chose[0] >= 2, "прижатый к уступу прыгает сам (%d из %d)" % [chose[0], n])


## Прикрывается врагом, тот не бьёт, потом летит в своих.
func _grab() -> void:
	var so := _start("trial", ["mercenary"], {"e_runner": 3}, 4)
	so.step(1.0 / 60.0)
	var b := so.heroes[0]
	for i in 3:
		so.foes[i].pos = b.pos + Vector2.from_angle(i * 1.2) * 0.8
	var f := so.foes[0]
	Despair._do(so, b, "grab", so.foes)
	var hits := 0
	for i in 400:
		so.step(1.0 / 60.0)
		hits += 1 if f.held_by == b and f.act != "" else 0
		if b.held == null:
			break
	_ok(hits == 0 and b.held == null and f.held_by == null, "схваченный не бьёт, хватка кончается")


## Камни в карманах летят во врага издали.
func _stones() -> void:
	var lobs := 0
	for n in 6:
		var so := _start("trial", ["farmer"], {"e_grunt": 1}, n)
		so.heroes[0].pocket = 2
		var was := ""
		for i in 600:
			so.step(1.0 / 60.0)
			lobs += 1 if so.heroes[0].act == "lob" and was != "lob" else 0
			was = so.heroes[0].act
	_ok(lobs >= 3, "бросает камни, пока враг идёт (%d за 6 боёв)" % lobs)


## Записанная посреди схватки вылазка помнит, у кого что в руках, кто кого держит и что лежит на земле.
func _save() -> void:
	var so := _start("trial", ["mercenary", "farmer"], {"e_runner": 3}, 6)
	so.step(1.0 / 60.0)
	Scramble.lose(so, so.heroes[1], "twisted", Vector2(1, 0))
	so.foes[0].pos = so.heroes[0].pos + Vector2(0.6, 0)
	Despair._do(so, so.heroes[0], "grab", so.foes)
	var back := _start("trial", ["mercenary", "farmer"], {}, 1)
	SortieSave.unpack(back, str_to_var(var_to_str(SortieSave.pack(so, Trial.ISLE))))
	_ok(back.heroes[1].tool == "" and back.litter.size() == so.litter.size(), "запись помнит потерянное оружие")
	_ok(back.heroes[0].held == back.foes[0] and back.foes[0].held_by == back.heroes[0], "запись помнит, кто кого держит")


## Никто не перескакивает с места на место: ни враг при выходе через край, ни свой в схватке.
func _smooth() -> void:
	var worst := 0.0
	var climbed := 0
	for n in 3:
		var so := _start("shore_01", ["farmer", "thief", "militia", "mercenary", "hunter"], {}, n)
		so.waves = [[1, "n", ["e_grunt", "e_runner", "e_shield", "e_grunt"]], [9, "w", ["e_grunt", "e_runner", "e_bow", "e_grunt"]]]
		var was := {}
		while so.result == 0 and so.time < 45.0:
			so.step(1.0 / 60.0)
			for b: Body in so.heroes + so.foes:
				if was.has(b) and b.carrier == null and not b.down and not b.aboard:
					worst = maxf(worst, b.pos.distance_to(was[b]))
				climbed += 1 if not was.has(b) and b.climb > 0.0 else 0
				was[b] = b.pos
				if b.carrier or b.down:
					was.erase(b)
	_ok(climbed >= 20, "враги лезут через край (%d)" % climbed)
	_ok(worst < 0.2, "тела не перескакивают: самый большой шаг за кадр %.2f м" % worst)


func _start(isle: String, trades: Array, them: Dictionary, sd: int) -> Sortie:
	HeroRules.now = HeroRules.clean({"them": them})
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var team: Array = []
	for t: String in trades:
		team.append(HeroMaker.make(rng, 1, [] as Array[String], t))
		team[-1].level = 4
	var so := Sortie.new()
	so.setup(IslandData.open(isle), team, sd, 1.0, isle, 2)
	return so


func _ok(yes: bool, what: String) -> void:
	print("ok   " if yes else "FAIL ", what)
	bad += 0 if yes else 1
