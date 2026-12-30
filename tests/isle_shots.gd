extends SceneTree
## Вид острова: godot --path . --script tests/isle_shots.gd -- ПАПКА ОСТРОВ ПОГОДА
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var w := World.create(a[1], a[2])
	root.add_child(w)
	await process_frame
	var n := 0
	for v: Array in [[0.0, 0.62, 30.0, Vector3(0, 0, 0)], [0.45, 0.5, 15.0, Vector3(6, 0, 4)], [-0.5, 0.42, 13.0, Vector3(-5, 0, 3)]]:
		w.camera.view(v[0], v[1], v[2], v[3])
		for f in 4: await process_frame
		root.get_texture().get_image().save_png("%s/isle_%d.png" % [a[0], n])
		n += 1
	quit()
