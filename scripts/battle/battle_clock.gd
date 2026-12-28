class_name BattleClock
extends Node
## Ход боя по кадрам. Шаг боя и подготовка картинки воинов считаются на другом ядре, пока главный
## поток рисует кадр: между frame_pre_draw и frame_post_draw игровой код не работает, поэтому гонок нет.
## Если угадать время следующего кадра не вышло, шаг досчитывается обычным способом.

var battle: Battle
var view: BattleView
var acc := 0.0
var threaded := true
var on_tick := Callable()
var _step := 0.0
var _task := -1
var _ticked := false
var _filled := false


func setup(b: Battle, v: BattleView) -> void:
	battle = b
	view = v
	RenderingServer.frame_pre_draw.connect(_start)
	RenderingServer.frame_post_draw.connect(_join)


func _exit_tree() -> void:
	_join()
	RenderingServer.frame_pre_draw.disconnect(_start)
	RenderingServer.frame_post_draw.disconnect(_join)


## Вызывается раз в кадр; dt уже с учётом замедления.
func frame(dt: float) -> void:
	_join()
	_step = dt
	acc += dt
	if _ticked:
		_ticked = false
		acc -= Battle.TICK
		battle.flush_events()
		if on_tick.is_valid():
			on_tick.call()
	var n := 0
	while acc >= Battle.TICK and n < 4:
		battle.tick()
		acc -= Battle.TICK
		n += 1
		_filled = false
		if on_tick.is_valid():
			on_tick.call()
	var alpha := clampf(acc / Battle.TICK, 0.0, 1.0)
	if not _filled:
		view.fill(alpha)
	_filled = false
	view.present(alpha)


func _start() -> void:
	if not threaded or _task >= 0 or battle == null:
		return
	var next := acc + _step
	var due := next >= Battle.TICK
	_ticked = due
	_filled = true
	battle.queue_events = true
	_task = WorkerThreadPool.add_task(_work.bind(due, clampf((next - (Battle.TICK if due else 0.0)) / Battle.TICK, 0.0, 1.0)), true)


func _work(due: bool, alpha: float) -> void:
	if due:
		battle.tick()
	view.fill(alpha)


func _join() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		battle.queue_events = false
