class_name Spirit
extends RefCounted
## Дух бойца: одно слово о том, что с ним сейчас. Меняется не чаще раза в HOLD секунд, чтобы его успели прочесть.
## Сам страх и ярость считают Mind и SortieHurt, здесь только итог, который видно на теле, на карточке и в поступках.

const HOLD := 2.5
const QUIET := 8.0      ## реже этого облачко над головой не появляется


static func of(b: Body) -> String:
	if b.rage > 0.0:
		return "rage"
	if b.wish == "flee" or b.fear > 1.0:
		return "panic"
	if b.fear > 0.55:
		return "fear"
	var near := b.foe != null and not b.foe.dead and b.foe.pos.distance_to(b.pos) < 4.5
	if near and b.fear < 0.3 and b.hp > b.max_hp * 0.4 and (b.heart > 0.0 or b.soul.steady > 0.5):
		return "brave"
	return ""


static func live(so: Sortie, b: Body, dt: float) -> void:
	b.heart -= dt
	b.spirit_t += dt
	var now := of(b)
	if now == b.spirit or b.spirit_t < HOLD:
		return
	b.spirit = now
	b.spirit_t = 0.0
	if now != "" and so.time - b.spirit_at > QUIET:
		b.spirit_at = so.time
		so.event.emit("spirit", b.v3(), b)


## Как человек понял последнее «Опасное место», пока оно действует.
static func heeds(so: Sortie, b: Body) -> String:
	return so.zones[-1].how.get(b.id, "") if not so.zones.is_empty() else ""
