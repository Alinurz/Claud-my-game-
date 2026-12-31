class_name HeroesScreen
extends CanvasLayer
## Лагерь на берегу: что случилось за вечер, кто готов плыть, призыв по одному человеку и память о погибших.

signal left
signal go(team: Array)

const CAMP := Vector2(-1.0, 3.6)
const YARD := Vector2(1.0, 2.3)     ## здесь тренируются
var store: HeroStore
var world: World
var camp: Camp
var news: Array = []           ## записи прошедшего вечера
var tab := "people"           ## evening, camp, people, summon, memory, rules, lab
var picked := 0
var rng := RandomNumberGenerator.new()
var _root: MarginContainer
var _rigs: Array[HeroRig] = []
var _clock := 0.0
var _newcomer: HeroRig
var _light: MeshInstance3D
var _light_k := 0.0
var _queue: Array = []
var _busy := false
var _free_l: Label
var _keep := 0
var _keep_lab := 0
var roam := false              ## панели убраны, камерой можно летать по лагерю
var _builds: Array[Node3D] = []
var _folk: Array[Dictionary] = []   ## кто сейчас в лагере: {h, rig, pos, to, wait, walk, amp}


func setup(s: HeroStore, w: World, evening := []) -> void:
	store = s
	camp = Camp.new(s)
	camp.catch_up()
	_now()
	news = s.camp.get("evening", [])
	_settle_team()
	world = w
	rng.randomize()
	_root = Ui.root(self)
	_light = MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.42
	tube.bottom_radius = 0.5
	tube.height = 7.0
	tube.cap_top = false
	tube.cap_bottom = false
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/beam.gdshader")
	tube.material = m
	_light.mesh = tube
	_light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_light.visible = false
	world.add_child(_light)
	if HeroStore.lab and news.is_empty():
		tab = "lab"
	elif store.list.is_empty():
		tab = "summon"
	elif not evening.is_empty() or s.camp.get("unread", false):
		tab = "evening"
	_ring()
	_show()


## Игра снова на экране: лагерь рассказывает, что было без игрока.
func returned() -> void:
	if _busy or camp.catch_up() < 1:
		return
	news = store.camp.get("evening", [])
	tab = "evening"
	roam = false
	world.camera.input_enabled = false
	_settle_team()
	_now()
	_ring()
	_show()


## Чем каждый занят прямо сейчас.
func _now() -> void:
	for p in camp.life.here():
		p.hero["doing"] = camp.routine.decide(p)


## Кто не готов плыть, в пятёрку не входит.
func _settle_team() -> void:
	store.team = store.team.filter(func(i: int) -> bool: return camp.ready(i).go)


## Пятёрка стоит у костра.
func _ring() -> void:
	for r in _rigs:
		r.queue_free()
	_rigs.clear()
	for f in _folk:
		if not f.still:
			f.rig.queue_free()
	_folk.clear()
	_raise()
	var crew := store.crew()
	for i in crew.size():
		var h: Dictionary = crew[i]
		var r := HeroRig.create(h.look, HeroMaker.style(h))
		world.add_child(r)
		world.weather.add_surface(r.mat)
		var a := -1.2 + i * 0.62
		var p := CAMP + Vector2(sin(a), -cos(a)) * 1.3
		r.position = Vector3(p.x, world.data.height_at(p), p.y)
		r.rotation.y = -a * 0.55
		r.snap()
		_rigs.append(r)
		_folk.append({"h": h, "rig": r, "pos": p, "still": true})
	# остальные заняты своими делами вокруг костра
	var rest := store.list.filter(func(h: Dictionary) -> bool: return not store.team.has(h.id))
	for i in mini(rest.size(), 7):
		var h: Dictionary = rest[i]
		var r := HeroRig.create(h.look, HeroMaker.style(h))
		world.add_child(r)
		world.weather.add_surface(r.mat)
		var p := YARD + Vector2.from_angle(i * 1.3) * 0.55 if h.get("doing", {}).get("what", "") == "train" else _spot(i)
		r.position = Vector3(p.x, world.data.height_at(p), p.y)
		r.rotation.y = i * 1.9
		r.snap()
		_folk.append({"h": h, "rig": r, "pos": p, "to": p, "wait": 1.5 + i, "walk": 0.0, "amp": 0.0, "still": false, "do": h.get("doing", {}).get("what", "")})
	_view()


## Построенное людьми стоит вокруг костра, чем выше ступень, тем больше.
func _raise() -> void:
	for b in _builds:
		b.queue_free()
	_builds.clear()
	var spots := {"tents": [Vector2(-4.4, 0.4), 0.9], "kitchen": [Vector2(3.1, 2.8), -0.9], "hospital": [Vector2(-4.6, 3.0), 1.3], "yard": [Vector2(1.6, 1.4), -0.6]}
	for k: String in spots:
		var at := camp.routine.built(k)
		if at < 1:
			continue
		var m := MeshInstance3D.new()
		m.mesh = IslandView.mesh_of(Content.camp.builds[k].model)
		m.material_override = world.island.surface
		var p: Vector2 = spots[k][0]
		m.position = Vector3(p.x, world.data.height_at(p) - 0.02, p.y)
		m.rotation.y = spots[k][1]
		m.scale = Vector3.ONE * (0.55 + 0.15 * at)
		world.add_child(m)
		_builds.append(m)


## Место для прогулки: вокруг костра, но не на пятёрке.
func _spot(i: int) -> Vector2:
	for t in 12:
		var p := CAMP + Vector2.from_angle(i * 0.9 + rng.randf() * TAU) * rng.randf_range(2.4, 5.5)
		var q := world.data.nearest_stand(p, world.data.height_at(CAMP) + 0.1)
		if q.distance_to(p) < 0.4 and absf(world.data.height_at(q) - world.data.height_at(CAMP)) < 0.4:
			return q
	return CAMP + Vector2(2.4, 1.0)


func _stroll(f: Dictionary, dt: float) -> void:
	var r: HeroRig = f.rig
	var d: Vector2 = f.to - f.pos
	var g := HeroRig.rest(r.style)
	if d.length() > 0.08:
		f.pos += d.normalized() * minf(d.length(), dt * 0.7)
		f.amp = lerpf(f.amp, 0.32, dt * 5.0)
		f.walk += dt * 5.4
		r.rotation.y = lerp_angle(r.rotation.y, atan2(d.x, d.y), dt * 5.0)
		r.position = Vector3(f.pos.x, lerpf(r.position.y, world.data.floor_at(f.pos, r.position.y + 0.3), minf(1.0, dt * 10.0)), f.pos.y)
	else:
		f.amp = lerpf(f.amp, 0.0, dt * 5.0)
		f.wait -= dt
		if f.wait <= 0.0:
			f.wait = rng.randf_range(4.0, 11.0)
			var to := _spot(rng.randi() % 7)
			if world.data.clear_line(f.pos, r.position.y, to):
				f.to = to
	r.phase = f.walk
	if f.do == "train":   # отрабатывает удар раз в пару секунд и никуда не ходит
		f.wait = 9.0
		f.walk += dt
		var k := fmod(f.walk, 2.2)
		g = r.clip({"bow": "shoot", "staff": "cast", "spear": "thrust"}.get(r.style, "chop" if int(f.walk / 2.2) % 3 == 0 else "slash"), k / 0.9) if k < 0.9 else HeroRig.guard(r.style)
		r.phase = 0.0
	r.gait(g, f.amp, false)
	r.goal = g
	r.settle(dt)


## Летать по лагерю: панели прячутся, камера свободна. Касание человека открывает его карточку.
func _roam(on: bool) -> void:
	roam = on
	world.camera.input_enabled = on
	if on:
		if not world.camera.tapped.is_connected(_on_tap):
			world.camera.tapped.connect(_on_tap)
	_show()
	_view()


func _on_tap(at: Vector2) -> void:
	if not roam:
		return
	var best := {}
	var far := 60.0
	for f in _folk:
		var d := world.camera.cam.unproject_position((f.rig as HeroRig).position + Vector3(0, 0.35, 0)).distance_to(at)
		if d < far:
			far = d
			best = f
	if best.is_empty():
		return
	Sfx.play("tap", -6.0)
	picked = best.h.id
	tab = "people"
	_roam(false)


func _view() -> void:
	if roam:
		return
	world.camera.fly_to(Vector3(CAMP.x + ({"people": 0.0, "evening": -1.9, "memory": -1.9, "camp": -1.9, "rules": -1.9, "lab": -1.9}.get(tab, 0.9) as float), 0.75, CAMP.y - 0.6), 0.0, deg_to_rad(20), 4.6)


func _show() -> void:
	for c in _root.get_children():
		c.queue_free()
	var all := Control.new()
	all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(all)
	var top := Ui.row(12)
	all.add_child(top)
	var back := RoundButton.new("back", 58)
	back.pressed.connect(func() -> void:
		if roam: _roam(false)
		else: left.emit())
	top.add_child(back)
	if roam:
		var hint := Ui.label("Водите пальцем, сводите два. Коснитесь человека", 20)
		var plate := Ui.panel(hint)
		plate.add_theme_stylebox_override("panel", Ui.box(Ui.PAPER, 16, 12))
		top.add_child(plate)
		return
	for t: Array in [["lab", "Мастерская"] if HeroStore.lab else ["summon", "Призыв"], ["evening", "Вечер"], ["camp", "Лагерь"], ["people", "Люди"], ["memory", "Память"]]:
		top.add_child(Ui.button(t[1], func() -> void:
			tab = t[0]
			_view()
			_show(), Ui.CORAL if tab == t[0] else Ui.TEAL, 160.0 if t[0] == "lab" else 130.0))
	var cr := Ui.row(8)
	cr.add_child(Ui.Icon.new("star", 26.0, Color("6fb0d8")))
	cr.add_child(Ui.label("%d" % store.crystals, 24, true))
	var purse := Ui.panel(cr)
	purse.add_theme_stylebox_override("panel", Ui.box(Ui.PAPER, 16, 12))
	purse.visible = not HeroStore.lab
	top.add_child(purse)
	var tune := RoundButton.new("sliders", 58)
	tune.name = "tune"
	tune.active = tab == "rules"
	tune.pressed.connect(func() -> void:
		tab = "people" if tab == "rules" else "rules"
		_view()
		_show())
	top.add_child(tune)
	var eye := RoundButton.new("eye", 58)
	eye.name = "roam"
	eye.pressed.connect(_roam.bind(true))
	top.add_child(eye)
	if tab != "summon":
		_free_l = null
	match tab:
		"evening":
			_evening(all)
		"camp":
			_camp(all)
		"people":
			_people(all)
		"summon":
			_summon(all)
		"memory":
			_memory(all)
		"rules":
			_rules(all)
		"lab":
			_lab(all)


func _side(all: Control, v: Control, right := false, width := 470.0) -> void:
	var p := Ui.panel(v)
	p.anchor_top = 0.0
	p.anchor_bottom = 1.0
	p.offset_top = 70
	if right:
		p.anchor_left = 1.0
		p.anchor_right = 1.0
		p.offset_left = -width
		p.offset_right = 0
	else:
		p.offset_right = width
	all.add_child(p)


## Что было в лагере после вылазки и почему. Просьба, если кто-то просит.
func _evening(all: Control) -> void:
	var v := Ui.column(10)
	var told: bool = not store.camp.get("report", {}).is_empty()
	v.add_child(Ui.label("Пока Голос молчал" if told else "Вечер в лагере", 28, true, Color("8a6fa8") if told else Ui.INK))
	var a: Dictionary = store.camp.get("ask", {})
	var h := store.by_id(int(a.get("id", 0)))
	if not h.is_empty():
		var q := Ui.column(8)
		var r := Ui.row(12)
		r.add_child(Portrait.of(h, 72.0))
		r.add_child(_wrap("%s просит несколько дней отдыха. Причина: %s." % [h.name, "; ".join(a.why)]))
		q.add_child(r)
		var two := Ui.row(10)
		for x: Array in [["Пусть отдохнёт", true, Ui.TEAL], ["Нет, ты нужен" if not h.fem else "Нет, ты нужна", false, Ui.CORAL]]:
			two.add_child(Ui.button(x[0], func() -> void:
				camp.answer(x[1])
				_ring()
				_show(), x[2], 240.0))
		q.add_child(two)
		v.add_child(Ui.framed(q))
	var body := Ui.column(9)
	if told:
		if store.camp.get("unread", false):
			store.camp.unread = false
			store.save()
		for t: Array in Routine.told(store.camp.report, store):
			body.add_child(Ui.label(t[0], 21, true) if t[1] == "head" else _wrap(t[0], {"good": Color("4d9a58"), "bad": Ui.CORAL, "soft": Ui.SOFT}.get(t[1], Ui.INK)))
		if not news.is_empty():
			body.add_child(Ui.label("О чём говорят", 21, true))
	for e: Dictionary in news:
		var c := Ui.column(1)
		c.add_child(_wrap(e.text))
		if not e.why.is_empty():
			c.add_child(_wrap("Почему: " + "; ".join(e.why), Ui.SOFT))
		body.add_child(c)
	if news.is_empty():
		body.add_child(_wrap("Пока тихо. Люди только присматриваются друг к другу."))
	v.add_child(Ui.scroll(body))
	_side(all, v, false, 560.0)


## Кладовая и постройки. Игрок советует, что строить, а строят люди сами.
func _camp(all: Control) -> void:
	var c := Content.camp
	var v := Ui.column(10)
	v.add_child(Ui.label("Лагерь, день %d" % (camp.life.day + 1), 28, true))
	v.add_child(_wrap("Еда: %d. Дерево: %d. Люди сами работают, строят и пируют, а без вас ходят за добычей туда, где вы уже победили." % [store.camp.food, store.camp.wood]))
	var body := Ui.column(9)
	var on := camp.routine.project()
	for k: String in c.builds:
		var at := camp.routine.built(k)
		var q := Ui.column(3)
		q.add_child(Ui.label("%s, ступень %d из %d" % [c.builds[k].name, at, Routine.BUILD_MAX], 22, true))
		q.add_child(_wrap(c.builds[k].about + ".", Ui.SOFT))
		if at < Routine.BUILD_MAX:
			var paid: bool = store.camp.get("paid", false) and store.camp.plan == k
			var r := Ui.row(10)
			r.add_child(_wrap("Строят: %d%%" % int(100.0 * float(store.camp.labour) / float(c.labour[at])) if paid else "Нужно дерева: %d" % c.wood[at], Color("4d9a58") if paid else Ui.INK))
			if not store.camp.get("paid", false):
				var chosen: bool = store.camp.plan == k
				var b := Ui.button("Начнут с этого" if chosen else "Строить это", func() -> void:
					store.camp.plan = "" if chosen else k
					store.save()
					_now()
					_show(), Ui.CORAL if chosen else Ui.TEAL, 200.0)
				b.name = "plan_" + k
				r.add_child(b)
			q.add_child(r)
		body.add_child(Ui.framed(q))
	if on == "":
		body.add_child(_wrap("Сейчас стройка стоит: не хватает дерева.", Ui.SOFT))
	v.add_child(Ui.scroll(body))
	_side(all, v, false, 560.0)


## Регуляторы: действуют со следующей вылазки и сразу в лагере. Отсюда же можно рассказать разработчику, что не так.
func _rules(all: Control) -> void:
	var v := Ui.column(9)
	v.add_child(Ui.label("Регуляторы мастерской" if HeroStore.lab else "Регуляторы", 28, true))
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 30)
	g.add_theme_constant_override("v_separation", 14)
	v.add_child(g)
	Knobs.sliders(g, HeroRules.KNOBS, store.rules, {}, 285.0, func(key: String, x: int) -> void:
		store.rules[key] = x
		store.set_rules(store.rules)
		store.save())
	v.add_child(_wrap("Действует со следующей вылазки. Неуклюжесть 0%: все дерутся как мастера. Ум врага: окружает, ждёт своих, ловит на промахе. Что-то идёт не так? Нажмите «Сообщить».", Ui.SOFT))
	var r := Ui.row(12)
	r.add_child(Ui.button("Как обычно", func() -> void:
		store.set_rules({"them": store.rules.them})
		store.save()
		_show(), Color("3f6f78"), 245.0))
	r.add_child(Ui.button("Сообщить", func() -> void: add_child(ReportCard.new()), Ui.CORAL, 245.0))
	v.add_child(r)
	var p := Ui.panel(v)
	p.position.y = 82
	all.add_child(p)


## Мастерская: новый человек, время лагеря, враг.
func _lab(all: Control) -> void:
	var v := Ui.column(9)
	v.add_child(Ui.label("Мастерская", 28, true))
	var body := Ui.column(10)
	body.add_child(_wrap("Место для проб. Настоящие люди, кристаллы и память отсюда не меняются. Погибшие здесь тоже не считаются.", Ui.SOFT))
	var q := Ui.column(5)
	q.add_child(Ui.label("Новый человек, всего %d из %d" % [store.list.size(), Lab.MOST], 22, true))
	var trades: Array = Content.trades.keys()
	var at := trades.find(Lab.trade)
	q.add_child(Knobs.step("trade", "Ремесло: " + String(Content.trades[Lab.trade].title).to_lower(), "", (at - 1 + trades.size()) % trades.size(), (at + 1) % trades.size(), 480.0, func(n: int) -> void:
		Lab.trade = trades[n]
		_show()))
	q.add_child(Knobs.step("level", "Уровень", str(Lab.level), Lab.level - 1 if Lab.level > 1 else -1, Lab.level + 1 if Lab.level < 20 else -1, 480.0, func(n: int) -> void:
		Lab.level = n
		_show()))
	q.add_child(Knobs.step("stars", "Звёзды, сколько помнит", str(Lab.stars), Lab.stars - 1 if Lab.stars > 1 else -1, Lab.stars + 1 if Lab.stars < Content.economy.stars.size() else -1, 480.0, func(n: int) -> void:
		Lab.stars = n
		_show()))
	var make := Ui.button("Создать", func() -> void:
		picked = Lab.add(store, rng, Lab.trade, Lab.level, Lab.stars).id
		_fresh(), Ui.CORAL, 480.0)
	make.disabled = store.list.size() >= Lab.MOST
	q.add_child(make)
	body.add_child(Ui.framed(q))
	q = Ui.column(5)
	q.add_child(Ui.label("Время лагеря, сейчас день %d" % (camp.life.day + 1), 22, true))
	var r := Ui.row(10)
	for d: int in [1, 3, 8]:
		var b := Ui.button("+%d %s" % [d, "день" if d == 1 else "дня" if d == 3 else "дней"], _pass.bind(d), Ui.TEAL, 153.0)
		b.disabled = store.list.is_empty()
		r.add_child(b)
	q.add_child(r)
	body.add_child(Ui.framed(q))
	q = Ui.column(5)
	var them: Dictionary = store.rules.them
	var n := Siege.sum(them)
	q.add_child(Ui.label("Врагов в высадке: как обычно" if n == 0 else "Врагов в каждой высадке: %d из %d" % [n, HeroRules.MOST_FOES], 22, true))
	for f: Array in HeroRules.FOES:
		var have := int(them.get(f[0], 0))
		q.add_child(Knobs.step(f[0], f[3], str(have), have - 1, have + 1 if have < int(f[2]) and n < HeroRules.MOST_FOES else -1, 480.0, func(x: int) -> void:
			store.rules.them = Knobs.with(store.rules.them, f[0], x)
			store.set_rules(store.rules)
			store.save()
			_show()))
	q.add_child(_wrap("Опасность выбирается на вкладке «Люди», открыты все ступени. Остров пока один, «Пустой берег».", Ui.SOFT))
	body.add_child(Ui.framed(q))
	body.add_child(Ui.button("Начать мастерскую заново", func() -> void:
		var old := store.rules
		HeroStore.wipe()
		store = HeroStore.load_saved()
		store.set_rules(old)
		Lab.fill(store)
		news = []
		_fresh(), Color("3f6f78"), 480.0))
	var sc := Ui.scroll(body)
	sc.name = "lab"
	sc.set_deferred("scroll_vertical", _keep_lab)
	sc.get_v_scroll_bar().value_changed.connect(func(x: float) -> void:
		if x > 0.0 or sc.get_v_scroll_bar().max_value > sc.size.y: _keep_lab = int(x))
	v.add_child(sc)
	_side(all, v, false, 560.0)


## Люди в мастерской изменились: лагерь собирается заново.
func _fresh() -> void:
	camp = Camp.new(store)
	camp.keep()
	_settle_team()
	_now()
	_ring()
	_show()


func _pass(days: int) -> void:
	camp.live(days * Routine.PARTS)
	news = store.camp.get("evening", [])
	tab = "evening"
	_fresh()


func _people(all: Control) -> void:
	var v := Ui.column(10)
	v.add_child(Ui.label("Пятёрка: %d из 5. Всего людей: %d" % [store.team.size(), store.list.size()], 21, true))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	var list := store.list.duplicate()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta := store.team.has(a.id)
		var tb := store.team.has(b.id)
		return ta if ta != tb else a.stars * 100 + a.level > b.stars * 100 + b.level)
	for h: Dictionary in list:
		var f := Face.new(h, store.team.has(h.id), h.id == picked, camp.ready(h.id).go)
		f.pressed.connect(func() -> void:
			picked = h.id
			_show())
		g.add_child(f)
	var sc := Ui.scroll(g)
	sc.scroll_vertical = _keep
	sc.get_v_scroll_bar().value_changed.connect(func(x: float) -> void: _keep = int(x))
	v.add_child(sc)
	if store.list.is_empty():
		v.add_child(Ui.label("Здесь пока никого. Призовите первых людей", 20))
	var b := Ui.button("На «Пустой берег»", func() -> void: go.emit(store.crew()), Ui.CORAL, 430.0)
	b.disabled = store.team.is_empty()
	v.add_child(_danger())
	v.add_child(b)
	_side(all, v)
	var h := store.by_id(picked)
	if h.is_empty():
		return
	var d := Ui.column(9)
	d.add_child(_about(h))
	var inside := store.team.has(h.id)
	var act := Ui.button("Убрать из пятёрки" if inside else "Взять в пятёрку" if store.team.size() < 5 else "Пятёрка полна", func() -> void:
		store.toggle(h.id)
		_settle_team()
		_ring()
		_show(), Ui.TEAL, 380.0)
	act.disabled = not inside and store.team.size() >= 5
	if not inside and not camp.ready(h.id).go:
		act.disabled = true
		act.text = "Не поплывёт"
	d.add_child(act)
	if HeroStore.lab:
		d.add_child(Ui.button("Отпустить насовсем", func() -> void:
			Lab.drop(store, h.id)
			_fresh(), Color("3f6f78"), 380.0))
	_side(all, d, true, 420.0)


## Опасность вылазки: слабые ступени, чтобы окрепнуть, следующая открывается после удачной.
func _danger() -> Control:
	var r := Ui.row(10)
	var most := mini(store.depth + 1, int(Content.economy.levels))
	store.level = clampi(store.level, 1, most)
	for d: int in [-1, 1]:
		var b := Ui.button("−" if d < 0 else "+", func() -> void:
			store.level = clampi(store.level + d, 1, most)
			store.save()
			_show(), Ui.TEAL, 58.0)
		b.disabled = store.level + d < 1 or store.level + d > most
		if d > 0:
			var l := Ui.label("Опасность %d из %d" % [store.level, most], 21, true)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			r.add_child(l)
		r.add_child(b)
	return r


func _about(h: Dictionary) -> Control:
	var v := Ui.column(8)
	var r := Ui.row(12)
	r.add_child(Portrait.of(h, 116.0))
	var n := Ui.column(3)
	n.add_child(Ui.label(h.name, 30, true))
	n.add_child(Ui.label("%s, %d" % [HeroMaker.title(h), h.age], 20))
	n.add_child(Ui.label("★".repeat(h.stars), 24, true, Color("d8a03c")))
	r.add_child(n)
	v.add_child(r)
	for t: Array in _facts(h):
		v.add_child(_wrap(t[0], t[1]))
	var bits := "Уровень %d, опыт %d из %d" % [h.level, h.exp, HeroStore.need(h.level)]
	if h.runs > 0:
		bits += "\nВылазок: %d. Врагов: %d. Спас%s своих: %d" % [h.runs, h.kills, "ла" if h.fem else "", h.saved]
	v.add_child(_wrap(bits, Ui.INK))
	var best := ""
	var most := 3.9
	for o: Dictionary in store.list:
		var k := float(h.bonds.get(str(o.id), 0))
		if k > most:
			most = k
			best = o.name
	if best != "":
		v.add_child(_wrap("Ближе всех: %s" % best, Color("5fae69")))
	for i in range(h.log.size() - 1, maxi(-1, h.log.size() - 13), -1):
		if i == h.log.size() - 1:
			v.add_child(Ui.label("Летопись", 20, true))
		v.add_child(_wrap(h.log[i].text, Ui.SOFT))
	return Ui.scroll(v)


## Что известно о человеке. Черты и слабость открываются в деле, прошлое помогает вспомнить память (звёзды).
func _facts(h: Dictionary) -> Array:
	var out: Array = []
	if camp.of(h.id):
		out.append([camp.ready(h.id).text + ".", Color("5fae69") if camp.ready(h.id).go else Ui.CORAL])
		out.append([(camp.feeling(h.id) + " " + camp.aim(h.id)).strip_edges(), Color("8a6fa8")])
		var now := camp.routine.now(camp.of(h.id))
		if now != "" and not store.team.has(h.id):   # пятёрка собралась у костра и ждёт
			out.append([now + ".", Color("4f8a8e")])
	for t: String in h.known:
		out.append(["%s. %s" % [HeroMaker.trait_name(h, t), HeroMaker.trait_about(h, t)], Ui.INK])
	if h.known.size() < h.traits.size():
		out.append(["Вторая черта покажет себя в деле.", Ui.SOFT])
	if h.get("weak_known", false):
		out.append(["Слабость: %s" % Content.people.weak[h.weak].about, Ui.CORAL])
	out.append(["Мечта: " + Content.say(Content.people.dreams[h.dream].text, h.fem), Color("b07d24")])
	out.append([Content.trades[h.trade].skill + ".", Color("4f8a8e")])
	out.append([h.story, Ui.SOFT])
	if h.stars < 2:
		out.append([Content.people.memory[0][1], Ui.SOFT])
	if h.stars >= 2:
		out.append(["Дом: %s. %s" % [h.home[1], h.kin], Ui.SOFT])
	if h.stars >= 3:
		out.append([h.witness, Ui.SOFT])
	if h.stars >= 4:
		out.append([h.secret, Ui.SOFT])
	return out


func _wrap(t: String, c := Ui.INK) -> Label:
	var l := Ui.label(t, 19, false, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _summon(all: Control) -> void:
	var v := Ui.column(9)
	v.add_child(Ui.label("Призыв", 28, true))
	v.add_child(_wrap("Маяк возвращает по одному человеку. Звёзды говорят, сколько он помнит о прошлом, а не сколько в нём силы."))
	var odds: Array = Content.economy.stars
	var s := ""
	for i in odds.size():
		s += "%s  %d%%%s" % ["★".repeat(i + 1), odds[i], "" if i == odds.size() - 1 else "\n" if i == 2 else "    "]
	v.add_child(_wrap(s, Color("b07d24")))
	v.add_child(_wrap("Следующий придёт не ниже ★★" if store.dry >= HeroStore.PITY or store.lost >= 3 else "Не ниже ★★ через %d" % (HeroStore.PITY - store.dry) + " или после трёх неудачных вылазок", Ui.SOFT))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(gap)
	_free_l = Ui.label("", 19)
	v.add_child(_free_l)
	var fr := Ui.button("Призвать бесплатно", _call_up.bind(1, true), Ui.CORAL, 380.0)
	fr.name = "free"
	fr.visible = store.free_in() == 0
	v.add_child(fr)
	for n: int in [5] if fr.visible else [1, 5]:
		var b := Ui.button("%s за %d" % ["Призвать одного" if n == 1 else "Призвать пятерых", n * HeroStore.PRICE], _call_up.bind(n, false), Ui.TEAL if fr.visible or n == 1 else Ui.CORAL, 380.0)
		b.disabled = store.crystals < n * HeroStore.PRICE
		v.add_child(b)
	_side(all, v, true, 420.0)


func _call_up(n: int, free: bool) -> void:
	if _busy:
		return
	_queue.clear()
	for i in n:
		var h := store.summon(rng, free)
		if not h.is_empty():
			_queue.append(h)
	camp = Camp.new(store)
	camp.keep()
	_settle_team()
	_next()


## Столб света, из него выходит один человек. Остальные ждут своей очереди.
func _next() -> void:
	if _newcomer:
		_newcomer.queue_free()
		_newcomer = null
	if _queue.is_empty():
		_busy = false
		_light.visible = false
		_ring()
		_show()
		return
	_busy = true
	for c in _root.get_children():
		c.queue_free()
	var h: Dictionary = _queue.pop_front()
	for f in _folk:
		f.rig.visible = false
	var p := CAMP + Vector2(0.2, 1.7)
	var at := Vector3(p.x, world.data.height_at(p), p.y)
	world.camera.fly_to(at + Vector3(0.55, 0.42, 0), 0.0, deg_to_rad(16), 3.2)
	_light.position = at + Vector3(0, 3.3, 0)
	_light.visible = true
	_light_k = 0.0
	(_light.mesh as CylinderMesh).material.set_shader_parameter("tint", [Color("dfe8ea"), Color("dfe8ea"), Color("8fd0f0"), Color("c79af0"), Color("ffcf6a"), Color("ff9a6a")][h.stars])
	Sfx.play("charge", -12.0)
	await get_tree().create_timer(0.9).timeout
	if not is_inside_tree():
		return
	_newcomer = HeroRig.create(h.look, HeroMaker.style(h))
	world.add_child(_newcomer)
	world.weather.add_surface(_newcomer.mat)
	_newcomer.position = at
	_newcomer.pose[HeroRig.ROOT] = Vector3(0, 0.5, 0)
	_newcomer.pose[HeroRig.CHEST] = Vector3(0.9, 0, 0)
	Sfx.play("coin" if h.stars < 3 else "win", -10.0)
	var all := Control.new()
	all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(all)
	var v := Ui.column(10)
	v.add_child(_about(h))
	v.add_child(Ui.button("Дальше" if _queue.is_empty() else "Следующий, ещё %d" % _queue.size(), _next, Ui.CORAL, 380.0))
	_side(all, v, true, 420.0)


func _memory(all: Control) -> void:
	var v := Ui.column(10)
	v.add_child(Ui.label("Память", 30, true))
	var body := Ui.column(10)
	if store.fallen.is_empty():
		body.add_child(_wrap("Пока все живы."))
	var list := store.fallen.duplicate()
	list.reverse()
	for h: Dictionary in list:
		var r := Ui.row(12)
		var p := Portrait.of(h, 84.0)
		p.modulate = Color(0.75, 0.75, 0.82)
		r.add_child(p)
		var n := Ui.column(2)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.add_child(Ui.label("%s, %s %s" % [h.name, HeroMaker.title(h).to_lower(), "★".repeat(h.stars)], 21, true))
		n.add_child(_wrap(h.get("end", ""), Ui.INK))
		n.add_child(_wrap(h.story, Ui.SOFT))
		r.add_child(n)
		body.add_child(Ui.framed(r))
	v.add_child(Ui.scroll(body))
	_side(all, v, false, 620.0)


func _process(dt: float) -> void:
	_clock += dt
	for i in _rigs.size():
		var r := _rigs[i]
		var g := HeroRig.rest(r.style)
		r.gait(g, 0.0, false)
		if fmod(_clock + i * 2.3, 11.0) < 1.6:
			g[HeroRig.HEAD] += Vector3(0, 0.6 if i % 2 else -0.6, 0)
			g[HeroRig.HAND_L] = Vector3(0.15, 0.33 + 0.05 * sin(_clock * 6.0), 0.13)
		r.goal = g
		r.settle(dt)
	for f in _folk:
		if not f.still:
			_stroll(f, dt)
	if _newcomer:
		var g := HeroRig.rest(_newcomer.style)
		_newcomer.gait(g, 0.0, false)
		_newcomer.stiff = 120.0
		_newcomer.damp = 13.0
		_newcomer.goal = g
		_newcomer.settle(dt)
	if _light.visible:
		_light_k = _light_k + dt
		(_light.mesh as CylinderMesh).material.set_shader_parameter("power", smoothstep(0.0, 0.5, _light_k) * (1.0 - 0.92 * smoothstep(1.0, 2.0, _light_k)))
	if _free_l and is_instance_valid(_free_l):
		var t := store.free_in()
		_free_l.text = "" if t == 0 else "Бесплатный призыв через %d:%02d:%02d" % [t / 3600, t / 60 % 60, t % 60]


## Лицо в списке людей.
class Face extends Control:
	signal pressed
	var h: Dictionary
	var inside := false
	var lit := false
	var _down := Vector2.INF

	func _init(who: Dictionary, team: bool, on: bool, ready := true) -> void:
		h = who
		if not ready:
			modulate = Color(0.78, 0.78, 0.84)
		inside = team
		lit = on
		custom_minimum_size = Vector2(100, 128)
		var p := Portrait.of(h, 78.0)
		p.position = Vector2(11, 4)
		p.size = Vector2(78, 78)
		add_child(p)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_down = e.global_position
			elif _down.distance_to(e.global_position) < 16.0:
				Sfx.play("tap", -6.0)
				pressed.emit()

	func _draw() -> void:
		var s := StyleBoxFlat.new()
		s.bg_color = Color("fff3d6") if inside else Color("f1eee6")
		s.set_corner_radius_all(14)
		if lit:
			s.border_color = Ui.CORAL
			s.set_border_width_all(3)
		draw_style_box(s, Rect2(Vector2.ZERO, size))
		draw_string(Ui.BOLD, Vector2(2, 100), h.name, HORIZONTAL_ALIGNMENT_CENTER, 96, 17, Ui.INK)
		draw_string(Ui.BOLD, Vector2(2, 121), "★".repeat(h.stars), HORIZONTAL_ALIGNMENT_CENTER, 96, 16, Color("d8a03c"))
		if inside:
			draw_circle(Vector2(86, 14), 10, Color("5fae69"), true, -1, true)
			Glyph.draw(self, "check", Vector2(86, 14), 0.5, Color.WHITE)
