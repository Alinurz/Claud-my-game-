extends SceneTree
## Снимки вылазки: godot --path . --script tests/sortie_shots.gd -- ПАПКА people|fight СЕКУНДЫ...
var dir := ""

func _snap(n: String, f := 4) -> void:
	RenderingServer.render_loop_enabled = true
	for i in f: await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [dir, n])

func _init() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	dir = a[0]
	root.add_child(Sfx.new())
	Sfx.enabled = false
	seed(5)
	HeroStore.path = "user://shots_heroes.json"
	HeroStore.wipe()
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
		s.call_up(1, false)
		for i in 60: await process_frame
		await _snap("light")
		for i in 60: await process_frame
		await _snap("reveal")
		s.next_newcomer()
		for i in 11: store.summon(s.rng)
		s.tab = "people"
		s.picked = store.list[2].id
		CampScene.gather(s)
		s.refresh()
		for i in 60: await process_frame
		await _snap("people")
		store.fallen = [store.list[4]]
		store.fallen[0]["end"] = "Погиб на Пустом берегу. Последний враг: громила. До этого поверг врагов: 4."
		s.tab = "memory"
		s.refresh()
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
	b.setup(w, store.crew(), int(a[3]) if a.size() > 3 and a[2] == "moves" else 3)
	b.set_process(false)
	if a.size() > 2 and a[2] == "moves":
		# по кадру на каждое движение: у героев и у врагов
		b._root.visible = false
		var want := {}
		for n: String in ["shove", "trip", "head", "stomp", "tackle", "toss", "leap", "flail", "back", "stumble", "kick"]:
			want["h_" + n] = true
			want["e_" + n] = true
		RenderingServer.render_loop_enabled = false
		var tick := 0
		while not want.is_empty() and b.so.time < 330.0 and b.so.result == 0:
			b.so.step(1.0 / 60.0)
			tick += 1
			b.view.present(1.0 / 60.0)
			for q: Body in b.so.heroes + b.so.foes:
				var n := ("h_" if q.team == 0 else "e_") + q.act
				var part := q.act_t / maxf(q.act_len, 0.01)
				if want.has(n) and part > (0.38 if q.act in ["leap", "back"] else 0.46) and part < 0.6:
					want.erase(n)
					var yaw := q.face + 1.2
					var at := q.v3(0.35)
					w.camera.view(yaw, 0.35, 3.2, Vector3(at.x, 0, at.z) + Vector3(sin(yaw), 0, cos(yaw)) * ((2.2 - at.y) / tan(0.35)))
					await _snap("mv_" + n, 2)
					break
		print("не увидел: ", want.keys())
		quit()
		return
	if a.size() > 2 and a[2] == "watch":
		# ищет нужные мгновения: раненый, перевязка, вынос, лодка, кадры схватки подряд
		var want := {"down": func(q: Body) -> bool: return q.down and q.carrier == null and q.bleed < 32.0, "mend": func(q: Body) -> bool: return q.act == "mend" and q.act_t > 0.8,
			"carry": func(q: Body) -> bool: return q.carried != null, "roll": func(q: Body) -> bool: return q.act == "roll" and q.act_t > 0.2, "pier": func(q: Body) -> bool: return q.board > 0.6 and q.board < 0.9, "sail": func(_q: Body) -> bool: return b.so.result > 0}
		b._root.visible = false
		var seq := 0
		while not want.is_empty() and b.so.time < 330.0:
			RenderingServer.render_loop_enabled = false
			b._process(1.0 / 60.0)
			w.camera._process(1.0 / 60.0)
			var fight: Body = null
			for q in b.so.heroes:
				if q.up() and q.foe and q.act != "" and q.foe.pos.distance_to(q.pos) < 1.2 and b.so.foes.size() > 3:
					fight = q
			if fight and seq < 6 and b.so.time > 25.0 and int(b.so.time * 60.0) % 9 == 0:
				w.camera.view(0.5, 0.42, 3.4, w.camera._limit(fight.v3()))
				await _snap("seq_%s_%d" % [a[1], seq], 2)
				seq += 1
			for k: String in want.keys():
				for q in b.so.heroes:
					if want.has(k) and want[k].call(q):
						want.erase(k)
						if k == "sail":
							for z in 60: b.view.present(1.0 / 60.0)
						w.camera.view(0.4, 0.42, 3.4 if k != "sail" else 7.0, q.v3())
						await _snap("st_%s_%s" % [a[1], k], 2)
						print(k, " ", b.so.time)
			if b.so.result != 0 and not want.has("sail"): break
			if b.so.result < 0: break
		quit()
		return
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
