class_name Spirit
extends RefCounted
## Дух бойца: одно слово о том, что с ним сейчас. Меняется не чаще раза в K.hold секунд, чтобы его успели прочесть.
## Сам страх и ярость считают Mind и SortieHurt, здесь только итог, который видно на теле, на карточке и в поступках.

static var K: Dictionary = Content.mind.spirit   ## hold: не чаще меняется, quiet: реже этого облачко над головой не появляется


static func of(b: Body) -> String:
	if b.rage > 0.0:
		return "rage"
	if b.wish == "flee" or b.fear > float(K.panic):
		return "panic"
	if b.fear > float(K.fear):
		return "fear"
	var near := b.foe != null and not b.foe.dead and b.foe.pos.distance_to(b.pos) < float(K.brave.near)
	if near and b.fear < float(K.brave.fear) and b.hp > b.max_hp * float(K.brave.hp) and (b.heart > 0.0 or b.soul.steady > 0.5):
		return "brave"
	return ""


static func live(so: Sortie, b: Body, dt: float) -> void:
	b.heart -= dt
	b.spirit_t += dt
	var now := of(b)
	if now == b.spirit or b.spirit_t < float(K.hold):
		return
	b.spirit = now
	b.spirit_t = 0.0
	if now != "" and so.time - b.spirit_at > float(K.quiet):
		b.spirit_at = so.time
		so.event.emit("spirit", b.v3(), b)


## Как человек понял последнее «Опасное место», пока оно действует.
static func heeds(so: Sortie, b: Body) -> String:
	return so.zones[-1].how.get(b.id, "") if not so.zones.is_empty() else ""
