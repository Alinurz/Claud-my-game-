class_name Person
extends RefCounted
## Один житель поселения: качества (почти не меняются), состояние, отношение к Голосу, связи с людьми, память.

static var KEEP := int(Content.life.numbers.keep)              ## столько воспоминаний хранится подробно, слабые сжимаются в счётчик

var hero: Dictionary          ## кто он: имя, ремесло, черты, прошлое
var q: Dictionary = {}        ## качества 0..1: храбрость, тревожность, устойчивость, эмпатия, гнев, долг, самосохранение, честолюбие, привязанность
var m: Dictionary = {}        ## состояние и отношение к Голосу 0..1: stress, guilt, live, fight, hope, trust, fear, respect, gratitude, hatred, faith
var ties: Dictionary = {}     ## номер человека строкой -> -10..10; у героя это же hero.bonds
var mem: Array[Dictionary] = []   ## {day, kind, who, w}: что запомнил и насколько сильно
var faded: Dictionary = {}    ## kind -> сколько таких воспоминаний стёрлось
var known: Dictionary = {}    ## номера чужих событий, о которых знает
var goal := "dream"           ## dream, revenge, protect, home, survive, teach, strong
var goal_who := ""
var state := "fighter"        ## fighter, retired, dead, left
var how := ""                 ## чем кончилось
var hurt := 0                 ## дней до выздоровления
var rest := 0                 ## дней отдыха
var runs := 0
var group := 0                ## номер круга несогласных
var asked := -99              ## день последней просьбы
var urgent := false           ## случилось важное, пора решать


const SAVED := ["q", "m", "mem", "faded", "known", "goal", "goal_who", "state", "how", "hurt", "rest", "runs", "group", "asked"]


## Новый человек получает качества из черт, знакомый берёт их из своей записи (hero.mind).
func _init(h: Dictionary, rng: RandomNumberGenerator) -> void:
	hero = h
	ties = h.bonds
	if h.get("mind", {}).has("q"):
		for k: String in SAVED:
			if get(k) is Array:
				(get(k) as Array).assign(h.mind[k])
			elif get(k) is int:
				set(k, int(h.mind[k]))
			else:
				set(k, h.mind[k])
		return
	var c := Content.life
	for k: String in c.qualities:
		var v := 0.5 + rng.randf_range(-0.12, 0.12)
		for t: String in h.traits:
			v += c.traits[t].get(k, 0.0)
		q[k] = clampf(v, 0.02, 0.98)
	m = c.start.duplicate()
	# кто больше помнит, тот меньше верит на слово
	m.faith = clampf(m.faith + 0.06 * (2 - int(h.stars)), 0.1, 0.6)
	m.hope = clampf(0.5 + (q.grit - q.anxiety) * 0.3, 0.2, 0.8)


## Записать душу обратно в человека.
func keep() -> void:
	var out := {}
	for k: String in SAVED:
		out[k] = get(k)
	hero.mind = out


func id() -> int:
	return hero.id


func name() -> String:
	return hero.name


func here() -> bool:
	return state == "fighter" or state == "retired"


func tie(o: Person) -> float:
	return ties.get(str(o.id()), 0.0)


func bind(o: Person, d: float) -> void:
	ties[str(o.id())] = clampf(tie(o) + d, -10.0, 10.0)


## Событие меняет состояние. Одно и то же люди переносят по-разному: зависит от качеств.
func feel(kind: String, k := 1.0) -> void:
	var e: Dictionary = Content.life.events[kind]
	for n: String in e:
		var d: float = e[n] * k
		if d > 0.0:
			match n:
				"stress": d *= 1.25 - q.grit * 0.9 + q.anxiety * 0.4
				"fear": d *= 0.4 + q.anxiety * 0.8 + (0.3 - q.courage * 0.3)
				"hatred": d *= 0.35 + q.anger * 1.1
				"guilt": d *= 0.2 + q.empathy * 1.4
				"gratitude", "trust": d *= 1.2 - m.hatred
		elif n in ["trust", "faith"]:
			d *= 1.2 - q.duty * 0.4
		m[n] = clampf(m[n] + d, 0.0, 1.0)
	if absf(k) > 0.4 and kind in ["friend_died", "crucible_friend", "failed", "memory_part", "wounded"]:
		urgent = true


func remember(day: int, kind: String, who: String, w: float) -> void:
	mem.append({"day": day, "kind": kind, "who": who, "w": w})
	if mem.size() > KEEP:
		var low := 0
		for i in mem.size() - 1:   # самое свежее не забывается сразу
			if mem[i].w < mem[low].w:
				low = i
		faded[mem[low].kind] = int(faded.get(mem[low].kind, 0)) + 1
		mem.remove_at(low)


func last(kind: String) -> Dictionary:
	for i in range(mem.size() - 1, -1, -1):
		if mem[i].kind == kind:
			return mem[i]
	return {}


## Время лечит: страх тает быстро, ненависть долго.
func fade() -> void:
	m.stress = maxf(0.0, m.stress - 0.012 - 0.016 * q.grit)
	m.fear = maxf(0.0, m.fear - 0.014)
	m.hatred = maxf(0.0, m.hatred - 0.004 * (1.2 - q.anger))
	m.guilt = maxf(0.0, m.guilt - 0.006)
	m.hope = lerpf(m.hope, 0.35 + 0.3 * q.grit, 0.01)
	m.fight = lerpf(m.fight, 0.45, 0.01)
	m.live = lerpf(m.live, 0.7, 0.01)
	hurt = maxi(0, hurt - 1)
	rest = maxi(0, rest - 1)
	for r in mem:
		r.w *= 0.985
