class_name Flock
extends MultiMeshInstance3D
## Овцы у мельницы: пасутся, иногда переходят на новое место.

const SPEED := 0.45
var data: IslandData
var _pos: Array[Vector2] = []
var _goal: Array[Vector2] = []
var _yaw: PackedFloat32Array = []
var _wait: PackedFloat32Array = []
var _rng := RandomNumberGenerator.new()


func setup(d: IslandData, mat: Material) -> void:
	data = d
	_rng.seed = 5
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = IslandView.mesh_of("sheep")
	multimesh.instance_count = d.sheep.size()
	material_override = mat
	for s: Array in d.sheep:
		var p := Vector2(s[0], s[1])
		_pos.append(p)
		_goal.append(p)
		_yaw.append(_rng.randf() * TAU)
		_wait.append(_rng.randf_range(1, 9))


func _process(dt: float) -> void:
	for i in _pos.size():
		var hop := 0.0
		if _wait[i] > 0.0:
			_wait[i] -= dt
			if _wait[i] <= 0.0:
				_goal[i] = _pick(i)
		else:
			var to := _goal[i] - _pos[i]
			if to.length() < 0.08:
				_wait[i] = _rng.randf_range(3, 11)
			else:
				_yaw[i] = rotate_toward(_yaw[i], atan2(-to.y, to.x), dt * 2.5)
				_pos[i] += Vector2(cos(_yaw[i]), -sin(_yaw[i])) * SPEED * dt
				hop = absf(sin(Time.get_ticks_msec() * 0.009 + i)) * 0.045
		var nod := sin(Time.get_ticks_msec() * 0.0011 + i * 2.0) * 0.07
		var b := Basis(Vector3.UP, _yaw[i]) * Basis(Vector3.BACK, nod - 0.05)
		multimesh.set_instance_transform(i, Transform3D(b, Vector3(_pos[i].x, data.height_at(_pos[i]) + hop, _pos[i].y)))


func _pick(i: int) -> Vector2:
	for _try in 12:
		var p := _pos[i] + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.6, 2.2)
		if _path_clear(_pos[i], p, i):
			return p
	return _pos[i]


## Весь отрезок должен быть на том же ярусе, вдали от кромки, построек и других овец.
func _path_clear(a: Vector2, b: Vector2, me: int) -> bool:
	var h := data.height_at(a)
	for k in range(1, 9):
		var q := a.lerp(b, k / 8.0)
		for o: Vector2 in [Vector2(0.55, 0), Vector2(-0.55, 0), Vector2(0, 0.55), Vector2(0, -0.55)]:
			if absf(data.height_at(q + o) - h) > 0.35 or data.blocked.has(data.cell_at(q + o)):
				return false
	for j in _pos.size():
		if j != me and _pos[j].distance_to(b) < 0.7:
			return false
	return true
