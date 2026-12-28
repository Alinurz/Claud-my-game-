extends Node3D
## Смотр воинов: godot --path . res://tests/lineup.tscn -- ФАЙЛ.png
const KINDS := ["sword", "spear", "archer", "heavy", "crossbow", "berserk", "cavalry", "e_grunt", "e_shield", "e_bow", "e_runner", "e_brute", "e_jarl", "e_hurler", "e_giant", "e_leaper", "engineer"]
const STYLE := {"sword": 0, "spear": 1, "archer": 2, "heavy": 3, "crossbow": 4, "berserk": 5, "cavalry": 1, "e_grunt": 0, "e_shield": 0, "e_bow": 2, "e_runner": 5, "e_brute": 3, "e_jarl": 3, "e_hurler": 2, "e_giant": 0, "e_leaper": 5, "engineer": 0}
const POSES := [Color(0, 0, 0, 0), Color(1.2, 1, 0, 0), Color(0, 2, 0.2, 0), Color(0, 2, 0.5, 0), Color(0, 0, 0, 0.3)]


func _ready() -> void:
	var w := Weather.new()
	add_child(w)
	w.set_now("clear")
	RenderingServer.global_shader_parameter_set("tide_cloud", 0.0)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("8fae6c")
	g.material_override = gm
	add_child(g)
	var from := 10 if OS.get_cmdline_user_args().size() > 1 else 0
	for n0 in 7:
		var i := from + n0
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/soldier.gdshader")
		m.set_shader_parameter("style", STYLE[KINDS[i]])
		m.set_shader_parameter("lift", 0.27 if KINDS[i] == "cavalry" else 0.0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = IslandView.mesh_of("s_" + KINDS[i])
		mm.instance_count = POSES.size()
		for k in POSES.size():
			var s := float(UnitTypes.T[KINDS[i]].size)
			mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, 0.75).scaled(Vector3.ONE * s), Vector3(n0 * 1.6 - 1.5, 0, k * 0.95 - 2.0)))
			mm.set_instance_color(k, Color(1, 1, 1))
			mm.set_instance_custom_data(k, POSES[k])
		var n := MultiMeshInstance3D.new()
		n.multimesh = mm
		n.material_override = m
		add_child(n)
	var c := Camera3D.new()
	c.projection = Camera3D.PROJECTION_ORTHOGONAL
	c.size = 5.6
	add_child(c)
	c.look_at_from_position(Vector3(3.3, 20, 24), Vector3(3.3, 0.2, 0))
	for i in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	get_tree().quit()
