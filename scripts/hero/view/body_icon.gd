class_name BodyIcon
extends RefCounted
## Фигурка вместо полоски здоровья: цвет всего тела говорит, много ли крови осталось, красное место ранено,
## отрубленного нет. Капля рядом: кровь ещё идёт.

const LINES := {   ## места тела: отрезки от середины фигурки и толщина
	"torso": [Vector2(0, -9), Vector2(0, 5), 11.0], "neck": [Vector2(0, -15), Vector2(0, -10), 5.0],
	"arm_r": [Vector2(-9, -11), Vector2(-14, 5), 5.0], "arm_l": [Vector2(9, -11), Vector2(14, 5), 5.0],
	"leg_r": [Vector2(-4, 8), Vector2(-6, 25), 6.0], "leg_l": [Vector2(4, 8), Vector2(6, 25), 6.0]}


static func draw(on: CanvasItem, c: Vector2, b: Body) -> void:
	var part := clampf(b.hp / b.max_hp, 0.0, 1.0)
	var whole := Ui.GOOD if part > 0.6 else Look.color("life_half") if part > 0.3 else Look.color("life_low")
	if b.down:
		whole = Look.color("life_bleeding")
	if b.dead:
		whole = Ui.SOFT
	var sore := Look.color("life_bleeding")
	for z: String in LINES:
		if z in b.lost:
			continue
		var l: Array = LINES[z]
		var tint := whole.lerp(sore, smoothstep(0.2, 0.7, Flesh.bad(b, z)))
		on.draw_line(c + l[0], c + l[1], tint, l[2], true)
		on.draw_circle(c + l[1], float(l[2]) * 0.5, tint)
	if not "head" in b.lost:
		on.draw_circle(c + Vector2(0, -21), 7.0, whole.lerp(sore, smoothstep(0.2, 0.7, Flesh.bad(b, "head"))))
	if not b.dead and (b.leak > b.max_hp * 0.006 or b.down or not b.lost.is_empty()):
		var d := c + Vector2(17, -20 + 2.0 * sin(Time.get_ticks_msec() * 0.006))
		on.draw_circle(d + Vector2(0, 2), 4.0, sore)
		on.draw_colored_polygon(PackedVector2Array([d + Vector2(-3.4, 0), d + Vector2(0, -7), d + Vector2(3.4, 0)]), sore)


## Самое заметное увечье словами или пусто.
static func words(b: Body) -> String:
	for z: Array in [["arm_r", "без правой руки"], ["arm_l", "без левой руки"]]:
		if z[0] in b.lost:
			return z[1]
	var worst := ""
	var top := 0.45
	for z: String in b.wounds:
		if Flesh.bad(b, z) > top:
			top = Flesh.bad(b, z)
			worst = z
	return {"head": "рана в голову", "neck": "рана в шею", "torso": "рана в бок", "arm_r": "правая рука слабеет", "arm_l": "левая рука слабеет", "leg_r": "хромает", "leg_l": "хромает"}.get(worst, "")
