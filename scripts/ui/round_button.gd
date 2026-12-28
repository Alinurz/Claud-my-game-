class_name RoundButton
extends Control
## Круглая кнопка со значком, нарисованным линиями: чёткая на любом экране.

signal pressed

var icon := "sun":
	set(v):
		icon = v
		queue_redraw()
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
				pressed.emit()
		accept_event()
		queue_redraw()


func _draw() -> void:
	var c := size / 2
	var r := size.x / 2 * (0.93 if _down else 1.0)
	draw_circle(c, r, Color(1, 0.99, 0.96, 0.92 if _down else 0.74), true, -1, true)
	var u := r / 30.0
	match icon:
		"clear", "sunset":
			var y := 0.0 if icon == "clear" else 4.0
			draw_circle(c + Vector2(0, y) * u, 6.5 * u, INK, true, -1, true)
			for i in 8:
				var d := Vector2.from_angle(i * PI / 4)
				if icon == "sunset" and d.y > 0.1:
					continue
				draw_line(c + Vector2(0, y) * u + d * 10 * u, c + Vector2(0, y) * u + d * 14 * u, INK, 2.4 * u, true)
			if icon == "sunset":
				draw_rect(Rect2(c + Vector2(-9, 5) * u, Vector2(18, 7) * u), Color(1, 0.99, 0.96))
				draw_line(c + Vector2(-14, 5) * u, c + Vector2(14, 5) * u, INK, 2.4 * u, true)
		"fog":
			for i in 4:
				var o := (i % 2) * 4 - 2
				draw_line(c + Vector2(-11 + o, -9 + i * 6) * u, c + Vector2(11 + o, -9 + i * 6) * u, INK, 2.6 * u, true)
		"rain":
			for p: Vector3 in [Vector3(-6, -4, 5), Vector3(1, -7, 7), Vector3(7, -3, 5)]:
				draw_circle(c + Vector2(p.x, p.y) * u, p.z * u, INK, true, -1, true)
			for i in 3:
				draw_line(c + Vector2(-5 + i * 6, 5) * u, c + Vector2(-8 + i * 6, 12) * u, INK, 2.2 * u, true)
		"menu":
			for i in 3:
				draw_line(c + Vector2(-10, -7 + i * 7) * u, c + Vector2(10, -7 + i * 7) * u, INK, 2.6 * u, true)
		"home":
			draw_arc(c, 10 * u, -2.2, 2.6, 24, INK, 2.6 * u, true)
			var a := c + Vector2.from_angle(-2.2) * 10 * u
			draw_colored_polygon([a + Vector2(-5, 0) * u, a + Vector2(3.5, -5) * u, a + Vector2(3, 5) * u], INK)
