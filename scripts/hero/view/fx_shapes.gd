class_name FxShapes
extends RefCounted
## Из чего сделаны брызги, огонь и стрелка с неба на вылазке.


## Гранёный шарик: клуб пыли, капля, искра, ком земли.
static func ball(r: float, sides: int, rings: int, tall := 0.9) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = 2.0 * r * tall
	s.radial_segments = sides
	s.rings = rings
	return s


## Краска без освещения: цвет даёт каждая копия сама.
static func paint() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/paint.gdshader")
	return m


## Ровный цвет или картинка без освещения, одни на весь предмет.
static func flat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## Четырёхгранная стрелка остриём вниз.
static func arrow_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim: Array[Vector3] = []
	var top: Array[Vector3] = []
	for i in 4:
		var a := i * PI / 2.0
		rim.append(Vector3(cos(a) * 0.26, 0.34, sin(a) * 0.26))
		top.append(Vector3(cos(a) * 0.1, 0.0, sin(a) * 0.1))
	for i in 4:
		var j := (i + 1) % 4
		var shade := Color.WHITE.darkened(0.1 + 0.12 * (i % 2))
		var a := top[i] + Vector3(0, 0.34, 0)
		var b := top[j] + Vector3(0, 0.34, 0)
		for t: Array in [[Vector3.ZERO, rim[i], rim[j]], [rim[i], Vector3(0, 0.34, 0), rim[j]], [a, a + Vector3(0, 0.42, 0), b], [b, a + Vector3(0, 0.42, 0), b + Vector3(0, 0.42, 0)], [a + Vector3(0, 0.42, 0), Vector3(0, 0.76, 0), b + Vector3(0, 0.42, 0)]]:
			for v: Vector3 in t:
				st.set_color(shade)
				st.add_vertex(v)
	return st.commit()


## Брызги крови, пыли и искр: вспышка на полсекунды.
static func puff_node(at: Node) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = ball(0.05, 5, 2)
	p.mesh.surface_set_material(0, paint())
	p.one_shot = true
	p.emitting = false
	p.amount = 8
	p.lifetime = 0.55
	p.explosiveness = 0.95
	var fade := Gradient.new()
	fade.set_color(0, Look.color("puff_start"))
	fade.set_color(1, Look.color("puff_end"))
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	at.add_child(p)
	return p


## Горящая земля и костёр.
static func fire_node(at: Node, k: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = ball(0.1, 5, 2, 1.3)
	p.mesh.surface_set_material(0, paint())
	p.amount = 18
	p.lifetime = 0.9
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.32 * k
	p.direction = Vector3(0.15, 1, 0.05)
	p.spread = 10.0
	p.gravity = Vector3(0.1, 0.5, 0.05)
	p.initial_velocity_min = 0.35
	p.initial_velocity_max = 0.8
	p.scale_amount_min = 0.5 * k
	p.scale_amount_max = 1.1 * k
	var g := Gradient.new()
	g.set_color(0, Look.color("fire_start"))
	g.set_color(1, Look.color("fire_end"))
	g.add_point(0.35, Look.color("fire_mid"))
	g.add_point(0.6, Look.color("fire_low"))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	at.add_child(p)
	return p
