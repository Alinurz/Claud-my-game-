class_name SortieSave
extends RefCounted
## Снимок вылазки: приложение можно закрыть посреди боя и продолжить с той же секунды.
## Хранится всё состояние целиком, поэтому продолжение совпадает с вылазкой без перерыва до мелочей.

const PATH := "user://sortie.dat"
const VERSION := 6
const SKIP := ["data", "isle", "rng", "heroes", "foes", "shots", "waves"]
static var path := PATH


static func _plain(o: Object) -> Dictionary:
	var out := {}
	for p: Dictionary in o.get_property_list():
		if not p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE or p.name in SKIP:
			continue
		var v: Variant = o.get(p.name)
		if v is Body:
			out["@" + p.name] = v.id
		elif v == null:
			out["@" + p.name] = -1
		else:
			out[p.name] = v
	return out


static func pack(so: Sortie, place: String) -> Dictionary:
	# погибшие враги уже убраны из списка, но на них ещё может ссылаться стрела или прицел
	var all: Array[Body] = so.heroes + so.foes
	var more: Array[Body] = []
	for b in all:
		for o: Body in [b.foe, b.order_foe, b.mend, b.held, b.held_by]:
			if o and not all.has(o) and not more.has(o):
				more.append(o)
	for s in so.shots:
		if s.by and not all.has(s.by) and not more.has(s.by):
			more.append(s.by)
	var shots: Array = []
	for s in so.shots:
		var c := s.duplicate()
		c.by = s.by.id if s.by else -1
		shots.append(c)
	return {"version": VERSION, "place": place, "own": _plain(so), "rng": so.rng.state, "shots": shots,
		"heroes": so.heroes.map(_plain), "foes": so.foes.map(_plain), "ghosts": more.map(_plain)}


static func unpack(so: Sortie, d: Dictionary) -> void:
	var by := {-1: null}
	var links: Array = []
	so.heroes.clear()
	so.foes.clear()
	for part: String in ["heroes", "foes", "ghosts"]:
		for w: Dictionary in d[part]:
			var b := Body.new()
			for k: String in w:
				if k.begins_with("@"):
					links.append([b, k.substr(1), w[k]])
				elif w[k] is Array:
					(b.get(k) as Array).assign(w[k])
				else:
					b.set(k, w[k])
			by[b.id] = b
			if part == "heroes":
				so.heroes.append(b)
			elif part == "foes":
				so.foes.append(b)
	for l: Array in links:
		if l[1] != "":
			l[0].set(l[1], by.get(l[2]))
	for k: String in d.own:
		if k.begins_with("@"):
			continue
		if d.own[k] is Array:
			(so.get(k) as Array).assign(d.own[k])
		else:
			so.set(k, d.own[k])
	so.shots.clear()
	for s: Dictionary in d.shots:
		var c := s.duplicate()
		c.by = by.get(s.by)
		so.shots.append(c)
	so.rng.state = d.rng


static func write(so: Sortie, place: String) -> void:
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		return
	f.store_var(pack(so, place))
	f.close()
	DirAccess.rename_absolute(path + ".new", path)


## Пусто, если вылазки нет или она из другой версии игры.
static func read() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	var d: Variant = f.get_var()
	return d if d is Dictionary and d.get("version", 0) == VERSION else {}


static func clear() -> void:
	DirAccess.remove_absolute(path)
