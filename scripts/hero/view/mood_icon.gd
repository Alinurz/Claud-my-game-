class_name MoodIcon
extends RefCounted
## Круглые значки: настроение, дух бойца и то, как он понял «Опасное место». Одни и те же в облачке и на карточке.


static func draw(on: CanvasItem, c: Vector2, kind: String) -> void:
	var w := Look.color("bubble_face")
	on.draw_circle(c, 15, Look.mood(kind))
	match kind:
		"alarm":
			on.draw_line(c + Vector2(0, -8), c + Vector2(0, 2), w, 3.4, true)
			on.draw_circle(c + Vector2(0, 7), 2.1, w)
		"help":
			on.draw_line(c + Vector2(0, -7), c + Vector2(0, 7), w, 4.0, true)
			on.draw_line(c + Vector2(-7, 0), c + Vector2(7, 0), w, 4.0, true)
		"spotted":    # увидел врага
			on.draw_line(c + Vector2(-5, -8), c + Vector2(-4, 2), w, 3.2, true)
			on.draw_line(c + Vector2(5, -8), c + Vector2(4, 2), w, 3.2, true)
			on.draw_circle(c + Vector2(-4, 7), 2.0, w)
			on.draw_circle(c + Vector2(4, 7), 2.0, w)
		"wonder":     # что это было?
			on.draw_arc(c + Vector2(0, -4), 4.6, PI, TAU + 1.1, 12, w, 3.0, true)
			on.draw_line(c + Vector2(1.2, 0), c + Vector2(0, 4), w, 3.0, true)
			on.draw_circle(c + Vector2(0, 8.5), 2.0, w)
		"hide":       # закрытый глаз
			on.draw_arc(c + Vector2(0, -7), 11.0, 0.5, PI - 0.5, 12, w, 2.6, true)
			for x: float in [-6.0, 0.0, 6.0]:
				on.draw_line(c + Vector2(x, 4.0 - absf(x) * 0.25), c + Vector2(x * 1.35, 9.0 - absf(x) * 0.3), w, 2.2, true)
		"shun":       # огибает точку
			on.draw_circle(c + Vector2(0, 3), 3.0, w)
			on.draw_arc(c + Vector2(0, 3), 8.5, PI, TAU - 0.35, 12, w, 2.6, true)
			_head(on, c + Vector2(8.5, 3), Vector2(0, 1), w)
		"watch":      # глаз
			on.draw_arc(c + Vector2(0, 6), 11.0, PI + 0.6, TAU - 0.6, 10, w, 2.4, true)
			on.draw_arc(c + Vector2(0, -6), 11.0, 0.6, PI - 0.6, 10, w, 2.4, true)
			on.draw_circle(c, 3.4, w)
		"bold":       # идёт прямо туда
			on.draw_circle(c + Vector2(7, 0), 3.0, w)
			on.draw_line(c + Vector2(-10, 0), c + Vector2(-2, 0), w, 3.0, true)
			_head(on, c + Vector2(1.5, 0), Vector2(1, 0), w)
		"deaf":       # не верит
			on.draw_line(c + Vector2(-6, -6), c + Vector2(6, 6), w, 3.4, true)
			on.draw_line(c + Vector2(6, -6), c + Vector2(-6, 6), w, 3.4, true)
		"brave":      # щит
			on.draw_colored_polygon(PackedVector2Array([c + Vector2(-8, -8), c + Vector2(8, -8), c + Vector2(8, 1), c + Vector2(0, 10), c + Vector2(-8, 1)]), w)
			on.draw_line(c + Vector2(0, -5), c + Vector2(0, 5), Look.mood(kind), 2.4, true)
			on.draw_line(c + Vector2(-4, -2), c + Vector2(4, -2), Look.mood(kind), 2.4, true)
		_:
			_face(on, c, kind, w)


static func _head(on: CanvasItem, at: Vector2, to: Vector2, w: Color) -> void:
	on.draw_colored_polygon(PackedVector2Array([at + to * 4.0, at + to.orthogonal() * 4.5 - to * 1.5, at - to.orthogonal() * 4.5 - to * 1.5]), w)


static func _face(on: CanvasItem, c: Vector2, kind: String, w: Color) -> void:
	var eye := 3.0 if kind == "panic" else 2.0
	on.draw_circle(c + Vector2(-5, -3), eye, w)
	on.draw_circle(c + Vector2(5, -3), eye, w)
	match kind:
		"laugh", "joy":
			on.draw_arc(c + Vector2(0, 1), 6.0, 0.2, PI - 0.2, 10, w, 2.4, true)
		"sad", "pain", "fear":
			on.draw_arc(c + Vector2(0, 10), 5.5, PI + 0.3, TAU - 0.3, 10, w, 2.4, true)
			if kind == "fear":   # капля пота
				on.draw_circle(c + Vector2(11, -7), 2.6, w)
		"panic":
			on.draw_circle(c + Vector2(0, 6), 3.6, w)
		"angry", "rage":
			on.draw_line(c + Vector2(-9, -9), c + Vector2(-3, -6), w, 2.4, true)
			on.draw_line(c + Vector2(9, -9), c + Vector2(3, -6), w, 2.4, true)
			if kind == "rage":
				on.draw_rect(Rect2(c + Vector2(-5, 4), Vector2(10, 5)), w)
			else:
				on.draw_line(c + Vector2(-5, 7), c + Vector2(5, 7), w, 2.4, true)
		_:
			on.draw_line(c + Vector2(-4, 6), c + Vector2(4, 6), w, 2.4, true)
