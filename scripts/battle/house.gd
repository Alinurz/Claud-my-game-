class_name House
extends RefCounted
## Дом, который защищает игрок.

var model := ""
var index := 0               ## номер экземпляра в MultiMesh
var pos := Vector2.ZERO
var y := 0.0
var cell := Vector2i.ZERO
var doors: Array[Vector2i] = []  ## клетки, с которых дом можно поджечь или прикрыть
var hp := 170.0
var max_hp := 170.0
var burnt := false
var heat := 0.0              ## сколько ещё гореть после поджога
