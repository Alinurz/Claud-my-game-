class_name Benchmark
extends Node
## Замер на самом телефоне, в том, во что играют: вылазка пятёрки, лагерь и самый тяжёлый большой остров.
## Первые секунды не считаются: телефон разгоняет частоты, а видеодрайвер готовит шейдеры.

const WARM := 5.0
var app: Node
var stage_time := 8.0
var _lines: PackedStringArray = []


func run() -> String:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	HeroStore.use("bench")   # настоящих людей замер не трогает
	HeroStore.wipe()
	var st := HeroStore.load_saved()
	Lab.fill(st, 12, 11)
	await _sortie(st)
	await _camp(st)
	await _land()
	HeroStore.wipe()
	HeroStore.use("")
	_lines.append("Предел %d к/с, качество: %s, %s рендер" % [Engine.max_fps, (Content.quality.levels[app.quality.level].name as String).to_lower(), "простой" if Quality.simple() else "обычный"])
	_lines.append("%s, %s" % [OS.get_model_name(), RenderingServer.get_video_adapter_name()])
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), false)
	return "\n".join(_lines)


func _sortie(st: HeroStore) -> void:
	await app.open_world(Content.place, "tide")
	var b := SortieScreen.new()
	b.demo = true
	app._set_screen(b)
	b.setup(app.world, st.crew(), 7, 1.0, {}, 6)
	for i in 1800:   # сразу к разгару боя
		if b.so.foes.filter(func(f: Body) -> bool: return not f.dead and f.act != "").size() >= 3:
			break
		b.so.step(1.0 / 60.0)
	await app._cover(0.0)
	await _wait(WARM)
	await _stage("вылазка, врагов %d" % b.so.foes.size())


func _camp(st: HeroStore) -> void:
	await app.open_world(Content.camp.home.isle, "clear")
	app.world.camera.input_enabled = false
	st.camp["joined"] = Homeland.GROW.keys()   # самый тяжёлый вид: приросло всё
	var s := HeroesScreen.new()
	app._set_screen(s)
	s.setup(st, app.world)
	s.tab = "people"
	s.refresh()
	await app._cover(0.0)
	await _wait(1.5)
	await _stage("лагерь")


## Большой остров целиком и вблизи.
func _land() -> void:
	await app.open_world(Content.lands.heaviest, "clear")
	await app._cover(0.0)
	await _wait(1.5)
	await _stage("большой остров целиком")
	app.world.camera.fly_to(Vector3.ZERO, app.world.camera.yaw, app.world.camera.pitch, 18.0)
	await _wait(1.5)
	await _stage("большой остров вблизи")


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


## Одна строка замера: кадры в секунду, худший кадр из ста, время видеоядра и отрисовки.
func _stage(title: String) -> void:
	var vp := get_viewport().get_viewport_rid()
	var times: Array[float] = []
	var gpu := 0.0
	var cpu := 0.0
	var logic := 0.0
	var t0 := Time.get_ticks_usec()
	var last := t0
	while Time.get_ticks_usec() - t0 < stage_time * 1e6:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		logic += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var k := times.size()
	times.sort()
	_lines.append("%s: %.0f к/с, худший 1%% %.0f мс\n    видеоядро %.1f, отрисовка %.1f, кадр %.1f мс" % [title, k / stage_time, times[int(k * 0.99)], gpu / k, cpu / k, logic / k])
