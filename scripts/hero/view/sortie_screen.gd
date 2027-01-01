class_name SortieScreen
extends CanvasLayer
## Вылазка на экране: карточки пятёрки, знаки Голоса касанием, лодка, смысл разговоров и решений.

signal finished(so: Sortie)
signal again                     ## «Проба оружия»: тот же бой ещё раз
signal setting_changed(key: String, on: bool)
signal left                      ## и выход к выбору бойцов

const SLOWLY := 0.3           ## замедление по кнопке в «Пробе оружия»
const COUNCIL := 12.0         ## так далеко камера, пока люди советуются
const CALM := 0.35            ## во столько раз медленнее, пока Голос подаёт знак

var so := Sortie.new()
var view := SortieView.new()
var world: World
var paused := false
var _slowly := false          ## «Проба оружия»: замедлено, чтобы разглядеть приёмы
var follow := true
var chosen: Array = []
var mark := ""                  ## что отметит следующее касание: danger опасное место, hide засаду
static var overlook := false   ## на совете камера отъезжает, чтобы видеть обе дороги; камеру без согласия Alinur не меняем
static var haptics := true     ## вибрация в бою, настройка из прогулки
var closeup: Closeup           ## приближение на приёмах мастера
var demo := false              ## замер скорости: ничего не сохранять
var _root: MarginContainer
var _cards: Dictionary = {}
var _goal: Label
var _hint: Label
var _ways: HBoxContainer         ## дороги, которые люди обсуждают на совете
var _beacon: RoundButton        ## в какой стороне из тумана идёт лодка врага, касание ведёт туда камеру
var _step := -1
var _feed: VBoxContainer
var _eye: RoundButton
var _pause: RoundButton
var _pace: Button
var _all: Button
var _boat: Button
var _free: Button
var _warn: Button
var _lurk: Button
var _off: Button
var _menu: Control
var _acc := 0.0
var _kept := 0.0
var _over := false
var _hand := -99.0              ## когда игрок последний раз крутил камеру
var _ask := 0.0


## saved: снимок прерванной вылазки, тогда она продолжается с той же секунды.
func setup(w: World, team: Array, seed_value: int, hard := 1.0, saved := {}, level := 1, place := "") -> void:
	world = w
	so.setup(w.data, team, seed_value, hard, place if place != "" else w.data.id, level)
	if not saved.is_empty():
		SortieSave.unpack(so, saved)
	w.add_child(view)
	if not demo or so.trial:   # замер меряет телефон как есть
		add_child(AutoQuality.new())
	view.setup(so, w)
	view.shaken.connect(w.camera.shake)
	closeup = Closeup.new(view, w.camera)
	so.said.connect(_on_said)
	so.event.connect(_on_event)
	w.camera.instant_taps = true
	w.camera.tapped.connect(_on_tap)
	w.camera.view(0.0, deg_to_rad(41), 7.5, Vector3(so.camp.x, 0, so.camp.y + 2.0))
	_build()
	view.present(0.016)
	_tell("" if so.trial else so.isle.quest.about if Quest.on(so) and saved.is_empty() else "Лодка в пути. Показывайте им путь, решать будут сами" if saved.is_empty() else "Вылазка продолжается", 5.0)
	if not saved.is_empty():
		toggle_pause()


func _build() -> void:
	_root = Ui.root(self)
	var all := Control.new()
	all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(all)
	var left_ := Ui.column(Look.px("gap_card"))
	left_.mouse_filter = Control.MOUSE_FILTER_IGNORE
	all.add_child(left_)
	for b in so.heroes:
		var c := FighterCard.new(b, so)
		c.pressed.connect(_pick_card.bind(b))
		left_.add_child(c)
		_cards[b] = c
	var top := Ui.column(Look.px("gap_tight"))
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	all.add_child(top)
	_goal = _light("", Look.px("text_goal"), true)
	_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_goal)
	_hint = _light("", Look.px("text"))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_hint)
	_ways = Ui.row(Look.px("gap"))
	_ways.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(_ways)
	for s: Dictionary in so.isle.quest.steps if Quest.on(so) else []:
		for i in s.get("ways", []).size():
			_ways.add_child(Ui.button(s.ways[i].name, _show_way.bind(i), Ui.TEAL, Look.px("button_sign")))
	var tools := Ui.row(Look.px("gap"))
	tools.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tools.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	all.add_child(tools)
	_eye = RoundButton.new("eye", Look.px("round"))
	_eye.active = true
	_eye.pressed.connect(func() -> void:
		follow = not follow
		_eye.active = follow
		_eye.queue_redraw()
		_hand = -99.0
		_tell("Камера следит за боем" if follow else "Камера свободна", 1.6))
	tools.add_child(_eye)
	_pause = RoundButton.new("pause", Look.px("round"))
	_pause.pressed.connect(toggle_pause)
	tools.add_child(_pause)
	var m := RoundButton.new("menu", Look.px("round"))
	m.pressed.connect(toggle_menu)
	tools.add_child(m)
	_beacon = RoundButton.new("flame", Look.px("round"))
	_beacon.active = true
	_beacon.visible = false
	_beacon.pressed.connect(func() -> void:
		_hand = view._clock
		world.camera.fly_to(view.raider(), world.camera.yaw, world.camera._pitch_t, 9.0))
	add_child(_beacon)
	var acts := Ui.column(Look.px("gap_icon"))
	acts.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	acts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	acts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	all.add_child(acts)
	_off = Ui.button("Отчаливать", _cast_off, Ui.CORAL, Look.px("button_sign"))
	_warn = Ui.button("Опасное место", _to_mark.bind("danger", "Коснитесь места, где ждать беды. Каждый поймёт по-своему"), Ui.TEAL, Look.px("button_sign"))
	_lurk = Ui.button("Засада", _to_mark.bind("hide", "Коснитесь места, где спрятаться. Сядут в ближние кусты и ударят, когда враг подойдёт"), Ui.TEAL, Look.px("button_sign"))
	_free = Ui.button("Пусть решают сами", _let_go, Ui.TEAL, Look.px("button_sign"))
	_boat = Ui.button("Все к лодке", _to_boat, Ui.TEAL, Look.px("button_sign"))
	_all = Ui.button("Выбрать всех", _pick_all, Ui.TEAL, Look.px("button_sign"))
	for x: Button in [_off, _free, _warn, _lurk, _boat, _all]:
		acts.add_child(x)
	if so.trial:
		_boat.visible = false
		_lurk.visible = false
		_all.visible = false
		_pace = Ui.button("Медленно", _change_pace, Ui.TEAL, Look.px("button_sign"))
		acts.add_child(_pace)
		acts.add_child(Ui.button("Настроить", func() -> void: left.emit(), Ui.DEEP, Look.px("button_sign")))
		acts.add_child(Ui.button("Заново", func() -> void: again.emit(), Ui.CORAL, Look.px("button_sign")))
	_feed = Ui.column(Look.px("gap_tight"))
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_feed.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_feed.grow_vertical = Control.GROW_DIRECTION_BEGIN
	all.add_child(_feed)


func _process(dt: float) -> void:
	if paused:
		return
	var k := (CALM if not chosen.is_empty() or mark != "" else 1.0) * view.slow * (SLOWLY if _slowly else 1.0)
	_acc = minf(_acc + dt * k, 0.1)
	while _acc >= 1.0 / 60.0 and so.result == 0:
		so.step(1.0 / 60.0)
		_acc -= 1.0 / 60.0
	view.chosen = chosen
	view.present(dt * (SLOWLY if _slowly else 1.0))
	_kept += dt
	if _kept > 8.0:
		keep()
	if not chosen.is_empty() or mark != "" or _over:
		closeup.stop()
	closeup.present(dt)
	_camera(dt)
	_words()
	if so.result != 0 and not _over:
		_over = true
		_finish()
	Sfx.ear = world.camera.focus
	Sfx.zoom = world.camera.size
	Sfx.melee(clampf(so.foes.filter(func(f: Body) -> bool: return not f.dead and f.act != "").size() * 0.16, 0.0, 0.8))


## Запомнить вылазку: закрытая игра продолжит её с этого места.
func keep() -> void:
	_kept = 0.0
	if so.result == 0 and not demo:
		SortieSave.write(so)
		Report.snap(so)


func _finish() -> void:
	if so.trial:   # площадка остаётся: дальше «Заново» или «Настроить»
		Sfx.melee(0.0)
		_tell("Победа за %d с" % so.time if so.result > 0 else "Свои полегли за %d с" % so.time, 60.0)
		return
	if not demo:
		Report.close(so)
	chosen.clear()
	Sfx.melee(0.0)
	Sfx.play("won" if so.result > 0 else "lost")
	_tell("Лодка уходит от берега" if so.result > 0 else "На берегу никого не осталось", 5.0)
	if so.result > 0:
		world.camera.fly_to(Vector3(so.pier_end.x, 0.4, so.pier_end.y + 2.0), 0.25, deg_to_rad(24), 9.0)
	await get_tree().create_timer(4.2).timeout
	if is_inside_tree():
		finished.emit(so)


## Камера идёт за самой горячей схваткой. После касания пальцем шесть секунд не вмешивается.
func _camera(dt: float) -> void:
	var cam := world.camera
	if not cam._touch.is_empty():
		_hand = view._clock
	if not follow or _over or view._clock - _hand < 6.0 or not chosen.is_empty():
		return
	_ask -= dt
	if _ask > 0.0:
		return
	_ask = 0.5
	if overlook and Council.on(so):   # на совете видно и людей, и обе дороги
		var xs: Array = (Council.marks(so) + [so.camp]).map(func(p: Vector2) -> float: return p.x)
		cam.fly_to(Vector3((xs.min() + xs.max()) * 0.5, so.data.height_at(so.camp) + 0.4, so.camp.y - 1.5), cam.yaw, cam._pitch_t, COUNCIL)
		return
	var mid := Vector2.ZERO
	var sum := 0.0
	var pts: Array[Vector2] = []
	for b in so.heroes:
		if b.dead or b.aboard:
			continue
		var w := 1.0 + (2.0 if b.foe and b.foe.pos.distance_to(b.pos) < 2.5 else 0.0) + (3.0 if b.down else 0.0)
		mid += b.pos * w
		sum += w
		pts.append(b.pos)
	if sum == 0.0:
		return
	mid /= sum
	var far := 0.0
	for p in pts:
		far = maxf(far, minf(p.distance_to(mid), 5.0))
	var hot := pts.size() > 0 and so.heroes.any(func(b: Body) -> bool: return b.up() and b.foe != null and b.foe.pos.distance_to(b.pos) < 2.0)
	var size := clampf(far * 1.25 + 2.2, 3.8 if hot else 5.4, 8.5)
	if cam._focus_t.distance_to(Vector3(mid.x, 0, mid.y)) > 0.7 or absf(cam._size_t - size) > 1.5:
		cam.fly_to(Vector3(mid.x, so.data.height_at(mid) + 0.4, mid.y), cam.yaw, cam._pitch_t, size)


func _words() -> void:
	if so.trial:
		_goal.text = "Врагов осталось: %d" % so.foes.filter(func(f: Body) -> bool: return not f.dead).size()
	elif so.boat_in:
		_goal.text = "Лодка ждёт ещё %d с" % maxi(0, int(so.boat_left))
	elif Quest.on(so):
		var s := Quest.step(so)
		_goal.text = ("Уходим к лодке" if so.quest.home else s.goal) + (": %d%%" % int(Quest.share(so) * 100.0) if Quest.share(so) >= 0.0 else "") + (". %s на %d%%" % [s.safe, int(100.0 - so.quest.harm * 100.0)] if s.has("safe") and so.quest.harm > 0.0 else "")
		if _step != int(so.quest.n):
			_step = so.quest.n
			if s.has("hint"):
				_tell(s.hint, 7.0)
	else:
		_goal.text = "Лодка будет через %d:%02d" % [int(so.boat_t) / 60, int(so.boat_t) % 60]
	_ways.visible = Council.on(so) and so.quest.council.get("hint", -1) < 0 and so.result == 0
	_point()
	var some := so.heroes.any(func(b: Body) -> bool: return b.aboard)
	_off.visible = so.boat_in and some and so.result == 0
	_boat.text = "Уйти с острова" if _early() else "К лодке" if not chosen.is_empty() else "Все к лодке"
	_free.visible = so.heroes.any(func(b: Body) -> bool: return b.ordered != "" and b.up() and (chosen.is_empty() or chosen.has(b)))
	_warn.text = "Отменить" if mark == "danger" else "Опасное место"
	_lurk.text = "Отменить" if mark == "hide" else "Засада"
	_all.text = "Снять выбор" if not chosen.is_empty() else "Выбрать всех"
	for b: Body in _cards:
		_cards[b].lit = chosen.has(b)
		_cards[b].queue_redraw()
	var cam := world.camera.cam
	var taken: Array[Rect2] = []
	for b: Body in view.bubbles():
		var u: RuneBubble = view.bubbles()[b]
		var p := b.v3(1.0)
		u.visible = not cam.is_position_behind(p)
		u.position = cam.unproject_position(p) - Vector2(57, 54)
		for o: Rect2 in taken:
			if o.intersects(Rect2(u.position, RuneBubble.SIZE)):
				u.position.y = o.position.y - 48.0
		taken.append(Rect2(u.position, RuneBubble.SIZE))


## Значок огня у края экрана смотрит в сторону лодки, а когда она видна, висит над ней.
func _point() -> void:
	var at := view.raider()
	_beacon.visible = at != Vector3.INF and so.result == 0
	if not _beacon.visible:
		return
	var cam := world.camera.cam
	var full := _root.get_viewport_rect().size
	var mid := full * 0.5
	var d := cam.unproject_position(at + Vector3.UP * 2.0) - mid
	if cam.is_position_behind(at):
		d = -d
	var room := mid - Vector2(Look.px("beacon_side"), Look.px("beacon_top"))
	d *= minf(1.0, minf(room.x / maxf(absf(d.x), 1.0), room.y / maxf(absf(d.y), 1.0)))
	_beacon.size = _beacon.custom_minimum_size
	_beacon.position = mid + d - _beacon.size * 0.5


## Светлая надпись с тёмной каймой: читается и на траве, и на песке.
static func _light(t: String, px: int, bold := false) -> Label:
	var l := Ui.label(t, px, bold, Look.color("light_text"))
	l.add_theme_color_override("font_outline_color", Look.color("light_text_edge"))
	l.add_theme_constant_override("outline_size", Look.px("outline_light"))
	return l


func _tell(t: String, sec := 3.0) -> void:
	_hint.text = t
	_hint.modulate.a = 1.0
	var q := _hint.create_tween()
	q.tween_interval(sec)
	q.tween_property(_hint, "modulate:a", 0.0, 0.5)


func _on_said(b: Body, mood: String, gist: String) -> void:
	var l := _light(gist, Look.px("text_line"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if mood in ["pain", "fear", "refuse"]:
		l.add_theme_color_override("font_color", Look.color("light_alarm"))
	_feed.add_child(l)
	while _feed.get_child_count() > 3:
		var old := _feed.get_child(0)
		_feed.remove_child(old)
		old.queue_free()
	var t := l.create_tween()
	t.tween_interval(5.0)
	t.tween_property(l, "modulate:a", 0.0, 0.6)
	t.tween_callback(l.queue_free)


func _on_event(kind: String, at: Vector3, who: Variant) -> void:
	match kind:
		"tide" when not so.trial:
			_tell(("На шум лезут враги: %s" if Quest.on(so) and Quest.step(so).do == "work" else "Прилив выносит врагов: %s") % {"w": "слева, с запада", "e": "справа, с востока", "n": "со скал, с севера", "s": "с юга"}[who], 4.0)
		"spring":
			_tell("Завал разобран, вода возвращается!", 6.0)
			_hand = view._clock
			world.camera.fly_to(at + Vector3(-3.5, 0.0, 1.0), world.camera.yaw, world.camera._pitch_t, 9.0)
		"ruined":
			_tell("Не уберегли. Люди уходят к лодке", 6.0)
		"boat":
			_tell("Лодка у пристани! Все, кого успеете", 6.0)
		"trait":
			var t: String = who[1]
			_on_said(who[0], "trait", "Теперь ясно: %s %s" % [who[0].hero.name, HeroMaker.trait_name(who[0].hero, t).to_lower()])
			Sfx.play("learned")
		"down", "death":
			chosen.erase(who)
			if haptics:
				Input.vibrate_handheld(60 if kind == "down" else 180)


# ---------- знаки ----------
## Голос показывает, люди решают. Отказы видны сразу: кто и почему.
func _sign(kind: String, what: String, at := Vector2.INF, who: Body = null) -> void:
	var list: Array = chosen if not chosen.is_empty() else so.heroes.duplicate()
	list = list.filter(func(b: Body) -> bool: return b.up() and b.board <= 0.0 and b != who)
	var yes := so.sign_to(list, kind, at, who)
	Sfx.play("sign")
	chosen = []
	mark = ""
	if list.is_empty():
		return
	if yes.size() == list.size():
		_tell(what + (". Послушали все" if list.size() > 1 else ". %s слушает" % list[0].hero.name), 2.2)
	elif yes.is_empty():
		_tell(what + ". Не послушал никто. Повторите, если уверены" if list.size() > 1 else "%s не слушает. Повторите, если уверены" % list[0].hero.name, 3.5)
	else:
		_tell("%s. Послушали %d из %d" % [what, yes.size(), list.size()], 3.0)


## Предупреждение: не приказ, поэтому показывает, кто как его понял.
func _beware(at: Vector2) -> void:
	var list: Array = chosen if not chosen.is_empty() else so.heroes.duplicate()
	so.sign_to(list, "danger", at)
	Sfx.play("sign")
	chosen = []
	mark = ""
	if so.zones.is_empty():
		return
	var parts: Array[String] = []
	for k: Array in [["shun", "обходят"], ["watch", "следят"], ["bold", "идут проверить"], ["deaf", "не верят"]]:
		var who := list.filter(func(b: Body) -> bool: return so.zones[-1].how.get(b.id, "") == k[0]).map(func(b: Body) -> String: return b.hero.name)
		if not who.is_empty():
			parts.append("%s: %s" % [k[1], ", ".join(who)])
	_tell("Там опасно. " + "; ".join(parts), 5.0)


func _pick_card(b: Body) -> void:
	if b.dead or b.aboard:
		return
	if b.down:
		if chosen.is_empty():
			_tell("Лежит тяжело раненым. Выберите, кто поможет", 3.0)
			_look(b)
		else:
			_save(b)
		return
	if chosen == [b]:
		chosen.clear()
		_look(b)
	else:
		chosen = [b]
		_tell(_mood(b), 5.0)


## Что с человеком и послушает ли он Голос.
func _mood(b: Body) -> String:
	var h := Mind.heed(so, b, "go", b.pos)
	return "%s: %s%s" % [b.hero.name, Mind.words(h.p), ". Сейчас: " + b.why if b.why != "" else ""]


func _look(b: Body) -> void:
	world.camera.fly_to(b.v3(0.4), world.camera.yaw, world.camera._pitch_t, 6.0)


func _pick_all() -> void:
	chosen = [] if not chosen.is_empty() else so.heroes.filter(func(b: Body) -> bool: return b.up() and b.board <= 0.0)


## Задание ещё не сделано: уйти можно, но остров останется неспасённым.
func _early() -> bool:
	return Quest.on(so) and not so.quest.won and not so.quest.home and chosen.is_empty()


func _to_boat() -> void:
	if _early():
		_dialog("Уйти с острова?", so.isle.quest.ask, [["Остаться", Ui.TEAL, func() -> void: pass], ["Уходим", Ui.CORAL, so.home]])
		paused = true
		return
	_sign("boat", "К лодке!" if so.boat_in else "К пристани")


func _to_mark(kind: String, words: String) -> void:
	mark = "" if mark == kind else kind
	_tell(words if mark != "" else "", 4.0 if mark != "" else 0.1)


## Подсказка на совете: решают всё равно они.
func _show_way(i: int) -> void:
	so.hint(i)
	Sfx.play("sign")
	_tell("Голос показал: %s" % Quest.step(so).ways[i].name.to_lower(), 2.5)


func _let_go() -> void:
	so.order_free(chosen if not chosen.is_empty() else so.heroes)
	chosen = []


func _cast_off() -> void:
	var stay := so.heroes.filter(func(b: Body) -> bool: return not b.dead and not b.aboard)
	if stay.is_empty():
		so.cast_off()
		return
	paused = true
	_dialog("Отчалить без них?", "На берегу останутся: %s. Они погибнут." % ", ".join(stay.map(func(b: Body) -> String: return b.hero.name)), [["Подождать", Ui.TEAL, func() -> void: pass], ["Отчалить", Ui.CORAL, so.cast_off]])


func _save(b: Body) -> void:
	_sign("save", "Помочь: %s" % b.hero.name, Vector2.INF, b)


func _on_tap(p: Vector2) -> void:
	if paused or _over:
		return
	var cam := world.camera.cam
	var best: Body = null
	var far := 46.0
	for b: Body in so.heroes + so.foes:
		if b.dead or b.aboard:
			continue
		var d := cam.unproject_position(b.v3(0.35 * b.size)).distance_to(p) - (8.0 if b.team == 0 and chosen.is_empty() else 0.0)
		if d < far:
			far = d
			best = b
	if mark != "":
		var spot := world.camera.touched(p)
		if mark == "danger":
			_beware(Vector2(spot.x, spot.z))
		else:
			_sign("hide", "В засаду", Vector2(spot.x, spot.z))
		return
	if chosen.is_empty():
		if best and best.team == 0:
			_pick_card(best)
		return
	if best and best.team == 1:
		_sign("kill", "Бить этого", Vector2.INF, best)
	elif best and best.down:
		_save(best)
		return
	elif best and chosen != [best]:
		chosen = [best]
		return
	else:
		var at := world.camera.touched(p)
		var q := Vector2(at.x, at.z)
		if so.data.nav(q) == 0:
			_tell("Туда не пройти", 1.5)
			return
		_sign("go", "Сюда", q)


# ---------- пауза ----------
func _change_pace() -> void:
	_slowly = not _slowly
	view.even = _slowly
	_pace.text = "Обычно" if _slowly else "Медленно"


func toggle_pause() -> void:
	if _menu:
		toggle_menu()
		return
	paused = not paused
	_pause.icon = "play" if paused else "pause"
	_tell("Пауза" if paused else "", 60.0 if paused else 0.1)


func toggle_menu() -> void:
	if _menu:
		_menu.queue_free()
		_menu = null
		paused = false
		_pause.icon = "pause"
		return
	paused = true
	if so.trial:
		_dialog("Проба оружия", "", [["Продолжить", Ui.TEAL, func() -> void: pass], _closer(), ["Настроить", Ui.DEEP, func() -> void: left.emit()]])
		return
	_dialog("Вылазка", "Игру можно просто закрыть: вылазка продолжится с этого места. Если что-то идёт странно, нажмите «Сообщить». Если бросить людей, все, кто на берегу, погибнут.", [["Продолжить", Ui.TEAL, func() -> void: pass], _closer(), ["Сообщить", Ui.DEEP, func() -> void:
		paused = true
		_pause.icon = "play"
		add_child(ReportCard.new(so))], ["Бросить их", Ui.CORAL, so.abandon]])


## Кнопка меню: приближать ли камеру на приёмах мастера.
func _closer() -> Array:
	if Council.on(so):   # на совете важнее другое: отъехать и видеть обе дороги
		return ["Отъезд камеры: %s" % ("да" if overlook else "нет"), Ui.DEEP, func() -> void:
			setting_changed.emit("overlook", not overlook)]
	return ["Приближение: %s" % ("да" if Closeup.on else "нет"), Ui.DEEP, func() -> void:
		setting_changed.emit("closeup", not Closeup.on)
		_tell("Камера приближается на приёмах мастера" if Closeup.on else "Камера больше не приближается сама", 2.5)]


func _dialog(title: String, text: String, list: Array) -> void:
	if _menu:
		_menu.queue_free()
	var shade := ColorRect.new()
	shade.color = Look.color("shade_menu")
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.theme = Ui.theme()
	add_child(shade)
	_menu = shade
	var v := Ui.column(Look.px("gap_window"))
	v.custom_minimum_size = Vector2(Look.px("dialog_width"), 0)
	v.add_child(Ui.label(title, Look.px("text_window"), true))
	var t := Ui.label(text, Look.px("text"))
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	var row := Ui.row(Look.px("gap_wide"))
	for a: Array in list:
		row.add_child(Ui.button(a[0], func() -> void:
			_menu.queue_free()
			_menu = null
			paused = false
			_pause.icon = "pause"
			(a[2] as Callable).call(), a[1], Look.px("button_dialog")))
	v.add_child(row)
	var mid := CenterContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	mid.add_child(Ui.panel(v))
	shade.add_child(mid)
