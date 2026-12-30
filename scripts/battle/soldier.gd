class_name Soldier
extends RefCounted
## Один воин. Все решения принимает Battle, здесь только состояние.

enum { CALM, PLAIN, HOT, SHY }

var id := 0
var squad: Squad
var team := 0
var pos := Vector2.ZERO
var prev := Vector2.ZERO
var y := 0.0
var prev_y := 0.0
var push := Vector2.ZERO     ## скорость от удара
var yaw := 0.0
var prev_yaw := 0.0
var hp := 1.0
var slot := 0
var home := Vector2.ZERO     ## место в строю
var prog := 0.0             ## пройдено по пути отряда
var idle := 0.0             ## сколько секунд не продвигается по дороге
var best := 0.0             ## докуда дошёл
var stuck := 0.0            ## сколько секунд топчется на месте в походе
var target: Soldier
var temper := 1              ## характер: CALM, PLAIN, HOT, SHY
var fear := 0.0              ## пятится, жмётся к своим
var anger := 0.0             ## рвётся вперёд
var rest := 0.0              ## ранен, уступил место в первом ряду
var cool := 0.0
var swing := -1.0            ## время с начала удара, -1 - не бьёт
var fired := false
var move := 0                ## вид удара: 0 обычный, 1 сбоку, 2 щитом, 4 сверху двумя руками, 5 пинок
var guard := 0.0             ## закрылся щитом или скрестил клинок: сколько ещё держит
var walk := 0.0
var prev_walk := 0.0
var amp := 0.0
var flash := 0.0
var dead := -1.0             ## время с момента гибели
var aboard := false
var hidden := false          ## внутри дома: не виден и недосягаем
var charged := 0.0           ## пауза между таранными ударами
var bypass := 0.0            ## с какой стороны обходит препятствие
var bypass_t := 0.0
var leap := -1.0             ## доля прыжка, -1 - на земле
var leap_from := Vector3.ZERO
var leap_to := Vector3.ZERO
var leap_cool := 0.0
var calm := false            ## стоит на месте, делать нечего
var air := false             ## сбит с ног и летит
var vel := Vector3.ZERO
var felled := 0.0           ## сколько пролежал подряд
var way := 0                 ## как падает убитый: 0-4
var down := 0.0              ## лежит после падения
var hop := 0.0               ## высота, с которой упал
var chill := 0.0             ## скован холодом
var torch := false
var trail: Array[Vector2] = []  ## свой обход, когда до места в строю не дойти по прямой
var climb := 0.0            ## перелезает через свою рогатку: 0..1
var trail_t := 0.0          ## когда можно искать обход снова
var jolt := Vector2.ZERO     ## последний удар: куда и насколько сильно качнуло
var jolt_t := 9.0           ## сколько секунд назад
var slip := 0.0              ## до какого времени протискивается мимо камня
var eyes := 0                ## сколько ближников выбрали его целью
var cut := 0                 ## чем ранен в последний раз: 0 стрелой, 1 оружием, 2 громилой
var loose := 0.0            ## выбит из строя: ещё столько не спешит на место
var narrow := false          ## идёт по узкому подъёму

## Снимок для картинки: пока следующий шаг считается, на экране остаётся прошлый.
var shown := false
var v_from := Vector2.ZERO
var v_to := Vector2.ZERO
var v_y0 := 0.0
var v_y1 := 0.0
var v_yaw0 := 0.0
var v_yaw1 := 0.0
var v_walk0 := 0.0
var v_walk1 := 0.0
var v_amp := 0.0
var v_swing := -1.0
var v_flash := 0.0
var v_move := 0
var v_guard := 0.0
var v_dead := -1.0
var v_low := 0.0             ## лежит или летит: насколько завалился
var v_jolt := Vector2.ZERO
var v_jolt_t := 9.0
var v_stance := false
var v_deck := false
var v_hidden := false


## Характер по номеру бойца: пятая часть спокойных, пятая горячих, каждый седьмой трусоват.
static func nature(n: int) -> int:
	var k := (n * 7919 + n / 100 * 104729) % 100
	return CALM if k < 20 else HOT if k < 40 else SHY if k < 54 else PLAIN


## Увиденное: k > 0 страшно, горячих вместо этого злит.
func dread(k: float) -> void:
	if temper == HOT:
		anger = minf(1.5, anger + k * 1.2)
	else:
		fear = minf(1.5, fear + k * [0.25, 0.8, 0.0, 1.7][temper])


func cheer(k: float) -> void:
	fear = maxf(0.0, fear - k)
	anger = minf(1.5, anger + k * [0.3, 0.5, 1.2, 0.2][temper])


func show() -> void:
	shown = true
	v_from = prev
	v_to = pos
	v_y0 = prev_y
	v_y1 = y + climb * 0.2
	v_yaw0 = prev_yaw
	v_yaw1 = yaw
	v_walk0 = prev_walk
	v_walk1 = walk
	v_amp = clampf(amp, 0.0, 1.0)
	v_swing = swing
	v_flash = flash
	v_move = move
	v_guard = guard
	v_jolt = jolt
	v_jolt_t = jolt_t
	v_dead = dead
	v_low = 0.16 if air else minf(0.3, down * 0.5) if down > 0.0 else 0.0
	if dead < 0.0:  # погибший падает из той позы, в которой стоял
		v_stance = target != null or torch or swing >= 0.0 or squad.wall_t > 0.0 or squad.charge
	v_deck = aboard
	v_hidden = hidden
