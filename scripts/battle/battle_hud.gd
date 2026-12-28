class_name BattleHud
extends CanvasLayer
## Интерфейс боя: карточки отрядов снизу, приказы у правого большого пальца, волны и дома сверху.

signal squad_pressed(s: Squad)
signal ability_pressed
signal pause_pressed
signal exit_pressed

var battle: Battle
var endless := false
var camera: OrbitCamera
var _root: MarginContainer
var _cards := Ui.row(8)
var _cards_for: Array[Squad] = []
var _wave := Ui.outlined("", 24, true)
var _houses := Ui.row(4)
var _note := Ui.outlined("", 24, true)
var _hint := Ui.outlined("", 20)
var _pause := RoundButton.new("pause", 62.0)
var _ability := RoundButton.new("wall", 78.0)
var _ability_name := Ui.outlined("", 18, true)
var _arrows := ShipMarks.new()
var _note_tween: Tween
var _menu: Control


func setup(b: Battle, cam: OrbitCamera) -> void:
	battle = b
	camera = cam
	_arrows.hud = self
	_arrows.set_anchors_preset(Control.PRESET_FULL_RECT)
	_arrows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_arrows)
	_root = Ui.root(self)

	var top := Ui.column(2)
	top.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	top.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_wave)
	_houses.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_houses)
	_root.add_child(top)
	for h in battle.houses:
		_houses.add_child(Ui.Icon.new("house", 24.0))

	var mid := Ui.column(2)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mid.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	for l: Label in [_note, _hint]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mid.add_child(l)
	_root.add_child(mid)

	_cards.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_cards.size_flags_vertical = Control.SIZE_SHRINK_END
	_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_cards)

	var right := Ui.column(10)
	right.size_flags_horizontal = Control.SIZE_SHRINK_END
	right.size_flags_vertical = Control.SIZE_SHRINK_END
	right.alignment = BoxContainer.ALIGNMENT_END
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ability_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_ability_name)
	_ability.size_flags_horizontal = Control.SIZE_SHRINK_END
	_pause.size_flags_horizontal = Control.SIZE_SHRINK_END
	right.add_child(_ability)
	right.add_child(_pause)
	_root.add_child(right)
	var menu := RoundButton.new("menu", 52.0)
	menu.size_flags_horizontal = Control.SIZE_SHRINK_END
	menu.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_root.add_child(menu)
	menu.pressed.connect(toggle_menu)
	_pause.pressed.connect(pause_pressed.emit)
	_ability.pressed.connect(ability_pressed.emit)
	_ability.visible = false
	for s in battle.player_squads():
		var c := SquadCard.new(s, battle)
		c.pressed.connect(func() -> void: squad_pressed.emit(s))
		_cards.add_child(c)


func note(t: String, sec := 2.4) -> void:
	_note.text = t
	_note.modulate.a = 1.0
	if _note_tween:
		_note_tween.kill()
	_note_tween = create_tween()
	_note_tween.tween_interval(sec)
	_note_tween.tween_property(_note, "modulate:a", 0.0, 0.7)


func hint(t: String) -> void:
	_hint.text = t


func set_paused(on: bool) -> void:
	_pause.icon = "play" if on else "pause"


func show_ability(s: Squad, aiming: bool) -> void:
	_ability.visible = s != null
	_ability_name.visible = s != null
	if s:
		_ability.icon = s.ability
		_ability.fill = 1.0 - s.ability_cd / float(UnitTypes.T[s.cls].cooldown)
		_ability.active = aiming
		_ability.queue_redraw()
		_ability_name.text = UnitTypes.ABILITIES[s.ability].title


func refresh(selected: Squad) -> void:
	if endless and battle.wave > 0:
		_wave.text = "Волна %d" % battle.wave
	elif battle.wave == 0:
		_wave.text = "Корабли через %d" % ceili(maxf(battle.wave_timer, 0.0))
	else:
		_wave.text = "Волна %d из %d" % [battle.wave, battle.waves.size()]
	for i in battle.houses.size():
		var h := battle.houses[i]
		var ic: Ui.Icon = _houses.get_child(i)
		var c := Ui.INK
		if h.burnt:
			c = Color(0.29, 0.33, 0.38, 0.25)
		elif h.heat > 0.0:
			c = Ui.CORAL if fmod(battle.time, 0.6) < 0.3 else Color("e8a24f")
		if ic.color != c:
			ic.color = c
			ic.queue_redraw()
	for c: SquadCard in _cards.get_children():
		c.active = c.squad == selected
		c.queue_redraw()
	_arrows.queue_redraw()


func toggle_menu() -> void:
	if _menu:
		_menu.queue_free()
		_menu = null
		return
	var v := Ui.column(12)
	v.add_child(Ui.label("Покинуть остров?", 26, true))
	v.add_child(Ui.label("Бой будет проигран, выжившие отряды уйдут.", 19))
	v.add_child(Ui.button("Остаться", toggle_menu))
	v.add_child(Ui.button("Отступить", exit_pressed.emit, Ui.CORAL))
	_menu = Ui.panel(v)
	_menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_menu.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_root.add_child(_menu)


## Карточка отряда: класс, цвет знамени, численность, перезарядка способности.
class SquadCard extends Control:
	signal pressed
	var squad: Squad
	var battle: Battle
	var active := false

	func _init(s: Squad, b: Battle) -> void:
		squad = s
		battle = b
		custom_minimum_size = Vector2(84, 92)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if e.pressed and squad.alive():
				pressed.emit()

	func _draw() -> void:
		var up := -8.0 if active else 0.0
		var r := Rect2(0, 8 + up, size.x, size.y - 8)
		var alive := squad.alive()
		var sb := Ui.box(Color(1, 0.99, 0.96, 0.95 if active else 0.78) if alive else Color(0.75, 0.76, 0.76, 0.5), 14, 0)
		if active:
			sb.set_border_width_all(3)
			sb.border_color = squad.color
		draw_style_box(sb, r)
		draw_style_box(Ui.box(squad.color if alive else Color("9a9da0"), 4, 0), Rect2(10, r.position.y + 7, size.x - 20, 6))
		var ink := Ui.INK if alive else Color("9a9da0")
		Glyph.draw(self, squad.cls if alive else "skull", Vector2(size.x / 2, r.position.y + 35), 1.05, ink)
		var n := squad.men.size()
		var w := size.x - 20
		var y := r.end.y - 21
		draw_style_box(Ui.box(Color(0.29, 0.33, 0.38, 0.18), 4, 0), Rect2(10, y, w, 8))
		if n > 0:
			var low := float(n) / squad.full < 0.4
			draw_style_box(Ui.box(Ui.CORAL if low else Color("7fa06c"), 4, 0), Rect2(10, y, maxf(8.0, w * n / squad.full), 8))
		if alive:
			var cd := 1.0 - squad.ability_cd / float(UnitTypes.T[squad.cls].cooldown)
			draw_rect(Rect2(10, r.end.y - 9, w * cd, 3), Color("e0b75c") if cd >= 1.0 else Color(0.6, 0.63, 0.66))
			if squad.fighting and fmod(battle.time, 0.7) < 0.4:
				draw_circle(Vector2(size.x - 13, r.position.y + 23), 5, Ui.CORAL, true, -1, true)
			elif n < squad.full and battle.refill_house(squad):
				Glyph.draw(self, "house", Vector2(size.x - 15, r.position.y + 24), 0.42, Color("7fa06c"))


## Указатели кораблей: у края экрана, если корабль не виден.
class ShipMarks extends Control:
	var hud: BattleHud

	func _draw() -> void:
		var cam := hud.camera.cam
		if not cam.is_inside_tree():
			return
		var area := get_viewport_rect().grow_individual(-58, -58, -108, -110)
		for sh in hud.battle.ships:
			if sh.state != Ship.State.SAIL:
				continue
			var p := sh.bow()
			var s := cam.unproject_position(Vector3(p.x, 0.8, p.y))
			var q := s.clamp(area.position, area.end)
			var off := s.distance_to(q) > 4.0
			var c := Color("3f5a68")
			if off:
				var d := (s - q).normalized()
				draw_colored_polygon(PackedVector2Array([q + d * 36, q + d.rotated(1.9) * 21, q + d.rotated(-1.9) * 21]), c)
			else:
				q.y -= 44
				draw_colored_polygon(PackedVector2Array([q + Vector2(0, 30), q + Vector2(-9, 16), q + Vector2(9, 16)]), c)
			draw_circle(q, 21, c, true, -1, true)
			Glyph.draw(self, "ship", q, 0.85, Color("f6f1e4"))
