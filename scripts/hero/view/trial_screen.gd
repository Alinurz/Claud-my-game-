class_name TrialScreen
extends CanvasLayer
## Выбор для «Пробы оружия»: слева свои, справа враги. Кнопка «Бой» начинает сразу.

signal go
signal left

var _root: MarginContainer


func setup() -> void:
	_root = Ui.root(self)
	refresh()


func refresh() -> void:
	for c in _root.get_children():
		c.queue_free()
	var all := Ui.column(Look.px("gap_list"))
	all.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	all.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sides := Ui.row(Look.px("gap_wide"))
	var mine := Ui.column(Look.px("gap_knob"))
	mine.add_child(Ui.label("Свои: %d из %d" % [Trial.count(Trial.ours), HeroStore.TEAM], Look.px("text_strong"), true))
	for a: Array in Trial.ARMS:
		var have := int(Trial.ours[a[0]])
		mine.add_child(Knobs.step(a[0], a[1], str(have), have - 1, have + 1 if Trial.count(Trial.ours) < HeroStore.TEAM else -1, Look.px("button_full"), func(n: int) -> void:
			Trial.ours[a[0]] = n
			refresh()))
	mine.add_child(_skill("ours", Trial.our_skill, func(n: int) -> void: Trial.our_skill = n))
	sides.add_child(Ui.framed(mine))
	var foes := Ui.column(Look.px("gap_knob"))
	foes.add_child(Ui.label("Враги: %d из %d" % [Trial.count(Trial.them), HeroRules.MOST_FOES], Look.px("text_strong"), true))
	for f: Array in HeroRules.FOES:
		var have := int(Trial.them.get(f[0], 0))
		foes.add_child(Knobs.step(f[0], f[3], str(have), have - 1, have + 1 if have < int(f[2]) and Trial.count(Trial.them) < HeroRules.MOST_FOES else -1, Look.px("button_full"), func(n: int) -> void:
			Trial.them = Knobs.with(Trial.them, f[0], n)
			refresh()))
	foes.add_child(_skill("foes", Trial.foe_skill, func(n: int) -> void: Trial.foe_skill = n))
	sides.add_child(Ui.framed(foes))
	var row := Ui.row(Look.px("gap_wide"))
	var title := Ui.label("Проба оружия", Look.px("text_head"), true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	row.add_child(Ui.button("Назад", func() -> void: left.emit(), Ui.DEEP, Look.px("button_pair")))
	var start := Ui.button("Бой", func() -> void: go.emit(), Ui.CORAL, Look.px("button_pair"))
	start.disabled = Trial.count(Trial.ours) == 0 or Trial.count(Trial.them) == 0
	row.add_child(start)
	all.add_child(row)
	all.add_child(sides)
	_root.add_child(Ui.panel(all))


## Умение словом: новички, бывалые, мастера.
func _skill(id: String, now: int, moved: Callable) -> Control:
	return Knobs.step("skill_" + id, "Умение: " + String(Trial.SKILL[now][0]), "", now - 1, now + 1 if now < Trial.SKILL.size() - 1 else -1, Look.px("button_full"), func(n: int) -> void:
		moved.call(n)
		refresh())
