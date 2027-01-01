class_name SpeechBubble
extends PanelContainer
## Облачко со словами над головой: значок настроения и одна-две строки. Держится над тем, кто говорит, и не вылезает за экран.

var on: Node3D
var mood := "talk"
var up := 0.6
var cam: Camera3D
var age := 0.0
var life := 4.0


func _init(who: Node3D, kind: String, text: String, high: float, camera: Camera3D) -> void:
	on = who
	mood = kind
	up = high
	cam = camera
	life = 2.2 + text.length() * 0.055
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", Ui.box(Look.color("bubble"), Look.px("radius_bubble"), Look.px("pad_button")))
	var r := Ui.row(Look.px("gap_icon"))
	add_child(r)
	r.add_child(Face.new(kind))
	var l := Ui.label(text, Look.px("text_small"))
	if text.length() > 26:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = Look.px("bubble_width")
	r.add_child(l)
	modulate.a = 0.0


func _process(dt: float) -> void:
	age += dt
	if age > life or not is_instance_valid(on):
		queue_free()
		return
	modulate.a = minf(1.0, age * 6.0) * clampf((life - age) * 3.0, 0.0, 1.0)
	var p := cam.unproject_position(on.global_position + Vector3(0, up, 0)) - Vector2(size.x * 0.5, size.y + 8.0)
	# кто заговорил раньше, тот остаётся на месте, новые облачка встают выше
	for o in get_parent().get_children():
		if o == self:
			break
		if o is SpeechBubble and Rect2(p, size).intersects(Rect2(o.position, o.size)):
			p.y = o.position.y - size.y - 6.0
	var edge := get_viewport_rect().size - size
	position = Vector2(clampf(p.x, 8.0, maxf(8.0, edge.x - 8.0)), clampf(p.y, Look.px("bubble_top"), maxf(8.0, edge.y - 8.0)))


class Face extends Control:
	var kind := ""

	func _init(k: String) -> void:
		kind = k
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2.ONE * Look.px("icon")

	func _draw() -> void:
		MoodIcon.draw(self, size * 0.5, kind)
