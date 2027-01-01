class_name QuestView
extends Node3D
## Задание на экране: завал тает от работы, за ним по руслу приходит вода, над целью висит стрелка.
## На совете стрелки показывают обе дороги. Ночью к острову из тумана идут лодки с огнями. Небо меняется по шагам задания.

const WHOLE := 1000.0         ## вода дошла до самого конца
static var BLOCKED: float = Content.quest.front      ## метры русла от родника до завала

var so: Sortie
var world: World
var _pile: Array[Node3D] = []
var _gone: Array[float] = []  ## сколько секунд кусок уже летит прочь
var _arrows: Array[MeshInstance3D] = []
var _raider: Node3D           ## лодка с огнём: следующая высадка ещё в тумане
var _blaze: CPUParticles3D    ## горит то, что берегут
var _sky := ""
var _front := 0.0
var _clock := 0.0


func setup(s: Sortie, w: World) -> void:
	so = s
	world = w
	var at := Content.v2(so.isle.quest.get("block", [0, 0]))
	for p: Array in Content.quest.pile if so.isle.quest.has("block") else []:
		var m := MeshInstance3D.new()
		m.mesh = IslandView.mesh_of(p[0])
		m.material_override = world.island.surface
		m.transform = Transform3D(Basis(Vector3.UP, p[4]) * Basis(Vector3.BACK, p[5]) * Basis.from_scale(Vector3.ONE * float(p[6])), Vector3(at.x + p[1], so.data.height_at(at) + p[2], at.y + p[3]))
		add_child(m)
		_pile.append(m)
		_gone.append(0.0)
	var am := StandardMaterial3D.new()
	am.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	am.cull_mode = BaseMaterial3D.CULL_DISABLED
	am.albedo_color = Look.color("sign_goal")
	for i in 2:
		var a := MeshInstance3D.new()
		a.mesh = FxShapes.arrow_mesh()
		a.material_override = am
		a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(a)
		_arrows.append(a)
	_raider = Node3D.new()
	_raider.visible = false
	add_child(_raider)
	var hull := MeshInstance3D.new()
	hull.mesh = IslandView.mesh_of("boat")
	hull.material_override = world.island.surface
	_raider.add_child(hull)
	FxShapes.fire_node(_raider, 0.7).position.y = 0.9
	_raider.get_child(1).emitting = true
	_blaze = FxShapes.fire_node(self, 1.3)
	for past: Dictionary in so.isle.quest.steps.slice(0, int(so.quest.n) + 1):
		_sky = past.get("sky", _sky)
	if _sky != "":
		world.weather.set_now(_sky)
	_front = WHOLE if _flowing() else BLOCKED
	for i in _pile.size():   # вылазку продолжили: разобранное уже убрано
		if _off(i):
			_pile[i].visible = false


## Верхние куски уходят первыми, последний вместе с концом работы.
func _off(i: int) -> bool:
	return so.quest.flow or Quest.part(so) > float(_pile.size() - i) / _pile.size()


## Есть ли в ручьях вода: там, где родник не завален, она течёт всегда.
func _flowing() -> bool:
	return so.quest.flow or not so.isle.quest.has("block")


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
	if _flowing() and _front < WHOLE:
		_front = _front + dt * (3.5 + _front * 0.35) if _front < 60.0 else WHOLE
	world.island.water.set_shader_parameter("front", _front)
	var s := Quest.step(so)
	if s.get("sky", _sky) != _sky:
		_sky = s.sky
		world.weather.change(_sky, 7.0)
	var marks: Array = Council.marks(so) if s.do == "council" else [Quest.place(so)]
	for i in 2:
		_arrows[i].visible = i < marks.size() and so.result == 0 and not so.boat_in
		if _arrows[i].visible:
			var to: Vector2 = marks[i]
			_arrows[i].transform = Transform3D(Basis(Vector3.UP, _clock * 1.6).scaled(Vector3.ONE * 1.5), Vector3(to.x, so.data.height_at(to) + (1.5 if s.do == "work" else 2.1) + 0.14 * sin(_clock * 3.0), to.y))
	_omen(s)
	_blaze.emitting = s.get("fire", false) and so.quest.harm > 0.05
	if _blaze.emitting:
		_blaze.position = Vector3(s.at[0], so.data.height_at(Content.v2(s.at)) + 0.3 + 1.2 * so.quest.harm, s.at[1] + float(s.room) * 0.75)   # перед стеной, а не внутри
		_blaze.scale = Vector3.ONE * (0.6 + 1.2 * so.quest.harm)


## Где сейчас лодка врага, INF если её нет.
func raider() -> Vector3:
	return _raider.position if _raider.visible else Vector3.INF


## Лодка следующей высадки выходит из тумана заранее: её видит игрок, а люди на острове нет.
func _omen(s: Dictionary) -> void:
	_raider.visible = false
	var list: Array = s.get("waves", []) if s.do == "hold" else []
	if so.quest.wave >= list.size():
		return
	var left: float = float(list[so.quest.wave][0]) - so.quest.t
	if left > float(Content.quest.omen):
		return
	var from := Content.v2(so.isle.sides[list[so.quest.wave][1]])
	var out := (from - Content.v2(s.at)).normalized()
	var p := from + out * lerpf(3.5, float(Content.quest.omen_far), left / float(Content.quest.omen))
	_raider.visible = true
	_raider.position = Vector3(p.x, 0.1 + 0.08 * sin(_clock * 2.0), p.y)
	_raider.rotation.y = atan2(-out.x, -out.y)
