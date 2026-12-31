extends SceneTree
## С любого места острова можно дойти до лагеря: godot --headless --path . --script tests/walk_test.gd -- [ОСТРОВ]


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var d := IslandData.open(a[0] if a.size() > 0 else "shore_01")
	var so := Sortie.new()
	so.setup(d, [HeroMaker.make(RandomNumberGenerator.new())], 1)
	var bad := 0
	var n := 0
	var slid := 0.0
	var to := so.camp
	for x in range(-24, 24):
		for z in range(-14, 14):
			var p := Vector2(x + 0.5, z + 0.5)
			if d.nav(p) == 0 or d.push_out(p, 0.15).distance_to(p) > 0.01:
				continue
			var b := Body.new()
			b.team = 1
			b.pos = p
			b.y = d.floor_at(p, d.height_at(p) + 0.3)
			b.speed = 2.2
			b.radius = 0.2
			n += 1
			var t := 0.0
			while t < 45.0 and b.pos.distance_to(to) > 1.5:
				SortieMove.walk(so, b, to, 1.0 / 30.0, 1.0)
				if b.wedge > 2.2: slid += 1.0
				t += 1.0 / 30.0
			if t >= 45.0:
				bad += 1
				print("не дошёл из (%.1f, %.1f), застрял в (%.2f, %.2f, %.2f), путь %s" % [p.x, p.y, b.pos.x, b.pos.y, b.y, b.path])
	print("Провалено %d из %d мест, выбирались %.0f с" % [bad, n, slid / 30.0])
	quit(1 if bad else 0)
