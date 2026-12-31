class_name Benchmark
extends Node
## Замер на самом телефоне, в том, во что играют: вылазка пятёрки, лагерь, осада со 100, 200 и 300 воинами.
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
	HeroStore.wipe()
	HeroStore.use("")
	await _siege()
	_lines.append("%s, %s" % [OS.get_model_name(), RenderingServer.get_video_adapter_name()])
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), false)
	return "\n".join(_lines)


func _sortie(st: HeroStore) -> void:
	await app.open_world(Sortie.PLACE, "tide")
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
	await app.open_world(Sortie.PLACE, "tide")
	app.world.camera.input_enabled = false
	var s := HeroesScreen.new()
	app._set_screen(s)
	s.setup(st, app.world)
	s.tab = "people"
	s.refresh()
	await app._cover(0.0)
	await _wait(1.5)
	await _stage("лагерь")


func _siege() -> void:
	await app.open_world("island_01", "clear")
	var world: World = app.world
	world.camera.input_enabled = false
	await app._cover(0.0)
	for n: int in [100, 200, 300]:
		var battle := crowd(world.data, n)
		var view := BattleView.new()
		world.add_child(view)
		view.setup(battle, world.island, world.weather)
		var clock := BattleClock.new()
		view.add_child(clock)
		clock.setup(battle, view)
		world.camera.view(world.camera.yaw, deg_to_rad(37), 24.0)
		await _wait(0.8)
		await _stage("осада, %d воинов" % n, func(dt: float) -> void:
			clock.frame(minf(dt, 0.1))
			world.camera.view(world.camera.yaw + dt * 0.4, world.camera.pitch, 24.0))
		view.queue_free()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


## Одна строка замера: кадры в секунду, худший кадр из ста, время видеоядра и отрисовки.
func _stage(title: String, each := Callable()) -> void:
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
		if each.is_valid():
			each.call((now - last) / 1e6)
		last = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		logic += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var k := times.size()
	times.sort()
	_lines.append("%s: %.0f к/с, худший 1%% %.0f мс, видеоядро %.1f, отрисовка %.1f, кадр %.1f мс" % [title, k / stage_time, times[int(k * 0.99)], gpu / k, cpu / k, logic / k])


## Две толпы в ближнем бою; здоровья много, чтобы число воинов не менялось.
static func crowd(d: IslandData, n: int) -> Battle:
	var b := Battle.new(d, 7)
	b.over = 1
	var cells: Array[Vector2i] = []
	for r in range(9, 15):
		for c in range(4, 20):
			if d.is_free(Vector2i(c, r)):
				cells.append(Vector2i(c, r))
	var kinds := [["sword", "e_grunt"], ["archer", "e_bow"], ["spear", "e_shield"]]
	var made := 0
	var i := 0
	while made < n:
		var k := mini(13, n - made)
		var s := b.add_squad(i % 2, kinds[(i / 2) % 3][i % 2], k, cells[(i * 5) % cells.size()])
		for m in s.men:
			m.hp = 1e6
		made += k
		i += 1
	return b
