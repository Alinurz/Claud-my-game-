extends SceneTree
## Крупные виды рваного острова: godot --path . --script tests/torn_shots.gd -- ПАПКА [ОСТРОВ] [ПОГОДА]
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var w := World.create(a[1] if a.size() > 1 else "shore_01", a[2] if a.size() > 2 else "clear")
	root.add_child(w)
	await process_frame
	var n := 0
	for v: Array in [[0.0, 0.62, 30.0, Vector3(0, 0, 1)], [0.35, 0.42, 14.0, Vector3(-17, 0, 6)], [-0.45, 0.4, 14.0, Vector3(17, 0, 6)], [0.15, 0.36, 12.0, Vector3(0, 0, 9)]]:
		w.camera.view(v[0], v[1], v[2], v[3])
		for f in 4: await process_frame
		root.get_texture().get_image().save_png("%s/torn_%d.png" % [a[0], n])
		n += 1
	quit()
