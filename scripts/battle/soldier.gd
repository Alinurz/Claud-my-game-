class_name Soldier
extends RefCounted
## Один воин. Все решения принимает Battle, здесь только состояние.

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
var cool := 0.0
var swing := -1.0            ## время с начала удара, -1 - не бьёт
var fired := false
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
var narrow := false          ## идёт по узкому подъёму
