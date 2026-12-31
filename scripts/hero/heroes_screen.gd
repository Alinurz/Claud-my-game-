class_name HeroesScreen
extends CanvasLayer
## Лагерь на берегу: кто есть, пятёрка на вылазку, призыв по одному человеку и память о погибших.

signal left
signal go(team: Array)

const CAMP := Vector2(-1.0, 3.6)
var store: HeroStore
var world: World
var tab := "people"           ## people, summon, memory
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


func setup(s: HeroStore, w: World) -> void:
	store = s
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
	if store.list.is_empty():
		tab = "summon"
	_ring()
	_show()


## Пятёрка стоит у костра.
func _ring() -> void:
	for r in _rigs:
		r.queue_free()
	_rigs.clear()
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
	_view()


func _view() -> void:
	world.camera.fly_to(Vector3(CAMP.x + (0.0 if tab == "people" else 0.9), 0.75, CAMP.y - 0.6), 0.0, deg_to_rad(20), 4.6)


func _show() -> void:
	for c in _root.get_children():
		c.queue_free()
	var all := Control.new()
	all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(all)
	var top := Ui.row(12)
	all.add_child(top)
	var back := RoundButton.new("back", 58)
	back.pressed.connect(left.emit)
	top.add_child(back)
	for t: Array in [["people", "Люди"], ["summon", "Призыв"], ["memory", "Память"]]:
		top.add_child(Ui.button(t[1], func() -> void:
			tab = t[0]
			_view()
			_show(), Ui.CORAL if tab == t[0] else Ui.TEAL, 130.0))
	var cr := Ui.row(8)
	cr.add_child(Ui.Icon.new("star", 26.0, Color("6fb0d8")))
	cr.add_child(Ui.label("%d" % store.crystals, 24, true))
	var purse := Ui.panel(cr)
	purse.add_theme_stylebox_override("panel", Ui.box(Ui.PAPER, 16, 12))
	top.add_child(purse)
	if tab != "summon":
		_free_l = null
	match tab:
		"people":
			_people(all)
		"summon":
			_summon(all)
		"memory":
			_memory(all)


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
		var f := Face.new(h, store.team.has(h.id), h.id == picked)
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
		_ring()
		_show(), Ui.TEAL, 380.0)
	act.disabled = not inside and store.team.size() >= 5
	d.add_child(act)
	_side(all, d, true, 420.0)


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
	var most := 2
	for o: Dictionary in store.list:
		var k := int(h.bonds.get(str(o.id), 0))
		if k > most:
			most = k
			best = o.name
	if best != "":
		v.add_child(_wrap("Ближе всех: %s" % best, Color("5fae69")))
	var sc := Ui.scroll(v)
	return sc


## Что известно о человеке: две черты, слабость, мечта, приём ремесла и то, что он помнит.
func _facts(h: Dictionary) -> Array:
	var out: Array = []
	for t: String in h.traits:
		out.append(["%s. %s" % [HeroMaker.trait_name(h, t), HeroMaker.trait_about(h, t)], Ui.INK])
	out.append(["Мечта: " + Content.say(Content.people.dreams[h.dream].text, h.fem), Color("b07d24")])
	out.append([Content.trades[h.trade].skill + ".", Color("4f8a8e")])
	out.append([h.story, Ui.SOFT])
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
	for r in _rigs:
		r.visible = false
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

	func _init(who: Dictionary, team: bool, on: bool) -> void:
		h = who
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
