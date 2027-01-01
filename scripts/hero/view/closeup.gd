class_name Closeup
extends RefCounted
## Приближение камеры с замедлением на приёмах мастера. Числа и поводы в look.json, раздел closeup.
## Вид игрока не меняется: камера сама возвращается туда, где была, а касание пальцем прерывает приближение сразу.

static var K: Dictionary = Content.look.closeup
static var on := true              ## настройка «Приближать камеру на приёмах»

var _view: SortieView
var _cam: OrbitCamera
var _who: Body
var _whom: Body
var _left := 0.0
var _gap := 0.0


func _init(v: SortieView, c: OrbitCamera) -> void:
	_view = v
	_cam = c
	v.so.event.connect(_on_event)


func present(dt: float) -> void:
	_gap -= dt
	_left -= dt
	if _left > 0.0 and on and not _view.even:
		_cam.peek(_who.v3(0.35).lerp(_whom.v3(0.35), 0.4) if _whom else _who.v3(0.35), K.size, float(K.turn) * (1.0 if _who.id % 2 else -1.0), K.low)


func stop() -> void:
	_left = 0.0


func _on_event(kind: String, _at: Vector3, who: Variant) -> void:
	match kind:
		"sever", "hurled", "seized", "gripped":
			_show(who[0], who[1])
		"disarm":   # показывают того, кто выбил оружие
			if who[2] in K.disarm:
				_show((who[0] as Body).foe, who[0])
		"hit":
			if who[0] and (who[0] as Body).act in K.acts:
				_show(who[0], who[1])
		"many":
			_show(who, null)


func _show(b: Body, o: Body) -> void:
	if not on or _view.even or b == null or _gap > 0.0 or b.team != 0 or b.craft < float(K.craft) or not _seen(b):
		return
	_who = b
	_whom = o
	_left = K.hold
	_gap = K.gap
	_view.linger(K.slow)


## Чужое место на экран не тащит: приближает только то, что игрок и так видит.
func _seen(b: Body) -> bool:
	var p := _cam.cam.unproject_position(b.v3(0.3))
	return _cam.get_viewport().get_visible_rect().grow(-40.0).has_point(p)
