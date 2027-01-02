class_name OrbitCamera
extends Node3D
## Ортографическая камера, вращающаяся вокруг острова.
## Один палец - поворот и лёгкий наклон, два - масштаб и сдвиг, касание - выбор клетки,
## двойное касание - приблизить или вернуть общий вид.

signal tapped(screen_pos: Vector2)

const SIZE_MIN := 3.2
const SIZE_MAX := 40.0
const PITCH_MIN := deg_to_rad(10)
const PITCH_MAX := deg_to_rad(58)
const DISTANCE := 70.0
const TAP_TIME := 0.28
const DOUBLE_TAP_TIME := 0.32
const HOME_SIZE := 33.0
const LIFT := 2.2
const CLOSE := 14.0             ## ближе этого камера крутится вокруг того, что в середине экрана

var yaw := 0.62
var pitch := deg_to_rad(37)
var size := HOME_SIZE
var focus := Vector3.ZERO
var reach := 1.0                ## размер острова: большой виден целиком и по нему можно дальше ходить
var lift := LIFT                ## высота точки, вокруг которой крутится камера

var cam := Camera3D.new()
var sun: DirectionalLight3D
var input_enabled := true
var instant_taps := false       ## в бою касание срабатывает сразу, без ожидания двойного

var ground := Callable()        ## высота земли в точке: вблизи палец должен держать именно то, что под ним
var grab := Callable()          ## кто первым смотрит на касания: рисование плана боя

var _yaw_t := yaw
var _pitch_t := pitch
var _size_t := size
var _focus_t := focus
var _spin := 0.0
var _touch: Dictionary = {}      ## палец -> позиция
var _start := Vector2.ZERO
var _start_time := 0.0
var _dragging := false
var _multi := false              ## жест был двухпальцевым - одиночный поворот ждёт нового касания
var _last_tap := -1.0
var _last_tap_pos := Vector2.ZERO
var _pending := Vector2.INF
var _now := 0.0
var _shake := 0.0
var _peek_at := Vector3.ZERO     ## короткое приближение поверх вида игрока: его собственный вид при этом цел
var _peek_size := HOME_SIZE
var _peek_yaw := 0.0
var _peek_low := 1.0             ## во сколько раз ниже встаёт камера
var _peek_t := 0.0
var _peek_k := 0.0


func _ready() -> void:
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 5.0
	cam.far = 400.0
	add_child(cam)
	cam.make_current()
	_apply()


## Порог, отделяющий касание от жеста: около 2 мм на любом экране.
func _dead_zone() -> float:
	var scale := get_viewport().get_screen_transform().get_scale().x
	return clampf(DisplayServer.screen_get_dpi() * 0.08 / maxf(scale, 0.01), 8.0, 26.0)


## Касания, начавшиеся у самой кромки, - это системные жесты Android или ладонь.
func _is_edge(p: Vector2) -> bool:
	var s := get_viewport().get_visible_rect().size
	return p.x < 10 or p.x > s.x - 10 or p.y < 8 or p.y > s.y - 8


func _unhandled_input(e: InputEvent) -> void:
	if not input_enabled or grab.is_valid() and grab.call(e):
		return
	if e is InputEventScreenTouch:
		_on_touch(e)
	elif e is InputEventScreenDrag:
		_on_drag(e)
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(0.88, e.position)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(1.0 / 0.88, e.position)
	elif e is InputEventMouseMotion and e.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		_pan(e.relative)


func _on_touch(e: InputEventScreenTouch) -> void:
	if e.canceled:
		_touch.clear()
		_dragging = false
		return
	if e.pressed:
		if _touch.is_empty():
			if _is_edge(e.position):
				return
			_start = e.position
			_start_time = _now
			_dragging = false
			_multi = false
			_spin = 0.0
			_yaw_t = yaw
			if size < CLOSE:
				_seat(touched(get_viewport().get_visible_rect().size * 0.5).y + 0.3)
		elif _touch.size() >= 2:
			return  # третий палец и ладонь игнорируются
		_touch[e.index] = e.position
		if _touch.size() == 2:
			_multi = true
	elif _touch.erase(e.index) and _touch.is_empty():
		if not _multi and not _dragging and _now - _start_time < TAP_TIME:
			_on_tap(e.position)


func _on_drag(e: InputEventScreenDrag) -> void:
	if not _touch.has(e.index):
		return
	if _touch.size() == 2:
		var other: Vector2 = Vector2.ZERO
		for k: int in _touch:
			if k != e.index:
				other = _touch[k]
		var before: Vector2 = _touch[e.index]
		_touch[e.index] = e.position
		var d0 := maxf(before.distance_to(other), 40.0)
		var d1 := maxf(e.position.distance_to(other), 40.0)
		_zoom_at(d0 / d1, (e.position + other) * 0.5)
		_pan((e.position - before) * 0.5)
		return
	_touch[e.index] = e.position
	if _multi:
		return
	if not _dragging:
		if e.position.distance_to(_start) < _dead_zone():
			return
		_dragging = true
		return
	var w := get_viewport().get_visible_rect().size.x
	var dy := -e.relative.x / w * PI * 1.15
	_yaw_t += dy
	_spin = lerpf(_spin, clampf(-e.velocity.x / w * PI * 1.15, -5.0, 5.0), 0.5)
	_pitch_t = clampf(_pitch_t + e.relative.y / w * 1.1, PITCH_MIN, PITCH_MAX)


func _on_tap(p: Vector2) -> void:
	if instant_taps:
		tapped.emit(p)
		return
	if _now - _last_tap < DOUBLE_TAP_TIME and p.distance_to(_last_tap_pos) < 60.0:
		_pending = Vector2.INF
		_last_tap = -1.0
		if _size_t < 20.0:
			reset_view()
		else:
			_focus_t = _limit(ground_point(p))
			_size_t = 14.0
		return
	_last_tap = _now
	_last_tap_pos = p
	_pending = p


## Сдвигает опорную точку вдоль взгляда на высоту y. Картинка при этом не меняется, меняется только ось поворота.
func _seat(y: float) -> void:
	var by := Vector3(sin(yaw), 0, cos(yaw)) * ((y - lift) / tan(pitch))
	focus += by
	_focus_t += by
	lift = y


func reset_view() -> void:
	_seat(LIFT)
	_size_t = HOME_SIZE * reach
	_focus_t = Vector3.ZERO
	_pitch_t = deg_to_rad(37)


## Плавно встаёт так, чтобы точка at оказалась в середине экрана.
func fly_to(at: Vector3, y: float, p: float, s: float) -> void:
	_seat(LIFT)
	_spin = 0.0
	_yaw_t = yaw + angle_difference(yaw, y)
	_pitch_t = clampf(p, PITCH_MIN, PITCH_MAX)
	_size_t = clampf(s, SIZE_MIN, SIZE_MAX * reach)
	var k := (2.2 - at.y) / tan(_pitch_t)
	_focus_t = _limit(Vector3(at.x + sin(y) * k, 0, at.z + cos(y) * k))


func view(y: float, p: float, s: float, f := Vector3.ZERO) -> void:
	yaw = y; _yaw_t = y
	pitch = p; _pitch_t = p
	size = s; _size_t = s
	focus = f; _focus_t = f
	lift = LIFT
	_spin = 0.0
	_apply()


## Ненадолго показывает точку at вблизи. Звать каждый кадр, пока нужно: без вызовов вид сам вернётся.
func peek(at: Vector3, s: float, turn: float, low: float) -> void:
	_peek_at = at if _peek_k < 0.02 else _peek_at.lerp(at, 0.2)
	_peek_size = minf(s, size)
	_peek_yaw = turn
	_peek_low = low
	_peek_t = 0.06


## Точка на средней высоте острова под пальцем.
func ground_point(p: Vector2) -> Vector3:
	var o := cam.project_ray_origin(p)
	var d := cam.project_ray_normal(p)
	return o + d * ((o.y - 1.5) / -d.y) if d.y < -0.01 else focus


## Что на самом деле под пальцем: первая встреча луча с землёй.
func touched(p: Vector2) -> Vector3:
	var o := cam.project_ray_origin(p)
	var d := cam.project_ray_normal(p)
	if d.y > -0.01 or not ground.is_valid():
		return ground_point(p)
	var at := o + d * ((o.y - 7.0) / -d.y)
	for i in 120:
		if at.y <= maxf(0.0, ground.call(Vector2(at.x, at.z))):
			break
		at += d * 0.25
	return at


func _zoom_at(k: float, p: Vector2) -> void:
	var s := clampf(_size_t * k, SIZE_MIN, SIZE_MAX * reach)
	var at := touched(p)
	var axis := Vector3(sin(yaw), 0, cos(yaw)) * ((at.y - lift) / tan(pitch))  # где ось камеры проходит на этой высоте
	var shift := (at - focus - axis) * (1.0 - s / _size_t)
	_size_t = s
	if s >= CLOSE and lift != LIFT:
		_seat(LIFT)
	_focus_t = _limit(_focus_t + Vector3(shift.x, 0, shift.z))


func _pan(d: Vector2) -> void:
	var u := size / get_viewport().get_visible_rect().size.y
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var back := Vector3(sin(yaw), 0, cos(yaw))
	_focus_t = _limit(_focus_t - right * d.x * u - back * d.y * u / sin(pitch))


## Чем дальше камера, тем ближе к центру держится остров - потерять его нельзя.
func _limit(f: Vector3) -> Vector3:
	var r := lerpf(20.0, 5.0, clampf(inverse_lerp(9.0, SIZE_MAX * reach, _size_t), 0.0, 1.0))
	return Vector3(f.x, 0, f.z).limit_length(r * reach)


func _process(dt: float) -> void:
	_now += dt
	if _pending != Vector2.INF and _now - _last_tap >= DOUBLE_TAP_TIME:
		tapped.emit(_pending)
		_pending = Vector2.INF
	if _touch.is_empty():
		_yaw_t += _spin * dt
		_spin *= exp(-dt * 3.2)
	var k := 1.0 - exp(-dt * 16.0)
	yaw = lerpf(yaw, _yaw_t, k)
	pitch = lerpf(pitch, _pitch_t, k)
	size = lerpf(size, _size_t, 1.0 - exp(-dt * 10.0))
	focus = focus.lerp(_focus_t, 1.0 - exp(-dt * 10.0))
	_shake = maxf(0.0, _shake - dt * 4.0)
	_peek_t -= dt
	_peek_k = lerpf(_peek_k, 1.0 if _peek_t > 0.0 and _touch.is_empty() else 0.0, 1.0 - exp(-dt * (9.0 if _peek_t > 0.0 else 5.0)))
	_apply()


## Короткая дрожь от сильного удара, 0..1.
func shake(k: float) -> void:
	_shake = maxf(_shake, k)


func _apply() -> void:
	var near := smoothstep(0.0, 1.0, _peek_k)
	var turned := yaw + _peek_yaw * near
	var tilt := lerpf(pitch, maxf(PITCH_MIN, pitch * _peek_low), near)
	var wide := lerpf(size, _peek_size, near)
	var mid := (focus + Vector3(0, lift, 0)).lerp(_peek_at, near)
	var dir := Vector3(sin(turned) * cos(tilt), sin(tilt), cos(turned) * cos(tilt))
	# чем ниже камера, тем дальше уходит земля под нижним краем экрана: отодвигаемся, чтобы её не срезало
	var reach := maxf(45.0, wide * 0.5 / sin(tilt) + 20.0)
	var far := maxf(DISTANCE, reach + 4.0)
	cam.look_at_from_position(mid + dir * far, mid)
	cam.size = wide
	if _shake > 0.0:  # картинка вздрагивает на пару точек, место под пальцем не уезжает
		cam.v_offset = sin(_now * 70.0) * _shake * _shake * wide * 0.006
		cam.h_offset = cos(_now * 57.0) * _shake * _shake * wide * 0.004
	else:
		cam.v_offset = 0.0
		cam.h_offset = 0.0
	if sun:  # тени считаются только для видимого объёма - так они чётче
		cam.near = far - reach
		sun.directional_shadow_max_distance = far + 45.0
