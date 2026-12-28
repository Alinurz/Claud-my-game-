class_name AutoQuality
extends Node
## Если видеоядро не успевает, понемногу уменьшает разрешение трёхмерной картинки. Надписи остаются чёткими.

const LOWEST := 0.7
var _t := 0.0
var _frames := 0
var _gpu := 0.0


func _ready() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func _exit_tree() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), false)
	get_viewport().scaling_3d_scale = 1.0


func _process(dt: float) -> void:
	_t += dt
	_frames += 1
	_gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	if _t < 2.0:
		return
	var goal := float(Engine.max_fps) if Engine.max_fps > 0 else 60.0
	var vp := get_viewport()
	if _frames / _t < goal * 0.9 and _gpu / _frames > 700.0 / goal and vp.scaling_3d_scale > LOWEST:
		vp.scaling_3d_scale = maxf(LOWEST, vp.scaling_3d_scale - 0.1)
	_t = 0.0
	_frames = 0
	_gpu = 0.0
