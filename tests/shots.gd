extends Node
## Снимки для визуальной проверки: godot --path . -- shots <папка> [имя ...]

const VIEWS := {
	"home": ["clear", 0.62, 37.0, 33.0, Vector3.ZERO], "back": ["clear", 3.6, 37.0, 33.0, Vector3.ZERO],
	"village": ["clear", 0.5, 33.0, 13.0, Vector3(-4, 0, 5)], "bridge": ["clear", 0.35, 32.0, 13.0, Vector3(3, 0, -6)],
	"mill": ["clear", 0.9, 32.0, 12.0, Vector3(13, 0, -7)], "beach": ["clear", 0.2, 35.0, 13.0, Vector3(13, 0, 9)],
	"spot": ["clear", 0.9, 32.0, 9.0, Vector3(6, 0, -2)], "dock": ["clear", 0.2, 32.0, 9.0, Vector3(14, 0, 12)],
	"ui": ["clear", 0.62, 37.0, 18.0, Vector3(-2, 0, 4)],
	"tower": ["clear", 0.6, 32.0, 12.0, Vector3(-11, 0, -9)],
	"sunset": ["sunset", 0.62, 35.0, 30.0, Vector3.ZERO], "fog": ["fog", 0.62, 37.0, 30.0, Vector3.ZERO], "rain": ["rain", 0.62, 35.0, 22.0, Vector3(0, 0, 3)],
}
var main: Node3D
var args: PackedStringArray


func _init(m: Node3D, a: PackedStringArray) -> void:
	main = m
	args = a


func _ready() -> void:
	if args[0] == "bench":
		main.bench.finished.connect(func(_t: String) -> void: get_tree().quit())
		main.bench.run()
		return
	var names := args.slice(2) if args.size() > 2 else PackedStringArray(VIEWS.keys())
	for n in names:
		var v: Array = VIEWS[n]
		main.weather.set_now(v[0])
		main.hud.set_weather_icon(v[0])
		main.camera.view(v[1], deg_to_rad(v[2]), v[3], v[4])
		main.hud.set_clean(not n in ["home", "ui"])
		if n == "ui":  # меню открыто, клетка выбрана
			main.hud._panel.visible = true
			main.marker.show_at(main.data, Vector2i(10, 13))
			await get_tree().create_timer(2.0).timeout
		for i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args[1].path_join(n + ".png"))
	get_tree().quit()
