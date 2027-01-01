extends SceneTree
## Походка лентой кадров, каждый ряд одна скорость: xvfb-run -a godot --path . --resolution 1560x900 --script tests/gait_shots.gd -- ФАЙЛ.png РЕМЕСЛО|ВРАГ скорость[:вбок] ... Ещё ряды: vault trip teeter pant, имя привычки.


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
	var foe := Content.foes.has(a[1])
	var of: Dictionary = Content.foes[a[1]] if foe else Content.trades[a[1]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var skin: Dictionary = HeroLook.foe(a[1], 0) if foe else HeroMaker.make(rng, 1, [], a[1]).look
	var rows := a.size() - 2
	for i in rows:
		for k in 10:
			var r := HeroRig.create(skin, of.style)
			r.gait = Gait.of(Stride.manners(of, []), 1)
			w.add_child(r)
			r.position = Vector3((k - 4.5) * 0.55, -i * 0.72, 0)
			r.rotation.y = 1.15
			_play(r, a[i + 2], k)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(0.75 * rows, 2.4)
	w.add_child(cam)
	cam.position = Vector3(0, 0.3 - 0.36 * (rows - 1) + 0.8, 4.0)
	cam.look_at(Vector3(0, 0.3 - 0.36 * (rows - 1), 0))
	for i in 6: await process_frame
	root.get_texture().get_image().save_png(a[0])
	quit()


## Проживает движение на пружинах до нужного кадра, как в игре.
func _play(r: HeroRig, what: String, k: int) -> void:
	var b := Body.new()
	b.style = r.style
	b.team = 1
	const DT := 1.0 / 60.0
	r.goal = HeroRig.rest(r.style)
	r.snap()
	if what.is_valid_float() or ":" in what:
		var v := Vector2(0, float(what.get_slice(":", 0)))
		if ":" in what:
			v = Vector2(float(what.get_slice(":", 1)), v.y)
		var rate := PI * v.length() / Stride.length(v.length(), v.normalized(), 1.0, r.gait.long)
		var t := TAU / rate * (3.0 + k / 10.0)
		for i in int(t / DT) + 1:
			var g := HeroRig.rest(r.style)
			r.gait.move(r, g, v, 0.0, rate * i * DT, false, DT)
			r.goal = g
			r.settle(DT)
		return
	if Stride.S.has(what):
		b.stunt = what
		b.stunt_len = Stride.S[what].get("len", 2.0)
		for i in int(b.stunt_len * k / 9.0 / DT) + 1:
			b.stunt_t = i * DT
			var g := HeroRig.rest(r.style)
			r.stiff = 240.0
			r.damp = 22.0
			Posture.stunt(b, g, r, r.clock)
			r.goal = g
			r.settle(DT)
		return
	r.goal = HeroRig.rest(r.style)
	r.gait.hold(r.goal, what, float(Gait.HABITS[what].time) * k / 9.0)
	r.snap()
