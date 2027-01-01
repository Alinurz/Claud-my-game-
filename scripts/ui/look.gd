class_name Look
extends RefCounted
## Внешний вид интерфейса и эффектов: цвета, размеры, брызги. Всё лежит в assets/content/look.json.
## Цвет записан как "rrggbb" или [красный, зелёный, синий, прозрачность] от 0 до 1.

static var _t: Dictionary = Content.look
static var _colors: Dictionary = _read(_t.colors)
static var _puffs: Dictionary = _t.puffs


static func color(name: String) -> Color:
	return _colors[name]


## Размер в точках экрана: надписи, кнопки, промежутки, скругления.
static func px(name: String) -> int:
	return int(_t.px[name])


## Цвет значка настроения или решения.
static func mood(kind: String) -> Color:
	return _colors[_t.moods[kind]]


## Брызги: [цвет, размер, скорость].
static func puff(kind: String) -> Array:
	var p: Array = _puffs[kind]
	return [paint(p[0]), p[1], p[2]]


## Что остаётся на земле после шага, падения или удара, см. GroundFx.
static func ground(kind: String) -> Dictionary:
	return _t.ground[kind]


static func paint(v: Variant) -> Color:
	return Color(v as String) if v is String else Color(v[0], v[1], v[2], v[3] if (v as Array).size() > 3 else 1.0)


static func _read(from: Dictionary) -> Dictionary:
	var out := {}
	for k: String in from:
		out[k] = paint(from[k])
	return out
