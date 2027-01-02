extends SceneTree
## Качество картинки: догадка по видеочипу, чёткость, понижение при тормозах, простой рендер.
## godot --headless --path . --script tests/quality_test.gd
var bad := 0


func _ok(what: String, yes: bool) -> void:
	if not yes:
		bad += 1
		print("FAIL ", what)


func _init() -> void:
	await process_frame
	var t: Dictionary = Content.quality
	for id: String in t.order:
		_ok("уровень «%s» описан" % id, t.levels.has(id))
	for g: Array in t.guess + [["", t.guess_simple], ["", t.guess_else]]:
		_ok("догадка ведёт на настоящий уровень: %s" % g[1], g[1] in t.order)
	for c: Array in [["Adreno (TM) 830", "high"], ["Adreno (TM) 740", "high"], ["Adreno (TM) 642L", "mid"], ["Adreno (TM) 710", "mid"], ["Adreno (TM) 610", "low"], ["Adreno (TM) 619", "mid"], ["Adreno (TM) 505", "low"],
			["Mali-G52 MC2", "low"], ["Mali-G57 MC2", "low"], ["Mali-G68", "mid"], ["Mali-G78", "high"], ["Mali-G715-Immortalis MC11", "high"], ["Mali-T830", "low"], ["PowerVR Rogue GE8320", "low"],
			["NVIDIA GeForce GTX 1060 6GB", "high"], ["NVIDIA GeForce GT 630", "mid"], ["Intel(R) HD Graphics 2500", "low"], ["AMD Radeon RX 580", "high"], ["Apple A13 GPU", "mid"], ["Apple A17 Pro GPU", "high"], ["неведомый", "mid"]]:
		_ok("%s: %s, а не %s" % [c[0], c[1], Quality.guess(c[0], false)], Quality.guess(c[0], false) == c[1])
	_ok("простой рендер начинает с низкого", Quality.guess("Adreno (TM) 830", true) == "low")
	_ok("экран в 720 строк", is_equal_approx(Quality.sharp(t.levels.low, 720.0), 600.0 / 720.0))
	_ok("маленький экран не растягивается", Quality.sharp(t.levels.low, 480.0) == 1.0)
	_ok("высокое как у экрана", Quality.sharp(t.levels.high, 2160.0) == 1.0)
	_watch(t)
	var had := Quality.asked_simple()
	Quality.ask_simple(true)
	_ok("выбор простого рендера записан", Quality.asked_simple() and "gl_compatibility" in FileAccess.get_file_as_string(Quality.RENDER))
	Quality.ask_simple(false)
	_ok("и снят", not Quality.asked_simple())
	Quality.ask_simple(had)
	print("Качество: провалено %d" % bad)
	quit(1 if bad else 0)


## Телефон не успевает: сначала чёткость, потом уровень, и только если тормозит видеочип.
func _watch(t: Dictionary) -> void:
	var q := Quality.new()
	root.add_child(q)
	q.choose("high")
	var vp := root
	for i in 20:
		q._judge(0.5, 0.4)
	_ok("видеочип свободен, чёткость ни при чём", vp.scaling_3d_scale == 1.0)
	for i in 20:
		q._judge(0.5, 0.95)
	_ok("выбранный игроком уровень не меняется", q.level == "high")
	_ok("чёткость упала до предела, %.2f" % vp.scaling_3d_scale, is_equal_approx(vp.scaling_3d_scale, t.levels.high.least))
	q.choose("auto", "high")
	_ok("новый выбор возвращает чёткость", vp.scaling_3d_scale == 1.0)
	var told: Array[String] = []
	q.lowered.connect(func(l: String) -> void: told.append(l))
	for i in 60:
		q._judge(0.5, 0.0)   # простой рендер на телефоне о занятости молчит
	_ok("«Авто» дошло до низкого: %s" % [told], told == (["mid", "low"] as Array[String]))
	for i in 20:
		q._judge(1.0, 0.95)
	_ok("успевает: ничего не трогаем", q.level == "low")
	q.free()
