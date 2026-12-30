class_name Benchmark
extends Node
## Замер на самом телефоне. Первые секунды не считаются: телефон разгоняет частоты, а видеодрайвер готовит шейдеры.
## Пустой остров меряется дважды, в начале и в конце: так видно, дело в сцене или в разогреве. Сначала пустой остров, затем бой 50, 100, 150, 200 и 300 воинов.

signal finished(text: String)

const STAGES := [0, 50, 100, 150, 200, 300, 0]
const WARM := 6.0
var stage_time := 6.0
var world: World


func run() -> void:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	world.camera.input_enabled = false
	var lines: PackedStringArray = []
	var cold := 0
	var c0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - c0 < WARM * 1e6:
		await get_tree().process_frame
		cold += 1
		world.camera.view(world.camera.yaw + 0.006, deg_to_rad(37), 24.0)
	lines.append("разогрев: %.0f к/с" % (cold / WARM))
	for n: int in STAGES:
		var battle: Battle = null
		var view: BattleView = null
		var clock: BattleClock = null
		if n > 0:
			battle = Benchmark.crowd(world.data, n)
			view = BattleView.new()
			world.add_child(view)
			view.setup(battle, world.island, world.weather)
			clock = BattleClock.new()
			view.add_child(clock)
			clock.setup(battle, view)
		world.camera.view(world.camera.yaw, deg_to_rad(37), 24.0)
		await get_tree().create_timer(0.8).timeout
		var times: Array[float] = []
		var parts: Array[Array] = []  # на каждый кадр: длительность, ожидание боя, картинка боя, отрисовка, видеоядро
		var before := Vector2.ZERO
		var gpu := 0.0
		var cpu := 0.0
		var sim := 0.0
		var peak := 0.0
		var t0 := Time.get_ticks_usec()
		var last := t0
		while Time.get_ticks_usec() - t0 < stage_time * 1e6:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			var dt := (now - last) / 1e6
			last = now
			times.append(dt * 1000.0)
			parts.append([dt * 1000.0, before.x, before.y, RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu(), RenderingServer.viewport_get_measured_render_time_gpu(vp)])
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
			if battle:
				clock.frame(minf(dt, 0.1))
				var took := (Time.get_ticks_usec() - now) / 1000.0
				sim += took
				peak = maxf(peak, took)
				before = Vector2(clock.waited / 1000.0, took - clock.waited / 1000.0)
			world.camera.view(world.camera.yaw + dt * 0.4, world.camera.pitch, 24.0)
		var late := clock.late if clock else 0
		var k := times.size()
		times.sort()
		lines.append("%s: %.0f к/с, худший 1%% %.0f мс, видеоядро %.1f, отрисовка %.1f, бой %.1f (пик %.0f, опозданий %d) мс" % ["без воинов" if n == 0 else "%d воинов" % n, k / stage_time, times[int(k * 0.99)], gpu / k, cpu / k, sim / k, peak, late])
		if n >= 100:  # из чего состоят худшие кадры
			parts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
			var w := maxi(1, k / 100)
			var m := [0.0, 0.0, 0.0, 0.0, 0.0]
			for i in w:
				for j in 5:
					m[j] += parts[i][j] / w
			lines.append("    худшие кадры %.0f: ждали бой %.0f, картинка боя %.0f, отрисовка %.0f, видеоядро %.0f" % m)
		if view:
			view.queue_free()
	lines.append("%s, %s" % [OS.get_model_name(), RenderingServer.get_video_adapter_name()])
	RenderingServer.viewport_set_measure_render_time(vp, false)
	world.camera.input_enabled = true
	world.camera.reset_view()
	finished.emit("\n".join(lines))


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
