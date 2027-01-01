extends SceneTree
## Движения по кадрам, каждый ряд одно движение: xvfb-run -a godot --path . --resolution 1560x720 --script tests/clip_shots.gd -- ФАЙЛ.png РЕМЕСЛО|ВРАГ[:ОРУЖИЕ] движение ...   (мельник с камнем: farmer:stone, голые руки: farmer:)
const BEATS: Array[float] = [0.0, 0.5, 0.8, 1.0, 1.15, 1.35, 1.65, 2.0]


func _init() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.68, 0.72)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.85, 1.0)
	env.environment.ambient_light_energy = 0.6
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	w.add_child(sun)
	var who := a[1].get_slice(":", 0)
	var foe := Content.foes.has(who)
	var style: String = Content.foes[who].style if foe else Content.trades[who].style
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var rows := a.size() - 2
	for i in rows:
		for k in BEATS.size():
			var r := HeroRig.create(HeroLook.foe(who, 0) if foe else HeroMaker.make(rng, 1, [], who).look, style)
			if ":" in a[1]:
				r.hold(a[1].get_slice(":", 1), Scramble.TOOLS[a[1].get_slice(":", 1)].style)
			w.add_child(r)
			r.position = Vector3((k - 3.5) * 0.62, -i * 0.72, 0)
			r.rotation.y = 1.15
			r.goal = r.clip(a[i + 2], BEATS[k])
			r.snap()
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(0.75 * rows, 2.4)
	w.add_child(cam)
	cam.position = Vector3(0, 0.3 - 0.36 * (rows - 1) + 1.0, 4.0)
	cam.look_at(Vector3(0, 0.3 - 0.36 * (rows - 1), 0))
	for i in 6: await process_frame
	root.get_texture().get_image().save_png(a[0])
	quit()
