class_name Ship
extends RefCounted
## Корабль налётчиков: подходит, высаживает отряды и остаётся у берега.

enum State { SAIL, UNLOAD, LEAVE, GONE, STAY }

const SPEED := 2.5
const LENGTH := {"ship_s": 3.0, "ship_m": 4.2, "ship_l": 5.6}
const START := 44.0

var model := "ship_s"
var state := State.SAIL
var land := Vector2.ZERO     ## точка, где нос касается песка
var dir := Vector2.ZERO      ## от берега в море
var cell := Vector2i.ZERO
var dist := START            ## расстояние носа до берега
var prev_dist := START
var seen_from := START     ## что нарисовано сейчас
var seen := START
var squads: Array[Squad] = []
var queue: Array[Soldier] = []
var timer := 0.0
var taken := 0               ## какой отряд игрока садится в эту лодку, чтобы уплыть


func bow() -> Vector2:
	return land + dir * dist


func yaw() -> float:
	return atan2(-dir.x, -dir.y)


## Место бойца на палубе.
func deck(i: int, n: int) -> Vector2:
	var l: float = LENGTH[model]
	var row := i / 2
	var rows := ceili(n / 2.0)
	var z := l * 0.24 + (l * 0.6) * (row / maxf(1.0, rows - 1.0))
	return bow() + dir * z + Vector2(dir.y, -dir.x) * (0.17 if i % 2 == 0 else -0.17) * (l / 3.4)
