extends SceneTree
## Эскизы чудовищ рядом с человеком: godot --path . --script tests/beast_shots.gd -- ПАПКА_МОДЕЛЕЙ ПАПКА_СНИМКОВ [имя ...]
var w: World
var cam := Camera3D.new()


func _mesh(path: String) -> Mesh:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(path, st)
	var n := doc.generate_scene(st)
	var m: Mesh = (n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	n.free()
	return m


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	w = World.create("shore_01", "tide")
	root.add_child(w)
	await process_frame
	cam.fov = 24
	w.add_child(cam)
	cam.make_current()
	var mid := Vector3(-6.0, 0, 8.6)
	mid.y = w.data.height_at(Vector2(mid.x, mid.z))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var h := HeroMaker.make(rng, 1, [] as Array[String], "hunter")
	var r := HeroRig.create(h.look, HeroMaker.style(h))
	w.add_child(r)
	r.snap()
	# имя: [где кто стоит и куда смотрит...], место человека, точка камеры, куда смотрит
	var plan := {"wolf": [[[0.0, 0.0, 0.75], [0.75, -0.7, 0.35], [-0.75, -0.75, 1.0]], Vector2(-1.3, 0.35), 4.6, 0.32],
		"boar": [[[0.15, 0.0, 0.75]], Vector2(-1.15, 0.0), 4.6, 0.55], "crow": [[[0.1, 0.0, 0.35]], Vector2(-0.95, 0.0), 3.7, 0.56], "crab": [[[0.1, -0.2, 0.2]], Vector2(-1.65, 0.3), 7.8, 0.62]}
	for n: String in a.slice(2) if a.size() > 2 else PackedStringArray(plan.keys()):
		var p: Array = plan[n]
		var m := _mesh("%s/%s.glb" % [a[0], n])
		var made: Array[Node] = []
		for q: Array in p[0]:
			var mi := MeshInstance3D.new()
			mi.mesh = m
			mi.material_override = w.island.surface
			w.add_child(mi)
			mi.position = mid + Vector3(q[0], 0, q[1])
			mi.position.y = w.data.height_at(Vector2(mi.position.x, mi.position.z))
			mi.rotation.y = q[2]
			made.append(mi)
		r.position = mid + Vector3(p[1].x, 0, p[1].y)
		r.position.y = w.data.height_at(Vector2(r.position.x, r.position.z))
		r.rotation.y = 0.8
		cam.look_at_from_position(mid + Vector3(-0.2, p[3] + p[2] * 0.4, p[2]), mid + Vector3(-0.2, p[3], 0))
		for f in 5: await process_frame
		root.get_texture().get_image().save_png("%s/b_%s.png" % [a[1], n])
		for x in made: x.queue_free()
	quit()
