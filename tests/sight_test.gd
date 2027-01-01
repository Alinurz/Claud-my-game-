extends SceneTree
## Зрение, слух и скрытность: godot --headless --path . --script tests/sight_test.gd [-- trace]
## Видят вперёд, а не спиной, куст и стена закрывают, бег слышно, к стоящему спиной подкрадываются, засада бьёт первой, спрятавшихся в конце концов находят.

const ISLE := "shore_01"
var data := IslandData.open(ISLE)
var bad := 0
var loud := false


func _init() -> void:
	loud = "trace" in OS.get_cmdline_user_args()
	var bush: Vector3 = data.cover[data.cover_around(Vector2(-0.06, 4.42), 0.5, 0.3)[0]]
	var at := Vector2(-1.0, 3.4)
	_ok("спереди замечает", _notice(at, 0.0, Vector2(0, 3.5), 1.0), 0.1, 3.0)
	_ok("спиной не видит", _notice(at, PI, Vector2(0, 3.5), 0.0), INF, INF)
	_ok("бег за спиной слышит", _notice(at, PI, Vector2(0, 3.0), 2.0), 0.1, 2.5)
	_ok("тихий шаг за спиной не слышит", _notice(at, PI, Vector2(0, 2.0), 0.5, true), INF, INF)
	var b2 := Vector2(bush.x, bush.z)
	_ok("в кусте не видит", _notice(b2 - Vector2(0, 3.0), 0.0, Vector2(0, 3.0), 0.0), INF, INF)
	_ok("вплотную видит и в кусте", _notice(b2 - Vector2(0, 0.9), 0.0, Vector2(0, 0.9), 0.0), 0.1, 3.0)
	_stalk()
	_ambush()
	_found()
	print("Зрение и скрытность: провалено %d" % bad)
	quit(1 if bad else 0)


func _ok(what: String, got: float, least: float, most: float) -> void:
	var good := got >= least and got <= most
	bad += 0 if good else 1
	print("%s %s: %.2f" % ["ok" if good else "FAIL", what, got])


func _sortie(s: int, trades: Array) -> Sortie:
	var so := Sortie.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = s * 77 + 3
	var team: Array = []
	var names: Array[String] = []
	for t: String in trades:
		var h := HeroMaker.make(rng, 1, names)
		h.merge({"trade": t, "traits": ["calm", "strict"], "weak": "", "level": 2}, true)
		names.append(h.name)
		team.append(h)
	so.setup(data, team, s, 1.0, ISLE, 1)
	return so


func _guard(so: Sortie, at: Vector2, face: float) -> Body:
	so.isle = so.isle.duplicate(true)
	so.isle.sides.test = [at.x, at.y]
	SortieFoe.land(so, "test", ["e_grunt"], true)
	var g: Body = so.foes[-1]
	g.pos = at
	g.y = data.floor_at(at, data.height_at(at) + 0.3)
	g.face = face
	g.goal = at          # стоит на месте и глядит в одну сторону
	g.seek_t = 99.0
	g.spot = PI * 0.5 - face
	return g


## Через сколько секунд стоящий в at часовой заметит человека на расстоянии off. INF: за 6 секунд не заметил.
func _notice(at: Vector2, face: float, off: Vector2, speed: float, sneak := false) -> float:
	var so := _sortie(1, ["farmer"])
	var g := _guard(so, at, face)
	g.role = ""
	var h := so.heroes[0]
	h.pos = at + off
	h.y = data.height_at(h.pos)
	h.run = Vector2(speed, 0)
	h.sneak = sneak
	for i in 24:
		so.time += 0.25
		Sight.look(so, h)
		Sight.look(so, g)
		if Sight.sees(so, g, h):
			return so.time
	return INF


## Двое подкрадываются к часовому, который стоит к ним спиной. Первый удар должен застать врасплох.
func _stalk() -> void:
	var n := 0
	# на 96 зёрнах удаётся около 4 раз из 10; на дюжине случай решал больше, чем код
	for s in 48:
		var so := _sortie(s, ["thief", "farmer"])
		var g := _guard(so, Vector2(4.6, 3.6), PI * 0.5)
		var got := [false]
		so.event.connect(func(k: String, _p: Vector3, _w: Variant) -> void: got[0] = got[0] or k == "caught")
		while so.result == 0 and so.time < 25.0 and not got[0] and not g.dead:
			so.step(1.0 / 60.0)
		n += int(got[0])
		if loud:
			print("  часовой %d: %s за %.1f с" % [s, "врасплох" if got[0] else "заметил", so.time])
	_ok("к часовому подкрались, из 48", n, 12, 48)


## По знаку «Засада» пятёрка садится в кусты. Враг ищет лагерь, и первый удар за ней.
func _ambush() -> void:
	var n := 0
	var sat := 0
	for s in 10:
		var so := _sortie(s, ["thief", "farmer", "militia", "hunter", "woodcutter"])
		var got := [0]
		so.event.connect(func(k: String, _p: Vector3, w: Variant) -> void:
			if k == "caught" and got[0] == 0: got[0] = 1 if w[0].team == 0 else -1
			if loud and k == "spotted":
				for h in so.heroes:
					if Sight.sees(so, w, h): print("    %.1f %s замечен с %.1f м: %s, скрыт %.1f, %s" % [so.time, h.trade, h.pos.distance_to(w.pos), h.plan, h.veil, h.pos]))
		so.sign_to(so.heroes, "hide", so.camp)
		while so.result == 0 and so.time < 45.0 and got[0] == 0:
			so.step(1.0 / 60.0)
			if so.steps == 840:
				sat += so.heroes.filter(func(b: Body) -> bool: return b.veil > 0.0 and b.plan == "hide").size()
		n += int(got[0] == 1)
		if loud:
			print("  засада %d: %d на %.1f с" % [s, got[0], so.time])
	_ok("сели в кусты из 50", sat, 30, 50)
	_ok("засада ударила первой, из 10", n, 6, 10)


## Бездельники не отсидятся: враг в конце концов находит по следам.
func _found() -> void:
	var longest := 0.0
	for s in 6:
		var so := _sortie(s, ["thief"])
		so.waves = [[1.0, "w", ["e_grunt", "e_runner"]]]
		var h := so.heroes[0]
		while so.result == 0 and so.time < 150.0 and not Sight.exposed(so, h):
			so.step(1.0 / 60.0)
		longest = maxf(longest, so.time)
	_ok("одиночку находят, дольше всего с", longest, 3.0, 120.0)
