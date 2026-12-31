extends SceneTree
## Снимки героев: godot --path . --script tests/hero_shots.gd -- ПАПКА
var w: World
var cam := Camera3D.new()

func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, w.data.height_at(Vector2(p.x, p.z)), p.z)

func _shot(path: String) -> void:
	for f in 4: await process_frame
	root.get_texture().get_image().save_png(path)

func _init() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	w = World.create("shore_01", "tide")
	root.add_child(w)
	await process_frame
	cam.fov = 20
	w.add_child(cam)
	cam.make_current()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var taken: Array[String] = []
	var crew: Array[Dictionary] = []
	for t: String in Content.trades:
		var h := HeroMaker.make(rng, 1, taken, t)
		taken.append(h.name)
		crew.append(h)
	var rigs: Array[HeroRig] = []
	var tags: Array[Label3D] = []
	var mid := _ground(Vector3(-6.0, 0, 8.6))
	for i in crew.size():
		var h := crew[i]
		var r := HeroRig.create(h.look, HeroMaker.style(h))
		w.add_child(r)
		rigs.append(r)
		r.position = _ground(mid + Vector3((i % 6 - 2.5) * 0.66, 0, 0))
		r.rotation.y = -(i % 6 - 2.5) * 0.1 + 0.1
		r.snap()
		var l := Label3D.new()
		l.text = "%s\n%s %s" % [h.name, HeroMaker.title(h), "★".repeat(h.stars)]
		l.font = Ui.BOLD
		l.font_size = 40
		l.pixel_size = 0.0021
		l.outline_size = 10
		l.modulate = Color("fff6e4")
		l.outline_modulate = Color(0.16, 0.14, 0.2, 0.9)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.position = r.position + Vector3(0, 0.98, 0)
		w.add_child(l)
		tags.append(l)
	cam.look_at_from_position(mid + Vector3(0, 1.5, 6.6), mid + Vector3(0, 0.42, 0))
	for k in 2:
		for i in 12:
			rigs[i].visible = i / 6 == k
			tags[i].visible = i / 6 == k
		await _shot(dir + "/roster_%d.png" % k)
	for t in tags: t.visible = false
	for r in rigs: r.visible = false
	# бой у корабля
	var at := _ground(Vector3(4.6, 0, 8.4))
	var plan := [[0, "thrust", 0.45, Vector3(-1.2, 0, 0.5), 1.5], [1, "slash", 0.44, Vector3(0.3, 0, 1.2), 0.7], [8, "left", 0.43, Vector3(-0.15, 0, 0.1), 1.3], [9, "spin", 0.44, Vector3(1.5, 0, 0.2), -0.6], [11, "cast", 0.52, Vector3(-2.0, 0, -0.4), 1.4]]
	for q: Array in plan:
		var r := rigs[q[0]]
		r.visible = true
		r.position = _ground(at + q[3])
		r.rotation.y = q[4]
		r.goal = r.clip(q[1], q[2])
		r.snap()
	var foes := [["e_grunt", Vector3(-0.45, 0, 0.55), -1.6], ["e_grunt", Vector3(0.75, 0, 0.35), -1.8], ["e_shield", Vector3(0.75, 0, 1.75), -2.4], ["e_runner", Vector3(2.2, 0, 0.7), -1.9], ["e_grunt", Vector3(1.9, 0, -0.6), -0.4], ["e_brute", Vector3(3.2, 0, 0.0), -1.5], ["e_grunt", Vector3(2.7, 0, 1.6), -2.2], ["e_bow", Vector3(4.2, 0, 1.1), -1.7]]
	for i in foes.size():
		var f: Array = foes[i]
		var r := HeroRig.create(HeroLook.foe(f[0], i), Content.foes[f[0]].style)
		w.add_child(r)
		r.position = _ground(at + f[1])
		r.rotation.y = f[2]
		r.snap()
	cam.fov = 24
	cam.look_at_from_position(at + Vector3(-1.2, 2.6, 7.6), at + Vector3(0.75, 0.35, 0.2))
	await _shot(dir + "/fight.png")
	quit()
