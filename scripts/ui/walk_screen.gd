class_name WalkScreen
extends Node
## Прогулка: погода, настройки, замер скорости. Боя нет.

var app: Node
var hud := Hud.new()
var marker := CellMarker.new()


func setup(a: Node) -> void:
	app = a
	var w: World = a.world
	w.add_child(marker)
	add_child(hud)
	hud.set_title(w.data.title)
	hud.set_weather_icon(w.weather.current)
	hud.show_isles(w.data.id)
	hud.isle_picked.connect(func(id: String) -> void: a.walk("", id))
	hud.exit_pressed.connect(a.menu)
	hud.weather_pressed.connect(func() -> void:
		var t := w.weather.next()
		hud.set_weather_icon(w.weather.current)
		hud.hint(t, 1.2))
	hud.home_pressed.connect(func() -> void:
		w.camera.reset_view()
		marker.hide_marker())
	hud.setting_changed.connect(a.set_setting)
	show_settings(a.settings, a.quality.level)
	hud.benchmark_pressed.connect(a.measure)
	w.camera.tapped.connect(_on_tap)
	hud.hint("Левая кнопка вращает остров, колесо приближает, правая двигает" if Ui.PC else "Палец вращает остров, два пальца приближают и двигают", 4.0)


func show_settings(settings: Dictionary, level: String) -> void:
	hud.show_settings(settings, level)


func _on_tap(p: Vector2) -> void:
	var w: World = app.world
	var hit := w.data.raycast(w.camera.cam.project_ray_origin(p), w.camera.cam.project_ray_normal(p))
	if hit != Vector3.INF:
		var c := w.data.cell_at(Vector2(hit.x, hit.z))
		if w.data.is_free(c):
			marker.show_at(w.data, c)
			return
	marker.hide_marker()
