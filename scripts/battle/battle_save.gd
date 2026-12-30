class_name BattleSave
extends RefCounted
## Снимок боя: приложение можно закрыть посреди сражения и продолжить с того же места.
## Ссылки между объектами записываются номерами. Стрелы в полёте и цели бойцов не хранятся: за полсекунды появятся снова.

const PATH := "user://battle.dat"
const SKIP := ["squad", "target", "ship", "shelter", "goal", "near", "men", "spots", "spots_key", "squads", "queue", "owner"]
const FIELDS := ["time", "step_no", "waves", "wave", "wave_timer", "kills", "weather", "supplies", "last_action", "_next", "hold", "army", "wave_men", "eased", "since", "gore", "away"]


static func _plain(o: Object) -> Dictionary:
	var out := {}
	for p: Dictionary in o.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not p.name in SKIP and not p.name.begins_with("v_") and p.name != "shown":
			out[p.name] = o.get(p.name)
	return out


static func _fill(o: Object, d: Dictionary) -> void:
	for k: String in d:
		if d[k] is Array and o.get(k) is Array:
			(o.get(k) as Array).assign(d[k])
		else:
			o.set(k, d[k])


static func pack(b: Battle) -> Dictionary:
	if b.ready_units() < Battle.UNITS:  # недосчитанный шаг сохранять нельзя
		b.finish()
		b.commit()
	var out := {"rng": b.rng.state, "squads": [], "ships": [], "houses": [], "barriers": []}
	for k: String in FIELDS:
		out[k] = b.get(k)
	for h in b.houses:
		out.houses.append([h.hp, h.burnt, h.heat])
	for s in b.squads:
		var men: Array = []
		for m in s.men:
			men.append(_plain(m))
		out.squads.append({"own": _plain(s), "men": men, "ship": b.ships.find(s.ship), "shelter": b.houses.find(s.shelter), "goal": b.houses.find(s.goal)})
	for sh in b.ships:
		out.ships.append({"own": _plain(sh), "squads": sh.squads.filter(func(s: Squad) -> bool: return s in b.squads).map(func(s: Squad) -> int: return s.id), "queue": sh.queue.map(func(m: Soldier) -> int: return m.id)})
	for r in b.barriers:
		out.barriers.append({"own": _plain(r), "owner": r.owner.id if r.owner else -1})
	return out


static func unpack(b: Battle, d: Dictionary) -> void:
	b.squads.clear()
	for k: String in FIELDS:
		b.set(k, d[k])
	b.rng.state = d.rng
	for i in b.houses.size():
		b.houses[i].hp = d.houses[i][0]
		b.houses[i].burnt = d.houses[i][1]
		b.houses[i].heat = d.houses[i][2]
	var by := {}
	var men := {}
	for q: Dictionary in d.squads:
		var s := Squad.new()
		_fill(s, q.own)
		for x: Dictionary in q.men:
			var m := Soldier.new()
			_fill(m, x)
			m.squad = s
			s.men.append(m)
			men[m.id] = m
		s.shelter = b.houses[q.shelter] if q.shelter >= 0 else null
		s.goal = b.houses[q.goal] if q.goal >= 0 else null
		by[s.id] = s
		b.squads.append(s)
	for q: Dictionary in d.ships:
		var sh := Ship.new()
		_fill(sh, q.own)
		for id: int in q.squads:
			if by.has(id):
				sh.squads.append(by[id])
		for id: int in q.queue:
			if men.has(id):
				sh.queue.append(men[id])
		b.ships.append(sh)
	for i in d.squads.size():
		if d.squads[i].ship >= 0:
			b.squads[i].ship = b.ships[d.squads[i].ship]
	for q: Dictionary in d.barriers:
		var r := Barrier.new()
		_fill(r, q.own)
		r.owner = by.get(q.owner)
		b.barriers.append(r)
	b.commit()


## info: что за бой (mode, node, ids, island, sky), state: снимок.
static func store(info: Dictionary, state: Dictionary) -> void:
	var f := FileAccess.open(PATH + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_var({"v": ProjectSettings.get_setting("application/config/version"), "info": info, "state": state})
	f.close()
	DirAccess.rename_absolute(PATH + ".tmp", PATH)


## Пусто, если боя нет или он из другой версии игры: острова могли измениться.
static func load_saved(mode := "") -> Dictionary:
	if not FileAccess.file_exists(PATH):
		return {}
	var f := FileAccess.open(PATH, FileAccess.READ)
	var d: Variant = f.get_var()
	if not d is Dictionary or d.get("v", "") != ProjectSettings.get_setting("application/config/version") or mode != "" and d.info.mode != mode:
		return {}
	return d


static func erase() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
