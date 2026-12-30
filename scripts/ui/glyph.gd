class_name Glyph
extends RefCounted
## Все значки игры, нарисованные линиями. u - масштаб: значок занимает примерно 30u на 30u.

const INK := Color("4a5560")
const PAPER := Color(1, 0.99, 0.96)


static func draw(ci: CanvasItem, kind: String, c: Vector2, u: float, k: Color = INK) -> void:
	var w := 2.6 * u
	var ln := func(a: Vector2, b: Vector2, q := 1.0) -> void: ci.draw_line(c + a * u, c + b * u, k, w * q, true)
	var pl := func(p: Array) -> void: ci.draw_colored_polygon(PackedVector2Array(p.map(func(v: Vector2) -> Vector2: return c + v * u)), k)
	match kind:
		"clear", "sunset":
			var y := 0.0 if kind == "clear" else 4.0
			ci.draw_circle(c + Vector2(0, y) * u, 6.5 * u, k, true, -1, true)
			for i in 8:
				var d := Vector2.from_angle(i * PI / 4)
				if kind == "clear" or d.y < 0.1:
					ln.call(Vector2(0, y) + d * 10, Vector2(0, y) + d * 14)
			if kind == "sunset":
				ci.draw_rect(Rect2(c + Vector2(-9, 5) * u, Vector2(18, 7) * u), PAPER)
				ln.call(Vector2(-14, 5), Vector2(14, 5))
		"fog":
			for i in 4:
				var o := (i % 2) * 4 - 2
				ln.call(Vector2(-11 + o, -9 + i * 6), Vector2(11 + o, -9 + i * 6))
		"rain":
			for p: Vector3 in [Vector3(-6, -4, 5), Vector3(1, -7, 7), Vector3(7, -3, 5)]:
				ci.draw_circle(c + Vector2(p.x, p.y) * u, p.z * u, k, true, -1, true)
			for i in 3:
				ln.call(Vector2(-5 + i * 6, 5), Vector2(-8 + i * 6, 12), 0.85)
		"menu":
			for i in 3:
				ln.call(Vector2(-10, -7 + i * 7), Vector2(10, -7 + i * 7))
		"home":
			ci.draw_arc(c, 10 * u, -2.2, 2.6, 24, k, w, true)
			var a := Vector2.from_angle(-2.2) * 10
			pl.call([a + Vector2(-5, 0), a + Vector2(3.5, -5), a + Vector2(3, 5)])
		"back":
			ln.call(Vector2(5, -10), Vector2(-5, 0))
			ln.call(Vector2(-5, 0), Vector2(5, 10))
		"close":
			ln.call(Vector2(-8, -8), Vector2(8, 8), 1.4)
			ln.call(Vector2(8, -8), Vector2(-8, 8), 1.4)
		"eye", "eye_off":
			for q: float in [1.0, -1.0]:
				ci.draw_arc(c + Vector2(0, 8.0 * q) * u, 15.5 * u, -PI / 2 * q - 0.86, -PI / 2 * q + 0.86, 20, k, w, true)
			ci.draw_circle(c, 4.2 * u, k, true, -1, true)
			if kind == "eye_off":
				ln.call(Vector2(-11, 11), Vector2(11, -11), 1.2)
		"pause":
			ln.call(Vector2(-5, -8), Vector2(-5, 8), 1.8)
			ln.call(Vector2(5, -8), Vector2(5, 8), 1.8)
		"play":
			pl.call([Vector2(-6, -10), Vector2(11, 0), Vector2(-6, 10)])
		"sword":
			ln.call(Vector2(-3, 3), Vector2(10, -10), 1.3)
			ln.call(Vector2(-8, 0), Vector2(0, 8))
			ln.call(Vector2(-5, 5), Vector2(-10, 10))
		"pike":
			ln.call(Vector2(-13, 13), Vector2(8, -8))
			pl.call([Vector2(14, -14), Vector2(10, -4), Vector2(4, -10)])
			ln.call(Vector2(-3, 13), Vector2(13, -3), 0.5)
		"spear":
			ln.call(Vector2(-10, 10), Vector2(5, -5))
			pl.call([Vector2(12, -12), Vector2(8, -1), Vector2(1, -8)])
		"archer":
			ci.draw_arc(c + Vector2(-5, 0) * u, 12 * u, -1.25, 1.25, 20, k, w, true)
			ln.call(Vector2(-1.2, -11.4), Vector2(-1.2, 11.4), 0.5)
			ln.call(Vector2(-10, 0), Vector2(9, 0), 0.8)
			pl.call([Vector2(13, 0), Vector2(7, -4), Vector2(7, 4)])
		"heavy", "veteran":
			ln.call(Vector2(0, -8), Vector2(0, 12))
			pl.call([Vector2(1, -9), Vector2(11, -12), Vector2(12, 3), Vector2(1, -2)])
			pl.call([Vector2(-1, -9), Vector2(-11, -12), Vector2(-12, 3), Vector2(-1, -2)])
		"crossbow":
			ln.call(Vector2(0, -10), Vector2(0, 12), 1.3)
			ci.draw_arc(c + Vector2(0, 5) * u, 13 * u, -2.6, -0.54, 18, k, w, true)
			ln.call(Vector2(-11, -2), Vector2(11, -2), 0.5)
		"berserk":
			for s: float in [-1.0, 1.0]:
				ln.call(Vector2(-9 * s, 11), Vector2(7 * s, -8))
				pl.call([Vector2(4 * s, -11), Vector2(13 * s, -9), Vector2(11 * s, 1), Vector2(6 * s, -4)])
		"cavalry":
			pl.call([Vector2(-8, 12), Vector2(-7, -1), Vector2(-1, -9), Vector2(1, -13), Vector2(4, -8), Vector2(11, 0), Vector2(9, 4), Vector2(2, 1), Vector2(4, 12)])
		"engineer":
			ln.call(Vector2(-9, 11), Vector2(5, -5), 1.3)
			pl.call([Vector2(-2, -9), Vector2(3, -14), Vector2(14, -3), Vector2(9, 2)])
		"barricade":
			ln.call(Vector2(-13, 3), Vector2(13, 3), 1.2)
			for i in 3:
				ln.call(Vector2(-11 + i * 8, 10), Vector2(-4 + i * 8, -9))
				ln.call(Vector2(-4 + i * 8, 10), Vector2(-11 + i * 8, -9))
		"wall":
			pl.call([Vector2(0, -12), Vector2(10, -8), Vector2(9, 3), Vector2(0, 12), Vector2(-9, 3), Vector2(-10, -8)])
			ci.draw_line(c + Vector2(0, -9) * u, c + Vector2(0, 8) * u, PAPER, 1.8 * u, true)
		"charge":
			for i in 2:
				ln.call(Vector2(-10 + i * 9, -9), Vector2(-1 + i * 9, 0), 1.3)
				ln.call(Vector2(-1 + i * 9, 0), Vector2(-10 + i * 9, 9), 1.3)
		"volley":
			for i in 3:
				var x := -9.0 + i * 8
				ln.call(Vector2(x, -10), Vector2(x + 3, 6), 0.8)
				pl.call([Vector2(x + 4.2, 12), Vector2(x - 0.6, 5), Vector2(x + 6.4, 3.6)])
		"slam":
			ln.call(Vector2(0, -12), Vector2(0, 2), 1.6)
			for s: float in [-1.0, 1.0]:
				ln.call(Vector2(3 * s, 5), Vector2(11 * s, 1))
				ln.call(Vector2(2 * s, 8), Vector2(8 * s, 12))
		"rage":
			pl.call([Vector2(0, -13), Vector2(3, -5), Vector2(8, -7), Vector2(10, 4), Vector2(5, 12), Vector2(-5, 12), Vector2(-10, 4), Vector2(-6, -4), Vector2(-3, -2)])
		"house":
			pl.call([Vector2(0, -12), Vector2(13, 0), Vector2(9, 0), Vector2(9, 11), Vector2(-9, 11), Vector2(-9, 0), Vector2(-13, 0)])
		"coin":
			ci.draw_circle(c, 10 * u, k, true, -1, true)
			ci.draw_arc(c, 6.5 * u, 0, TAU, 24, PAPER, 1.6 * u, true)
		"star":
			var p: Array = []
			for i in 10:
				p.append(Vector2.from_angle(-PI / 2 + i * PI / 5) * (12.0 if i % 2 == 0 else 5.2))
			pl.call(p)
		"relic":
			pl.call([Vector2(0, -12), Vector2(9, -3), Vector2(0, 12), Vector2(-9, -3)])
		"recruit":
			ln.call(Vector2(-6, -12), Vector2(-6, 12))
			pl.call([Vector2(-5, -12), Vector2(12, -7), Vector2(-5, 0)])
		"skull":
			ci.draw_circle(c + Vector2(0, -3) * u, 9 * u, k, true, -1, true)
			ci.draw_rect(Rect2(c + Vector2(-5, 3) * u, Vector2(10, 8) * u), k)
			for s: float in [-1.0, 1.0]:
				ci.draw_circle(c + Vector2(3.6 * s, -3) * u, 2.4 * u, PAPER, true, -1, true)
		"ship":
			pl.call([Vector2(-13, 3), Vector2(13, 3), Vector2(8, 11), Vector2(-8, 11)])
			pl.call([Vector2(1, -12), Vector2(1, 0), Vector2(11, 0)])
			pl.call([Vector2(-1, -9), Vector2(-1, 0), Vector2(-9, 0)])
		"night":
			ci.draw_circle(c, 10 * u, k, true, -1, true)
			ci.draw_circle(c + Vector2(5, -4) * u, 8.5 * u, PAPER, true, -1, true)
		"tower":
			pl.call([Vector2(-11, -5), Vector2(0, -14), Vector2(11, -5)])
			ln.call(Vector2(-7, -5), Vector2(-9, 12))
			ln.call(Vector2(7, -5), Vector2(9, 12))
			ln.call(Vector2(-8, 1), Vector2(8, 1))
			ln.call(Vector2(-8, 11), Vector2(7, 2), 0.7)
		"spikes":
			for i in 4:
				pl.call([Vector2(-13 + i * 7, 9), Vector2(-9.5 + i * 7, -9), Vector2(-6 + i * 7, 9)])
		"swords":
			for s: float in [-1.0, 1.0]:
				ln.call(Vector2(-8 * s, 9), Vector2(10 * s, -11), 1.2)
				ln.call(Vector2(-10 * s, 3), Vector2(-3 * s, 10), 0.9)
		"form_square", "form_line", "form_loose", "form_wall":
			var g: Array = {"form_square": [3, 3, 7.5, 7.5], "form_line": [5, 2, 6.0, 7.5], "form_loose": [3, 3, 10.0, 10.0], "form_wall": [4, 3, 6.0, 6.0]}[kind]
			for x in g[0]:
				for y in g[1]:
					ci.draw_circle(c + Vector2((x - (g[0] - 1) * 0.5) * g[2], (y - (g[1] - 1) * 0.5) * g[3]) * u, (2.9 if kind == "form_wall" else 2.4) * u, k, true, -1, true)
		"own":  # сам решает: голова и лучи мысли
			ci.draw_circle(c + Vector2(0, 5) * u, 5.6 * u, k, true, -1, true)
			ln.call(Vector2(0, -5), Vector2(0, -12))
			ln.call(Vector2(-6, -2), Vector2(-11, -8))
			ln.call(Vector2(6, -2), Vector2(11, -8))
		"flag":
			ln.call(Vector2(-6, 11), Vector2(-6, -11))
			ln.call(Vector2(-6, -10), Vector2(8, -5))
			ln.call(Vector2(8, -5), Vector2(-6, 0))
		"sliders":
			for q: Array in [[-7.0, 4.0], [0.0, -5.0], [7.0, 2.0]]:
				ln.call(Vector2(-11, q[0]), Vector2(11, q[0]))
				ci.draw_circle(c + Vector2(q[1], q[0]) * u, 3.4 * u, k, true, -1, true)
		"plan":
			ln.call(Vector2(-11, 10), Vector2(-4, 1))
			ln.call(Vector2(-4, 1), Vector2(4, 4))
			ln.call(Vector2(4, 4), Vector2(9, -5))
			ln.call(Vector2(4, -11), Vector2(13, -8))
			ln.call(Vector2(13, -8), Vector2(10, -1))
			ln.call(Vector2(9, -5), Vector2(12, -9))
			ci.draw_circle(c + Vector2(-11, 10) * u, 3.4 * u, k, true, -1, true)
		"check":
			ln.call(Vector2(-10, 1), Vector2(-3, 8), 1.5)
			ln.call(Vector2(-3, 8), Vector2(11, -8), 1.5)
		"lock":
			ci.draw_arc(c + Vector2(0, -3) * u, 6 * u, PI, TAU, 14, k, w, true)
			ci.draw_rect(Rect2(c + Vector2(-8, -2) * u, Vector2(16, 12) * u), k)
