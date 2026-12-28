class_name Barrier
extends RefCounted
## Рогатка инженеров: налётчики не пройдут, пока не разрубят.

const HALF := 0.62           ## половина длины
const THICK := 0.22
var cell := Vector2i.ZERO
var pos := Vector2.ZERO
var y := 0.0
var yaw := 0.0               ## куда смотрят колья
var hp := 70.0
var max_hp := 70.0
var owner: Squad


## Ближайшая к точке часть рогатки.
func closest(p: Vector2) -> Vector2:
	var along := Vector2(cos(yaw), -sin(yaw))
	return pos + along * clampf((p - pos).dot(along), -HALF, HALF)
