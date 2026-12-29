class_name BattleHud
extends CanvasLayer
## Интерфейс боя: карточки отрядов снизу, приказы у правого большого пальца, волны и дома сверху.

signal squad_pressed(s: Squad)
signal ability_pressed
signal pause_pressed
signal leave_pressed
signal exit_pressed
signal form_pressed
signal heal_pressed
signal fort_picked(kind: String)
signal start_pressed
signal clash_pressed(at: Vector2)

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
var _form := RoundButton.new("form_square", 62.0)
var _heal := RoundButton.new("house", 62.0)
var _arrows := ShipMarks.new()
var _clashes := Ui.column(6)
var _clash_for: Dictionary = {}   ## отряд -> плашка
var _seen: Dictionary = {}        ## отряд -> плашку уже нажали в этой стычке
var _forts := Ui.row(8)
var _start: Button
var _supply := Ui.outlined("", 22, true)
var _boss := BossBar.new()
var fort := ""
var lighthouse := 0
var _note_tween: Tween
var _menu: Control
var clean := false          ## всё спрятано: видно только остров
var _eye := RoundButton.new("eye", 52.0)
var _menu_button := RoundButton.new("menu", 52.0)
var _hideable: Array[CanvasItem] = []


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
	_clashes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_clashes)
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
	mid.add_child(_boss)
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
	_ability.size_flags_horizontal = Control.SIZE_SHRINK_END
	_pause.size_flags_horizontal = Control.SIZE_SHRINK_END
	_form.size_flags_horizontal = Control.SIZE_SHRINK_END
	_form.visible = false
	_form.pressed.connect(form_pressed.emit)
	_heal.size_flags_horizontal = Control.SIZE_SHRINK_END
	_heal.visible = false
	_heal.pressed.connect(heal_pressed.emit)
	right.add_child(_heal)
	right.add_child(_form)
	right.add_child(_ability_name)
	right.add_child(_ability)
	right.add_child(_pause)
	_root.add_child(right)
	var corner := Ui.row(10)
	corner.size_flags_horizontal = Control.SIZE_SHRINK_END
	corner.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.add_child(_eye)
	corner.add_child(_menu_button)
	_root.add_child(corner)
	_eye.pressed.connect(func() -> void: set_clean(not clean))
	_menu_button.pressed.connect(toggle_menu)
	_hideable = [top, mid, _cards, _arrows]
	_pause.pressed.connect(pause_pressed.emit)
	_ability.pressed.connect(ability_pressed.emit)
	_ability.visible = false
	for s in battle.player_squads():
		var c := SquadCard.new(s, battle)
		c.pressed.connect(func() -> void: squad_pressed.emit(s))
		_cards.add_child(c)


## Спрятать или вернуть всё, что закрывает картинку. Глаз и пауза остаются.
func set_clean(on: bool) -> void:
	clean = on
	for n in _hideable:
		if is_instance_valid(n):
			n.visible = not on
	_eye.icon = "eye_off" if on else "eye"
	_eye.modulate.a = 0.6 if on else 1.0


## Полоса расстановки: укрепления и кнопка начала боя.
func show_prep(on: bool) -> void:
	_pause.visible = not on
	if not on:
		for n: Node in [_forts, _start, _supply]:
			n.queue_free()
		return
	var v := Ui.column(6)
	v.size_flags_horizontal = Control.SIZE_SHRINK_END
	v.size_flags_vertical = Control.SIZE_SHRINK_END
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_supply.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(_supply)
	for k: String in Barrier.COST:
		var b := FortCard.new(k, self)
		b.pressed.connect(func() -> void: fort_picked.emit(k))
		_forts.add_child(b)
	_forts.alignment = BoxContainer.ALIGNMENT_END
	_forts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_forts)
	_start = Ui.button("К бою", start_pressed.emit, Ui.CORAL, 268.0)
	v.add_child(_start)
	_root.add_child(v)
	_hideable.append(v)


## Плашки стычек: отряд сцепился с врагом, нажатие переносит камеру к нему.
func _show_clashes() -> void:
	for s in battle.player_squads():
		var hot := s.fighting and s.clash_t > 0.25 and s.shot <= 0.0 or s.shaken > 0.0
		if not s.fighting and s.shaken <= 0.0:
			_seen.erase(s)
		if hot and not _clash_for.has(s) and not _seen.has(s) and _clash_for.size() < 4:
			var c := ClashCard.new(s)
			c.born = battle.time
			c.pressed.connect(func() -> void:
				_seen[s] = true
				clash_pressed.emit(s.center))
			_clashes.add_child(c)
			_clash_for[s] = c
	for s: Squad in _clash_for.keys():
		var c: ClashCard = _clash_for[s]
		if s.fighting:
			c.last = battle.time
		if _seen.has(s) or not s.alive() or battle.time - c.last > 2.0 and s.shaken <= 0.0:
			c.queue_free()
			_clash_for.erase(s)
		else:
			c.queue_redraw()


## Надпись сверху. Важное показывается цветом и крупнее, чтобы не потерялось.
func note(t: String, sec := 2.4, color := Color.TRANSPARENT) -> void:
	_note.text = t
	var loud := color.a > 0.0
	_note.add_theme_color_override("font_color", color if loud else Ui.INK)
	_note.add_theme_color_override("font_outline_color", Color("2b333c") if loud else Color(1, 1, 1, 0.6))
	_note.add_theme_constant_override("outline_size", 10 if loud else 6)
	_note.add_theme_font_size_override("font_size", 32 if loud else 24)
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
	_form.visible = s != null
	_heal.visible = s != null and _pause.visible and (s.shelter != null or s.wounded())
	if s:
		_heal.active = s.shelter != null
		_heal.queue_redraw()
		_form.icon = Squad.FORMS[s.form][1]
		_ability.icon = s.ability
		_ability.fill = clampf(1.0 - s.ability_cd / (float(UnitTypes.T[s.cls].cooldown) * s.cool_k), 0.0, 1.0)
		_ability.active = aiming
		_ability.queue_redraw()
		_ability_name.text = UnitTypes.ABILITIES[s.ability].title


func refresh(selected: Squad) -> void:
	if endless and battle.wave > 0:
		_wave.text = "Волна %d" % battle.wave
	elif _pause.visible == false:
		_wave.text = "Расстановка"
		_supply.text = "Запас: %d" % battle.supplies
		for c in _forts.get_children():
			c.queue_redraw()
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
	_show_clashes()
	_boss.look(battle)


func toggle_menu() -> void:
	set_clean(false)
	if _menu:
		_menu.queue_free()
		_menu = null
		return
	var v := Ui.column(12)
	v.add_child(Ui.label("Покинуть остров?", 26, true))
	v.add_child(Ui.button("Остаться", toggle_menu, Ui.TEAL, 380.0))
	v.add_child(Ui.button("В меню, бой сохранится", leave_pressed.emit, Color("3f6f78"), 380.0))
	v.add_child(Ui.label("Отступление: бой проигран, выжившие отряды уйдут.", 17, false, Ui.SOFT))
	v.add_child(Ui.button("Отступить", exit_pressed.emit, Ui.CORAL, 380.0))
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
			var cd := clampf(1.0 - squad.ability_cd / (float(UnitTypes.T[squad.cls].cooldown) * squad.cool_k), 0.0, 1.0)
			if squad.morale < 0.6:  # дух: точки над полосой численности гаснут, когда отряд готов дрогнуть
				for i in 3:
					draw_circle(Vector2(16 + i * 9, y - 7), 2.8, Ui.CORAL if squad.morale > 0.22 + i * 0.13 else Color(0.29, 0.33, 0.38, 0.25), true, -1, true)
			if squad.relic != "":
				Glyph.draw(self, "relic", Vector2(15, r.position.y + 24), 0.42, Color("d8a03c"))
			draw_rect(Rect2(10, r.end.y - 9, w * cd, 3), Color("e0b75c") if cd >= 1.0 else Color(0.6, 0.63, 0.66))
			if squad.fighting and fmod(battle.time, 0.7) < 0.4:
				draw_circle(Vector2(size.x - 13, r.position.y + 23), 5, Ui.CORAL, true, -1, true)
			elif squad.shelter:
				draw_circle(Vector2(size.x - 16, r.position.y + 25), 11, Color("5fae69"), true, -1, true)
				Glyph.draw(self, "house", Vector2(size.x - 16, r.position.y + 25), 0.45, Color.WHITE)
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
			if sh.state != Ship.State.SAIL or sh.dist > (15.0 if hud.battle.weather in ["fog", "night"] and hud.lighthouse < 2 else 99.0):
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


## Плашка стычки: цвет и значок отряда, скрещённые мечи; пульсирует, пока её не нажали.
class ClashCard extends Control:
	signal pressed
	var squad: Squad
	var born := 0.0
	var last := 0.0

	func _init(s: Squad) -> void:
		squad = s
		custom_minimum_size = Vector2(236, 52)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			accept_event()
			Sfx.play("tap")
			pressed.emit()

	func _draw() -> void:
		var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
		var sb := Ui.box(Color("fff8ee"), 14, 0)
		sb.set_border_width_all(3)
		sb.border_color = squad.color.lerp(Ui.CORAL, beat)
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		draw_circle(Vector2(27, 26), 18, squad.color, true, -1, true)
		Glyph.draw(self, squad.cls, Vector2(27, 26), 0.75, Color.WHITE)
		draw_string(Ui.BOLD, Vector2(53, 23), squad.title, HORIZONTAL_ALIGNMENT_LEFT, 138, 19, Ui.INK)
		draw_string(Ui.FONT, Vector2(53, 42), "бегут!" if squad.shaken > 0.0 else "в бою, осталось %d" % squad.men.size(), HORIZONTAL_ALIGNMENT_LEFT, 138, 16, Ui.CORAL)
		Glyph.draw(self, "swords", Vector2(212, 26), 0.8 + 0.1 * beat, Ui.CORAL)


## Кнопка укрепления с ценой.
class FortCard extends Control:
	signal pressed
	var kind := ""
	var hud: BattleHud

	func _init(k: String, h: BattleHud) -> void:
		kind = k
		hud = h
		custom_minimum_size = Vector2(84, 92)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			accept_event()
			Sfx.play("tap")
			pressed.emit()

	func _draw() -> void:
		var ok := hud.battle.supplies >= int(Barrier.COST[kind])
		var sb := Ui.box(Color(1, 0.99, 0.96, 0.95 if hud.fort == kind else 0.8), 14, 0)
		if hud.fort == kind:
			sb.set_border_width_all(3)
			sb.border_color = Ui.CORAL
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		Glyph.draw(self, kind, Vector2(42, 32), 1.05, Ui.INK if ok else Color("a9b0b4"))
		draw_string(Ui.FONT, Vector2(0, 66), Barrier.TITLE[kind], HORIZONTAL_ALIGNMENT_CENTER, 84, 16, Ui.INK)
		for i in int(Barrier.COST[kind]):
			draw_circle(Vector2(42 + (i - (int(Barrier.COST[kind]) - 1) * 0.5) * 12, 79), 4, Color("d8a03c") if ok else Color("a9b0b4"), true, -1, true)


## Полоса здоровья вожака.
class BossBar extends Control:
	var boss: Soldier

	func _init() -> void:
		custom_minimum_size = Vector2(420, 40)
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func look(b: Battle) -> void:
		boss = null
		for s in b.squads:
			if s.boss != "" and s.alive():
				boss = s.men[0]
		visible = boss != null
		if visible:
			queue_redraw()

	func _draw() -> void:
		draw_string_outline(Ui.BOLD, Vector2(0, 17), boss.squad.title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 19, 6, Color(1, 1, 1, 0.6))
		draw_string(Ui.BOLD, Vector2(0, 17), boss.squad.title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 19, Ui.INK)
		draw_style_box(Ui.box(Color(0.2, 0.23, 0.28, 0.55), 6, 0), Rect2(0, 25, size.x, 12))
		draw_style_box(Ui.box(Color("d2402f"), 6, 0), Rect2(2, 27, maxf(8.0, (size.x - 4) * clampf(boss.hp / boss.squad.hp, 0.0, 1.0)), 8))
