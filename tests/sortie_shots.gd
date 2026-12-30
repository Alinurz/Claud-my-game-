extends SceneTree
## Снимки вылазки: godot --path . --script tests/sortie_shots.gd -- ПАПКА people|fight СЕКУНДЫ...
var dir := ""

func _snap(n: String, f := 4) -> void:
	RenderingServer.render_loop_enabled = true
	for i in f: await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [dir, n])

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	dir = a[0]
	root.add_child(Sfx.new())
	Sfx.enabled = false
	seed(5)
	HeroStore.path = "user://shots_heroes.json"
	DirAccess.remove_absolute(HeroStore.path)
	var w := World.create("shore_01", "tide")
	root.add_child(w)
	var store := HeroStore.load_saved()
	if a[1] == "people":
		store.crystals = 400
		var s := HeroesScreen.new()
		root.add_child(s)
		s.setup(store, w)
		s.rng.seed = 12
		for i in 30: await process_frame
		await _snap("summon")
		s._call_up(1, false)
		for i in 60: await process_frame
		await _snap("light")
		for i in 60: await process_frame
		await _snap("reveal")
		s._next()
		for i in 11: store.summon(s.rng)
		s.tab = "people"
		s.picked = store.list[2].id
		s._ring()
		s._show()
		for i in 60: await process_frame
		await _snap("people")
		store.fallen = [store.list[4]]
		store.fallen[0]["end"] = "Погиб на Пустом берегу. Последний враг: громила. До этого поверг врагов: 4."
		s.tab = "memory"
		s._show()
		for i in 12: await process_frame
		await _snap("memory")
		quit()
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for t: String in ["militia", "thief", "woodcutter", "healer", "hunter"] if a[1] == "fight" else ["farmer", "fisher", "mercenary", "mage", "knight"]:
		var h := HeroMaker.make(rng, 1, [], t)
		store.list.append(h)
		store.team.append(h.id)
	var b := SortieScreen.new()
	root.add_child(b)
	b.setup(w, store.crew(), 3)
	b.set_process(false)
	for i in a.size() - 2:
		var to := float(a[i + 2])
		while b.so.time < to - 1.2 and b.so.result == 0:
			b.so.step(1.0 / 60.0)
		RenderingServer.render_loop_enabled = false
		while b.so.time < to and b.so.result == 0:
			b._process(1.0 / 60.0)
			w.camera._process(1.0 / 60.0)
		b._ask = 0.0
		for k in 60:
			b._camera(0.02)
			w.camera._process(0.05)
		await _snap("fight_%s_%d" % [a[1], int(to)], 3)
		print("%d: врагов %d, %s" % [to, b.so.foes.size(), b.so.heroes.map(func(q: Body) -> String: return "%s %s %s" % [q.hero.name, q.act, q.plan])])
	if a[1] == "fight":
		while b.so.result == 0:
			b.so.step(1.0 / 60.0)
		var got := store.settle(b.so, "shore_01")
		var r := SortieResult.new()
		root.add_child(r)
		r.setup(b.so, got)
		await _snap("result", 8)
	quit()
