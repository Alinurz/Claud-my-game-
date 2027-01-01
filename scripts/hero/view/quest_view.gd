class_name QuestView
extends Node3D
## Задание на экране: завал тает от работы, за ним по руслу приходит вода, над целью висит стрелка.

const WHOLE := 1000.0         ## вода дошла до самого конца
static var BLOCKED: float = Content.quest.front      ## метры русла от родника до завала

var so: Sortie
var world: World
var _pile: Array[Node3D] = []
var _gone: Array[float] = []  ## сколько секунд кусок уже летит прочь
var _arrow: MeshInstance3D
var _front := 0.0
var _clock := 0.0


func setup(s: Sortie, w: World) -> void:
	so = s
	world = w
	var at := Content.v2(so.isle.quest.block)
	for p: Array in Content.quest.pile:
		var m := MeshInstance3D.new()
		m.mesh = IslandView.mesh_of(p[0])
		m.material_override = world.island.surface
		m.transform = Transform3D(Basis(Vector3.UP, p[4]) * Basis(Vector3.BACK, p[5]) * Basis.from_scale(Vector3.ONE * float(p[6])), Vector3(at.x + p[1], so.data.height_at(at) + p[2], at.y + p[3]))
		add_child(m)
		_pile.append(m)
		_gone.append(0.0)
	_arrow = MeshInstance3D.new()
	_arrow.mesh = FxShapes.arrow_mesh()
	var am := StandardMaterial3D.new()
	am.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	am.cull_mode = BaseMaterial3D.CULL_DISABLED
	am.albedo_color = Look.color("sign_goal")
	_arrow.material_override = am
	_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_arrow)
	_front = WHOLE if so.quest.won else BLOCKED
	for i in _pile.size():   # вылазку продолжили: разобранное уже убрано
		if _off(i):
			_pile[i].visible = false


## Верхние куски уходят первыми, последний вместе с концом работы.
func _off(i: int) -> bool:
	return so.quest.won or Quest.part(so) > float(_pile.size() - i) / _pile.size()


func present(dt: float) -> void:
	_clock += dt
	for i in _pile.size():
		if not _pile[i].visible or not _off(i):
			continue
		_gone[i] += dt
		var side := Vector3(1.0 if i % 2 else -1.0, 0.0, 0.8)
		_pile[i].position += (side * 1.6 + Vector3.UP * (2.6 - 9.0 * _gone[i])) * dt
		_pile[i].rotate_z(dt * 3.0)
		_pile[i].visible = _gone[i] < 0.75
	if so.quest.won and _front < WHOLE:
		_front = _front + dt * (3.5 + _front * 0.35) if _front < 60.0 else WHOLE
	world.island.water.set_shader_parameter("front", _front)
	var s := Quest.step(so)
	var to := so.pier if s.do == "leave" else Content.v2(s.at)
	_arrow.visible = so.result == 0 and not so.boat_in
	_arrow.transform = Transform3D(Basis(Vector3.UP, _clock * 1.6).scaled(Vector3.ONE * 1.5), Vector3(to.x, so.data.height_at(to) + (1.5 if s.do == "work" else 2.1) + 0.14 * sin(_clock * 3.0), to.y))
