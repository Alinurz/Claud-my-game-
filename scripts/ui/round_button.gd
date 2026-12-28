class_name RoundButton
extends Control
## Круглая кнопка со значком, нарисованным линиями: чёткая на любом экране.

signal pressed

var icon := "sun":
	set(v):
		icon = v
		queue_redraw()
var fill := 1.0       ## доля перезарядки
var active := false
var _down := false
const INK := Color("4a5560")


func _init(kind: String, diameter := 60.0) -> void:
	icon = kind
	custom_minimum_size = Vector2(diameter, diameter)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_down = true
		elif _down:
			_down = false
			if Rect2(Vector2.ZERO, size).grow(12).has_point(e.position):
				Sfx.play("tap", -6.0)
				pressed.emit()
		accept_event()
		queue_redraw()


func _draw() -> void:
	var c := size / 2
	var r := size.x / 2 * (0.93 if _down else 1.0)
	draw_circle(c, r, Color(1, 0.99, 0.96, 0.92 if _down else 0.74), true, -1, true)
	if active:
		draw_arc(c, r - 2, 0, TAU, 48, Color("cf6f5e"), 4.0, true)
	if fill < 1.0:
		draw_arc(c, r - 4, -PI / 2, -PI / 2 + TAU * fill, 48, Color("6f9fa3"), 5.0, true)
	Glyph.draw(self, icon, c, r / 30.0, INK if fill >= 1.0 else Color("a9b0b4"))
