class_name Trial
extends RefCounted
## «Проба оружия»: кто и против кого выходит на ровную площадку. Настоящих людей и мастерскую не меняет.
## Виды оружия, ступени умения и обычный состав лежат в assets/content/rules.json, раздел trial.

const ISLE := "trial"
static var ARMS: Array = Content.rules.trial.arms
static var SKILL: Array = Content.rules.trial.skill
static var ours: Dictionary = Content.rules.trial.arms.reduce(func(d: Dictionary, a: Array) -> Dictionary: return d.merged({a[0]: int(a[3])}), {})
static var them: Dictionary = Content.rules.trial.foes.duplicate()
static var our_skill := 1
static var foe_skill := 0


static func count(d: Dictionary) -> int:
	return d.values().reduce(func(a: int, b: Variant) -> int: return a + int(b), 0)


static func team(rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var names: Array[String] = []
	for a: Array in ARMS:
		for i in int(ours[a[0]]):
			var h := HeroMaker.make(rng, 1, names, a[2][i % (a[2] as Array).size()])
			h.level = int(SKILL[our_skill][1])
			names.append(String(h.name))
			out.append(h)
	return out


static func foe_level() -> int:
	return int(SKILL[foe_skill][1])


static func rules() -> Dictionary:
	return HeroRules.clean({"them": them})
