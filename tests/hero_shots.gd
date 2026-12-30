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
	for t: String in HeroMaker.TRADES:
		var h := HeroMaker.make(rng, 1, taken, t)
		taken.append(h.name)
		crew.append(h)
	var rigs: Array[HeroRig] = []
	var tags: Array[Label3D] = []
	var mid := _ground(Vector3(-6.0, 0, 8.6))
	for i in crew.size():
		var h := crew[i]
		var r := HeroRig.create(h.look, HeroMaker.TRADES[h.trade].style)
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
	var foes := [["e_grunt", Vector3(-0.45, 0, 0.55), -1.6, 0.0, 0.5], ["e_grunt", Vector3(0.75, 0, 0.35), -1.8, 1.45, 0.0], ["e_shield", Vector3(0.75, 0, 1.75), -2.4, 0.3, 0.0], ["e_runner", Vector3(2.2, 0, 0.7), -1.9, 0.5, 0.0], ["e_grunt", Vector3(1.9, 0, -0.6), -0.4, 0.42, 0.6], ["e_brute", Vector3(3.2, 0, 0.0), -1.5, 4.2, 0.0], ["e_grunt", Vector3(2.7, 0, 1.6), -2.2, 0.0, 0.0], ["e_bow", Vector3(4.2, 0, 1.1), -1.7, 0.3, 0.0]]
	for f: Array in foes:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/soldier.gdshader")
		m.set_shader_parameter("style", UnitTypes.T[f[0]].style)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = IslandView.mesh_of("s_" + String(f[0]))
		mm.instance_count = 1
		var size := UnitTypes.body(f[0])
		var hurt: float = f[4]
		var b := Basis(Vector3.UP, f[2]) * Basis(Vector3.RIGHT, -hurt) * Basis.from_scale(Vector3.ONE * size)
		mm.set_instance_transform(0, Transform3D(b, _ground(at + f[1]) + Vector3(0, hurt * 0.35, 0)))
		mm.set_instance_color(0, Color.WHITE)
		mm.set_instance_custom_data(0, Color(1.0, 2.0, f[3], 0))
		var n := MultiMeshInstance3D.new()
		n.multimesh = mm
		n.material_override = m
		w.add_child(n)
	cam.fov = 24
	cam.look_at_from_position(at + Vector3(-1.2, 2.6, 7.6), at + Vector3(0.75, 0.35, 0.2))
	await _shot(dir + "/fight.png")
	quit()
