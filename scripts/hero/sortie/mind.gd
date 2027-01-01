class_name Mind
extends RefCounted
## Ум героя на вылазке. Каждое желание получает оценку числом, побеждает сильнейшее.
## Черты, слабость и мечта меняют оценки через числа soul (Content.soul). У выбора всегда есть причина b.why.
## Само исполнение (удары, шаги, перевязка) остаётся в Sortie.

static var K: Dictionary = Content.mind
static var WISH: Dictionary = Content.mind.wish      ## сила каждого желания
const TICK := 0.28            ## с: в среднем между двумя мыслями, см. K.think


## Черта человека, которая сильнее всего толкает число key вверх (up) или вниз.
static func cause(b: Body, key: String, up := true) -> String:
	var best := ""
	var top := 0.0
	for t: String in b.hero.get("traits", []):
		var d: float = (Content.traits[t].do.get(key, Content.usual[key]) - Content.usual[key]) * (1.0 if up else -1.0)
		if d > top:
			top = d
			best = t
	return best


## Черта проявилась на деле: игрок узнаёт о ней.
static func reveal(s: Sortie, b: Body, t: String) -> void:
	if t == "" or b.hero.get("known", [t]).has(t):
		return
	b.hero.known.append(t)
	s.event.emit("trait", b.v3(), [b, t])


static func think(s: Sortie, b: Body) -> void:
	_tidy(s, b)
	b.goal = Vector2.INF
	if b.carried:   # раненого на руках не бросают ради новых мыслей
		b.plan = "carry" if b.ordered not in ["go", "boat"] else {"go": "go", "boat": "boat"}[b.ordered]
		b.goal = SortieHero.haven(s, b) if b.ordered == "" else b.order_at if b.ordered == "go" else s.pier
		b.foe = null
		b.why = "несёт раненого"
		return
	var near := Sight.nearest(s, b, b.pos, Sight.K.far)
	var gap := near.pos.distance_to(b.pos) if near else 99.0
	if near and SortieMove.apart_by_cliff(b, near):   # под обрывом он пока не страшен
		gap += float(K.leash.cliff)
	_weakness(s, b, near)
	var part := b.hp / b.max_hp
	var soul := b.soul
	# оценки: [число, причина, черта, цель]
	var list := {"idle": [WISH.idle, "", "", null]}
	if b.ordered != "":
		list.voice = [float(WISH.voice.base) + float(WISH.voice.trust) * b.trust + float(WISH.voice.awe) * b.awe, "[послушал|послушала] Голос", "", null]
	var hurt := _patient(s, b, near)
	if hurt[1] != null:
		var o: Body = hurt[1]
		var friend: bool = b.hero.bonds.get(str(o.hero.id), 0) >= 4
		var t := cause(b, "save")
		list.save = [float(WISH.save.base) + hurt[0], "там друг, %s" % o.hero.name if friend else "не бросает раненых" if t != "" else "рядом раненый, %s" % o.hero.name, "" if friend else t, o]
	if soul.steady < 0.5 and (b.fear > float(WISH.flee.from) or b.plan == "flee" and b.fear > float(WISH.flee.keep)):
		list.flee = [float(WISH.flee.base) + b.fear, b.dread if b.dread != "" else "страх сильнее", cause(b, "alarm"), null]
	if part < soul.rest and gap < float(WISH.rest.keep if b.wish == "rest" else WISH.rest.near) and s.count(s.heroes, b.pos, 99.0) > 1 and b.rage <= 0.0 and not _last(s, near):
		var t := cause(b, "rest")
		list.rest = [float(WISH.rest.base) + (soul.rest - part) * float(WISH.rest.low), "бережёт себя" if t != "" else "еле стоит на ногах", t, null]
	var z := s.shunned(b, b.pos, 0.5 if b.wish == "avoid" else 0.0)
	if not z.is_empty():   # спиной к врагу, который уже рядом, не уходят
		list.avoid = [WISH.avoid.fight if gap < float(WISH.avoid.near) or z.how[b.id] == "watch" else WISH.avoid.base, "Голос предупредил об этом месте", "", z]
	if s.leaving or s.boat_in and s.boat_left < float(WISH.hurry):
		list.leave = [WISH.leave, "лодка не будет ждать", "", null]
	var foe := _enemy(s, b, near, gap)
	var post := Crew.post(s, b)
	if Quest.busy(s, b, gap):   # пока прикрывают, руки заняты делом
		foe = null
	elif post != Vector2.INF and Crew.rank(b) < 2:
		foe = SortieHero.pick(s, b, s.crew.at, Crew.K.contact)
	var pest := Quest.threat(s, b, gap)
	if pest:
		foe = pest
	var bush := Sight.lair(s, b, near, gap)
	if bush != Vector2.INF and b.ordered == "":
		list.hide = [Sight.K.hide.want, "ждёт в засаде", "", bush]
	if foe:
		list.fight = [WISH.fight, "", "", foe]
	if post != Vector2.INF and foe == null and not Quest.hand(s, b):   # стрелок бьёт из-за строя, как только достаёт
		var solo: float = b.soul.solo
		list.line = [Crew.K.want + float(WISH.line.rally) * b.soul.rally - float(WISH.line.solo) * solo - (float(WISH.line.rage) if b.rage > 0.0 else 0.0), "держит проход", "", post]
	var duty := Quest.post(s, b)
	if duty != Vector2.INF:
		list.duty = [Quest.K.want, Quest.why(s, b), "", duty]
	# сильнейшее желание
	var best := "idle"
	var top := -INF
	for k: String in list:
		var v: float = list[k][0] + (float(K.hold) if k == b.wish else 0.0)
		if v > top:
			top = v
			best = k
	var c: Array = list[best]
	var fresh := best != b.wish
	b.wish = best
	b.sneak = best in ["fight", "duty", "line", "voice", "hide"] and Sight.creeps(s, b, Sight.seen(s, b))
	_into(s, b, best, c[3])
	if best != "fight":
		b.why = Content.say(c[1], b.hero.fem)
	reveal(s, b, c[2])
	if best != "save":
		b.mend = null
	match best:
		"voice":
			_heeding(s, b, near, gap)
		"save":
			if fresh:
				s.say(b, "help", "%s спешит на помощь: %s" % [b.hero.name, (c[3] as Body).hero.name])
			b.plan = "save"
			b.mend = c[3]
		"flee":
			if fresh:
				s.say(b, "fear", "%s отступает: %s" % [b.hero.name, b.why])
				s.deed("fled", b)
				b.ordered = ""
			b.plan = "flee"
			b.goal = s.pier if s.boat_in else SortieHero.haven(s, b)
			b.foe = near if gap < 1.5 and s.facing(b, near) else null
		"rest":
			if fresh:
				s.say(b, "pain", "%s отходит: %s" % [b.hero.name, b.why])
			b.plan = "rest"
			b.goal = SortieHero.haven(s, b)
			b.foe = near if gap < 0.9 else null
		"avoid":
			b.plan = "go"
			b.foe = null
			var out: Vector2 = (b.pos - z.pos).normalized() if b.pos.distance_to(z.pos) > 0.1 else Vector2.DOWN
			b.goal = s.data.nearest_stand(z.pos + out * (z.r + 0.8), b.y + 0.1)
		"line":
			b.plan = "line"
			b.foe = null
			b.goal = c[3]
		"duty":
			b.plan = "work" if Quest.hand(s, b) else "line"
			b.foe = null
			b.goal = c[3]
			if s.foes.is_empty() and s.time - s.spoke > 9.0 and s.rng.randf() < 0.1:
				s.chat(b)
		"hide":
			if fresh:
				s.say(b, "hide", "%s прячется в кустах" % b.hero.name)
			b.plan = "hide"
			b.foe = null
			b.goal = c[3]
		"leave":
			b.ordered = "boat"
			b.own_will = true
			_heeding(s, b, near, gap)
		"fight":
			b.foe = foe
			b.plan = "fight"
			_why_foe(s, b, foe)
		_:
			b.foe = null
			b.why = ""
			_quiet(s, b)


## Знак Голоса больше не нужен: дело сделано, враг убит, место удержано.
static func _tidy(s: Sortie, b: Body) -> void:
	if b.ordered == "kill" and (b.order_foe == null or b.order_foe.dead):
		b.ordered = ""
	if b.ordered == "save" and (b.order_foe == null or not b.order_foe.down or b.order_foe.dead) and b.carried == null:
		b.ordered = ""
	if b.ordered == "go" and b.pos.distance_to(b.order_at) < 0.5:
		b.hold_t -= TICK
		if b.hold_t <= 0.0:
			b.ordered = ""
	if b.ordered == "hide":
		b.hold_t -= TICK
		var near := Sight.nearest(s, b, b.pos, Sight.K.hide.spring)
		if b.hold_t <= 0.0 or near or Sight.exposed(s, b):
			if near:
				s.say(b, "angry", "%s: вперёд!" % b.hero.name)
			for h in s.heroes:   # выскакивают все разом
				if h.ordered == "hide" and (h == b or near):
					h.ordered = ""
					h.lair = Vector2.INF
					h.think = minf(h.think, 0.12)
					if near:
						h.known[near.id] = [s.time, near.pos]


static func _heeding(s: Sortie, b: Body, near: Body, gap: float) -> void:
	match b.ordered:
		"go":
			b.goal = b.order_at
			if b.pos.distance_to(b.order_at) > 0.9 and b.hold_t > 21.0:
				b.plan = "go"
				b.foe = null
				return
			b.hold_t = minf(b.hold_t, 20.9)
			b.foe = SortieHero.pick(s, b, b.order_at, 2.6 if b.style != "bow" and not Content.job(b.trade, "casts") else 7.0)
			b.plan = "fight" if b.foe else "go"
		"hide":
			b.goal = b.order_at
			b.plan = "hide"
			b.foe = null
		"boat":
			b.goal = s.pier
			if s.boat_in or near == null:
				b.plan = "boat"
				b.foe = near if gap < 1.5 and b.pos.distance_to(s.pier) > 1.0 and s.facing(b, near) else null   # дорогу преградили
				if not s.boat_in and b.pos.distance_to(s.pier) < 2.0:
					b.foe = SortieHero.pick(s, b, s.pier, 4.0)
					b.plan = "fight" if b.foe else "boat"
				return
			b.foe = SortieHero.pick(s, b, b.pos if b.pos.distance_to(s.pier) < 3.0 else s.pier, 4.0)
			b.plan = "fight" if b.foe else "boat"
		"kill":
			b.foe = b.order_foe
			b.plan = "fight"
		"save":
			b.plan = "save"
			b.mend = b.order_foe


## Раненый товарищ, к которому тянет сильнее всего: [сила желания, кто].
static func _patient(s: Sortie, b: Body, near: Body) -> Array:
	var w: Dictionary = WISH.save
	var best: Body = null
	var top := 0.0
	for o in s.heroes:
		if not o.down or o.dead or o.carrier or o == b:
			continue
		var d := o.pos.distance_to(b.pos)
		var v: float = b.soul.save + float(b.hero.bonds.get(str(o.hero.id), 0)) * float(w.bond)
		v += float(w.healer) if Content.job(b.trade, "heals") else 0.0
		v += float(w.blood) * (1.0 - o.bleed / s.BLEED) - d * float(w.way) - float(w.foes) * s.count(s.foes, o.pos, 2.0)
		for q in s.heroes:
			if q != b and q.up() and q.mend == o and q.plan == "save":
				v -= float(w.taken)
		if v > top and d < float(w.reach):
			top = v
			best = o
	return [top, best if top > float(w.calm if near == null else w.fight) else null]


## Остался один обычный враг, а своих хотя бы двое: раненые не прячутся от него, а добивают вместе.
static func _last(s: Sortie, near: Body) -> bool:
	return near != null and not Content.foe(near.cls, "big") and Quest.awake(s).size() == 1 and s.count(s.heroes, near.pos, 99.0) > 1


static func _enemy(s: Sortie, b: Body, near: Body, gap: float) -> Body:
	# держатся друг друга: гонятся недалеко, смелые дальше остальных
	var leash: float = b.soul.leash
	if b.style == "bow" or Content.job(b.trade, "support"):
		leash += float(K.leash.shooter)
	if b.wish == "fight":   # уже погнался: не бросает на полдороге и не мечется
		leash += float(K.leash.chase)
	var f := SortieHero.pick(s, b, (b.pos + s.middle(b)) * 0.5, leash)
	return f if f else near if gap < float(K.leash.close) else null


static func _why_foe(s: Sortie, b: Body, f: Body) -> void:
	if f.role == "raze":
		b.why = "не даёт ломать"
	elif Content.foe(f.cls, "big") and b.soul.big > 0.5:
		b.why = "выбирает самого сильного"
		reveal(s, b, cause(b, "big"))
	elif f.foe and f.foe != b and f.foe.team == 0 and f.pos.distance_to(f.foe.pos) < 2.0 and f.pos.distance_to(b.pos) < 2.5:
		b.why = ("прикрывает: %s" if Content.job(f.foe.trade, "prey") else "помогает: %s") % f.foe.hero.name
	elif f.pos.distance_to(b.pos) < 2.0 and s.count(s.heroes, f.pos, 2.0) >= 2 and Crew.astray(s, f):
		b.why = "окружает"
	elif f.hp < f.max_hp * 0.4 and b.soul.finish > 1.5:
		b.why = "добивает раненого"
		reveal(s, b, cause(b, "finish"))
	elif b.rage > 0.0:
		b.why = "в ярости"
		reveal(s, b, cause(b, "wrath"))
	else:
		b.why = ""


## Слабость: у каждого своя. Страх растёт, пока причина рядом.
static func _weakness(s: Sortie, b: Body, near: Body) -> void:
	var w: Dictionary = Content.people.weak.get(b.hero.get("weak", ""), {})
	var f: Dictionary = K.fear
	var on := false
	match b.hero.get("weak", ""):
		"brute": on = s.foes.any(func(o: Body) -> bool: return not o.dead and Content.foe(o.cls, "big") and o.pos.distance_to(b.pos) < float(f.brute))
		"arrows": on = s.shots.any(func(a: Dictionary) -> bool: return a.team == 1 and Vector2(a.p.x, a.p.z).distance_to(b.pos) < float(f.arrows))
		"blood": on = s.heroes.any(func(o: Body) -> bool: return o.down and not o.dead and o.carrier == null and o.pos.distance_to(b.pos) < float(f.blood))
		"alone": on = near != null and not s.heroes.any(func(o: Body) -> bool: return o != b and o.up() and o.pos.distance_to(b.pos) < float(f.alone))
		"crowd": on = s.count(s.foes, b.pos, f.crowd[0]) >= int(f.crowd[1])
		"fire": on = b.burn > 0.0 or s.pyres.any(func(p: Dictionary) -> bool: return Vector2(p.pos.x, p.pos.z).distance_to(b.pos) < float(f.fire))
	if on:
		scare(s, b, float(w.rate) * TICK * float(f.rate))
	elif b.fear < float(f.forget):
		b.dread = ""


static func scare(s: Sortie, b: Body, k: float) -> void:
	var w: Dictionary = Content.people.weak[b.hero.weak]
	b.fear = minf(K.fear.most, b.fear + k * s.comfort(b) * (float(K.fear.brave) if b.spirit == "brave" else 1.0))
	b.dread = w.why
	if b.fear > float(K.fear.pale) and not b.weak_seen:
		b.weak_seen = true
		b.hero["weak_known"] = true
		s.say(b, "fear", "%s бледнеет: %s" % [b.hero.name, w.why])


## Пока тихо: вместе, но не вплотную, каждый занят своим.
static func _quiet(s: Sortie, b: Body) -> void:
	b.plan = "idle"
	if b.last_act < s.time:
		b.last_act = s.time + s.rng.randf_range(4.0, 9.0)
		var spots: Array[Vector2] = [s.camp, s.camp + Vector2(1.5, 1.6), s.camp + Vector2(2.6, 1.5), s.camp + Vector2(-3.0, 0.8), s.pier + Vector2(0.8, -1.2), s.camp + Vector2(0.5, -2.2)]
		var p: Vector2 = spots[s.rng.randi() % spots.size()]
		var mate := s.middle(b)
		if not s.foes.is_empty():   # враг на берегу: собираются вместе
			p = s.middle(null).lerp(s.camp, 0.4)
		elif b.soul.solo < 0.5 and b.pos.distance_to(mate) > 6.0:
			p = mate
		for w in s.zones:   # настороже: встают лицом к опасному месту, чуть в стороне
			if w.how.get(b.id, "") == "watch" and s.foes.is_empty():
				p = w.pos + (s.camp - w.pos).normalized().rotated(s.rng.randf_range(-0.7, 0.7)) * (w.r + 1.3) if w.pos.distance_to(s.camp) > 1.0 else s.camp + Vector2.from_angle(b.id * 1.3) * (w.r + 1.0)
			elif w.how.get(b.id, "") == "shun" and p.distance_to(w.pos) < w.r + 1.0:
				p = w.pos + (b.pos - w.pos).normalized() * (w.r + 1.4)
		p += Vector2.from_angle(s.rng.randf() * TAU) * 1.1
		for w in s.zones:
			if w.how.get(b.id, "") in ["shun", "watch"] and p.distance_to(w.pos) < w.r + 0.7:
				p = w.pos + (p - w.pos).normalized() * (w.r + 0.7)
		b.order_at = s.data.nearest_stand(p, s.data.height_at(p) + 0.1)
		if s.foes.is_empty() and s.time - s.spoke > 7.0 and s.rng.randf() < 0.5:
			s.chat(b)
	b.goal = b.order_at


# ---------- Голос ----------
## Как человек понял «там опасно»: [shun обходит, watch встаёт настороже, bold идёт проверить, deaf не верит; слова; черта].
static func wary(s: Sortie, b: Body, at: Vector2) -> Array:
	var n: String = b.hero.name
	var fem: bool = b.hero.fem
	var w: Dictionary = K.wary
	var v := {
		"shun": float(w.shun.base) + float(w.shun.danger) * float(b.soul.danger) + float(w.shun.fear) * b.fear + float(w.shun.awe) * b.awe,
		"watch": float(w.watch.base) + float(w.watch.craft) * b.craft + (float(w.watch.guard) if b.soul.rally > 0.5 or b.soul.guard > 0.05 else 0.0),
		"bold": float(w.bold.base) + (float(w.bold.steady) if b.soul.steady > 0.5 else 0.0) + float(w.bold.big) * float(b.soul.big) + float(w.bold.craft) * b.craft - float(w.bold.fear) * b.fear,
		"deaf": float(w.deaf.base) - float(w.deaf.trust) * (b.trust - 0.5) - float(w.deaf.obey) * float(b.soul.obey),
	}
	if not s.shunned(b, at, 1.0).is_empty():   # уже сторонится этого места
		v.shun += float(w.shun.again)
	var best := "watch"
	for k: String in v:
		v[k] += s.rng.randf() * float(w.whim)
		if v[k] > v[best]:
			best = k
	var t: String = {"shun": cause(b, "danger"), "bold": cause(b, "steady"), "deaf": cause(b, "obey", false)}.get(best, "")
	var text: String = {
		"shun": "%s обойдёт стороной: %s" % [n, "страшно" if b.fear > float(w.scared) else "лучше поверить Голосу"],
		"watch": "%s держит это место на глазах" % n,
		"bold": "%s идёт проверить, что там" % n,
		"deaf": "%s не верит: %s" % [n, "Голос уже ошибался" if b.trust < float(w.fooled) else "там ничего не видно"],
	}[best]
	if best == "bold":
		b.order_at = s.data.nearest_stand(at, s.data.height_at(at) + 0.1)
		b.last_act = s.time + 7.0
	return [best, Content.say(text, fem), t]


## Человек сам решил войти туда, куда не советовал Голос. Причину он назовёт один раз.
static func _into(s: Sortie, b: Body, wish: String, what: Variant) -> void:
	if wish not in ["save", "fight"] or not what is Body or not s.shunned(b, b.pos).is_empty():
		return
	var z := s.shunned(b, (what as Body).pos)
	if z.is_empty() or z.told.has(b.id):
		return
	z.told[b.id] = true
	s.say(b, "help" if wish == "save" else "angry", "%s всё равно идёт туда: %s" % [b.hero.name, "там раненый, %s" % (what as Body).hero.name if wish == "save" else "больше некому остановить врага"])


## Послушает ли герой знак: {p: вероятность, no: главная причина сомнений, trait}. Одинаково считается для игры и для подсказки.
static func heed(s: Sortie, b: Body, kind: String, at := Vector2.INF, who: Body = null) -> Dictionary:
	var w: Dictionary = K.heed
	var parts: Array = [[(b.trust - 0.5) * float(w.trust), "не доверяет Голосу", ""], [b.soul.obey, "[привык|привыкла] решать [сам|сама]", cause(b, "obey", false)], [float(w.awe) * b.awe, "", ""]]
	var shy: float = b.soul.danger
	match kind:
		"go":
			parts.append([-shy * float(w.go.foe) * mini(s.count(s.foes, at, w.go.near), int(w.go.most)), "там слишком опасно", cause(b, "danger")])
		"kill":
			if who and Content.foe(who.cls, "big"):
				parts.append([-shy * float(w.kill.big) - (float(w.kill.brute) if b.hero.get("weak", "") == "brute" else 0.0), "громила слишком страшен", cause(b, "danger")])
		"save":
			parts.append([(b.soul.save - 1.0) * float(w.save.care), "своя жизнь дороже", cause(b, "save", false)])
			if who:
				var bond := float(b.hero.bonds.get(str(who.hero.id), 0))
				parts.append([bond * float(w.save.friend if bond > 0.0 else w.save.enemy), "давняя вражда с человеком по имени %s" % who.hero.name, ""])
		"boat":
			parts.append([w.boat.base, "", ""])
			if b.rage > 0.0:
				parts.append([-float(w.boat.rage), "[ослеплён|ослеплена] яростью", cause(b, "avenge")])
			for o in s.heroes:
				if o.down and not o.dead and o.carrier == null and o != b:
					parts.append([-float(w.boat.left) * maxf(0.0, b.soul.save - float(w.boat.calm)) - float(w.boat.bond) * maxf(0.0, float(b.hero.bonds.get(str(o.hero.id), 0))), "не уйдёт без раненого, %s" % o.hero.name, cause(b, "save")])
		"hide":   # сидеть в кустах согласны почти все, кроме тех, кому невтерпёж
			parts.append([float(w.hide.base) - float(w.hide.wrath) * float(b.soul.wrath) - float(w.hide.big) * float(b.soul.big), "не [привык|привыкла] прятаться", cause(b, "wrath")])
	if b.fear > float(w.scared[0]) and kind in ["go", "kill", "save"] and b.soul.steady < 0.5:
		parts.append([-float(w.scared[1]), b.dread if b.dread != "" else "страх сильнее", cause(b, "alarm")])
	var p: float = w.base
	var low := 0.0
	var no := ["[решил|решила] по-своему", ""]
	for a: Array in parts:
		p += a[0]
		if a[0] < low:
			low = a[0]
			no = [a[1], a[2]]
	if b.last_sign == kind and s.time - b.sign_t < float(w.again):   # Голос настаивает
		p += float(w.insist)
	return {"p": clampf(p, w.range[0], w.range[1]), "no": Content.say(no[0], b.hero.fem), "trait": no[1]}


static func words(p: float) -> String:
	return "послушает почти наверняка" if p > 0.88 else "скорее послушает" if p > 0.7 else "может ослушаться" if p > 0.45 else "вряд ли послушает"
