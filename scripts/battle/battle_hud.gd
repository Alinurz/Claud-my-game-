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
signal cover_pressed
signal plan_pressed
signal signal_pressed
signal plan_picked(kind: String)   ## hold, attack или clear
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
var voices := Voices.new()
var _cover := RoundButton.new("wall", 62.0)
var _clashes := Ui.column(6)
var _clash_for: Dictionary = {}   ## отряд -> плашка
var _seen: Dictionary = {}        ## отряд -> плашку уже нажали в этой стычке
var _forts := Ui.row(8)
var _start: Button
var _supply := Ui.outlined("", 22, true)
var _boss := BossBar.new()
var fort := ""
var _note_tween: Tween
var _menu: Control
var clean := false          ## всё спрятано: видно только остров
var _eye := RoundButton.new("eye", 52.0)
var _plan := RoundButton.new("plan", 52.0)
var _signal: Button         ## общий сигнал для тех, кто его ждёт
var _choice: Control        ## что делать в конце нарисованного пути
var _menu_button := RoundButton.new("menu", 52.0)
var _hideable: Array[CanvasItem] = []


func setup(b: Battle, cam: OrbitCamera) -> void:
	battle = b
	camera = cam
	voices.hud = self
	voices.set_anchors_preset(Control.PRESET_FULL_RECT)
	voices.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(voices)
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
	_cover.size_flags_horizontal = Control.SIZE_SHRINK_END
	_cover.visible = false
	_cover.pressed.connect(cover_pressed.emit)
	right.add_child(_cover)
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
	corner.add_child(_plan)
	corner.add_child(_eye)
	corner.add_child(_menu_button)
	_root.add_child(corner)
	_eye.pressed.connect(func() -> void: set_clean(not clean))
	_menu_button.pressed.connect(toggle_menu)
	_plan.pressed.connect(plan_pressed.emit)
	_signal = Ui.button("Сигнал!", signal_pressed.emit, Color("c08a2a"), 200.0)
	_signal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_signal.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_signal.visible = false
	mid.add_child(_signal)
	_hideable = [top, mid, _cards, voices]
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


func set_planning(on: bool) -> void:
	_plan.active = on
	_plan.queue_redraw()
	if on and clean:
		set_clean(false)
	if not on:
		plan_choice(false)


## Что делать отряду в конце пути.
func plan_choice(on: bool) -> void:
	if _choice:
		_choice.queue_free()
		_choice = null
	if not on:
		return
	var box := Ui.column(0)
	var v := Ui.row(10)
	v.add_child(Ui.button("Держать", plan_picked.emit.bind("hold"), Ui.TEAL, 145.0))
	v.add_child(Ui.button("Атаковать", plan_picked.emit.bind("attack"), Ui.CORAL, 160.0))
	v.add_child(Ui.button("Засада", plan_picked.emit.bind("ambush"), Color("4f8a4a"), 130.0))
	v.add_child(Ui.button("Ждать сигнала", plan_picked.emit.bind("signal"), Color("c08a2a"), 200.0))
	v.add_child(Ui.button("Стереть", plan_picked.emit.bind("clear"), Color("7d8790"), 135.0))
	var gap := Control.new()  # над карточками отрядов
	gap.custom_minimum_size = Vector2(0, 112)
	box.add_child(v)
	box.add_child(gap)
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.size_flags_vertical = Control.SIZE_SHRINK_END
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choice = box
	_root.add_child(box)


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
	_cover.visible = s != null and s.shot > 0.0 and _pause.visible
	_heal.visible = s != null and _pause.visible and (s.shelter != null or s.wounded())
	if s:
		_cover.active = s.escort_id > 0
		_cover.queue_redraw()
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
	elif battle.hold > 0.0:
		var left := maxi(0, ceili(battle.hold - battle.time))
		_wave.text = "До рассвета %d:%02d" % [left / 60, left % 60]
	else:
		_wave.text = ""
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
	_signal.visible = _pause.visible and not _plan.active and battle.squads.any(func(s: Squad) -> bool: return s.team == 0 and s.wait_signal)
	voices.queue_redraw()
	_show_clashes()
	_boss.look(battle)


func toggle_menu() -> void:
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
		if alive and squad.lost_t > 0.0 and fmod(battle.time, 0.6) < 0.35:  # отряд быстро тает
			sb.bg_color = Color("f08a7a")
			sb.set_border_width_all(4)
			sb.border_color = Color("d2261c")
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


## Возгласы над отрядами и полоски отдыха над домами.
class Voices extends Control:
	var hud: BattleHud
	var said: Array = []     ## [отряд, слова, когда]

	func say(s: Squad, text: String) -> void:
		said = said.filter(func(q: Array) -> bool: return q[0] != s)
		said.append([s, text, hud.battle.time])
		if said.size() > 5:
			said.pop_front()

	func _draw() -> void:
		var cam := hud.camera.cam
		if not cam.is_inside_tree():
			return
		var b := hud.battle
		for h in b.houses:
			var s := b.guest(h) if not h.burnt else null
			if s and s.inside():
				var p := cam.unproject_position(Vector3(h.pos.x, h.y + 2.3, h.pos.y))
				var part := 0.0
				for m in s.men:
					part += m.hp / s.hp / s.full
				draw_style_box(Ui.box(Color(0.2, 0.23, 0.28, 0.6), 5, 0), Rect2(p - Vector2(36, 5), Vector2(72, 10)))
				draw_style_box(Ui.box(Color("7fc06c"), 4, 0), Rect2(p - Vector2(34, 3), Vector2(maxf(6.0, 68 * clampf(part, 0.0, 1.0)), 6)))
		said = said.filter(func(q: Array) -> bool: return b.time - float(q[2]) < 3.0 and (q[0] as Squad).alive())
		for q: Array in said:
			var s: Squad = q[0]
			var age: float = b.time - float(q[2])
			var at := Vector3(s.center.x, s.men[0].y + 1.25 * float(UnitTypes.T[s.cls].size), s.center.y)
			if cam.is_position_behind(at):
				continue
			var p := cam.unproject_position(at)
			var a := minf(1.0, minf(0.3 + age * 8.0, (3.0 - age) * 2.0))
			var w := Ui.BOLD.get_string_size(q[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 24.0
			var r := Rect2(p - Vector2(w / 2, 44), Vector2(w, 32))
			var c := Color("fff6ea", 0.95 * a) if s.team == 0 else Color("7c2f2a", 0.92 * a)
			draw_style_box(Ui.box(c, 12, 0), r)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-7, -13), p + Vector2(7, -13), p + Vector2(0, -3)]), c)
			draw_string(Ui.BOLD, r.position + Vector2(12, 23), q[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(Ui.INK if s.team == 0 else Color("fff1e2"), a))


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
			if s.boss != "" and s.alive() and s.ship == null:
				boss = s.men[0]
		visible = boss != null
		if visible:
			queue_redraw()

	func _draw() -> void:
		draw_string_outline(Ui.BOLD, Vector2(0, 17), boss.squad.title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 19, 6, Color(1, 1, 1, 0.6))
		draw_string(Ui.BOLD, Vector2(0, 17), boss.squad.title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 19, Ui.INK)
		draw_style_box(Ui.box(Color(0.2, 0.23, 0.28, 0.55), 6, 0), Rect2(0, 25, size.x, 12))
		draw_style_box(Ui.box(Color("d2402f"), 6, 0), Rect2(2, 27, maxf(8.0, (size.x - 4) * clampf(boss.hp / boss.squad.hp, 0.0, 1.0)), 8))
