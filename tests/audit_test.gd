extends SceneTree
## Полные бои с ботом: кто и где упёрся, кого пришлось переносить к своим.
## godot --headless --path . --script tests/audit_test.gd -- isle_14 new_302 ...
func _initialize() -> void:
	for id in OS.get_cmdline_user_args():
		var d := IslandData.open(id)
		var b := Battle.new(d, 7)
		b.wits = true
		var own := OS.has_environment("OWN")  # OWN=1: без бота, отряды решают сами
		b.self_rule = own
		b.waves = WaveMaker.make(6.0, 7, 5, "", 0.6)
		b.wave_timer = 2.0
		var cells := b.deploy_cells(4)
		var i := 0
		for cls: String in ["sword", "archer", "heavy", "spear"]:
			b.add_squad_hero({"cls": cls, "level": 1, "title": cls, "hero": {}}, cells[i]); i += 1
		var bot := BattleBot.new(b)
		var t0 := Time.get_ticks_msec()
		var bad := {}
		var seen := {}
		var still := {}
		var last_r := 0
		var men_t := 0
		for n in 20 * 330:
			if b.over != 0: break
			if not own:
				bot.think(0.05)
			b.tick()
			for s in b.squads:
				for m in s.men:
					men_t += 1
					if (m.stuck > 2.5 or m.idle > 4.0) and not seen.has(m.id):
						seen[m.id] = 1
						var br := b.barriers.filter(func(r: Barrier) -> bool: return r.pos.distance_to(m.pos) < 1.3).map(func(r: Barrier) -> String: return "%s %.1f" % [r.kind, r.pos.distance_to(m.pos)])
						print("  ! %s %.0fс %s%d %s y%.1f дом %s (%.2f) кл %s->%s %s prog %.1f/%.1f/%.1f stuck %.1f idle %.1f late nav %d/%d trail %d преграды %s толпа %d отряд в %.1f погоня %d дрогнул %.0f" % [id, b.time, s.cls, m.id, m.pos, m.y, m.home, m.pos.distance_to(m.home), d.cell_at(m.pos), s.cell, "M" if s.mode else "H", m.prog, s.gone, s.total_len(), m.stuck, m.idle, d.nav(m.pos), d.nav(m.home), m.trail.size(), br, b._all.filter(func(o: Soldier) -> bool: return o.pos.distance_to(m.pos) < 0.6).size(), s.center.distance_to(m.pos), s.chase_id, s.shaken])
					if m.stuck > 1.5 or m.idle > 3.0:
						var k := [s.cls, d.cell_at(m.pos), "march" if s.mode == Squad.Mode.MARCH else "hold"]
						bad[k] = int(bad.get(k, 0)) + 1
				# отряд стоит, хотя идёт
				if s.team == 1 and s.mode == Squad.Mode.MARCH and not s.fighting and s.ship == null:
					var w: Array = still.get(s.id, [s.center, b.time])
					if s.center.distance_to(w[0]) > 0.4: w = [s.center, b.time]
					elif b.time - w[1] > 4.0:
						print("   %s: %s %s стоит на марше с %.0f по %.0f у %s, цель %s этап %s" % [id, "свой" if s.team == 0 else "враг", s.cls, w[1], b.time, d.cell_at(s.center), s.cell, s.stage])
						for m in s.men.slice(0, 5):
							print("      %.2f,%.2f y%.2f home %.2f,%.2f prog %.1f stuck %.1f idle %.1f trail %d tgt %s torch %s down %.1f" % [m.pos.x, m.pos.y, m.y, m.home.x, m.home.y, m.prog, m.stuck, m.idle, m.trail.size(), m.target != null, m.torch, m.down])
						print("      gone %.1f/%.1f anchor %s evade %s skirt %.1f daze %.1f windup %.1f storm %.1f wait %.1f plan %s преграды %s" % [s.gone, s.total_len(), s.anchor, s.evade, s.skirt, s.daze, s.windup, s.storm, s.wait_t, s.plan, b.barriers.filter(func(r: Barrier) -> bool: return r.pos.distance_to(s.center) < 2.5).map(func(r: Barrier) -> String: return r.kind)])
						w = [s.center, b.time + 20.0]
					still[s.id] = w
				else: still.erase(s.id)
			if b.rescued > last_r:
				last_r = b.rescued
		var top := bad.keys()
		top.sort_custom(func(x: Array, y: Array) -> bool: return bad[x] > bad[y])
		print("%s: итог %d за %d с, перенесено %d, упирались %.2f%% времени; %s" % [id, b.over, b.time, b.rescued, 100.0 * bad.values().reduce(func(a: int, c: int) -> int: return a + c, 0) / maxf(men_t, 1.0), str(top.slice(0, 4).map(func(k: Array) -> Array: return [k, bad[k] / 20]))])
	quit()
