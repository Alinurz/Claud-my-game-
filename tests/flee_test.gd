extends SceneTree
## Рогатки у подножия подъёма: свои проходят и убегают сквозь них, бегство уводит от врага. -- острова
func _initialize() -> void:
	var bad := 0
	for id in OS.get_cmdline_user_args():
		var n := [0, 0, 0, 0, 0]  # заходов, не дошли, перенесено, убежали недалеко, погибли на бегу
		var d := IslandData.open(id)
		for li in d.links.size():
			for cls: String in ["sword", "cavalry", "heavy", "archer"]:
				var l: Dictionary = d.links[li]
				if not d.is_free(l.low) or not d.is_free(l.high):
					continue
				var b := Battle.new(d, 5 + li)
				b.over = 1
				b._raise("barricade", l.low, 0.4 * li, 1.0)
				var k := 0
				for o: Vector2i in d.neighbours(l.low):
					if k < 2 and o != l.high and d.is_free(o):
						b._raise("barricade", o, 0.9 * k, 1.0)
						k += 1
				var s := b.add_squad(0, cls, 8 if cls == "cavalry" else 14, l.high)
				b.station(s, l.high)
				n[0] += 1
				b.order(s, l.low)
				_run(b, 14.0)
				for m in s.men:
					n[1] += int(m.pos.distance_to(m.home) > 0.6)
				n[2] += b.rescued
				b.rescued = 0
				# враг наверху подъёма, отряд ломается у рогаток
				var foe := b.add_squad(1, "e_grunt", 12, l.high)
				var men := s.men.size()
				s.morale = 0.0
				_run(b, 9.0)
				n[2] += b.rescued
				n[4] += men - s.men.size()
				if s.alive() and foe.alive() and s.center.distance_to(foe.center) < 5.0:
					n[3] += 1
		bad += n[1] + n[2]
		print("%s: заходов %d, не дошли %d, перенесено %d, враг рядом после бегства %d, погибло на бегу %d" % ([id] + n))
	quit(1 if bad else 0)


func _run(b: Battle, sec: float) -> void:
	for i in int(sec / Battle.TICK):
		b.tick()
