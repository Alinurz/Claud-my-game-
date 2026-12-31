class_name RuneBubble
extends Control
## Облачко с непонятными рунами и значком настроения. Без рун (plain) это маленький кружок: сменился дух бойца.

var mood := "talk"
var plain := false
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
	if plain:
		var c := Vector2(57, 26)
		draw_circle(c, 20, back.bg_color)
		draw_colored_polygon(PackedVector2Array([Vector2(50, 43), Vector2(64, 43), Vector2(57, 52)]), back.bg_color)
		MoodIcon.draw(self, c, mood)
		return
	draw_style_box(back, Rect2(Vector2.ZERO, SIZE))
	draw_colored_polygon(PackedVector2Array([Vector2(50, 43), Vector2(66, 43), Vector2(57, 54)]), back.bg_color)
	MoodIcon.draw(self, Vector2(22, 22), mood)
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
