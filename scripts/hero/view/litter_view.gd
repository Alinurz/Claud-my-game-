class_name LitterView
extends Node3D
## Оружие без хозяина: лежит на земле, торчит из неё, летит из выбитой руки или из руки бросившего.

const FLY := 0.5

var so: Sortie
var _paint: Material
var _lying: Dictionary = {}        ## номер вещи -> узел
var _air: Array = []               ## летит: [узел, откуда, куда, возраст, чем станет: номер вещи или -1, кувырки]
var _stones: MultiMesh


func setup(s: Sortie, paint: Material) -> void:
	so = s
	_paint = paint
	_stones = Draw.multi(self, HeroLook.arm("stone"), paint, 8)


## Вылетело из рук. how: застрявшее никуда не летит, у сломанного улетает обломок.
func fly(tool: String, from: Vector3, to: Vector3, how: String) -> void:
	var last: Dictionary = so.litter.back() if not so.litter.is_empty() else {}
	var id: int = last.id if how != "snapped" and last.get("tool", "") == tool else -1
	var n := _make("plank" if id < 0 else tool)
	if how == "stuck":   # торчит из земли рукоятью вверх
		n.rotation = Vector3(1.05, atan2(to.x - from.x, to.z - from.z), 0)
		n.position = to + Vector3(0, 0.3, 0)
		_lying[id] = n
		return
	n.position = from
	_air.append([n, from, to, 0.0, id, randf_range(2.0, 3.5) * TAU])
	if id >= 0:
		_lying[id] = n


func present(dt: float) -> void:
	for i in range(_air.size() - 1, -1, -1):
		var q: Array = _air[i]
		var n: Node3D = q[0]
		q[3] += dt / FLY
		var k := minf(1.0, q[3])
		n.position = (q[1] as Vector3).lerp(q[2], k) + Vector3(0, 1.1 * k * (1.0 - k) * 2.0 + 0.03, 0)
		n.rotation = Vector3(q[5] * (1.0 - k), n.rotation.y, 0)
		if k >= 1.0:
			_air.remove_at(i)
			if q[4] < 0:
				n.queue_free()
	var here := {}
	for it in so.litter:
		if it.count > 0:   # часть обстановки, её рисует остров
			continue
		here[it.id] = true
		if not _lying.has(it.id):
			var n := _make(it.tool)
			n.position = Vector3(it.pos.x, it.y + 0.03, it.pos.y)
			_lying[it.id] = n
	for id: int in _lying.keys():
		if not here.has(id):
			var gone: Node3D = _lying[id]
			_air = _air.filter(func(q: Array) -> bool: return q[0] != gone)
			gone.queue_free()
			_lying.erase(id)
	var m := 0
	for s in so.shots:
		if s.kind == "stone" and m < 8:
			_stones.set_instance_transform(m, Transform3D(Basis.from_euler(Vector3(s.t * 14.0, s.t * 9.0, 0)), s.p))
			m += 1
	_stones.visible_instance_count = m


func _make(tool: String) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = HeroLook.arm(tool)
	n.material_override = _paint
	n.rotation.y = randf() * TAU
	add_child(n)
	return n
