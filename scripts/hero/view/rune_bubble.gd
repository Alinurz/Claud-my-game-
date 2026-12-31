class_name RuneBubble
extends Control
## Облачко с непонятными рунами и значком настроения.

var mood := "talk"
var tint := Color.GRAY
var seed_ := 0
var age := 0.0
var life := 3.0
const SIZE := Vector2(118, 44)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = SIZE


func _process(_dt: float) -> void:
	modulate.a = minf(1.0, age * 6.0) * clampf((life - age) * 3.0, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var back := StyleBoxFlat.new()
	back.bg_color = Look.color("bubble")
	back.set_corner_radius_all(Look.px("radius_bubble"))
	draw_style_box(back, Rect2(Vector2.ZERO, SIZE))
	draw_colored_polygon(PackedVector2Array([Vector2(50, 43), Vector2(66, 43), Vector2(57, 54)]), back.bg_color)
	draw_circle(Vector2(22, 22), 15, tint)
	_face(Vector2(22, 22))
	# руны проявляются одна за другой
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var n := mini(5, int(age * 7.0) + 1)
	for i in n:
		var x := 46.0 + i * 13.5
		var top := 12.0
		var low := 32.0
		var ink := Look.color("rune")
		draw_line(Vector2(x, top), Vector2(x, low), ink, 2.4, true)
		for k in rng.randi_range(1, 2):
			var y := rng.randf_range(top, low - 8.0)
			var d := 1.0 if rng.randf() < 0.75 else -1.0
			draw_line(Vector2(x, y), Vector2(x + 7.0 * d, y + rng.randf_range(-3.0, 8.0)), ink, 2.2, true)


func _face(c: Vector2) -> void:
	var w := Look.color("bubble_face")
	match mood:
		"alarm":
			draw_line(c + Vector2(0, -8), c + Vector2(0, 2), w, 3.4, true)
			draw_circle(c + Vector2(0, 7), 2.1, w)
			return
		"help":
			draw_line(c + Vector2(0, -7), c + Vector2(0, 7), w, 4.0, true)
			draw_line(c + Vector2(-7, 0), c + Vector2(7, 0), w, 4.0, true)
			return
	draw_circle(c + Vector2(-5, -3), 2.0, w)
	draw_circle(c + Vector2(5, -3), 2.0, w)
	match mood:
		"laugh", "joy":
			draw_arc(c + Vector2(0, 1), 6.0, 0.2, PI - 0.2, 10, w, 2.4, true)
		"sad", "pain", "fear":
			draw_arc(c + Vector2(0, 10), 5.5, PI + 0.3, TAU - 0.3, 10, w, 2.4, true)
		"angry":
			draw_line(c + Vector2(-9, -9), c + Vector2(-3, -6), w, 2.4, true)
			draw_line(c + Vector2(9, -9), c + Vector2(3, -6), w, 2.4, true)
			draw_line(c + Vector2(-5, 7), c + Vector2(5, 7), w, 2.4, true)
		_:
			draw_line(c + Vector2(-4, 6), c + Vector2(4, 6), w, 2.4, true)
