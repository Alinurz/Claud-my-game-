class_name HeroRules
extends RefCounted
## Регуляторы героев: чувства, умение, враг, добыча и время лагеря. Хранятся вместе с людьми (HeroStore.rules),
## поэтому у «Мастерской» они свои. Меняют только числа: решения люди по-прежнему принимают сами.

## key, название, от, до, шаг, обычное значение, как подписать
const KNOBS := [
	["fear", "Страх", 0, 200, 25, 100, "%"],
	["trust", "Доверие к Голосу", 0, 200, 25, 100, "%"],
	["clumsy", "Неуклюжесть новичков", 0, 200, 25, 100, "%"],
	["foe", "Сила врага", 50, 200, 10, 100, "%"],
	["wits", "Ум врага", 0, 200, 25, 100, "%"],
	["loot", "Добыча", 50, 300, 25, 100, "%"],
	["camp", "Время лагеря без вас", 1, 12, 1, 4, "x"],
]
## Враги вылазки, которых можно выбрать в «Мастерской»: [класс, шаг, предел, название].
const FOES := [["e_grunt", 1, 10, "Налётчики"], ["e_shield", 1, 10, "Щитоносцы"], ["e_bow", 1, 8, "Стрелки"], ["e_runner", 1, 10, "Головорезы"], ["e_brute", 1, 4, "Громилы"]]
const MOST_FOES := 16         ## врагов в одной высадке
static var now := fresh()


static func fresh() -> Dictionary:
	var out := {"them": {}}
	for k: Array in KNOBS:
		out[k[0]] = k[5]
	return out


static func clean(d: Dictionary) -> Dictionary:
	var out := fresh()
	for k: Array in KNOBS:
		if d.has(k[0]):
			out[k[0]] = clampi(int(d[k[0]]), k[2], k[3])
	if d.get("them") is Dictionary:
		var sum := 0
		for f: Array in FOES:
			var n := mini(clampi(int(d.them.get(f[0], 0)), 0, f[2]), MOST_FOES - sum)
			if n > 0:
				out.them[f[0]] = n
				sum += n
	return out


static func k(key: String) -> float:
	return int(now[key]) / 100.0


## Неуклюжесть растягивает или сжимает то, чего человеку не хватает до мастера.
static func craft(c: float) -> float:
	return c if int(now.clumsy) == 100 else clampf(1.0 - (1.0 - c) * k("clumsy"), 0.05, 1.0)


static func trust(t: float) -> float:
	return clampf(t + (k("trust") - 1.0) * 0.5, 0.0, 1.0)
