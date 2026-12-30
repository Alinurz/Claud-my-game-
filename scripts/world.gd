class_name World
extends Node3D
## Живой остров: рельеф, погода, камера, чайки, овцы. Используется в меню, на прогулке и в бою.

var data: IslandData
var island := IslandView.new()
var camera := OrbitCamera.new()
var weather := Weather.new()
var idle_spin := 0.0          ## медленный облёт в меню


static func create(id: String, sky := "clear", ready_data: IslandData = null) -> World:
	var w := World.new()
	w.data = ready_data if ready_data else IslandData.open(id)
	w.weather.current = sky
	return w


func _ready() -> void:
	add_child(weather)
	add_child(island)
	island.build(data)
	if not data.sheep.is_empty():
		var flock := Flock.new()
		flock.setup(data, island.surface)
		add_child(flock)
	add_child(Gulls.new())
	camera.sun = weather.sun
	camera.ground = data.height_at
	add_child(camera)
	weather.surfaces = [island.surface, island.cloth, (island.get_node("Terrain") as MeshInstance3D).material_override as ShaderMaterial]
	weather.set_now(weather.current)


func _process(dt: float) -> void:
	if idle_spin != 0.0:
		camera.view(camera.yaw + idle_spin * dt, camera.pitch, camera.size, camera.focus)
