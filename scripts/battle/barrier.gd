class_name Barrier
extends RefCounted
## Полевое укрепление: рогатка держит проход, вышка стреляет сама, шипы ранят наступившего.

const HALF := 0.62           ## половина длины рогатки
const THICK := {"barricade": 0.22, "tower": 0.42, "spikes": 0.0}
const HP := {"barricade": 70.0, "tower": 110.0, "spikes": 12.0}
const COST := {"barricade": 1, "spikes": 1, "tower": 3}
const TITLE := {"barricade": "Рогатка", "spikes": "Шипы", "tower": "Вышка"}
const NOTE := {"barricade": "Налётчики не пройдут, пока не разрубят", "spikes": "Ранят 12 наступивших и сбивают шаг", "tower": "Сама стреляет по врагам вокруг"}
var kind := "barricade"
var cell := Vector2i.ZERO
var pos := Vector2.ZERO
var y := 0.0
var yaw := 0.0               ## куда смотрят колья
var hp := 70.0
var max_hp := 70.0
var cool := 0.0
var owner: Squad


func thick() -> float:
	return THICK[kind]


## Ближайшая к точке часть укрепления.
func closest(p: Vector2) -> Vector2:
	if kind != "barricade":
		return pos
	var along := Vector2(cos(yaw), -sin(yaw))
	return pos + along * clampf((p - pos).dot(along), -HALF, HALF)
