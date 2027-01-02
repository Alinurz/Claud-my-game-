class_name HeroesScreen
extends CanvasLayer
## Лагерь на берегу: что случилось за вечер, кто готов плыть, призыв по одному человеку и память о погибших.

signal left
signal go(team: Array)
signal trial

var store: HeroStore
var world: World
var camp: Camp
var news: Array = []           ## записи прошедшего вечера
var tab := "people"           ## evening, camp, people, summon, memory, rules, lab
var picked := 0
var rng := RandomNumberGenerator.new()
var _root: MarginContainer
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
var scene: CampScene
var want := ""                 ## что выбрали построить
var plot := -1                 ## и куда
var keep_build := 0
var _after := "people"         ## какая вкладка откроется, когда кусок прирастёт
var _stage := "free"           ## шаг стройки, который сейчас на экране


func setup(s: HeroStore, w: World, evening := []) -> void:
	store = s
	camp = Camp.new(s)
	camp.catch_up()
	mark_doing()
	news = s.camp.get("evening", [])
	settle_team()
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
	scene = CampScene.new(self)
	world.add_child(scene)
	if HeroStore.lab and news.is_empty():
		tab = "lab"
	elif store.list.is_empty():
		tab = "summon"
	elif not evening.is_empty() or s.camp.get("unread", false):
		tab = "evening"
	scene.gather()
	refresh()
	_after = tab
	scene.greet()


## Игра снова на экране: лагерь рассказывает, что было без игрока.
func returned() -> void:
	if _busy or building() or camp.catch_up() < 1:
		return
	news = store.camp.get("evening", [])
	tab = "evening"
	roam = false
	world.camera.input_enabled = false
	settle_team()
	mark_doing()
	scene.gather()
	refresh()


## Чем каждый занят прямо сейчас.
func mark_doing() -> void:
	for p in camp.life.here():
		p.hero["doing"] = camp.routine.decide(p)


## Кто не готов плыть, в пятёрку не входит.
func settle_team() -> void:
	store.team = store.team.filter(func(i: int) -> bool: return camp.ready(i).go)


## Летать по лагерю: панели прячутся, камера свободна. Касание человека открывает его карточку.
func set_roam(on: bool) -> void:
	roam = on
	world.camera.input_enabled = on
	if on:
		_listen()
	refresh()
	aim()


func _listen() -> void:
	if not world.camera.tapped.is_connected(on_tap):
		world.camera.tapped.connect(on_tap)


# ---------- стройка ----------
func building() -> bool:
	return scene.site.stage != "free"


func begin_build() -> void:
	store.camp.said = []
	want = ""
	plot = -1
	scene.site.call_in()
	aim()


func choose(kind: String) -> void:
	want = kind
	var free := camp.builds.vacant()
	plot = camp.builds.site(kind) if camp.builds.at(kind) > 0 else plot if free.has(plot) else free[0]
	_show_choice()


func _show_choice() -> void:
	scene.show_plots(want != "" and camp.builds.at(want) == 0, plot)
	scene.show_ghost(want, plot)
	refresh()


func buy_build() -> void:
	var kind := want
	want = ""
	scene.show_ghost("", -1)
	if scene.site.buy(kind, plot):
		scene.grow(kind)
	plot = -1
	_show_choice()


func end_build() -> void:
	want = ""
	scene.show_plots(false)
	scene.show_ghost("", -1)
	camp.heard(scene.site.open())


## Кнопка телефона «назад» посреди стройки: выводит людей, а не выходит в меню.
func step_back() -> void:
	if scene.site.stage == "build":
		end_build()
	else:
		scene.site.hurry()


## Шаг стройки сменился: другая панель и другой вид.
func _turn_stage() -> void:
	if scene.site.stage == _stage:
		return
	var was := _stage
	_stage = scene.site.stage
	world.camera.input_enabled = roam or _stage == "build"
	if _stage == "build":
		_listen()
	elif _stage == "free":
		tab = _after if was == "join" else "camp"
	refresh()
	aim()


func on_tap(at: Vector2) -> void:
	if scene.site.stage == "build":
		var at_plot := scene.plot_at(at)
		if want != "" and camp.builds.at(want) == 0 and camp.builds.vacant().has(at_plot):
			Sfx.play("tap")
			plot = at_plot
			_show_choice()
		return
	if not roam:
		return
	var best := scene.who_at(at)
	if best.is_empty():
		return
	Sfx.play("tap")
	picked = best.id
	tab = "people"
	set_roam(false)


func aim() -> void:
	if roam:
		return
	if building():
		var v: Array = scene.view()
		world.camera.fly_to(v[0], 0.0, deg_to_rad(v[1]), v[2])
		return
	world.camera.fly_to(Vector3(Site.FIRE.x + ({"people": 0.0, "evening": -1.9, "memory": -1.9, "camp": -1.9, "rules": -1.9, "lab": -1.9}.get(tab, 0.9) as float), world.data.height_at(Site.FIRE) + 0.75, Site.FIRE.y - 0.6), 0.0, deg_to_rad(20), 4.6)


func refresh() -> void:
	for c in _root.get_children():
		c.queue_free()
	var all := Control.new()
	all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(all)
	if building():
		if scene.site.stage == "build":
			TabBuild.build(self, all)
		else:
			TabBuild.walking(self, all)
		return
	var top := Ui.row(Look.px("gap_wide"))
	all.add_child(top)
	var back := RoundButton.new("back", Look.px("round"))
	back.pressed.connect(func() -> void:
		if roam: set_roam(false)
		else: left.emit())
	top.add_child(back)
	if roam:
		var hint := Ui.label("Ведите мышью, крутите колесо. Щёлкните по человеку" if Ui.PC else "Водите пальцем, сводите два. Коснитесь человека", Look.px("text_line"))
		var plate := Ui.panel(hint)
		plate.add_theme_stylebox_override("panel", Ui.box(Ui.PAPER, Look.px("radius_button"), Look.px("pad_plate")))
		top.add_child(plate)
		return
	for t: Array in [["lab", "Мастерская"] if HeroStore.lab else ["summon", "Призыв"], ["evening", "Вечер"], ["camp", "Лагерь"], ["people", "Люди"], ["memory", "Память"]]:
		top.add_child(Ui.button(t[1], func() -> void:
			tab = t[0]
			aim()
			refresh(), Ui.CORAL if tab == t[0] else Ui.TEAL, Look.px("button_tab_wide") if t[0] == "lab" else Look.px("button_tab")))
	var cr := Ui.row(Look.px("gap_icon"))
	cr.add_child(Ui.Icon.new("star", Look.px("icon_purse"), Look.color("crystal")))
	cr.add_child(Ui.label("%d" % store.crystals, Look.px("text_sub"), true))
	var purse := Ui.panel(cr)
	purse.add_theme_stylebox_override("panel", Ui.box(Ui.PAPER, Look.px("radius_button"), Look.px("pad_plate")))
	purse.visible = not HeroStore.lab
	top.add_child(purse)
	var tune := RoundButton.new("sliders", Look.px("round"))
	tune.name = "tune"
	tune.active = tab == "rules"
	tune.pressed.connect(func() -> void:
		tab = "people" if tab == "rules" else "rules"
		aim()
		refresh())
	top.add_child(tune)
	var eye := RoundButton.new("eye", Look.px("round"))
	eye.name = "roam"
	eye.pressed.connect(set_roam.bind(true))
	top.add_child(eye)
	if tab != "summon":
		_free_l = null
	match tab:
		"evening":
			TabNews.evening(self, all)
		"camp":
			TabBuild.show(self, all)
		"people":
			TabPeople.show(self, all)
		"summon":
			_summon(all)
		"memory":
			TabNews.memory(self, all)
		"rules":
			TabTune.rules(self, all)
		"lab":
			TabTune.lab(self, all)


func side(all: Control, v: Control, right := false, width := 470.0) -> void:
	var p := Ui.panel(v)
	p.anchor_top = 0.0
	p.anchor_bottom = 1.0
	p.offset_top = Look.px("tabs_height")
	if right:
		p.anchor_left = 1.0
		p.anchor_right = 1.0
		p.offset_left = -width
		p.offset_right = 0
	else:
		p.offset_right = width
	all.add_child(p)


func _summon(all: Control) -> void:
	var v := Ui.column(Look.px("gap_list"))
	v.add_child(Ui.label("Призыв", Look.px("text_head"), true))
	v.add_child(Ui.wrap("Маяк возвращает по одному человеку. Звёзды говорят, сколько он помнит о прошлом, а не сколько в нём силы."))
	var odds: Array = Content.economy.stars
	var s := ""
	for i in odds.size():
		s += "%s  %d%%%s" % ["★".repeat(i + 1), odds[i], "" if i == odds.size() - 1 else "\n" if i == 2 else "    "]
	v.add_child(Ui.wrap(s, Look.color("dream")))
	v.add_child(Ui.wrap("Следующий придёт не ниже ★★" if store.dry >= HeroStore.PITY or store.lost >= 3 else "Не ниже ★★ через %d" % (HeroStore.PITY - store.dry) + " или после трёх неудачных вылазок", Ui.SOFT))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(gap)
	_free_l = Ui.label("", Look.px("text_note"))
	v.add_child(_free_l)
	var fr := Ui.button("Призвать бесплатно", call_up.bind(1, true), Ui.CORAL, Look.px("button_side"))
	fr.name = "free"
	fr.visible = store.free_in() == 0
	v.add_child(fr)
	for n: int in [HeroStore.TEAM] if fr.visible else [1, HeroStore.TEAM]:
		var b := Ui.button("%s за %d" % ["Призвать одного" if n == 1 else "Призвать пятерых", n * HeroStore.PRICE], call_up.bind(n, false), Ui.TEAL if fr.visible or n == 1 else Ui.CORAL, Look.px("button_side"))
		b.disabled = store.crystals < n * HeroStore.PRICE
		v.add_child(b)
	side(all, v, true, Look.px("side_people"))


func call_up(n: int, free: bool) -> void:
	if _busy:
		return
	_queue.clear()
	for i in n:
		var h := store.summon(rng, free)
		if not h.is_empty():
			_queue.append(h)
	camp = Camp.new(store)
	camp.keep()
	settle_team()
	next_newcomer()


## Столб света, из него выходит один человек. Остальные ждут своей очереди.
func next_newcomer() -> void:
	if _newcomer:
		_newcomer.queue_free()
		_newcomer = null
	if _queue.is_empty():
		_busy = false
		_light.visible = false
		scene.gather()
		refresh()
		return
	_busy = true
	for c in _root.get_children():
		c.queue_free()
	var h: Dictionary = _queue.pop_front()
	scene.show_people(false)
	var p := Site.FIRE + Vector2(0.2, 1.7)
	var at := Vector3(p.x, world.data.height_at(p), p.y)
	world.camera.fly_to(at + Vector3(0.55, 0.42, 0), 0.0, deg_to_rad(16), 3.2)
	_light.position = at + Vector3(0, 3.3, 0)
	_light.visible = true
	_light_k = 0.0
	(_light.mesh as CylinderMesh).material.set_shader_parameter("tint", [Look.color("beam_1"), Look.color("beam_1"), Look.color("beam_3"), Look.color("beam_4"), Look.color("beam_5"), Look.color("beam_6")][h.stars])
	Sfx.play("beam")
	await get_tree().create_timer(0.9).timeout
	if not is_inside_tree():
		return
	_newcomer = HeroRig.create(h.look, HeroMaker.style(h))
	world.add_child(_newcomer)
	world.weather.add_surface(_newcomer.mat)
	_newcomer.position = at
	_newcomer.pose[HeroRig.ROOT] = Vector3(0, 0.5, 0)
	_newcomer.pose[HeroRig.CHEST] = Vector3(0.9, 0, 0)
	Sfx.play("newcomer" if h.stars < 3 else "newcomer_rare")
	var all := Control.new()
	all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(all)
	var v := Ui.column(Look.px("gap"))
	v.add_child(TabPeople.about(self, h))
	v.add_child(Ui.button("Дальше" if _queue.is_empty() else "Следующий, ещё %d" % _queue.size(), next_newcomer, Ui.CORAL, Look.px("button_side")))
	side(all, v, true, Look.px("side_people"))


func _process(dt: float) -> void:
	_clock += dt
	_turn_stage()
	if _newcomer:
		var g := HeroRig.rest(_newcomer.style)
		_newcomer.gait.move(_newcomer, g, Vector2.ZERO, 0.0, 0.0, false, dt)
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
