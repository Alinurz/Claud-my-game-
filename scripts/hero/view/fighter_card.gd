class_name FighterCard
extends Control
## Карточка бойца: лицо, имя, раны на фигурке, что с ним.

signal pressed
var b: Body
var so: Sortie
var lit := false


func _init(body: Body, sortie: Sortie) -> void:
	b = body
	so = sortie
	custom_minimum_size = Vector2(Look.px("fighter_width"), Look.px("fighter_height"))
	var p := Portrait.of(b.hero, Look.px("fighter_portrait"))
	p.position = Vector2(4, 4)
	p.size = Vector2(Look.px("fighter_portrait"), Look.px("fighter_portrait"))
	add_child(p)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		Sfx.play("tap")
		pressed.emit()
		accept_event()


func _draw() -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = Look.color("card_chosen") if lit else Look.color("card")
	if b.down and not b.dead:
		s.bg_color = Look.color("card_down_a").lerp(Look.color("card_down_b"), 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008))
	if b.no_t > 0.0:
		s.bg_color = Look.color("card_refused")
	if b.dead:
		s.bg_color = Look.color("card_dead")
	s.set_corner_radius_all(Look.px("radius_button"))
	if lit:
		s.border_color = Ui.CORAL
		s.set_border_width_all(Look.px("border_chosen"))
	draw_style_box(s, Rect2(Vector2.ZERO, Vector2(Look.px("fighter_width"), Look.px("fighter_height"))))
	get_child(0).modulate = Look.color("card_face_dead") if b.dead else Color.WHITE
	draw_string(Ui.BOLD, Vector2(80, 24), b.hero.name, HORIZONTAL_ALIGNMENT_LEFT, Look.px("fighter_text"), Look.px("text_line"), Ui.INK)
	BodyIcon.draw(self, Vector2(Look.px("fighter_width") - 24, 38), b)
	var ache := BodyIcon.words(b) if not b.dead and not b.aboard else ""
	if b.down and not b.dead:
		ache = "ещё %d с" % ceili(b.bleed)
	draw_string(Ui.FONT, Vector2(80, 43), ache, HORIZONTAL_ALIGNMENT_LEFT, Look.px("fighter_text"), Look.px("text_tiny"), Look.color("state_down"))
	# длинные слова не обрезаются, а становятся мельче
	var text := _state()
	var size_ := Look.px("text_tiny")
	while size_ > 9 and Ui.FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x > Look.px("fighter_state"):
		size_ -= 1
	draw_string(Ui.FONT, Vector2(80, 63), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, Ui.SOFT if not b.down or b.dead else Look.color("state_down"))
	# значки справа от карточки: дух и то, как понято «Опасное место»
	if b.up():
		var x := Look.px("fighter_width") + 20.0
		for kind: String in ["hide" if Sight.lying_low(b) else "", b.spirit, Spirit.heeds(so, b)]:
			if kind != "":
				MoodIcon.draw(self, Vector2(x, 38), kind)
				x += 34.0


func _state() -> String:
	var f: bool = b.hero.fem
	if b.dead:
		return "погибла" if f else "погиб"
	if b.aboard:
		return "в лодке"
	if b.carrier:
		return "несут"
	if b.down:
		return "истекает кровью"
	if b.carried:
		return "несёт раненого"
	if b.act == "mend":
		return "перевязывает"
	if b.no_t > 0.0:
		return "не послушал%s" % ("а" if f else "")
	if b.sneak and b.plan != "hide":
		return "крадётся"
	if b.wish == "voice" and not b.own_will and b.plan not in ["fight", "hide"]:
		return "слушает Голос"
	if b.dread != "" and b.fear > 0.6:
		return b.dread
	if (b.plan == "fight" or b.wish in ["duty", "line"]) and b.why != "":
		return b.why
	if b.wish in ["avoid", "idle"] and Spirit.heeds(so, b) != "":
		return {"shun": "обходит опасное место", "watch": "следит за опасным местом", "bold": "идёт проверить", "deaf": "не верит Голосу"}[Spirit.heeds(so, b)]
	return {"fight": "сражается", "save": "спешит помочь", "rest": "переводит дух", "flee": "отступает в страхе", "boat": "идёт к лодке", "hide": "сидит в засаде"}.get(b.plan, "осматривается") as String
