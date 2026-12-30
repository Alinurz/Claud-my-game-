class_name BattleClock
extends Node
## Ход боя по кадрам. Шаг боя (50 мс) делится на доли: в каждом кадре на другом ядре считается только часть,
## пока главный поток рисует. Между frame_pre_draw и frame_post_draw игровой код не работает, поэтому гонок нет.
## На экране снимок прошлого готового шага, поэтому тяжёлый бой не задерживает кадр.
## Если шаг к сроку не готов, остаток досчитывается сразу.

var battle: Battle
var view: BattleView
var acc := 0.0
var threaded := true
var on_tick := Callable()
var waited := 0          ## сколько мкс в этом кадре ждали второе ядро (для замера)
var late := 0            ## сколько раз пришлось досчитывать в главном потоке (для замера)
var _wait := 0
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
	waited = _wait
	_wait = 0
	_step = dt
	acc += dt
	if _ticked:
		_ticked = false
		acc -= Battle.TICK
		battle.flush_events()
		if on_tick.is_valid():
			on_tick.call()
	var n := 0
	while acc >= Battle.TICK and n < 2:
		if battle.ready_units() > 0:
			late += 1
		battle.queue_events = true
		battle.tick()
		battle.queue_events = false
		battle.flush_events()
		acc -= Battle.TICK
		n += 1
		_filled = false
		if on_tick.is_valid():
			on_tick.call()
	acc = minf(acc, Battle.TICK)  # совсем не успеваем: бой идёт медленнее, а не рывками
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
	var rest := next - (Battle.TICK if due else 0.0)
	# сколько кадров осталось до срока следующего шага, столько и частей
	var frames := maxi(1, floori((Battle.TICK - rest) / maxf(_step, 0.001)))
	_ticked = due
	_filled = true
	battle.queue_events = true
	_task = WorkerThreadPool.add_task(_work.bind(due, clampf(rest / Battle.TICK, 0.0, 1.0), frames), true)


func _work(due: bool, alpha: float, frames: int) -> void:
	if due:
		battle.finish()
		battle.commit()
	view.fill(alpha)
	if _step > 0.0:  # при расстановке и на паузе время стоит, следующий шаг не начинается
		battle.part(ceili(battle.ready_units() / float(frames)))


func _join() -> void:
	if _task >= 0:
		var t := Time.get_ticks_usec()
		WorkerThreadPool.wait_for_task_completion(_task)
		_wait += Time.get_ticks_usec() - t
		_task = -1
		battle.queue_events = false
