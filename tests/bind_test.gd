extends SceneTree
## Сцепка и захват: godot --headless --path . --script tests/bind_test.gd [-- show]
## Поединки один на один: как часто сцепляются, сколько длится, чем кончается, не зависает ли пара.
const PAIRS := [["mercenary", "e_grunt", 6, 6], ["knight", "e_grunt", 8, 8], ["militia", "e_grunt", 6, 6], ["militia", "e_shield", 2, 2], ["thief", "e_runner", 8, 8], ["fisher", "e_grunt", 5, 5]]
const N := 12
var bad := 0
var seen := {}
var longest := 0.0


func _init() -> void:
	var d := IslandData.open(Trial.ISLE)
	var show := "show" in OS.get_cmdline_user_args()
	var sum := {}
	for p: Array in PAIRS:
		seen = {}
		for n in N:
			_fight(d, p, 300 + n)
		if show:
			print(p, " ", seen)
		for k: String in seen:
			sum[k] = sum.get(k, 0) + seen[k]
	_ok(sum.get("bind", 0) >= N, "клинки сцепляются (%d)" % sum.get("bind", 0))
	_ok(sum.get("gripped", 0) >= 5, "ловят за руку (%d)" % sum.get("gripped", 0))
	_ok(sum.get("overpowered", 0) >= 3, "пересиливают (%d)" % sum.get("overpowered", 0))
	_ok(longest < float(Bind.T.most) + 1.0, "никто не зависает в сцепке (дольше всех %.1f с)" % longest)
	_ok(sum.get("half", 0) == 0, "связаны всегда оба")
	print("Сцепка: провалено %d" % bad)
	quit(1 if bad else 0)


func _fight(d: IslandData, p: Array, sd: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var h := HeroMaker.make(rng, 1, [] as Array[String], p[0])
	h.level = p[2]
	HeroRules.now = HeroRules.clean({"them": {p[1]: 1}})
	var so := Sortie.new()
	so.setup(d, [h], sd, 1.0, Trial.ISLE, p[3])
	so.event.connect(func(kind: String, _at: Vector3, _who: Variant) -> void:
		if kind in ["bind", "gripped", "overpowered", "grabbed"]:
			seen[kind] = seen.get(kind, 0) + 1)
	var t := 0.0
	var was := false
	while so.result == 0 and so.time < 60.0:
		so.step(1.0 / 60.0)
		var b := so.heroes[0]
		var on := Bind.on(b)
		if on:
			t = b.act_t
			longest = maxf(longest, t)
			if not Bind.on(b.tied) and b.tied.up() and b.tied.stun <= 0.0 and b.tied.lying <= 0.0:
				seen["half"] = seen.get("half", 0) + 1
		elif was:
			var out := b.act if b.act != "" else "-"
			seen[">" + out] = seen.get(">" + out, 0) + 1
			seen["sec"] = seen.get("sec", 0.0) + t
		was = on
	HeroRules.now = HeroRules.clean({})


func _ok(yes: bool, what: String) -> void:
	print("ok   " if yes else "FAIL ", what)
	bad += 0 if yes else 1
