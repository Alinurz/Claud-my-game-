extends Node3D
## Точка входа: собирает остров, камеру, погоду и интерфейс.

const MAP := "res://assets/maps/island_01.json"
const SETTINGS := "user://settings.cfg"

var data: IslandData
var island := IslandView.new()
var camera := OrbitCamera.new()
var weather := Weather.new()
var hud := Hud.new()
var marker := CellMarker.new()
var bench := Benchmark.new()
var sound := AudioStreamPlayer.new()
var settings := {"sound": true, "fps60": true, "shadows": true, "fps": false}


func _ready() -> void:
	data = IslandData.load_file(MAP)
	add_child(weather)
	add_child(island)
	island.build(data)
	var flock := Flock.new()
	flock.setup(data, island.surface)
	add_child(flock)
	add_child(Gulls.new())
	add_child(marker)
	camera.sun = weather.sun
	add_child(camera)
	var ground := (island.get_node("Terrain") as MeshInstance3D).material_override as ShaderMaterial
	weather.surfaces = [island.surface, island.cloth, ground]
	weather.set_now("clear")
	add_child(hud)
	bench.camera = camera
	add_child(bench)
	sound.stream = preload("res://assets/audio/sea.ogg")
	(sound.stream as AudioStreamOggVorbis).loop = true
	sound.volume_db = -9.0
	add_child(sound)

	hud.set_title(data.title)
	hud.weather_pressed.connect(func() -> void:
		var t := weather.next()
		hud.set_weather_icon(weather.current)
		hud.hint(t, 1.2))
	hud.home_pressed.connect(func() -> void:
		camera.reset_view()
		marker.hide_marker())
	hud.setting_changed.connect(_on_setting)
	hud.benchmark_pressed.connect(func() -> void:
		hud.report("Идёт замер, не трогайте экран")
		bench.run())
	bench.finished.connect(func(t: String) -> void:
		print(t)
		hud.report(t))
	camera.tapped.connect(_on_tap)
	_load_settings()
	hud.hint("Палец вращает остров, два пальца приближают и двигают", 5.0)
	if OS.has_feature("editor") or OS.has_feature("pc"):
		var args := OS.get_cmdline_user_args()
		if not args.is_empty():
			add_child(preload("res://tests/shots.gd").new(self, args))


func _on_tap(p: Vector2) -> void:
	var hit := data.raycast(camera.cam.project_ray_origin(p), camera.cam.project_ray_normal(p))
	if hit != Vector3.INF:
		var c := data.cell_at(Vector2(hit.x, hit.z))
		if data.is_free(c):
			marker.show_at(data, c)
			return
	marker.hide_marker()


func _on_setting(key: String, on: bool) -> void:
	settings[key] = on
	_apply_settings()
	var f := ConfigFile.new()
	for k: String in settings:
		f.set_value("main", k, settings[k])
	f.save(SETTINGS)


func _load_settings() -> void:
	var f := ConfigFile.new()
	if f.load(SETTINGS) == OK:
		for k: String in settings:
			settings[k] = f.get_value("main", k, settings[k])
	for k: String in settings:
		hud.set_switch(k, settings[k])
	_apply_settings()


func _apply_settings() -> void:
	Engine.max_fps = 60 if settings.fps60 else 30
	weather.sun.shadow_enabled = settings.shadows
	if settings.sound and not sound.playing:
		sound.play()
	elif not settings.sound:
		sound.stop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		sound.stream_paused = true
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		sound.stream_paused = false
