class_name SortieResult
extends CanvasLayer
## Итог вылазки: кто вернулся, кто погиб навсегда, что принесли.

signal closed


func setup(so: Sortie, got: Dictionary) -> void:
	layer = 5
	var shade := ColorRect.new()
	shade.color = Look.color("shade_result")
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var root := Ui.root(self)
	var v := Ui.column(Look.px("gap_window"))
	var safe: Array = got.safe
	v.add_child(Ui.label("Вернулись все" if got.dead.is_empty() else "Не вернулся никто" if safe.is_empty() else "Лодка вернулась, но не все" , Look.px("text_result"), true))
	var row := Ui.row(Look.px("gap_wide"))
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for b: Body in so.heroes:
		var h: Dictionary = b.hero
		var alive: bool = safe.has(b)
		var c := Ui.column(Look.px("gap_near"))
		c.custom_minimum_size = Vector2(Look.px("result_card"), 0)
		var p := Portrait.of(h, Look.px("portrait_result"))
		p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		p.modulate = Color.WHITE if alive else Look.color("face_dead")
		c.add_child(p)
		var lines: Array = [[h.name, Look.px("text_name"), Ui.INK, true]]
		if alive:
			lines.append(["уровень %d%s" % [h.level, ", новый!" if got.ups.has(h.id) else ""], Look.px("text_small"), Ui.GOOD if got.ups.has(h.id) else Ui.SOFT, false])
		else:
			lines.append(["погибла навсегда" if h.fem else "погиб навсегда", Look.px("text_small"), Ui.CORAL, false])
		lines.append(["врагов: %d" % b.kills, Look.px("text_small"), Ui.INK, false])
		if b.saves > 0:
			lines.append(["спас%s своих: %d" % ["ла" if h.fem else "", b.saves], Look.px("text_small"), Ui.GOOD, false])
		for l: Array in lines:
			var t := Ui.label(l[0], l[1], l[3], l[2])
			t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			c.add_child(t)
		var f := Ui.framed(c, Look.px("pad_result"))
		f.size_flags_vertical = Control.SIZE_FILL
		row.add_child(f)
	v.add_child(row)
	var coin := Ui.row(Look.px("gap"))
	coin.add_child(Ui.Icon.new("star", Look.px("icon_reward"), Look.color("crystal")))
	coin.add_child(Ui.label("Кристаллов: +%d. Повержено врагов: %d" % [got.crystals, so.kills], Look.px("text_strong")))
	v.add_child(coin)
	if Quest.on(so):
		v.add_child(Ui.label(so.isle.quest.done if so.won() else so.isle.quest.failed, Look.px("text_strong"), true, Ui.GOOD if so.won() else Ui.CORAL))
	if got.has("first") and Homeland.GROW.has(so.start.place):
		v.add_child(Ui.label("Остров спасён и плывёт к вашему дому", Look.px("text"), true, Ui.GOOD))
	if got.has("opened"):
		v.add_child(Ui.label("Опасность %d пройдена. Открыта опасность %d" % [so.level, got.opened], Look.px("text"), true, Ui.GOOD))
	v.add_child(Ui.button("К людям", closed.emit, Ui.CORAL, Look.px("button_result")))
	var p := Ui.panel(v)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	root.add_child(p)
