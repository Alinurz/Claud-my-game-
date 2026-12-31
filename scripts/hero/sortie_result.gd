class_name SortieResult
extends CanvasLayer
## Итог вылазки: кто вернулся, кто погиб навсегда, что принесли.

signal closed


func setup(so: Sortie, got: Dictionary) -> void:
	layer = 5
	var shade := ColorRect.new()
	shade.color = Color(0.2, 0.24, 0.32, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var root := Ui.root(self)
	var v := Ui.column(14)
	var safe: Array = got.safe
	v.add_child(Ui.label("Вернулись все" if got.dead.is_empty() else "Не вернулся никто" if safe.is_empty() else "Лодка вернулась, но не все" , 36, true))
	var row := Ui.row(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for b: Body in so.heroes:
		var h: Dictionary = b.hero
		var alive: bool = safe.has(b)
		var c := Ui.column(3)
		c.custom_minimum_size = Vector2(176, 0)
		var p := Portrait.of(h, 120.0)
		p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		p.modulate = Color.WHITE if alive else Color(0.5, 0.5, 0.58)
		c.add_child(p)
		var lines: Array = [[h.name, 23, Ui.INK, true]]
		if alive:
			lines.append(["уровень %d%s" % [h.level, ", новый!" if got.ups.has(h.id) else ""], 18, Color("5fae69") if got.ups.has(h.id) else Ui.SOFT, false])
		else:
			lines.append(["погибла навсегда" if h.fem else "погиб навсегда", 18, Ui.CORAL, false])
		lines.append(["врагов: %d" % b.kills, 18, Ui.INK, false])
		if b.saves > 0:
			lines.append(["спас%s своих: %d" % ["ла" if h.fem else "", b.saves], 18, Color("5fae69"), false])
		for l: Array in lines:
			var t := Ui.label(l[0], l[1], l[3], l[2])
			t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			c.add_child(t)
		var f := Ui.framed(c, 10)
		f.size_flags_vertical = Control.SIZE_FILL
		row.add_child(f)
	v.add_child(row)
	var coin := Ui.row(10)
	coin.add_child(Ui.Icon.new("star", 28.0, Color("6fb0d8")))
	coin.add_child(Ui.label("Кристаллов: +%d. Повержено врагов: %d" % [got.crystals, so.kills], 22))
	v.add_child(coin)
	if got.has("opened"):
		v.add_child(Ui.label("Опасность %d пройдена. Открыта опасность %d" % [so.level, got.opened], 21, true, Color("5fae69")))
	v.add_child(Ui.button("К людям", closed.emit, Ui.CORAL, 400.0))
	var p := Ui.panel(v)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	root.add_child(p)
