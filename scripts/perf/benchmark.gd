class_name Benchmark
extends Node
## Замер на самом телефоне: облёт острова, затем честные цифры по кадрам.

signal finished(text: String)

const STAGES := [["общий вид", 34.0], ["средний", 20.0], ["вблизи", 10.0]]
const STAGE_TIME := 6.0

var camera: OrbitCamera


func run() -> void:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	camera.input_enabled = false
	var lines: PackedStringArray = []
	var all: PackedFloat32Array = []
	for s: Array in STAGES:
		camera.view(camera.yaw, deg_to_rad(37), s[1])
		await get_tree().create_timer(0.6).timeout
		var times: PackedFloat32Array = []
		var gpu := 0.0
		var cpu := 0.0
		var t0 := Time.get_ticks_usec()
		var last := t0
		while Time.get_ticks_usec() - t0 < STAGE_TIME * 1e6:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			last = now
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
			camera.view(camera.yaw + times[-1] * 0.0005, camera.pitch, s[1])
		all.append_array(times)
		lines.append("%s: %.0f к/с, видеоядро %.1f мс, подготовка кадра %.1f мс" % [s[0], times.size() / STAGE_TIME, gpu / times.size(), cpu / times.size()])
	var sorted := Array(all)
	sorted.sort()
	var worst: float = sorted[int(sorted.size() * 0.99)]
	lines.append("худший 1%% кадров: %.1f мс" % worst)
	lines.append("вызовов отрисовки: %d, треугольников: %d тыс." % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	lines.append("%s, %s" % [OS.get_model_name(), RenderingServer.get_video_adapter_name()])
	RenderingServer.viewport_set_measure_render_time(vp, false)
	camera.input_enabled = true
	camera.reset_view()
	finished.emit("\n".join(lines))
