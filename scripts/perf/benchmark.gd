class_name Benchmark
extends Node
## Замер на самом телефоне: сначала пустой остров, затем бой 50, 100, 150, 200 и 300 воинов.

signal finished(text: String)

const STAGES := [0, 50, 100, 150, 200, 300]
var stage_time := 6.0
var world: World


func run() -> void:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	world.camera.input_enabled = false
	var lines: PackedStringArray = []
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
		var gpu := 0.0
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
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			if battle:
				clock.frame(minf(dt, 0.1))
				var took := (Time.get_ticks_usec() - now) / 1000.0
				sim += took
				peak = maxf(peak, took)
			world.camera.view(world.camera.yaw + dt * 0.4, world.camera.pitch, 24.0)
		var late := clock.late if clock else 0
		var k := times.size()
		times.sort()
		lines.append("%s: %.0f к/с, худший 1%% %.0f мс, видеоядро %.1f мс, бой %.1f (пик %.0f, опозданий %d) мс" % ["без воинов" if n == 0 else "%d воинов" % n, k / stage_time, times[int(k * 0.99)], gpu / k, sim / k, peak, late])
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
