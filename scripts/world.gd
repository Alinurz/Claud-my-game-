class_name World
extends Node3D
## Живой остров: рельеф, погода, камера, чайки, овцы. Используется в меню, на прогулке и в бою.

var gulls := Gulls.new()
var data: IslandData
var island := IslandView.new()
var camera := OrbitCamera.new()
var weather := Weather.new()
var spots := Spots.new()
var idle_spin := 0.0          ## медленный облёт в меню


static func create(id: String, sky := "clear", ready_data: IslandData = null) -> World:
	var w := World.new()
	w.data = ready_data if ready_data else IslandData.open(id)
	w.weather.current = sky
	return w


func _ready() -> void:
	weather.reach = data.reach
	add_child(weather)
	add_child(island)
	island.build(data)
	if not data.sheep.is_empty():
		var flock := Flock.new()
		flock.setup(data, island.surface)
		add_child(flock)
	gulls.reach = data.reach
	add_child(gulls)
	spots.ground = data
	add_child(spots)
	camera.reach = data.reach
	camera.reset_view()
	camera.sun = weather.sun
	camera.ground = data.height_at
	add_child(camera)
	weather.surfaces = [island.surface, island.low, island.cloth, (island.get_node("Terrain") as MeshInstance3D).material_override as ShaderMaterial]
	if island.water:
		weather.surfaces.append(island.water)
	weather.set_now(weather.current)
	set_quality(Content.quality.levels[Content.quality.order[0]])   # лучшее, пока Quality не скажет иначе


## Уровень качества из quality.json. Меняется и на ходу.
func set_quality(l: Dictionary) -> void:
	weather.shade(l.shadow > 0, l.bias * (Content.quality.bias_simple if Quality.simple() else 1.0))
	weather.thin(l.rain)
	spots.visible = l.spots
	island.thin(l.grass)


func _process(dt: float) -> void:
	island.detail(camera.size)
	gulls.yield_to(camera.size)
	if idle_spin != 0.0:
		camera.view(camera.yaw + idle_spin * dt, camera.pitch, camera.size, camera.focus)
